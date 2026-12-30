import Foundation

/// Evaluates Block List, Map Local, Rewrite, Breakpoint, and SSL Proxying rules against flows.
enum RuleEngine {
    static func shouldDecryptSSL(host: String, port: Int, entries: [SSLProxyEntry], decryptAllByDefault: Bool) -> Bool {
        let enabled = entries.filter { $0.isEnabled }
        for entry in enabled {
            let matcher = RuleMatcher(pattern: entry.hostPattern, isRegex: false, method: "ANY")
            let portMatches = entry.port == "*" || entry.port.isEmpty || Int(entry.port) == port
            if portMatches && matcher.matches(url: "https://\(host):\(port)/", host: host, method: "CONNECT") {
                return entry.decrypt
            }
        }
        return decryptAllByDefault
    }

    static func matchingBlockRule(for flow: CapturedFlow, rules: [BlockRule]) -> BlockRule? {
        rules.first { $0.isEnabled && $0.matcher.matches(url: flow.urlString, host: flow.host, method: flow.method) }
    }

    static func matchingMapLocalRule(for flow: CapturedFlow, rules: [MapLocalRule]) -> MapLocalRule? {
        rules.first { $0.isEnabled && $0.matcher.matches(url: flow.urlString, host: flow.host, method: flow.method) }
    }

    static func shouldBreakpointRequest(for flow: CapturedFlow, rules: [BreakpointRule]) -> Bool {
        rules.contains { $0.isEnabled && $0.interceptRequest && $0.matcher.matches(url: flow.urlString, host: flow.host, method: flow.method) }
    }

    static func shouldBreakpointResponse(for flow: CapturedFlow, rules: [BreakpointRule]) -> Bool {
        rules.contains { $0.isEnabled && $0.interceptResponse && $0.matcher.matches(url: flow.urlString, host: flow.host, method: flow.method) }
    }

    static func applyRequestRewrites(to flow: CapturedFlow, rules: [RewriteRule], noCaching: Bool) -> CapturedFlow {
        var out = flow
        var modified = false

        if noCaching {
            out.requestHeaders.removeAll { ["if-none-match", "if-modified-since"].contains($0.name.lowercased()) }
            upsertHeader(name: "Cache-Control", value: "no-cache, no-store, must-revalidate", in: &out.requestHeaders)
            upsertHeader(name: "Pragma", value: "no-cache", in: &out.requestHeaders)
            modified = true
        }

        for rule in rules where rule.isEnabled && rule.matcher.matches(url: flow.urlString, host: flow.host, method: flow.method) {
            switch rule.actionType {
            case .addRequestHeader:
                upsertHeader(name: rule.key, value: rule.replaceValue, in: &out.requestHeaders)
                modified = true
            case .removeRequestHeader:
                out.requestHeaders.removeAll { $0.name.lowercased() == rule.key.lowercased() }
                modified = true
            case .replaceRequestBody:
                let updated = replaceText(in: out.requestBodyString, find: rule.findValue, replace: rule.replaceValue, isRegex: rule.isRegexReplace)
                out.requestBody = Data(updated.utf8)
                modified = true
            case .redirectURL:
                if let target = URL(string: rule.replaceValue), let h = target.host {
                    out.scheme = target.scheme ?? out.scheme
                    out.host = h
                    out.port = target.port ?? (out.scheme == "https" ? 443 : 80)
                    out.path = target.path.isEmpty ? "/" : target.path
                    out.query = target.query ?? ""
                    upsertHeader(name: "Host", value: h, in: &out.requestHeaders)
                    modified = true
                }
            default:
                break
            }
        }
        if modified { out.isRewritten = true }
        return out
    }

    static func applyResponseRewrites(to flow: CapturedFlow, rules: [RewriteRule], noCaching: Bool) -> CapturedFlow {
        var out = flow
        var modified = false

        if noCaching {
            out.responseHeaders.removeAll { ["etag", "last-modified", "expires"].contains($0.name.lowercased()) }
            upsertHeader(name: "Cache-Control", value: "no-store, no-cache, must-revalidate", in: &out.responseHeaders)
            modified = true
        }

        for rule in rules where rule.isEnabled && rule.matcher.matches(url: flow.urlString, host: flow.host, method: flow.method) {
            switch rule.actionType {
            case .addResponseHeader:
                upsertHeader(name: rule.key, value: rule.replaceValue, in: &out.responseHeaders)
                modified = true
            case .removeResponseHeader:
                out.responseHeaders.removeAll { $0.name.lowercased() == rule.key.lowercased() }
                modified = true
            case .replaceResponseBody:
                let updated = replaceText(in: out.responseBodyString, find: rule.findValue, replace: rule.replaceValue, isRegex: rule.isRegexReplace)
                out.responseBody = Data(updated.utf8)
                modified = true
            case .overrideStatus:
                if let code = Int(rule.replaceValue.trimmingCharacters(in: .whitespaces)) {
                    out.statusCode = code
                    out.statusMessage = HTTPURLResponse.localizedString(forStatusCode: code)
                    modified = true
                }
            default:
                break
            }
        }
        if modified { out.isRewritten = true }
        return out
    }

    static func makeMockResponse(from rule: MapLocalRule, for flow: CapturedFlow) -> CapturedFlow {
        var out = flow
        out.statusCode = rule.statusCode
        out.statusMessage = HTTPURLResponse.localizedString(forStatusCode: rule.statusCode)
        var bodyData = Data(rule.bodyText.utf8)
        if let filePath = rule.localFilePath, !filePath.isEmpty,
           let fileData = try? Data(contentsOf: URL(fileURLWithPath: filePath)) {
            bodyData = fileData
        }
        out.responseBody = bodyData
        var hdrs = rule.headers.filter { $0.isEnabled }
        if !hdrs.contains(where: { $0.name.lowercased() == "content-type" }) {
            hdrs.append(HTTPHeader(name: "Content-Type", value: rule.contentType))
        }
        hdrs.append(HTTPHeader(name: "X-WireLens-MapLocal", value: rule.name))
        out.responseHeaders = hdrs
        out.state = .mocked
        return out
    }

    static func matchingMapRemoteRule(for flow: CapturedFlow, rules: [MapRemoteRule]) -> MapRemoteRule? {
        rules.first { $0.isEnabled && $0.matcher.matches(url: flow.urlString, host: flow.host, method: flow.method) }
    }

    static func resolveHostOverride(host: String, rules: [HostOverrideRule]) -> String? {
        let lower = host.lowercased()
        return rules.first { $0.isEnabled && $0.hostname.lowercased() == lower && !$0.ipAddress.isEmpty }?.ipAddress
    }

    private static func upsertHeader(name: String, value: String, in headers: inout [HTTPHeader]) {
        if let idx = headers.firstIndex(where: { $0.name.lowercased() == name.lowercased() }) {
            headers[idx].value = value
            headers[idx].isEnabled = true
        } else {
            headers.append(HTTPHeader(name: name, value: value))
        }
    }

    private static func replaceText(in source: String, find: String, replace: String, isRegex: Bool) -> String {
        guard !find.isEmpty else { return replace }
        if isRegex, let regex = try? NSRegularExpression(pattern: find) {
            return regex.stringByReplacingMatches(in: source, range: NSRange(source.startIndex..., in: source), withTemplate: replace)
        }
        return source.replacingOccurrences(of: find, with: replace)
    }
}
