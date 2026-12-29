import Foundation

// MARK: - HTTP Key-Value Pair

struct HTTPHeader: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var value: String
    var isEnabled: Bool = true

    init(id: UUID = UUID(), name: String, value: String, isEnabled: Bool = true) {
        self.id = id
        self.name = name
        self.value = value
        self.isEnabled = isEnabled
    }
}

// MARK: - Timing Breakdown

struct FlowTiming: Codable, Hashable {
    var dnsMs: Double = 0
    var connectMs: Double = 0
    var tlsMs: Double = 0
    var sendMs: Double = 0
    var waitMs: Double = 0
    var receiveMs: Double = 0

    var totalMs: Double {
        max(0, dnsMs + connectMs + tlsMs + sendMs + waitMs + receiveMs)
    }

    static let zero = FlowTiming()
}

// MARK: - WebSocket Frame

struct WebSocketFrame: Identifiable, Codable, Hashable {
    enum Direction: String, Codable, CaseIterable {
        case outgoing = "OUT"
        case incoming = "IN"
    }

    enum Opcode: String, Codable, CaseIterable {
        case text = "TEXT"
        case binary = "BIN"
        case ping = "PING"
        case pong = "PONG"
        case close = "CLOSE"
    }

    var id: UUID = UUID()
    var timestamp: Date = Date()
    var direction: Direction
    var opcode: Opcode
    var payloadText: String
    var payloadSize: Int
}

// MARK: - Captured Request / Response State

enum FlowState: String, Codable, CaseIterable {
    case pending = "PENDING"
    case intercepted = "PAUSED"
    case completed = "DONE"
    case failed = "FAILED"
    case blocked = "BLOCKED"
    case mocked = "MOCKED"
    case websocket = "WS"
}

