import Foundation
import SwiftUI

enum MainTab: String, CaseIterable, Identifiable {
    case traffic = "Traffic"
    case rules = "Rules"
    case client = "API Client"
    case tools = "Tools"
    case settings = "Settings"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .traffic: return "waveform.path.ecg"
        case .rules: return "slider.horizontal.3"
        case .client: return "paperplane.fill"
        case .tools: return "wrench.and.screwdriver.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

@MainActor
final class AppState: ObservableObject {
    // Navigation
    @Published var selectedTab: MainTab = .traffic
    @Published var selectedFlowID: UUID?

    // Core Data
    @Published var flows: [CapturedFlow] = []
    @Published var filter: TrafficFilter = TrafficFilter()
    @Published var settings: AppSettings = AppSettings()

    // Debugging Rules
    @Published var breakpoints: [BreakpointRule] = []
    @Published var mapLocals: [MapLocalRule] = []
    @Published var blockRules: [BlockRule] = []
    @Published var rewriteRules: [RewriteRule] = []
    @Published var scriptRules: [ScriptRule] = []
    @Published var sslEntries: [SSLProxyEntry] = []

    // API Client & Tools State
    @Published var collections: [APICollection] = []
    @Published var environments: [APIEnvironment] = []
    @Published var activeEnvironmentID: UUID?
    @Published var activeDraft: APIRequestDraft = APIRequestDraft()
    @Published var repeaterDraft: APIRequestDraft = APIRequestDraft(name: "Repeater Request", method: "GET", url: "https://httpbin.org/get")
    @Published var comparerLeftText: String = ""
    @Published var comparerRightText: String = ""
    @Published var comparerLeftLabel: String = "Item A"
    @Published var comparerRightLabel: String = "Item B"
    @Published var decoderInput: String = ""
    @Published var toastMessage: String?

    // Services
    let store = SQLiteStore.shared
    let proxyEngine = ProxyEngine()
    let tunnelController = TunnelController()
    let ca = CertificateAuthority.shared
    let biometricAuth = BiometricAuth()
    let breakpointCoordinator = BreakpointCoordinator.shared

    private let keys = (
        settings: "settings.v1",
        breakpoints: "rules.breakpoints.v1",
        mapLocals: "rules.maplocals.v1",
        blocks: "rules.blocks.v1",
        rewrites: "rules.rewrites.v1",
        scripts: "rules.scripts.v1",
        ssl: "rules.ssl.v1",
        collections: "client.collections.v1",
        environments: "client.environments.v1",
        activeEnv: "client.activeEnv.v1"
    )

    init() {
        loadFromStore()
        configureProxyCallbacks()
        if settings.biometricLockEnabled {
            biometricAuth.lockIfEnabled(true)
        }
    }

    // MARK: - Persistence

    private func loadFromStore() {
        settings = store.loadCodable(AppSettings.self, forKey: keys.settings) ?? AppSettings()
        flows = store.loadFlows(limit: settings.maxStoredFlows)
        breakpoints = store.loadCodable([BreakpointRule].self, forKey: keys.breakpoints) ?? []
        mapLocals = store.loadCodable([MapLocalRule].self, forKey: keys.mapLocals) ?? []
        blockRules = store.loadCodable([BlockRule].self, forKey: keys.blocks) ?? [
            BlockRule(name: "Example Analytics Block", matcher: RuleMatcher(pattern: "*.tracker.invalid"), mode: .status403, isEnabled: false)
        ]
        rewriteRules = store.loadCodable([RewriteRule].self, forKey: keys.rewrites) ?? []
        scriptRules = store.loadCodable([ScriptRule].self, forKey: keys.scripts) ?? [
            ScriptRule(name: "Annotate JSON Responses", matcher: RuleMatcher(pattern: "*api*"), sourceCode: ScriptRule.defaultTemplate, isEnabled: false)
        ]
        sslEntries = store.loadCodable([SSLProxyEntry].self, forKey: keys.ssl) ?? [
            SSLProxyEntry(hostPattern: "*.apple.com", decrypt: false, isEnabled: true),
            SSLProxyEntry(hostPattern: "*.icloud.com", decrypt: false, isEnabled: true)
        ]

        if let savedCols = store.loadCodable([APICollection].self, forKey: keys.collections), !savedCols.isEmpty {
            collections = savedCols
        } else {
            collections = [
                APICollection(
                    name: "Starter Collection",
                    description: "Quick smoke-test requests",
                    requests: [
                        APIRequestDraft(name: "HTTPBin GET", method: "GET", url: "https://httpbin.org/get"),
                        APIRequestDraft(name: "HTTPBin POST JSON", method: "POST", url: "https://httpbin.org/post", headers: [HTTPHeader(name: "Content-Type", value: "application/json")], bodyMode: .json, bodyText: "{\n  \"hello\": \"wirelens\"\n}"),
                        APIRequestDraft(name: "Inspect Headers", method: "GET", url: "https://httpbin.org/headers")
                    ]
                )
            ]
        }

        if let savedEnvs = store.loadCodable([APIEnvironment].self, forKey: keys.environments), !savedEnvs.isEmpty {
            environments = savedEnvs
        } else {
            let dev = APIEnvironment(name: "Development", variables: [
                EnvironmentVariable(key: "base_url", value: "https://httpbin.org"),
                EnvironmentVariable(key: "token", value: "dev_sample_token", isSecret: true)
            ])
            let staging = APIEnvironment(name: "Staging", variables: [
                EnvironmentVariable(key: "base_url", value: "https://staging.example.io"),
                EnvironmentVariable(key: "token", value: "stg_sample_token", isSecret: true)
            ])
            environments = [dev, staging]
            activeEnvironmentID = dev.id
        }

        if let envID = store.loadCodable(UUID.self, forKey: keys.activeEnv) {
            activeEnvironmentID = envID
        }
    }

