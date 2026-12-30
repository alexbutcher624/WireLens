import Foundation

// MARK: - Rule Matching

struct RuleMatcher: Codable, Hashable {
    var pattern: String = "*"
    var isRegex: Bool = false
    var method: String = "ANY"

    func matches(url: String, host: String, method reqMethod: String) -> Bool {
        if method != "ANY" && method.uppercased() != reqMethod.uppercased() {
            return false
        }
        let trimmed = pattern.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "*" { return true }

        if isRegex {
            guard let regex = try? NSRegularExpression(pattern: trimmed, options: [.caseInsensitive]) else {
                return false
            }
            return regex.firstMatch(in: url, range: NSRange(url.startIndex..., in: url)) != nil
        }

        // Wildcard glob -> regex
        let escaped = NSRegularExpression.escapedPattern(for: trimmed)
            .replacingOccurrences(of: "\\*", with: ".*")
            .replacingOccurrences(of: "\\?", with: ".")
        if let regex = try? NSRegularExpression(pattern: escaped, options: [.caseInsensitive]) {
            if regex.firstMatch(in: url, range: NSRange(url.startIndex..., in: url)) != nil {
                return true
            }
            if regex.firstMatch(in: host, range: NSRange(host.startIndex..., in: host)) != nil {
                return true
            }
        }
        return url.localizedCaseInsensitiveContains(trimmed) || host.localizedCaseInsensitiveContains(trimmed)
    }
}

// MARK: - Breakpoint Rule

struct BreakpointRule: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var matcher: RuleMatcher = RuleMatcher()
    var interceptRequest: Bool = true
    var interceptResponse: Bool = true
    var isEnabled: Bool = true
}

// MARK: - Map Local Rule

struct MapLocalRule: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var matcher: RuleMatcher = RuleMatcher()
    var statusCode: Int = 200
    var contentType: String = "application/json"
    var headers: [HTTPHeader] = []
    var bodyText: String = "{\n  \"mocked\": true\n}"
    var localFilePath: String?
    var delayMs: Int = 0
    var isEnabled: Bool = true
}

// MARK: - Block List Rule

struct BlockRule: Identifiable, Codable, Hashable {
    enum Mode: String, Codable, CaseIterable {
        case status403 = "403 Forbidden"
        case status404 = "404 Not Found"
        case dropConnection = "Close Socket"
    }

    var id: UUID = UUID()
    var name: String
    var matcher: RuleMatcher = RuleMatcher()
    var mode: Mode = .status403
    var isEnabled: Bool = true
}

// MARK: - Rewrite Rule

struct RewriteRule: Identifiable, Codable, Hashable {
    enum ActionType: String, Codable, CaseIterable {
        case addRequestHeader = "Add Req Header"
        case removeRequestHeader = "Remove Req Header"
        case replaceRequestBody = "Replace Req Body"
        case addResponseHeader = "Add Res Header"
        case removeResponseHeader = "Remove Res Header"
        case replaceResponseBody = "Replace Res Body"
        case redirectURL = "Redirect URL"
        case overrideStatus = "Override Status"
    }

    var id: UUID = UUID()
    var name: String
    var matcher: RuleMatcher = RuleMatcher()
    var actionType: ActionType = .addResponseHeader
    var key: String = "X-WireLens-Debug"
    var findValue: String = ""
    var replaceValue: String = "true"
    var isRegexReplace: Bool = false
    var isEnabled: Bool = true
}

// MARK: - JavaScript Rule

struct ScriptRule: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var matcher: RuleMatcher = RuleMatcher()
    var sourceCode: String
    var isEnabled: Bool = true
    var lastRunStatus: String = "Ready"
    var updatedAt: Date = Date()

    static let defaultTemplate = """
    // WireLens JavaScript Interceptor
    // Modify request or response objects and return them.

    function onRequest(context, request) {
      request.headers["X-WireLens-Script"] = "active";
      return request;
    }

    function onResponse(context, request, response) {
      // Example: annotate JSON responses
      if (response.headers["Content-Type"] && response.headers["Content-Type"].includes("json")) {
        try {
          var data = JSON.parse(response.body);
          data._wirelens_debug = true;
          response.body = JSON.stringify(data, null, 2);
        } catch (e) {}
      }
      return response;
    }
    """

    static let snippets: [(title: String, code: String)] = [
        ("Add Auth Header", """
        function onRequest(context, request) {
          request.headers["Authorization"] = "Bearer YOUR_TOKEN";
          return request;
        }
        """),
        ("Inject Mock JSON", """
        function onResponse(context, request, response) {
          response.statusCode = 200;
          response.headers["Content-Type"] = "application/json";
          response.body = JSON.stringify({ ok: true, mockedBy: "WireLens" }, null, 2);
          return response;
        }
        """),
        ("Force Error 500", """
        function onResponse(context, request, response) {
          response.statusCode = 500;
          response.body = JSON.stringify({ error: "Simulated server failure" });
          return response;
        }
        """),
        ("Strip Cache Headers", """
        function onResponse(context, request, response) {
          delete response.headers["ETag"];
          delete response.headers["Last-Modified"];
          response.headers["Cache-Control"] = "no-store, no-cache";
          return response;
        }
        """),
        ("Replace Text in Body", """
        function onResponse(context, request, response) {
          if (typeof response.body === "string") {
            response.body = response.body.replace(/production/gi, "staging");
          }
          return response;
        }
        """)
    ]
}

// MARK: - SSL Proxying Rule

struct SSLProxyEntry: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var hostPattern: String
    var port: String = "*"
    var decrypt: Bool = true
    var isEnabled: Bool = true
}

// MARK: - Map Remote Rule

struct MapRemoteRule: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var matcher: RuleMatcher = RuleMatcher()
    var targetScheme: String = "https"
    var targetHost: String = "staging.example.com"
    var targetPort: Int = 443
    var targetPath: String = "" // empty = preserve original path
    var isEnabled: Bool = true
}

// MARK: - Hosts / DNS Override Rule

struct HostOverrideRule: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var hostname: String
    var ipAddress: String
    var isEnabled: Bool = true
}

