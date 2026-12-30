import Foundation

// MARK: - Auth Config

enum AuthType: String, Codable, CaseIterable, Identifiable {
    case none = "None"
    case bearer = "Bearer Token"
    case basic = "Basic Auth"
    case apiKey = "API Key"
    case jwt = "JWT Helper"
    case oauth2 = "OAuth 2.0"

    var id: String { rawValue }
}

struct AuthConfig: Codable, Hashable {
    var type: AuthType = .none
    var bearerToken: String = ""
    var username: String = ""
    var password: String = ""
    var apiKeyName: String = "X-API-Key"
    var apiKeyValue: String = ""
    var apiKeyInQuery: Bool = false
    var jwtSecret: String = ""
    var jwtPayloadJSON: String = "{\"sub\":\"dev\",\"iat\":1700000000}"
    var oauthTokenURL: String = ""
    var oauthClientID: String = ""
    var oauthClientSecret: String = ""
    var oauthScope: String = ""
    var oauthAccessToken: String = ""
}

// MARK: - Body Mode

enum RequestBodyMode: String, Codable, CaseIterable, Identifiable {
    case none = "None"
    case json = "JSON"
    case raw = "Raw"
    case form = "Form URL-Encoded"
    case graphql = "GraphQL"

    var id: String { rawValue }
}

// MARK: - API Request Draft

struct APIRequestDraft: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String = "New Request"
    var method: String = "GET"
    var url: String = "https://httpbin.org/get"
    var params: [HTTPHeader] = []
    var headers: [HTTPHeader] = [
        HTTPHeader(name: "Accept", value: "application/json")
    ]
    var bodyMode: RequestBodyMode = .none
    var bodyText: String = ""
    var graphQLQuery: String = "query {\n  viewer {\n    login\n  }\n}"
    var graphQLVariables: String = "{}"
    var auth: AuthConfig = AuthConfig()
    var collectionID: UUID?
    var updatedAt: Date = Date()

    static func from(flow: CapturedFlow) -> APIRequestDraft {
        let mode: RequestBodyMode
        if flow.isGraphQL {
            mode = .graphql
        } else if flow.contentType.lowercased().contains("json") {
            mode = .json
        } else if flow.contentType.lowercased().contains("form-urlencoded") {
            mode = .form
        } else if flow.requestBody.isEmpty {
            mode = .none
        } else {
            mode = .raw
        }

        let headers = flow.requestHeaders.filter {
            !["content-length", "host", "connection"].contains($0.name.lowercased())
        }

        return APIRequestDraft(
            name: "\(flow.method) \(flow.path)",
            method: flow.method,
            url: flow.urlString,
            params: flow.queryItems,
            headers: headers,
            bodyMode: mode,
            bodyText: flow.requestBody.isEmpty ? "" : flow.requestBodyString,
            updatedAt: Date()
        )
    }
}

// MARK: - Collections & Environments

struct APICollection: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var description: String = ""
    var requests: [APIRequestDraft] = []
    var updatedAt: Date = Date()
}

struct EnvironmentVariable: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var key: String
    var value: String
    var isSecret: Bool = false
    var isEnabled: Bool = true
}

struct APIEnvironment: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var variables: [EnvironmentVariable] = []

    func resolve(_ input: String) -> String {
        var result = input
        for variable in variables where variable.isEnabled && !variable.key.isEmpty {
            result = result.replacingOccurrences(of: "{{\(variable.key)}}", with: variable.value)
        }
        return result
    }
}

// MARK: - Batch Runner Result

struct BatchRunResult: Identifiable, Hashable {
    var id: UUID = UUID()
    var index: Int
    var inputValue: String
    var resolvedURL: String
    var statusCode: Int?
    var responseLength: Int
    var durationMs: Double
    var errorMessage: String?
    var flow: CapturedFlow?
}

// MARK: - App Settings

enum CaptureMode: String, Codable, CaseIterable, Identifiable {
    case manualProxy = "Manual Proxy"
    case packetTunnel = "VPN Tunnel"

    var id: String { rawValue }
}

enum NetworkThrottleProfile: String, Codable, CaseIterable, Identifiable {
    case unlimited = "Unlimited"
    case wifiFast = "Fast Wi-Fi"
    case lte4G = "4G LTE"
    case slow3G = "Slow 3G"
    case edge2G = "2G Edge"

    var id: String { rawValue }

    var addedLatencyMs: Int {
        switch self {
        case .unlimited: return 0
        case .wifiFast: return 15
        case .lte4G: return 80
        case .slow3G: return 320
        case .edge2G: return 850
        }
    }

    var bandwidthKBps: Int? {
        switch self {
        case .unlimited: return nil
        case .wifiFast: return 5000
        case .lte4G: return 1200
        case .slow3G: return 150
        case .edge2G: return 40
        }
    }
}

enum AppAppearance: String, Codable, CaseIterable, Identifiable {
    case system = "System"
    case dark = "Dark"
    case amoled = "AMOLED Black"
    case light = "Light"

    var id: String { rawValue }
}

struct AppSettings: Codable, Equatable {
    var proxyPort: Int = 9090
    var captureMode: CaptureMode = .manualProxy
    var allowLANConnections: Bool = true
    var sslDecryptAllByDefault: Bool = true
    var noCaching: Bool = false
    var autoScrollTraffic: Bool = true
    var maxStoredFlows: Int = 2000
    var throttleProfile: NetworkThrottleProfile = .unlimited
    var biometricLockEnabled: Bool = false
    var appearance: AppAppearance = .dark
    var groupByDomain: Bool = false
    var showRawIPAddresses: Bool = false
    var externalProxyEnabled: Bool = false
    var externalProxyHost: String = ""
    var externalProxyPort: Int = 8888
    var certServerPort: Int = 9099
}