    func persistAll() {
        store.saveCodable(settings, forKey: keys.settings)
        store.saveCodable(breakpoints, forKey: keys.breakpoints)
        store.saveCodable(mapLocals, forKey: keys.mapLocals)
        store.saveCodable(blockRules, forKey: keys.blocks)
        store.saveCodable(rewriteRules, forKey: keys.rewrites)
        store.saveCodable(scriptRules, forKey: keys.scripts)
        store.saveCodable(sslEntries, forKey: keys.ssl)
        store.saveCodable(collections, forKey: keys.collections)
        store.saveCodable(environments, forKey: keys.environments)
        if let envID = activeEnvironmentID {
            store.saveCodable(envID, forKey: keys.activeEnv)
        }
    }

    func persistSettings() { store.saveCodable(settings, forKey: keys.settings) }
    func persistRules() {
        store.saveCodable(breakpoints, forKey: keys.breakpoints)
        store.saveCodable(mapLocals, forKey: keys.mapLocals)
        store.saveCodable(blockRules, forKey: keys.blocks)
        store.saveCodable(rewriteRules, forKey: keys.rewrites)
        store.saveCodable(scriptRules, forKey: keys.scripts)
        store.saveCodable(sslEntries, forKey: keys.ssl)
    }
    func persistCollections() { store.saveCodable(collections, forKey: keys.collections) }
    func persistEnvironments() {
        store.saveCodable(environments, forKey: keys.environments)
        if let envID = activeEnvironmentID {
            store.saveCodable(envID, forKey: keys.activeEnv)
        }
    }

    // MARK: - Proxy Lifecycle

    private func configureProxyCallbacks() {
        proxyEngine.settingsProvider = { [weak self] in
            self?.settings ?? AppSettings()
        }
        proxyEngine.rulesProvider = { [weak self] in
            guard let self = self else { return ([], [], [], [], [], []) }
            return (self.breakpoints, self.mapLocals, self.blockRules, self.rewriteRules, self.scriptRules, self.sslEntries)
        }
        proxyEngine.onFlowUpdated = { [weak self] flow in
            self?.upsertFlow(flow)
        }
    }

    var isCapturing: Bool {
        proxyEngine.isRunning || tunnelController.isTunnelConnected
    }

    func toggleCapture() {
        if isCapturing {
            stopCapture()
        } else {
            startCapture()
        }
    }

    func startCapture() {
        proxyEngine.start(port: settings.proxyPort)
        if settings.captureMode == .packetTunnel {
            tunnelController.startTunnel(proxyPort: settings.proxyPort) { [weak self] ok in
                if !ok {
                    self?.showToast("VPN unavailable — running Manual Proxy on :\(self?.settings.proxyPort ?? 9090)")
                } else {
                    self?.showToast("VPN Tunnel capture started")
                }
            }
        } else {
            showToast("Manual Proxy listening on \(proxyEngine.localIPAddress):\(settings.proxyPort)")
        }
    }

    func stopCapture() {
        tunnelController.stopTunnel()
        proxyEngine.stop()
        showToast("Capture stopped")
    }

    // MARK: - Flows

    var filteredFlows: [CapturedFlow] {
        flows.filter { filter.matches($0) }
    }

    var availableDomains: [String] {
        Array(Set(flows.map { $0.host })).sorted()
    }

    func upsertFlow(_ flow: CapturedFlow) {
        if let idx = flows.firstIndex(where: { $0.id == flow.id }) {
            flows[idx] = flow
        } else {
            flows.insert(flow, at: 0)
            if flows.count > settings.maxStoredFlows {
                flows.removeLast(flows.count - settings.maxStoredFlows)
            }
        }
        store.saveFlow(flow)
    }

