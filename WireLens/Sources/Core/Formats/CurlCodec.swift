import Foundation

/// Converts requests to and from cURL commands.
enum CurlCodec {
    static func exportCurl(method: String, url: String, headers: [HTTPHeader], body: String) -> String {
        var parts = ["curl -X \(method.uppercased()) '\(shellEscape(url))'"]
        for h in headers where h.isEnabled && !h.name.isEmpty {
            let lower = h.name.lowercased()
            if lower == "content-length" || lower == "host" { continue }
            parts.append("  -H '\(shellEscape(h.name)): \(shellEscape(h.value))'")
        }
        if !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts.append("  --data-raw '\(shellEscape(body))'")
        }
        return parts.joined(separator: " \\\n")
    }

    static func exportCurl(flow: CapturedFlow) -> String {
        exportCurl(
            method: flow.method,
            url: flow.urlString,
            headers: flow.requestHeaders,
            body: flow.requestBody.isEmpty ? "" : flow.requestBodyString
        )
    }

    static func parseCurl(_ input: String) -> APIRequestDraft? {
        let normalized = input
            .replacingOccurrences(of: "\\\r\n", with: " ")
            .replacingOccurrences(of: "\\\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let tokens = tokenize(normalized)
        guard !tokens.isEmpty else { return nil }

        var method = "GET"
        var explicitMethod = false
        var url = ""
        var headers: [HTTPHeader] = []
        var body = ""
        var i = 0

        if tokens.first?.lowercased() == "curl" { i = 1 }

        while i < tokens.count {
            let tok = tokens[i]
            switch tok {
            case "-X", "--request":
                if i + 1 < tokens.count {
                    method = tokens[i + 1].uppercased()
                    explicitMethod = true
                    i += 1
                }
            case "-H", "--header":
                if i + 1 < tokens.count {
                    let h = tokens[i + 1]
                    let kv = h.split(separator: ":", maxSplits: 1)
                    if kv.count == 2 {
                        headers.append(HTTPHeader(
                            name: String(kv[0]).trimmingCharacters(in: .whitespaces),
                            value: String(kv[1]).trimmingCharacters(in: .whitespaces)
                        ))
                    }
                    i += 1
                }
            case "-d", "--data", "--data-raw", "--data-binary", "--data-urlencode":
                if i + 1 < tokens.count {
                    body = tokens[i + 1]
                    if !explicitMethod { method = "POST" }
                    i += 1
                }
            case "-u", "--user":
                if i + 1 < tokens.count {
                    let creds = Data(tokens[i + 1].utf8).base64EncodedString()
                    headers.append(HTTPHeader(name: "Authorization", value: "Basic \(creds)"))
                    i += 1
                }
            case "--url":
                if i + 1 < tokens.count {
                    url = tokens[i + 1]
                    i += 1
                }
            default:
                if !tok.hasPrefix("-") && url.isEmpty && (tok.hasPrefix("http://") || tok.hasPrefix("https://") || tok.contains(".")) {
                    url = tok
                }
            }
            i += 1
        }

        guard !url.isEmpty else { return nil }
        if !url.hasPrefix("http://") && !url.hasPrefix("https://") {
            url = "https://" + url
        }

        let isJSON = headers.first(where: { $0.name.lowercased() == "content-type" })?.value.lowercased().contains("json") == true
            || body.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("{")
            || body.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("[")

        return APIRequestDraft(
            name: "\(method) \(URL(string: url)?.path ?? "/")",
            method: method,
            url: url,
            headers: headers,
            bodyMode: body.isEmpty ? .none : (isJSON ? .json : .raw),
            bodyText: body
        )
    }

    private static func shellEscape(_ value: String) -> String {
        value.replacingOccurrences(of: "'", with: "'\\''")
    }

    private static func tokenize(_ input: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var quote: Character?
        var escaping = false

        for ch in input {
            if escaping {
                current.append(ch)
                escaping = false
                continue
            }
            if ch == "\\" && quote != "'" {
                escaping = true
                continue
            }
            if let q = quote {
                if ch == q {
                    quote = nil
                } else {
                    current.append(ch)
                }
                continue
            }
            if ch == "'" || ch == "\"" {
                quote = ch
                continue
            }
            if ch.isWhitespace {
                if !current.isEmpty {
                    tokens.append(current)
                    current = ""
                }
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty { tokens.append(current) }
        return tokens
    }
}