struct CapturedFlow: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var timestamp: Date = Date()
    var method: String = "GET"
    var scheme: String = "https"
    var host: String = ""
    var port: Int = 443
    var path: String = "/"
    var query: String = ""
    var httpVersion: String = "HTTP/1.1"
    var clientAddress: String = "127.0.0.1"

    // Request
    var requestHeaders: [HTTPHeader] = []
    var requestBody: Data = Data()

    // Response
    var statusCode: Int?
    var statusMessage: String = ""
    var responseHeaders: [HTTPHeader] = []
    var responseBody: Data = Data()

    // Metadata
    var state: FlowState = .pending
    var isTLS: Bool = true
    var isDecrypted: Bool = true
    var isPinned: Bool = false
    var isRewritten: Bool = false
    var isScripted: Bool = false
    var tagColorHex: String?
    var note: String = ""
    var errorMessage: String?
    var timing: FlowTiming = .zero
    var webSocketFrames: [WebSocketFrame] = []
    var sourceApp: String = ""

    var urlString: String {
        let defaultPort = (scheme.lowercased() == "https" || scheme.lowercased() == "wss") ? 443 : 80
        let portPart = (port == defaultPort || port == 0) ? "" : ":\(port)"
        let queryPart = query.isEmpty ? "" : "?\(query)"
        return "\(scheme)://\(host)\(portPart)\(path.hasPrefix("/") ? path : "/\(path)")\(queryPart)"
    }

    var contentType: String {
        responseHeaders.first(where: { $0.name.lowercased() == "content-type" })?.value
            ?? requestHeaders.first(where: { $0.name.lowercased() == "content-type" })?.value
            ?? ""
    }

    var requestSizeBytes: Int {
        let hdrs = requestHeaders.reduce(0) { $0 + $1.name.utf8.count + $1.value.utf8.count + 4 }
        return hdrs + requestBody.count
    }

    var responseSizeBytes: Int {
        let hdrs = responseHeaders.reduce(0) { $0 + $1.name.utf8.count + $1.value.utf8.count + 4 }
        return hdrs + responseBody.count
    }

    var queryItems: [HTTPHeader] {
        guard !query.isEmpty else { return [] }
        return query.split(separator: "&").map { pair in
            let parts = pair.split(separator: "=", maxSplits: 1)
            let k = String(parts.first ?? "").removingPercentEncoding ?? String(parts.first ?? "")
            let v = parts.count > 1 ? (String(parts[1]).removingPercentEncoding ?? String(parts[1])) : ""
            return HTTPHeader(name: k, value: v)
        }
    }

    var requestCookies: [HTTPHeader] {
        var result: [HTTPHeader] = []
        for header in requestHeaders where header.name.lowercased() == "cookie" {
            for part in header.value.split(separator: ";") {
                let trimmed = part.trimmingCharacters(in: .whitespaces)
                let kv = trimmed.split(separator: "=", maxSplits: 1)
                if let k = kv.first {
                    result.append(HTTPHeader(name: String(k), value: kv.count > 1 ? String(kv[1]) : ""))
                }
            }
        }
        return result
    }

    var responseCookies: [HTTPHeader] {
        responseHeaders.filter { $0.name.lowercased() == "set-cookie" }.map { h in
            let first = h.value.split(separator: ";", maxSplits: 1).first.map(String.init) ?? h.value
            let kv = first.split(separator: "=", maxSplits: 1)
            let name = kv.first.map(String.init) ?? "cookie"
            let attrs = h.value.dropFirst(first.count).trimmingCharacters(in: CharacterSet(charactersIn: "; "))
            let val = kv.count > 1 ? String(kv[1]) : ""
            return HTTPHeader(name: name, value: attrs.isEmpty ? val : "\(val)  (\(attrs))")
        }
    }

    var requestBodyString: String {
        String(data: requestBody, encoding: .utf8) ?? requestBody.map { String(format: "%02x", $0) }.joined(separator: " ")
    }

    var responseBodyString: String {
        String(data: responseBody, encoding: .utf8) ?? responseBody.map { String(format: "%02x", $0) }.joined(separator: " ")
    }

    var rawRequestString: String {
        let target = query.isEmpty ? path : "\(path)?\(query)"
        var lines = ["\(method) \(target) \(httpVersion)"]
        if !requestHeaders.contains(where: { $0.name.lowercased() == "host" }) {
            lines.append("Host: \(host)")
        }
        for h in requestHeaders where h.isEnabled {
            lines.append("\(h.name): \(h.value)")
        }
        lines.append("")
        if !requestBody.isEmpty {
            lines.append(requestBodyString)
        }
        return lines.joined(separator: "\r\n")
    }

    var rawResponseString: String {
        guard let code = statusCode else { return "(No response received)" }
        let msg = statusMessage.isEmpty ? HTTPURLResponse.localizedString(forStatusCode: code) : statusMessage
        var lines = ["\(httpVersion) \(code) \(msg)"]
        for h in responseHeaders where h.isEnabled {
            lines.append("\(h.name): \(h.value)")
        }
        lines.append("")
        if !responseBody.isEmpty {
            lines.append(responseBodyString)
        }
        return lines.joined(separator: "\r\n")
    }

    var shortDurationLabel: String {
        let ms = timing.totalMs
        if ms <= 0 { return "—" }
        if ms < 1000 { return String(format: "%.0f ms", ms) }
        return String(format: "%.2f s", ms / 1000.0)
    }

    var isGraphQL: Bool {
        path.lowercased().contains("graphql") ||
        (requestBodyString.contains("\"query\"") && contentType.lowercased().contains("json"))
    }
}

// MARK: - Traffic Filter

struct TrafficFilter: Equatable {
    var searchText: String = ""
    var useRegex: Bool = false
    var methods: Set<String> = []
    var statusCategories: Set<Int> = [] // 2, 3, 4, 5
    var contentTypes: Set<String> = []  // json, xml, html, form, image, ws, other
    var selectedDomain: String?
    var pinnedOnly: Bool = false
    var webSocketOnly: Bool = false
    var searchHeadersAndBody: Bool = true

    var isActive: Bool {
        !searchText.isEmpty || !methods.isEmpty || !statusCategories.isEmpty ||
        !contentTypes.isEmpty || selectedDomain != nil || pinnedOnly || webSocketOnly
    }