    func togglePin(flowID: UUID) {
        guard let idx = flows.firstIndex(where: { $0.id == flowID }) else { return }
        flows[idx].isPinned.toggle()
        store.saveFlow(flows[idx])
    }

    func deleteFlow(flowID: UUID) {
        flows.removeAll { $0.id == flowID }
        if selectedFlowID == flowID { selectedFlowID = nil }
        store.deleteFlow(id: flowID)
    }

    func clearFlows(keepPinned: Bool = true) {
        if keepPinned {
            flows.removeAll { !$0.isPinned }
            store.clearUnpinnedFlows()
        } else {
            flows.removeAll()
            selectedFlowID = nil
            store.clearAllFlows()
        }
        showToast(keepPinned ? "Cleared unpinned requests" : "All traffic cleared")
    }

    func loadSampleSession() {
        let samples = SampleTrafficFactory.makeSampleFlows()
        for sample in samples {
            upsertFlow(sample)
        }
        showToast("Loaded \(samples.count) sample requests")
    }

    // MARK: - Tool Handoffs

    func sendToRepeater(_ flow: CapturedFlow) {
        repeaterDraft = APIRequestDraft.from(flow: flow)
        selectedTab = .tools
        showToast("Sent to Repeater")
    }

    func sendToComposer(_ flow: CapturedFlow) {
        activeDraft = APIRequestDraft.from(flow: flow)
        selectedTab = .client
        showToast("Loaded in API Client")
    }

    func sendToComparer(_ flow: CapturedFlow, slot: Int) {
        let text = flow.rawResponseString + "\n\n---\n\n" + flow.rawRequestString
        if slot == 0 {
            comparerLeftText = text
            comparerLeftLabel = "\(flow.method) \(flow.path) (\(flow.statusCode ?? 0))"
        } else {
            comparerRightText = text
            comparerRightLabel = "\(flow.method) \(flow.path) (\(flow.statusCode ?? 0))"
        }
        showToast("Loaded into Comparer \(slot == 0 ? "A" : "B")")
    }

    func sendToDecoder(_ text: String) {
        decoderInput = text
        selectedTab = .tools
        showToast("Copied to Decoder")
    }

    func activeEnvironment() -> APIEnvironment? {
        environments.first(where: { $0.id == activeEnvironmentID })
    }

    func resolvedString(_ text: String) -> String {
        activeEnvironment()?.resolve(text) ?? text
    }

    // MARK: - Live HTTP Client Execution (used by API Client, Repeater & Batch Runner)

    func executeDraft(_ draft: APIRequestDraft, logToTraffic: Bool = true) async -> CapturedFlow {
        let resolvedURLString = resolvedString(draft.url).trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: resolvedURLString), components.host != nil else {
            return CapturedFlow(
                method: draft.method,
                host: "invalid-url",
                path: resolvedURLString,
                state: .failed,
                errorMessage: "Invalid URL: \(resolvedURLString)"
            )
        }

        // Merge query params
        var queryItems = components.queryItems ?? []
        for p in draft.params where p.isEnabled && !p.name.isEmpty {
            queryItems.append(URLQueryItem(name: resolvedString(p.name), value: resolvedString(p.value)))
        }

        // Apply API Key in query if configured
        if draft.auth.type == .apiKey && draft.auth.apiKeyInQuery && !draft.auth.apiKeyName.isEmpty {
            queryItems.append(URLQueryItem(name: draft.auth.apiKeyName, value: resolvedString(draft.auth.apiKeyValue)))
        }
        if !queryItems.isEmpty { components.queryItems = queryItems }

        guard let finalURL = components.url else {
            return CapturedFlow(method: draft.method, host: components.host ?? "", state: .failed, errorMessage: "Could not construct URL")
        }

        var request = URLRequest(url: finalURL)
        request.httpMethod = draft.method.uppercased()
        request.timeoutInterval = 30

        var headersToSend: [HTTPHeader] = []
        for h in draft.headers where h.isEnabled && !h.name.isEmpty {
            let val = resolvedString(h.value)
            request.setValue(val, forHTTPHeaderField: h.name)
            headersToSend.append(HTTPHeader(name: h.name, value: val))
        }

