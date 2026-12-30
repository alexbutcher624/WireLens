import Foundation
import Network

/// Always-on local HTTP server dedicated to 1-tap Root CA certificate installation in Safari.
/// Because iOS only triggers the native Configuration Profile installer from Safari over HTTP,
/// this server stays ready on localhost:9099 even before proxy capture is toggled on.
final class LocalCertServer: ObservableObject {
    static let shared = LocalCertServer()

    @Published private(set) var isRunning: Bool = false
    @Published private(set) var port: Int = 9099

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "io.wirelens.certserver", qos: .userInitiated)

    var installURL: URL {
        URL(string: "http://127.0.0.1:\(port)/ssl")!
    }

    var lanInstallURL: String {
        "http://\(NetworkInterfaceHelper.localIPv4Address()):\(port)/ssl"
    }

    func startIfNeeded(preferredPort: Int = 9099, proxyPort: Int = 9090) {
        guard !isRunning else { return }
        start(port: preferredPort, proxyPort: proxyPort)
    }

    func start(port: Int = 9099, proxyPort: Int = 9090) {
        stop()
        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(clamping: port)) else { return }
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        params.acceptLocalOnly = false

        guard let newListener = try? NWListener(using: params, on: nwPort) else { return }
        newListener.stateUpdateHandler = { [weak self] state in
            DispatchQueue.main.async {
                switch state {
                case .ready:
                    self?.port = port
                    self?.isRunning = true
                case .failed, .cancelled:
                    self?.isRunning = false
                default:
                    break
                }
            }
        }
        newListener.newConnectionHandler = { [weak self] conn in
            conn.start(queue: self?.queue ?? .global())
            self?.serve(connection: conn, proxyPort: proxyPort)
        }
        newListener.start(queue: queue)
        self.listener = newListener
    }

    func stop() {
        listener?.cancel()
        listener = nil
        DispatchQueue.main.async {
            self.isRunning = false
        }
    }

    private func serve(connection: NWConnection, proxyPort: Int) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self] data, _, _, error in
            guard let self = self, let data = data, error == nil,
                  let text = String(data: data, encoding: .utf8) else {
                connection.cancel()
                return
            }
            let firstLine = text.components(separatedBy: "\r\n").first ?? ""
            let path = firstLine.split(separator: " ").dropFirst().first.map(String.init)?.lowercased() ?? "/"

            if path.hasPrefix("/ssl") || path.hasPrefix("/cert.mobileconfig") || path.hasPrefix("/install") {
                if let profile = CertificateAuthority.shared.mobileConfigData {
                    self.send(
                        connection,
                        status: "200 OK",
                        contentType: "application/x-apple-aspen-config",
                        body: profile,
                        headers: ["Content-Disposition": "attachment; filename=\"WireLensRootCA.mobileconfig\""]
                    )
                } else {
                    self.send(connection, status: "500 Internal Server Error", contentType: "text/plain", body: Data("Root CA unavailable".utf8))
                }
            } else if path.hasPrefix("/cert.pem") || path.hasPrefix("/ca.pem") {
                let pem = CertificateAuthority.shared.rootCertPEM ?? ""
                self.send(connection, status: "200 OK", contentType: "application/x-pem-file", body: Data(pem.utf8))
            } else if path.hasPrefix("/cert.der") || path.hasPrefix("/ca.der") {
                let der = CertificateAuthority.shared.rootCertDER ?? Data()
                self.send(connection, status: "200 OK", contentType: "application/pkix-cert", body: der)
            } else if path.hasPrefix("/pac") {
                let ip = NetworkInterfaceHelper.localIPv4Address()
                let pac = """
                function FindProxyForURL(url, host) {
                  if (isPlainHostName(host) || shExpMatch(host, "*.local") || host === "127.0.0.1" || host === "localhost") {
                    return "DIRECT";
                  }
                  return "PROXY \(ip):\(proxyPort); DIRECT";
                }
                """
                self.send(connection, status: "200 OK", contentType: "application/x-ns-proxy-autoconfig", body: Data(pac.utf8))
            } else {
                let ip = NetworkInterfaceHelper.localIPv4Address()
                let html = """
                <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">
                <title>WireLens Root CA</title>
                <style>
                  *{box-sizing:border-box}
                  body{font-family:-apple-system,BlinkMacSystemFont,sans-serif;background:#070A10;color:#F8FAFC;margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;padding:20px}
                  .card{width:100%;max-width:420px;background:#101722;border:1px solid #1E293B;border-radius:24px;padding:28px;text-align:center;box-shadow:0 24px 80px rgba(0,0,0,.55)}
                  .badge{display:inline-block;padding:6px 12px;border-radius:99px;background:rgba(56,189,248,.14);color:#38BDF8;font-size:12px;font-weight:700;letter-spacing:.04em;margin-bottom:14px}
                  h1{margin:0 0 8px;font-size:26px}
                  p{color:#94A3B8;font-size:14px;line-height:1.55;margin:0 0 18px}
                  .btn{display:block;width:100%;padding:15px;border-radius:14px;background:linear-gradient(135deg,#0EA5E9,#6366F1);color:#fff;font-weight:700;text-decoration:none;font-size:15px}
                  .row{display:flex;gap:10px;margin-top:12px}
                  .alt{flex:1;padding:11px;border-radius:12px;background:#172030;border:1px solid #263244;color:#CBD5E1;text-decoration:none;font-size:13px;font-weight:600}
                  .steps{text-align:left;background:#0B1018;border:1px solid #1E293B;border-radius:14px;padding:14px 16px;margin-top:18px;font-size:13px;color:#CBD5E1;line-height:1.65}
                  .steps b{color:#38BDF8}
                </style></head><body><div class="card">
                  <div class="badge">WIRELENS 2.0</div>
                  <h1>Install Root CA</h1>
                  <p>Tap below to download the local WireLens configuration profile. Proxy: <b>\(ip):\(proxyPort)</b></p>
                  <a class="btn" href="/ssl">Download iOS Profile (.mobileconfig)</a>
                  <div class="row">
                    <a class="alt" href="/cert.pem">PEM Cert</a>
                    <a class="alt" href="/cert.der">DER Cert</a>
                    <a class="alt" href="/pac">PAC File</a>
                  </div>
                  <div class="steps">
                    <b>1.</b> Tap Allow when iOS prompts to download.<br>
                    <b>2.</b> Settings → General → VPN &amp; Device Management → <b>WireLens Root CA</b> → Install.<br>
                    <b>3.</b> Settings → General → About → Certificate Trust Settings → toggle ON <b>WireLens Root CA</b>.
                  </div>
                </div></body></html>
                """
                self.send(connection, status: "200 OK", contentType: "text/html; charset=utf-8", body: Data(html.utf8))
            }
        }
    }

    private func send(
        _ connection: NWConnection,
        status: String,
        contentType: String,
        body: Data,
        headers: [String: String] = [:]
    ) {
        var lines = [
            "HTTP/1.1 \(status)",
            "Content-Type: \(contentType)",
            "Content-Length: \(body.count)",
            "Cache-Control: no-store",
            "Connection: close"
        ]
        for (k, v) in headers { lines.append("\(k): \(v)") }
        var packet = Data((lines.joined(separator: "\r\n") + "\r\n\r\n").utf8)
        packet.append(body)
        connection.send(content: packet, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }
}