    mutating func reset() {
        self = TrafficFilter()
    }

    func matches(_ flow: CapturedFlow) -> Bool {
        if pinnedOnly && !flow.isPinned { return false }
        if webSocketOnly && flow.state != .websocket && flow.webSocketFrames.isEmpty { return false }
        if let domain = selectedDomain, flow.host.lowercased() != domain.lowercased() { return false }
        if !methods.isEmpty && !methods.contains(flow.method.uppercased()) { return false }
        if !statusCategories.isEmpty {
            guard let code = flow.statusCode else { return false }
            if !statusCategories.contains(code / 100) { return false }
        }
        if !contentTypes.isEmpty {
            let ct = flow.contentType.lowercased()
            let matched = contentTypes.contains { key in
                switch key {
                case "json": return ct.contains("json")
                case "xml": return ct.contains("xml")
                case "html": return ct.contains("html")
                case "form": return ct.contains("form-urlencoded") || ct.contains("multipart")
                case "image": return ct.contains("image/")
                case "ws": return flow.state == .websocket || !flow.webSocketFrames.isEmpty
                default: return true
                }
            }
            if !matched { return false }
        }
        if !searchText.isEmpty {
            let haystacks: [String]
            if searchHeadersAndBody {
                let reqH = flow.requestHeaders.map { "\($0.name): \($0.value)" }.joined(separator: "\n")
                let resH = flow.responseHeaders.map { "\($0.name): \($0.value)" }.joined(separator: "\n")
                haystacks = [flow.urlString, flow.method, flow.host, reqH, resH,
                             flow.requestBodyString.prefix(8000).description,
                             flow.responseBodyString.prefix(8000).description]
            } else {
                haystacks = [flow.urlString, flow.method, flow.host]
            }
            if useRegex {
                guard let regex = try? NSRegularExpression(pattern: searchText, options: [.caseInsensitive]) else {
                    return false
                }
                let found = haystacks.contains { s in
                    regex.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
                }
                if !found { return false }
            } else {
                let needle = searchText.lowercased()
                if !haystacks.contains(where: { $0.lowercased().contains(needle) }) {
                    return false
                }
            }
        }
        return true
    }
}

// MARK: - Sample Session Factory

