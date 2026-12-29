import Foundation
import Network
import Security

/// On-device HTTP/HTTPS/WebSocket debugging proxy built natively on Apple Network.framework.
/// Supports both Manual Proxy mode (Wi-Fi proxy / LAN QR pairing) and loopback forwarding
/// for Packet Tunnel Provider mode.
final class ProxyEngine: ObservableObject {
    @Published private(set) var isRunning: Bool = false
    @Published private(set) var listeningPort: Int = 9090
    @Published private(set) var localIPAddress: String = NetworkInterfaceHelper.localIPv4Address()
    @Published private(set) var statusMessage: String = "Stopped"
    @Published private(set) var activeConnections: Int = 0

    var onFlowUpdated: ((CapturedFlow) -> Void)?
    var settingsProvider: (() -> AppSettings)?
    var rulesProvider: (() -> (
        breakpoints: [BreakpointRule],
        mapLocals: [MapLocalRule],
        blocks: [BlockRule],
        rewrites: [RewriteRule],
        scripts: [ScriptRule],
        sslEntries: [SSLProxyEntry]
    ))?

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "io.wirelens.proxy", qos: .userInitiated, attributes: .concurrent)
    private let stateLock = NSLock()
    private var activeTLSListeners: [UUID: NWListener] = [:]

    func start(port: Int) {
        stop()
        localIPAddress = NetworkInterfaceHelper.localIPv4Address()
        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(clamping: max(1024, min(65535, port)))) else {
            updateStatus(running: false, message: "Invalid port \(port)")
            return
        }

        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        params.acceptLocalOnly = !(settingsProvider?().allowLANConnections ?? true)

        do {
            let newListener = try NWListener(using: params, on: nwPort)
            newListener.stateUpdateHandler = { [weak self] state in
                guard let self = self else { return }
                switch state {
                case .ready:
                    self.listeningPort = port
                    self.updateStatus(running: true, message: "Listening on \(self.localIPAddress):\(port)")
                case .failed(let error):
                    self.updateStatus(running: false, message: "Proxy error: \(error.localizedDescription)")
                case .cancelled:
                    self.updateStatus(running: false, message: "Stopped")
                default:
                    break
                }
            }
            newListener.newConnectionHandler = { [weak self] connection in
                self?.handleClientConnection(connection, decryptedHost: nil, decryptedPort: nil)
            }
            newListener.start(queue: queue)
            self.listener = newListener
        } catch {
            updateStatus(running: false, message: "Failed to bind port \(port): \(error.localizedDescription)")
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        stateLock.lock()
        let tlsListeners = activeTLSListeners.values
        activeTLSListeners.removeAll()
        stateLock.unlock()
        for l in tlsListeners { l.cancel() }
        updateStatus(running: false, message: "Stopped")
    }

    private func updateStatus(running: Bool, message: String) {
        DispatchQueue.main.async {
            self.isRunning = running
            self.statusMessage = message
        }
    }

    private func adjustConnections(_ delta: Int) {
        DispatchQueue.main.async {
            self.activeConnections = max(0, self.activeConnections + delta)
        }
    }

    // MARK: - Connection Entry Point

    private func handleClientConnection(_ connection: NWConnection, decryptedHost: String?, decryptedPort: Int?) {
        adjustConnections(1)
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled:
                self?.adjustConnections(-1)
            default:
                break
            }
        }
        connection.start(queue: queue)
        readHTTPRequest(from: connection, buffer: Data(), decryptedHost: decryptedHost, decryptedPort: decryptedPort)
    }

    private func readHTTPRequest(
        from client: NWConnection,
        buffer: Data,
        decryptedHost: String?,
        decryptedPort: Int?
    ) {
        client.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self = self else {
                client.cancel()
                return
            }
            if error != nil {
                client.cancel()
                return
            }
            var combined = buffer
            if let data = data, !data.isEmpty {
                combined.append(data)
            }

            if let parsed = HTTPMessageCodec.parseRequest(from: combined) {
                let req = parsed.request
                if req.method.uppercased() == "CONNECT" {
                    self.handleConnectTunnel(req: req, client: client)
                } else {
                    self.handleHTTPRequest(
                        req: req,
                        client: client,
                        isTLS: decryptedHost != nil,
                        overrideHost: decryptedHost,
                        overridePort: decryptedPort
                    )
                }
                return
            }

            if isComplete || combined.count > 16 * 1024 * 1024 {
                client.cancel()
                return
            }
            self.readHTTPRequest(from: client, buffer: combined, decryptedHost: decryptedHost, decryptedPort: decryptedPort)
        }
    }

    // MARK: - Local Certificate & PAC Endpoints

    private func handleSpecialEndpointIfMatched(req: ParsedHTTPRequest, client: NWConnection) -> Bool {
        let host = req.host.lowercased()
        let path = req.path.lowercased()
        let isLocalHost = host == "wirelens.local" || host == "cert.wirelens" ||
            host == "127.0.0.1" || host == "localhost" || host == localIPAddress.lowercased()
        guard isLocalHost else { return false }

        if path == "/ssl" || path == "/cert" || path == "/cert.mobileconfig" {
            guard let config = CertificateAuthority.shared.mobileConfigData else {
                sendSimpleResponse(client: client, status: 500, contentType: "text/plain", body: Data("Root CA not ready".utf8))
                return true
            }
            sendSimpleResponse(
                client: client,
                status: 200,
                contentType: "application/x-apple-aspen-config",
                body: config,
                extraHeaders: ["Content-Disposition": "attachment; filename=\"WireLensRootCA.mobileconfig\""]
            )
            return true
        }

        if path == "/cert.pem" || path == "/ca.pem" {
            let pem = CertificateAuthority.shared.rootCertPEM ?? ""
            sendSimpleResponse(client: client, status: 200, contentType: "application/x-pem-file", body: Data(pem.utf8))
            return true
        }

        if path == "/pac" || path == "/proxy.pac" {
            let pac = """
            function FindProxyForURL(url, host) {
              if (isPlainHostName(host) || shExpMatch(host, "*.local") || host === "127.0.0.1") {
                return "DIRECT";
              }
              return "PROXY \(localIPAddress):\(listeningPort); DIRECT";
            }
            """
            sendSimpleResponse(client: client, status: 200, contentType: "application/x-ns-proxy-autoconfig", body: Data(pac.utf8))
            return true
        }

        if path == "/" || path == "/index.html" {
            let html = """
            <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">
            <title>WireLens Proxy</title>
            <style>body{font-family:-apple-system,sans-serif;background:#090C12;color:#F3F6FC;display:flex;align-items:center;justify-content:center;min-height:100vh;margin:0;padding:24px;box-sizing:border-box}
            .card{max-width:420px;background:#111722;border:1px solid #1F2937;border-radius:20px;padding:28px;text-align:center}
            h1{margin:0 0 8px;font-size:24px}p{color:#94A3B8;font-size:14px;line-height:1.5}
            a.btn{display:block;margin-top:18px;padding:14px;border-radius:12px;background:linear-gradient(135deg,#0EA5E9,#6366F1);color:#fff;text-decoration:none;font-weight:600}
            a.alt{display:block;margin-top:10px;color:#38BDF8;font-size:13px;text-decoration:none}</style></head>
            <body><div class="card"><h1>WireLens</h1>
            <p>Local HTTP/HTTPS Debugging Proxy<br>Listening on <b>\(localIPAddress):\(listeningPort)</b></p>
            <a class="btn" href="/ssl">Install Root CA Profile (.mobileconfig)</a>
            <a class="alt" href="/cert.pem">Download PEM Certificate</a>
            <a class="alt" href="/pac">Download PAC Auto-Config</a>
            <p style="margin-top:18px;font-size:12px">After installing, enable full trust in<br>Settings → General → About → Certificate Trust Settings.</p>
            </div></body></html>
            """
            sendSimpleResponse(client: client, status: 200, contentType: "text/html; charset=utf-8", body: Data(html.utf8))
            return true
        }
        return false
    }

    private func sendSimpleResponse(
        client: NWConnection,
        status: Int,
        contentType: String,
        body: Data,
        extraHeaders: [String: String] = [:]
    ) {
        var hdrs: [HTTPHeader] = [
            HTTPHeader(name: "Content-Type", value: contentType),
            HTTPHeader(name: "Connection", value: "close")
        ]
        for (k, v) in extraHeaders {
            hdrs.append(HTTPHeader(name: k, value: v))
        }
        let res = ParsedHTTPResponse(
            version: "HTTP/1.1",
            statusCode: status,
            statusMessage: HTTPURLResponse.localizedString(forStatusCode: status),
            headers: hdrs,
            body: body
        )
        client.send(content: res.serialize(), completion: .contentProcessed { _ in
            client.cancel()
        })
    }

    // MARK: - HTTP Request Pipeline

    private func handleHTTPRequest(
        req: ParsedHTTPRequest,
        client: NWConnection,
        isTLS: Bool,
        overrideHost: String?,
        overridePort: Int?
    ) {
        if handleSpecialEndpointIfMatched(req: req, client: client) {
            return
        }

        let host = overrideHost ?? req.host
        let port = overridePort ?? req.port
        guard !host.isEmpty else {
            sendSimpleResponse(client: client, status: 400, contentType: "text/plain", body: Data("Missing Host header".utf8))
            return
        }

        let isWSUpgrade = req.headerValue("upgrade")?.lowercased() == "websocket"
        let scheme = isWSUpgrade ? (isTLS ? "wss" : "ws") : (isTLS ? "https" : req.scheme)

        var flow = CapturedFlow(
            timestamp: Date(),
            method: req.method,
            scheme: scheme,
            host: host,
            port: port,
            path: req.path,
            query: req.query,
            httpVersion: req.version,
            clientAddress: extractClientIP(client),
            requestHeaders: req.headers,
            requestBody: req.body,
            state: isWSUpgrade ? .websocket : .pending,
            isTLS: isTLS,
            isDecrypted: true
        )

        let settings = settingsProvider?() ?? AppSettings()
        let emptyRules: (breakpoints: [BreakpointRule], mapLocals: [MapLocalRule], blocks: [BlockRule], rewrites: [RewriteRule], scripts: [ScriptRule], sslEntries: [SSLProxyEntry]) = ([], [], [], [], [], [])
        let rules = rulesProvider?() ?? emptyRules

        Task {
            // 1. Block List
            if let block = RuleEngine.matchingBlockRule(for: flow, rules: rules.blocks) {
                flow.state = .blocked
                flow.statusMessage = block.mode.rawValue
                if block.mode == .dropConnection {
                    flow.errorMessage = "Connection dropped by Block List: \(block.name)"
                    self.emit(flow)
                    client.cancel()
                    return
                }
                let code = block.mode == .status404 ? 404 : 403
                flow.statusCode = code
                flow.responseHeaders = [HTTPHeader(name: "X-WireLens-Blocked", value: block.name)]
                flow.responseBody = Data("Blocked by WireLens rule: \(block.name)".utf8)
                self.emit(flow)
                self.sendSimpleResponse(client: client, status: code, contentType: "text/plain", body: flow.responseBody, extraHeaders: ["X-WireLens-Blocked": block.name])
                return
            }

            // 2. Rewrite rules & No Caching on request
            flow = RuleEngine.applyRequestRewrites(to: flow, rules: rules.rewrites, noCaching: settings.noCaching)

            // 3. JavaScript onRequest scripts
            let reqScript = ScriptingEngine.shared.applyRequestScripts(rules: rules.scripts, to: flow)
            flow = reqScript.flow

            // 4. Breakpoint on request
            if RuleEngine.shouldBreakpointRequest(for: flow, rules: rules.breakpoints) {
                flow.state = .intercepted
                self.emit(flow)
                let action = await BreakpointCoordinator.shared.pause(phase: .request, flow: flow)
                switch action {
                case .drop:
                    flow.state = .blocked
                    flow.errorMessage = "Dropped at request breakpoint"
                    self.emit(flow)
                    client.cancel()
                    return
                case .resume(let edited):
                    flow = edited
                    flow.state = .pending
                }
            }

            // 5. Map Local mock
            if let mock = RuleEngine.matchingMapLocalRule(for: flow, rules: rules.mapLocals) {
                if mock.delayMs > 0 {
                    try? await Task.sleep(nanoseconds: UInt64(mock.delayMs) * 1_000_000)
                }
                flow = RuleEngine.makeMockResponse(from: mock, for: flow)
                flow.timing.waitMs = Double(mock.delayMs)
                self.emit(flow)
                let res = ParsedHTTPResponse(
                    version: "HTTP/1.1",
                    statusCode: flow.statusCode ?? 200,
                    statusMessage: flow.statusMessage,
                    headers: flow.responseHeaders,
                    body: flow.responseBody
                )
                client.send(content: res.serialize(), completion: .contentProcessed { _ in
                    client.cancel()
                })
                return
            }

            // 6. Optional simulated network throttle delay
            if settings.throttleProfile.addedLatencyMs > 0 {
                try? await Task.sleep(nanoseconds: UInt64(settings.throttleProfile.addedLatencyMs) * 1_000_000)
            }

            self.emit(flow)
            self.forwardToUpstream(flow: flow, client: client, isWSUpgrade: isWSUpgrade, settings: settings, rules: rules)
        }
    }

    private func forwardToUpstream(
        flow initialFlow: CapturedFlow,
        client: NWConnection,
        isWSUpgrade: Bool,
        settings: AppSettings,
        rules: (breakpoints: [BreakpointRule], mapLocals: [MapLocalRule], blocks: [BlockRule], rewrites: [RewriteRule], scripts: [ScriptRule], sslEntries: [SSLProxyEntry])
    ) {
        let startTime = Date()
        let connectTargetHost = settings.externalProxyEnabled && !settings.externalProxyHost.isEmpty
            ? settings.externalProxyHost : initialFlow.host
        let connectTargetPort = settings.externalProxyEnabled && !settings.externalProxyHost.isEmpty
            ? settings.externalProxyPort : initialFlow.port

        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(clamping: max(1, min(65535, connectTargetPort)))) else {
            sendSimpleResponse(client: client, status: 502, contentType: "text/plain", body: Data("Invalid upstream port".utf8))
            return
        }

        let parameters: NWParameters
        if initialFlow.isTLS && !settings.externalProxyEnabled {
            let tlsOpts = NWProtocolTLS.Options()
            sec_protocol_options_set_tls_server_name(tlsOpts.securityProtocolOptions, initialFlow.host)
            parameters = NWParameters(tls: tlsOpts)
        } else {
            parameters = NWParameters.tcp
        }

        let upstream = NWConnection(host: NWEndpoint.Host(connectTargetHost), port: nwPort, using: parameters)
        var flow = initialFlow
        var sentAt = Date()

        upstream.stateUpdateHandler = { [weak self] state in
            guard let self = self else { return }
            switch state {
            case .ready:
                let connectedMs = Date().timeIntervalSince(startTime) * 1000
                if flow.isTLS {
                    flow.timing.connectMs = connectedMs * 0.45
                    flow.timing.tlsMs = connectedMs * 0.55
                } else {
                    flow.timing.connectMs = connectedMs
                }
                let originForm = !(settings.externalProxyEnabled && !flow.isTLS)
                let outgoing = ParsedHTTPRequest(
                    method: flow.method,
                    target: originForm ? (flow.query.isEmpty ? flow.path : "\(flow.path)?\(flow.query)") : flow.urlString,
                    version: "HTTP/1.1",
                    headers: flow.requestHeaders,
                    body: flow.requestBody
                ).serializeForUpstream(originForm: originForm)

                sentAt = Date()
                upstream.send(content: outgoing, completion: .contentProcessed { sendErr in
                    if let sendErr = sendErr {
                        flow.state = .failed
                        flow.errorMessage = sendErr.localizedDescription
                        self.emit(flow)
                        client.cancel()
                        upstream.cancel()
                        return
                    }
                    flow.timing.sendMs = max(0.5, Date().timeIntervalSince(sentAt) * 1000)
                    self.readUpstreamResponse(
                        upstream: upstream,
                        client: client,
                        flow: flow,
                        buffer: Data(),
                        sentAt: sentAt,
                        isWSUpgrade: isWSUpgrade,
                        settings: settings,
                        rules: rules
                    )
                })
            case .failed(let error):
                flow.state = .failed
                flow.statusCode = 502
                flow.statusMessage = "Bad Gateway"
                flow.errorMessage = error.localizedDescription
                self.emit(flow)
                self.sendSimpleResponse(client: client, status: 502, contentType: "text/plain", body: Data("Upstream error: \(error.localizedDescription)".utf8))
                upstream.cancel()
            default:
                break
            }
        }
        upstream.start(queue: queue)
    }

    private func readUpstreamResponse(
        upstream: NWConnection,
        client: NWConnection,
        flow initialFlow: CapturedFlow,
        buffer: Data,
        sentAt: Date,
        isWSUpgrade: Bool,
        settings: AppSettings,
        rules: (breakpoints: [BreakpointRule], mapLocals: [MapLocalRule], blocks: [BlockRule], rewrites: [RewriteRule], scripts: [ScriptRule], sslEntries: [SSLProxyEntry])
    ) {
        upstream.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self = self else {
                client.cancel()
                upstream.cancel()
                return
            }

            var combined = buffer
            var flow = initialFlow
            if let data = data, !data.isEmpty {
                if combined.isEmpty {
                    flow.timing.waitMs = max(0.5, Date().timeIntervalSince(sentAt) * 1000)
                }
                combined.append(data)
            }

            let isHEAD = flow.method.uppercased() == "HEAD"
            if let parsed = HTTPMessageCodec.parseResponse(from: combined, expectNoBody: isHEAD, isEOF: isComplete || error != nil) {
                let res = parsed.response
                flow.statusCode = res.statusCode
                flow.statusMessage = res.statusMessage
                flow.responseHeaders = res.headers
                flow.responseBody = res.body
                flow.timing.receiveMs = max(0.5, Date().timeIntervalSince(sentAt) * 1000 - flow.timing.waitMs)

                // WebSocket handshake upgraded!
                if isWSUpgrade && res.statusCode == 101 {
                    flow.state = .websocket
                    self.emit(flow)
                    client.send(content: res.serialize(), completion: .contentProcessed { _ in
                        self.relayWebSocket(client: client, upstream: upstream, flow: flow)
                    })
                    return
                }

                Task {
                    // Rewrite & No Caching on response
                    flow = RuleEngine.applyResponseRewrites(to: flow, rules: rules.rewrites, noCaching: settings.noCaching)

                    // JS onResponse scripts
                    let resScript = ScriptingEngine.shared.applyResponseScripts(rules: rules.scripts, to: flow)
                    flow = resScript.flow

                    // Breakpoint on response
                    if RuleEngine.shouldBreakpointResponse(for: flow, rules: rules.breakpoints) {
                        flow.state = .intercepted
                        self.emit(flow)
                        let action = await BreakpointCoordinator.shared.pause(phase: .response, flow: flow)
                        switch action {
                        case .drop:
                            flow.state = .blocked
                            flow.errorMessage = "Dropped at response breakpoint"
                            self.emit(flow)
                            client.cancel()
                            upstream.cancel()
                            return
                        case .resume(let edited):
                            flow = edited
                        }
                    }

                    flow.state = .completed
                    self.emit(flow)
                    let finalRes = ParsedHTTPResponse(
                        version: "HTTP/1.1",
                        statusCode: flow.statusCode ?? 200,
                        statusMessage: flow.statusMessage,
                        headers: flow.responseHeaders,
                        body: flow.responseBody
                    )
                    client.send(content: finalRes.serialize(), completion: .contentProcessed { _ in
                        client.cancel()
                        upstream.cancel()
                    })
                }
                return
            }

            if isComplete || error != nil {
                flow.state = .failed
                flow.errorMessage = error?.localizedDescription ?? "Incomplete upstream response"
                self.emit(flow)
                client.cancel()
                upstream.cancel()
                return
            }

            self.readUpstreamResponse(
                upstream: upstream,
                client: client,
                flow: flow,
                buffer: combined,
                sentAt: sentAt,
                isWSUpgrade: isWSUpgrade,
                settings: settings,
                rules: rules
            )
        }
    }

    // MARK: - HTTPS CONNECT & TLS MITM Termination

    private func handleConnectTunnel(req: ParsedHTTPRequest, client: NWConnection) {
        let hostPort = req.target.split(separator: ":", maxSplits: 1)
        let host = String(hostPort.first ?? "")
        let port = hostPort.count > 1 ? (Int(hostPort[1]) ?? 443) : 443
        guard !host.isEmpty else {
            client.cancel()
            return
        }

        let settings = settingsProvider?() ?? AppSettings()
        let emptyRules: (breakpoints: [BreakpointRule], mapLocals: [MapLocalRule], blocks: [BlockRule], rewrites: [RewriteRule], scripts: [ScriptRule], sslEntries: [SSLProxyEntry]) = ([], [], [], [], [], [])
        let rules = rulesProvider?() ?? emptyRules
        let shouldDecrypt = RuleEngine.shouldDecryptSSL(
            host: host,
            port: port,
            entries: rules.sslEntries,
            decryptAllByDefault: settings.sslDecryptAllByDefault
        )

        if shouldDecrypt, let identity = CertificateAuthority.shared.identity(forHost: host),
           let secIdentity = sec_identity_create(identity) {
            startTLSBridge(client: client, host: host, port: port, secIdentity: secIdentity)
        } else {
            // Passthrough tunnel (no decryption)
            let flow = CapturedFlow(
                timestamp: Date(),
                method: "CONNECT",
                scheme: "https",
                host: host,
                port: port,
                path: "/",
                clientAddress: extractClientIP(client),
                requestHeaders: req.headers,
                statusCode: 200,
                statusMessage: "Tunnel Established (Passthrough)",
                state: .completed,
                isTLS: true,
                isDecrypted: false
            )
            emit(flow)
            openOpaqueTunnel(client: client, host: host, port: port)
        }
    }

    private func startTLSBridge(client: NWConnection, host: String, port: Int, secIdentity: sec_identity_t) {
        let tlsOptions = NWProtocolTLS.Options()
        sec_protocol_options_set_local_identity(tlsOptions.securityProtocolOptions, secIdentity)
        let params = NWParameters(tls: tlsOptions)
        params.acceptLocalOnly = true
        params.allowLocalEndpointReuse = true

        guard let bridgeListener = try? NWListener(using: params, on: .any) else {
            openOpaqueTunnel(client: client, host: host, port: port)
            return
        }

        let id = UUID()
        stateLock.lock()
        activeTLSListeners[id] = bridgeListener
        stateLock.unlock()

        bridgeListener.newConnectionHandler = { [weak self] tlsClient in
            self?.handleClientConnection(tlsClient, decryptedHost: host, decryptedPort: port)
        }

        bridgeListener.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                guard let localPort = bridgeListener.port else {
                    bridgeListener.cancel()
                    self?.openOpaqueTunnel(client: client, host: host, port: port)
                    return
                }
                let established = Data("HTTP/1.1 200 Connection Established\r\nProxy-Agent: WireLens/1.0\r\n\r\n".utf8)
                client.send(content: established, completion: .contentProcessed { err in
                    if err != nil {
                        bridgeListener.cancel()
                        client.cancel()
                        return
                    }
                    let loopback = NWConnection(host: "127.0.0.1", port: localPort, using: .tcp)
                    loopback.start(queue: self?.queue ?? .global())
                    self?.pipeBidirectional(a: client, b: loopback) {
                        bridgeListener.cancel()
                        self?.stateLock.lock()
                        self?.activeTLSListeners.removeValue(forKey: id)
                        self?.stateLock.unlock()
                    }
                })
            case .failed, .cancelled:
                self?.stateLock.lock()
                self?.activeTLSListeners.removeValue(forKey: id)
                self?.stateLock.unlock()
            default:
                break
            }
        }
        bridgeListener.start(queue: queue)
    }

    private func openOpaqueTunnel(client: NWConnection, host: String, port: Int) {
        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(clamping: max(1, min(65535, port)))) else {
            client.cancel()
            return
        }
        let upstream = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
        upstream.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                let ok = Data("HTTP/1.1 200 Connection Established\r\n\r\n".utf8)
                client.send(content: ok, completion: .contentProcessed { err in
                    if err != nil {
                        client.cancel()
                        upstream.cancel()
                        return
                    }
                    self?.pipeBidirectional(a: client, b: upstream, onClose: {})
                })
            case .failed:
                client.cancel()
                upstream.cancel()
            default:
                break
            }
        }
        upstream.start(queue: queue)
    }

    private func pipeBidirectional(a: NWConnection, b: NWConnection, onClose: @escaping () -> Void) {
        let closeBoth = {
            a.cancel()
            b.cancel()
            onClose()
        }
        forwardStream(from: a, to: b, onDone: closeBoth)
        forwardStream(from: b, to: a, onDone: closeBoth)
    }

    private func forwardStream(from src: NWConnection, to dst: NWConnection, onDone: @escaping () -> Void) {
        src.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            if let data = data, !data.isEmpty {
                dst.send(content: data, completion: .contentProcessed { sendErr in
                    if sendErr != nil || isComplete || error != nil {
                        onDone()
                    } else {
                        self?.forwardStream(from: src, to: dst, onDone: onDone)
                    }
                })
            } else if isComplete || error != nil {
                onDone()
            } else {
                self?.forwardStream(from: src, to: dst, onDone: onDone)
            }
        }
    }

    // MARK: - WebSocket Relay

    private func relayWebSocket(client: NWConnection, upstream: NWConnection, flow initialFlow: CapturedFlow) {
        var flow = initialFlow
        let lock = NSLock()
        let appendFrames: ([WebSocketFrame]) -> Void = { [weak self] frames in
            guard !frames.isEmpty else { return }
            lock.lock()
            flow.webSocketFrames.append(contentsOf: frames)
            if flow.webSocketFrames.count > 500 {
                flow.webSocketFrames.removeFirst(flow.webSocketFrames.count - 500)
            }
            let snapshot = flow
            lock.unlock()
            self?.emit(snapshot)
        }

        func pump(from src: NWConnection, to dst: NWConnection, direction: WebSocketFrame.Direction) {
            src.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, isComplete, error in
                if let data = data, !data.isEmpty {
                    appendFrames(WebSocketCodec.parseFrames(from: data, direction: direction))
                    dst.send(content: data, completion: .contentProcessed { sendErr in
                        if sendErr != nil || isComplete || error != nil {
                            client.cancel()
                            upstream.cancel()
                        } else {
                            pump(from: src, to: dst, direction: direction)
                        }
                    })
                } else {
                    client.cancel()
                    upstream.cancel()
                }
            }
        }

        pump(from: client, to: upstream, direction: .outgoing)
        pump(from: upstream, to: client, direction: .incoming)
    }

    private func emit(_ flow: CapturedFlow) {
        DispatchQueue.main.async {
            self.onFlowUpdated?(flow)
        }
    }

    private func extractClientIP(_ connection: NWConnection) -> String {
        if case let .hostPort(host, _) = connection.endpoint {
            return "\(host)"
        }
        return "127.0.0.1"
    }
}
