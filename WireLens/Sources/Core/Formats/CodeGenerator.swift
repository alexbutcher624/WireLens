import Foundation

/// Generates ready-to-run client code snippets from any CapturedFlow or APIRequestDraft.
enum CodeGenerator {
    enum Language: String, CaseIterable, Identifiable {
        case curl = "cURL"
        case swift = "Swift"
        case python = "Python"
        case javascript = "JS Fetch"
        case go = "Go"
        case http = "Raw HTTP"
        var id: String { rawValue }
    }

    static func generate(_ lang: Language, flow: CapturedFlow) -> String {
        let headers = flow.requestHeaders.filter {
            $0.isEnabled && !["content-length", "host", "connection"].contains($0.name.lowercased())
        }
        let body = flow.requestBody.isEmpty ? "" : flow.requestBodyString
        return generate(lang, method: flow.method, url: flow.urlString, headers: headers, body: body)
    }

    static func generate(_ lang: Language, method: String, url: String, headers: [HTTPHeader], body: String) -> String {
        let m = method.uppercased()
        switch lang {
        case .curl:
            return CurlCodec.exportCurl(method: m, url: url, headers: headers, body: body)

        case .swift:
            var lines = [
                "import Foundation",
                "",
                "let url = URL(string: \"\(escapeDouble(url))\")!",
                "var request = URLRequest(url: url)",
                "request.httpMethod = \"\(m)\""
            ]
            for h in headers {
                lines.append("request.setValue(\"\(escapeDouble(h.value))\", forHTTPHeaderField: \"\(escapeDouble(h.name))\")")
            }
            if !body.isEmpty && m != "GET" && m != "HEAD" {
                lines.append("request.httpBody = \"\"\"\n\(body)\n\"\"\".data(using: .utf8)")
            }
            lines.append("")
            lines.append("let (data, response) = try await URLSession.shared.data(for: request)")
            lines.append("print((response as? HTTPURLResponse)?.statusCode ?? 0)")
            lines.append("print(String(data: data, encoding: .utf8) ?? \"\")")
            return lines.joined(separator: "\n")

        case .python:
            var lines = ["import requests", ""]
            lines.append("url = \"\(escapeDouble(url))\"")
            if !headers.isEmpty {
                lines.append("headers = {")
                for h in headers {
                    lines.append("    \"\(escapeDouble(h.name))\": \"\(escapeDouble(h.value))\",")
                }
                lines.append("}")
            }
            var args = ["url"]
            if !headers.isEmpty { args.append("headers=headers") }
            if !body.isEmpty && m != "GET" && m != "HEAD" {
                lines.append("data = \"\"\"\(body)\"\"\"")
                args.append("data=data")
            }
            lines.append("")
            lines.append("response = requests.request(\"\(m)\", \(args.joined(separator: ", ")))")
            lines.append("print(response.status_code)")
            lines.append("print(response.text)")
            return lines.joined(separator: "\n")

        case .javascript:
            var opts = ["  method: \"\(m)\""]
            if !headers.isEmpty {
                let hLines = headers.map { "    \"\(escapeDouble($0.name))\": \"\(escapeDouble($0.value))\"" }.joined(separator: ",\n")
                opts.append("  headers: {\n\(hLines)\n  }")
            }
            if !body.isEmpty && m != "GET" && m != "HEAD" {
                opts.append("  body: `\(body.replacingOccurrences(of: "`", with: "\\`"))`")
            }
            return """
            const response = await fetch("\(escapeDouble(url))", {
            \(opts.joined(separator: ",\n"))
            });
            console.log(response.status, await response.text());
            """

        case .go:
            let hasBody = !body.isEmpty && m != "GET" && m != "HEAD"
            var lines = [
                "package main",
                "",
                "import (",
                "    \"fmt\"",
                "    \"io\"",
                "    \"net/http\""
            ]
            if hasBody { lines.append("    \"strings\"") }
            lines.append(")")
            lines.append("")
            lines.append("func main() {")
            if hasBody {
                lines.append("    body := strings.NewReader(`\(body.replacingOccurrences(of: "`", with: "'"))`)")
                lines.append("    req, _ := http.NewRequest(\"\(m)\", \"\(escapeDouble(url))\", body)")
            } else {
                lines.append("    req, _ := http.NewRequest(\"\(m)\", \"\(escapeDouble(url))\", nil)")
            }
            for h in headers {
                lines.append("    req.Header.Set(\"\(escapeDouble(h.name))\", \"\(escapeDouble(h.value))\")")
            }
            lines.append("    res, _ := http.DefaultClient.Do(req)")
            lines.append("    defer res.Body.Close()")
            lines.append("    data, _ := io.ReadAll(res.Body)")
            lines.append("    fmt.Println(res.StatusCode, string(data))")
            lines.append("}")
            return lines.joined(separator: "\n")

        case .http:
            let path = URL(string: url).map { $0.path.isEmpty ? "/" : $0.path } ?? "/"
            let host = URL(string: url)?.host ?? ""
            var lines = ["\(m) \(path) HTTP/1.1", "Host: \(host)"]
            for h in headers { lines.append("\(h.name): \(h.value)") }
            if !body.isEmpty {
                lines.append("Content-Length: \(body.utf8.count)")
                lines.append("")
                lines.append(body)
            }
            return lines.joined(separator: "\r\n")
        }
    }

    private static func escapeDouble(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }
}