enum SampleTrafficFactory {
    static func makeSampleFlows() -> [CapturedFlow] {
        let now = Date()
        return [
            CapturedFlow(
                timestamp: now.addingTimeInterval(-12),
                method: "GET",
                scheme: "https",
                host: "api.wirelens.dev",
                port: 443,
                path: "/v2/workspace/telemetry",
                query: "window=15m&include_metrics=true",
                requestHeaders: [
                    HTTPHeader(name: "Host", value: "api.wirelens.dev"),
                    HTTPHeader(name: "Authorization", value: "Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c3JfODQyMSIsInJvbGUiOiJkZXZlbG9wZXIiLCJleHAiOjE4OTM0NTYwMDB9.sample"),
                    HTTPHeader(name: "Accept", value: "application/json"),
                    HTTPHeader(name: "User-Agent", value: "WireLens/1.0 iOS/18.2"),
                    HTTPHeader(name: "Cookie", value: "wl_session=abc9812def; theme=obsidian")
                ],
                statusCode: 200,
                statusMessage: "OK",
                responseHeaders: [
                    HTTPHeader(name: "Content-Type", value: "application/json; charset=utf-8"),
                    HTTPHeader(name: "Cache-Control", value: "max-age=60, private"),
                    HTTPHeader(name: "X-Request-Id", value: "req_01JHK98A7B"),
                    HTTPHeader(name: "Server", value: "cloudflare"),
                    HTTPHeader(name: "Set-Cookie", value: "wl_csrf=f49d2a1; Path=/; HttpOnly; Secure")
                ],
                responseBody: Data("""
                {
                  "workspace": "Core Mobile Team",
                  "region": "ap-south-1",
                  "healthy": true,
                  "metrics": {
                    "requests_per_sec": 428.6,
                    "p50_ms": 24,
                    "p95_ms": 112,
                    "error_rate": 0.004
                  },
                  "services": [
                    { "name": "gateway", "status": "up", "latency_ms": 14 },
                    { "name": "auth-edge", "status": "up", "latency_ms": 29 },
                    { "name": "billing-api", "status": "degraded", "latency_ms": 342 }
                  ]
                }
                """.utf8),
                state: .completed,
                isTLS: true,
                isDecrypted: true,
                isPinned: true,
                timing: FlowTiming(dnsMs: 12, connectMs: 28, tlsMs: 41, sendMs: 3, waitMs: 54, receiveMs: 11),
                sourceApp: "Safari"
            ),
            CapturedFlow(
                timestamp: now.addingTimeInterval(-38),
                method: "POST",
                scheme: "https",
                host: "graphql.example.io",
                port: 443,
                path: "/graphql",
                requestHeaders: [
                    HTTPHeader(name: "Host", value: "graphql.example.io"),
                    HTTPHeader(name: "Content-Type", value: "application/json"),
                    HTTPHeader(name: "X-Apollo-Operation-Name", value: "FetchUserProfile")
                ],
                requestBody: Data("""
                {
                  "operationName": "FetchUserProfile",
                  "query": "query FetchUserProfile($id: ID!) { user(id: $id) { id name email plan badges } }",
                  "variables": { "id": "usr_8421" }
                }
                """.utf8),
                statusCode: 200,
                statusMessage: "OK",
                responseHeaders: [
                    HTTPHeader(name: "Content-Type", value: "application/json"),
                    HTTPHeader(name: "X-Cache", value: "MISS")
                ],
                responseBody: Data("""
                {
                  "data": {
                    "user": {
                      "id": "usr_8421",
                      "name": "Aarav Mehta",
                      "email": "aarav@wirelens.dev",
                      "plan": "pro",
                      "badges": ["beta", "contributor"]
                    }
                  }
                }
                """.utf8),
                state: .completed,
                timing: FlowTiming(dnsMs: 8, connectMs: 22, tlsMs: 35, sendMs: 4, waitMs: 88, receiveMs: 9),
                sourceApp: "SampleApp"
            ),
            CapturedFlow(
                timestamp: now.addingTimeInterval(-64),
                method: "POST",
                scheme: "https",
                host: "payments.sandbox.dev",
                port: 443,
                path: "/v1/charges",
                requestHeaders: [
                    HTTPHeader(name: "Host", value: "payments.sandbox.dev"),
                    HTTPHeader(name: "Content-Type", value: "application/json"),
                    HTTPHeader(name: "Idempotency-Key", value: "idem_88420c")
                ],
                requestBody: Data("""
                {"amount":4999,"currency":"USD","customer":"cus_9281","capture":true}
                """.utf8),
                statusCode: 402,
                statusMessage: "Payment Required",
                responseHeaders: [
                    HTTPHeader(name: "Content-Type", value: "application/json"),
                    HTTPHeader(name: "Retry-After", value: "30")
                ],
                responseBody: Data("""
                {"error":{"code":"insufficient_funds","message":"Sandbox card declined for testing.","decline_code":"test_decline"}}
                """.utf8),
                state: .completed,
                timing: FlowTiming(dnsMs: 14, connectMs: 31, tlsMs: 48, sendMs: 5, waitMs: 210, receiveMs: 14),
                sourceApp: "CheckoutDemo"
            ),
            CapturedFlow(
                timestamp: now.addingTimeInterval(-95),
                method: "GET",
                scheme: "https",
                host: "cdn.example.io",
                port: 443,
                path: "/v3/feature-flags.json",
                requestHeaders: [
                    HTTPHeader(name: "Host", value: "cdn.example.io"),
                    HTTPHeader(name: "If-None-Match", value: "\"v3-918a\"")
                ],
                statusCode: 304,
                statusMessage: "Not Modified",
                responseHeaders: [
                    HTTPHeader(name: "ETag", value: "\"v3-918a\""),
                    HTTPHeader(name: "Age", value: "412")
                ],
                state: .mocked,
                timing: FlowTiming(dnsMs: 5, connectMs: 11, tlsMs: 18, sendMs: 2, waitMs: 19, receiveMs: 3),
                sourceApp: "SampleApp"
            ),
            CapturedFlow(
                timestamp: now.addingTimeInterval(-120),
                method: "GET",
                scheme: "wss",
                host: "stream.wirelens.dev",
                port: 443,
                path: "/v1/events",
                requestHeaders: [
                    HTTPHeader(name: "Host", value: "stream.wirelens.dev"),
                    HTTPHeader(name: "Upgrade", value: "websocket"),
                    HTTPHeader(name: "Connection", value: "Upgrade")
                ],
                statusCode: 101,
                statusMessage: "Switching Protocols",
                responseHeaders: [
                    HTTPHeader(name: "Upgrade", value: "websocket"),
                    HTTPHeader(name: "Connection", value: "Upgrade")
                ],
                state: .websocket,
                timing: FlowTiming(dnsMs: 6, connectMs: 19, tlsMs: 29, sendMs: 2, waitMs: 25, receiveMs: 0),
                webSocketFrames: [
                    WebSocketFrame(timestamp: now.addingTimeInterval(-118), direction: .outgoing, opcode: .text, payloadText: "{\"action\":\"subscribe\",\"channel\":\"orders\"}", payloadSize: 41),
                    WebSocketFrame(timestamp: now.addingTimeInterval(-115), direction: .incoming, opcode: .text, payloadText: "{\"event\":\"subscribed\",\"channel\":\"orders\",\"seq\":1}", payloadSize: 50),
                    WebSocketFrame(timestamp: now.addingTimeInterval(-109), direction: .incoming, opcode: .text, payloadText: "{\"event\":\"order.created\",\"id\":\"ord_5512\",\"total\":79.50}", payloadSize: 55),
                    WebSocketFrame(timestamp: now.addingTimeInterval(-102), direction: .outgoing, opcode: .ping, payloadText: "", payloadSize: 0),
                    WebSocketFrame(timestamp: now.addingTimeInterval(-101), direction: .incoming, opcode: .pong, payloadText: "", payloadSize: 0)
                ],
                sourceApp: "OrdersApp"
            ),
            CapturedFlow(
                timestamp: now.addingTimeInterval(-180),
                method: "POST",
                scheme: "https",
                host: "metrics.tracker.invalid",
                port: 443,
                path: "/collect",
                requestHeaders: [
                    HTTPHeader(name: "Host", value: "metrics.tracker.invalid"),
                    HTTPHeader(name: "Content-Type", value: "application/x-www-form-urlencoded")
                ],
                requestBody: Data("event=app_open&device=iphone16&v=1.0".utf8),
                statusCode: 403,
                statusMessage: "Blocked by WireLens",
                responseHeaders: [
                    HTTPHeader(name: "X-WireLens-Action", value: "Blocked")
                ],
                state: .blocked,
                timing: FlowTiming(dnsMs: 0, connectMs: 0, tlsMs: 0, sendMs: 1, waitMs: 1, receiveMs: 0)
            ),
            CapturedFlow(
                timestamp: now.addingTimeInterval(-240),
                method: "PUT",
                scheme: "https",
                host: "api.wirelens.dev",
                port: 443,
                path: "/v2/webhooks/primary",
                requestHeaders: [
                    HTTPHeader(name: "Host", value: "api.wirelens.dev"),
                    HTTPHeader(name: "Content-Type", value: "application/json")
                ],
                requestBody: Data("{\"url\":\"https://hooks.example.io/wl\",\"events\":[\"alert.triggered\"]}".utf8),
                statusCode: 502,
                statusMessage: "Bad Gateway",
                responseHeaders: [
                    HTTPHeader(name: "Content-Type", value: "text/html")
                ],
                responseBody: Data("<html><body><h1>502 Bad Gateway</h1><p>Upstream service timed out.</p></body></html>".utf8),
                state: .completed,
                timing: FlowTiming(dnsMs: 9, connectMs: 25, tlsMs: 39, sendMs: 4, waitMs: 812, receiveMs: 12)
            )
        ]
    }
}