        // Auth headers
        switch draft.auth.type {
        case .none:
            break
        case .bearer:
            let token = resolvedString(draft.auth.bearerToken)
            if !token.isEmpty {
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                headersToSend.append(HTTPHeader(name: "Authorization", value: "Bearer \(token)"))
            }
        case .basic:
            let raw = "\(resolvedString(draft.auth.username)):\(resolvedString(draft.auth.password))"
            let enc = Data(raw.utf8).base64EncodedString()
            request.setValue("Basic \(enc)", forHTTPHeaderField: "Authorization")
            headersToSend.append(HTTPHeader(name: "Authorization", value: "Basic \(enc)"))
        case .apiKey:
            if !draft.auth.apiKeyInQuery && !draft.auth.apiKeyName.isEmpty {
                let val = resolvedString(draft.auth.apiKeyValue)
                request.setValue(val, forHTTPHeaderField: draft.auth.apiKeyName)
                headersToSend.append(HTTPHeader(name: draft.auth.apiKeyName, value: val))
            }
        case .jwt:
            let token = resolvedString(draft.auth.bearerToken)
            if !token.isEmpty {
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                headersToSend.append(HTTPHeader(name: "Authorization", value: "Bearer \(token)"))
            }
        case .oauth2:
            let token = resolvedString(draft.auth.oauthAccessToken)
            if !token.isEmpty {
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                headersToSend.append(HTTPHeader(name: "Authorization", value: "Bearer \(token)"))
            }
        }

        // Body
        var bodyData = Data()
        switch draft.bodyMode {
        case .none:
            break
        case .json:
            bodyData = Data(resolvedString(draft.bodyText).utf8)
            if request.value(forHTTPHeaderField: "Content-Type") == nil {
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                headersToSend.append(HTTPHeader(name: "Content-Type", value: "application/json"))
            }
        case .raw:
            bodyData = Data(resolvedString(draft.bodyText).utf8)
        case .form:
            bodyData = Data(resolvedString(draft.bodyText).utf8)
            if request.value(forHTTPHeaderField: "Content-Type") == nil {
                request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
                headersToSend.append(HTTPHeader(name: "Content-Type", value: "application/x-www-form-urlencoded"))
            }
        case .graphql:
            let varsObj = (try? JSONSerialization.jsonObject(with: Data(resolvedString(draft.graphQLVariables).utf8))) ?? [:]
            let payload: [String: Any] = [
                "query": resolvedString(draft.graphQLQuery),
                "variables": varsObj
            ]
            bodyData = (try? JSONSerialization.data(withJSONObject: payload, options: [])) ?? Data()
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            headersToSend.append(HTTPHeader(name: "Content-Type", value: "application/json"))
        }

        if !bodyData.isEmpty && !["GET", "HEAD"].contains(request.httpMethod ?? "GET") {
            request.httpBody = bodyData
        }

        var flow = CapturedFlow(
            timestamp: Date(),
            method: draft.method.uppercased(),
            scheme: finalURL.scheme ?? "https",
            host: finalURL.host ?? "",
            port: finalURL.port ?? ((finalURL.scheme == "https") ? 443 : 80),
            path: finalURL.path.isEmpty ? "/" : finalURL.path,
            query: finalURL.query ?? "",
            requestHeaders: headersToSend,
            requestBody: bodyData,
            state: .pending,
            isTLS: finalURL.scheme == "https",
            sourceApp: "WireLens Client"
        )

        let started = Date()
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let totalMs = max(1, Date().timeIntervalSince(started) * 1000)
            if let http = response as? HTTPURLResponse {
                flow.statusCode = http.statusCode
                flow.statusMessage = HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
                flow.responseHeaders = http.allHeaderFields.compactMap { k, v in
                    HTTPHeader(name: "\(k)", value: "\(v)")
                }.sorted { $0.name < $1.name }
            }
            flow.responseBody = data
            flow.state = .completed
            flow.timing = FlowTiming(
                dnsMs: totalMs * 0.08,
                connectMs: totalMs * 0.16,
                tlsMs: flow.isTLS ? totalMs * 0.22 : 0,
                sendMs: totalMs * 0.05,
                waitMs: totalMs * 0.39,
                receiveMs: totalMs * 0.10
            )
        } catch {
            flow.state = .failed
            flow.errorMessage = error.localizedDescription
            flow.timing.waitMs = Date().timeIntervalSince(started) * 1000
        }

        if logToTraffic {
            upsertFlow(flow)
        }
        return flow
    }

    // MARK: - Toast Feedback

    func showToast(_ message: String) {
        toastMessage = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
            if self?.toastMessage == message {
                withAnimation(.easeOut(duration: 0.25)) {
                    self?.toastMessage = nil
                }
            }
        }
    }

    // MARK: - Export / Import HAR

    func exportHARFileURL() -> URL? {
        guard let data = HARCodec.exportJSON(flows: filteredFlows) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("WireLens-Session-\(Int(Date().timeIntervalSince1970)).har")
        try? data.write(to: url)
        return url
    }

    func importHAR(from url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            showToast("Failed to read HAR file")
            return
        }
        let imported = HARCodec.importJSON(data: data)
        guard !imported.isEmpty else {
            showToast("No valid entries in HAR file")
            return
        }
        for f in imported {
            upsertFlow(f)
        }
        showToast("Imported \(imported.count) requests")
    }
}
