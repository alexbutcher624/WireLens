import Foundation

struct ParsedHTTPRequest {
    var method: String
    var target: String
    var version: String
    var headers: [HTTPHeader]
    var body: Data

    var host: String {
        if let url = URL(string: target), let h = url.host, !h.isEmpty {
            return h
        }
        if let h = headerValue("host") {
            return h.split(separator: ":").first.map(String.init) ?? h
        }
        return ""
    }

    var port: Int {
        if let url = URL(string: target), let p = url.port {
            return p
        }
        if let h = headerValue("host") {
            let parts = h.split(separator: ":")
            if parts.count == 2, let p = Int(parts[1]) {
                return p
            }
        }
        return scheme == "https" ? 443 : 80
    }

    var scheme: String {
        if target.lowercased().hasPrefix("https://") { return "https" }
        if target.lowercased().hasPrefix("http://") { return "http" }
        return port == 443 ? "https" : "http"
    }

    var path: String {
        if let url = URL(string: target), !url.path.isEmpty {
            return url.path
        }
        if target.hasPrefix("/") {
            return target.split(separator: "?", maxSplits: 1).first.map(String.init) ?? "/"
        }
        return "/"
    }

    var query: String {
        if let url = URL(string: target), let q = url.query {
            return q
        }
        let parts = target.split(separator: "?", maxSplits: 1)
        return parts.count > 1 ? String(parts[1]) : ""
    }

    func headerValue(_ name: String) -> String? {
        headers.first(where: { $0.name.lowercased() == name.lowercased() })?.value
    }

    func serializeForUpstream(originForm: Bool = true) -> Data {
        let requestTarget: String
        if originForm {
            requestTarget = query.isEmpty ? path : "\(path)?\(query)"
        } else {
            requestTarget = target
        }
        var lines: [String] = ["\(method) \(requestTarget) \(version)"]
        var hasContentLength = false
        for h in headers where h.isEnabled {
            let lower = h.name.lowercased()
            if lower == "proxy-connection" || lower == "proxy-authorization" { continue }
            if lower == "content-length" {
                hasContentLength = true
                lines.append("Content-Length: \(body.count)")
                continue
            }
            lines.append("\(h.name): \(h.value)")
        }
        if !body.isEmpty && !hasContentLength {
            lines.append("Content-Length: \(body.count)")
        }
        var data = Data((lines.joined(separator: "\r\n") + "\r\n\r\n").utf8)
        data.append(body)
        return data
    }
}

struct ParsedHTTPResponse {
    var version: String
    var statusCode: Int
    var statusMessage: String
    var headers: [HTTPHeader]
    var body: Data

    func headerValue(_ name: String) -> String? {
        headers.first(where: { $0.name.lowercased() == name.lowercased() })?.value
    }

    func serialize() -> Data {
        let msg = statusMessage.isEmpty ? HTTPURLResponse.localizedString(forStatusCode: statusCode) : statusMessage
        var lines: [String] = ["\(version) \(statusCode) \(msg)"]
        var hasContentLength = false
        for h in headers where h.isEnabled {
            let lower = h.name.lowercased()
            if lower == "transfer-encoding" { continue } // send dechunked body with explicit length
            if lower == "content-length" {
                hasContentLength = true
                lines.append("Content-Length: \(body.count)")
                continue
            }
            lines.append("\(h.name): \(h.value)")
        }
        if !hasContentLength {
            lines.append("Content-Length: \(body.count)")
        }
        var data = Data((lines.joined(separator: "\r\n") + "\r\n\r\n").utf8)
        data.append(body)
        return data
    }
}

enum HTTPMessageCodec {
    static let headerSeparator = Data("\r\n\r\n".utf8)

    static func parseRequest(from buffer: Data) -> (request: ParsedHTTPRequest, consumed: Int)? {
        guard let range = buffer.range(of: headerSeparator) else { return nil }
        let headerData = buffer.subdata(in: buffer.startIndex..<range.lowerBound)
        guard let headerString = String(data: headerData, encoding: .utf8) ?? String(data: headerData, encoding: .isoLatin1) else {
            return nil
        }
        let lines = headerString.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { return nil }
        let parts = requestLine.split(separator: " ", maxSplits: 2)
        guard parts.count >= 2 else { return nil }
        let method = String(parts[0])
        let target = String(parts[1])
        let version = parts.count >= 3 ? String(parts[2]) : "HTTP/1.1"

        var headers: [HTTPHeader] = []
        for line in lines.dropFirst() where !line.isEmpty {
            let kv = line.split(separator: ":", maxSplits: 1)
            if kv.count == 2 {
                headers.append(HTTPHeader(
                    name: String(kv[0]).trimmingCharacters(in: .whitespaces),
                    value: String(kv[1]).trimmingCharacters(in: .whitespaces)
                ))
            }
        }

        let bodyStart = range.upperBound
        let remaining = buffer.subdata(in: bodyStart..<buffer.endIndex)
        let contentLength = Int(headers.first(where: { $0.name.lowercased() == "content-length" })?.value ?? "") ?? 0
        let isChunked = headers.first(where: { $0.name.lowercased() == "transfer-encoding" })?.value.lowercased().contains("chunked") == true

        if isChunked {
            guard let (decoded, used) = decodeChunked(remaining) else { return nil }
            let consumed = (bodyStart - buffer.startIndex) + used
            return (ParsedHTTPRequest(method: method, target: target, version: version, headers: headers, body: decoded), consumed)
        }

        guard remaining.count >= contentLength else { return nil }
        let body = contentLength > 0 ? remaining.prefix(contentLength) : Data()
        let consumed = (bodyStart - buffer.startIndex) + contentLength
        return (ParsedHTTPRequest(method: method, target: target, version: version, headers: headers, body: Data(body)), consumed)
    }

    static func parseResponse(from buffer: Data, expectNoBody: Bool = false, isEOF: Bool = false) -> (response: ParsedHTTPResponse, consumed: Int)? {
        guard let range = buffer.range(of: headerSeparator) else { return nil }
        let headerData = buffer.subdata(in: buffer.startIndex..<range.lowerBound)
        guard let headerString = String(data: headerData, encoding: .utf8) ?? String(data: headerData, encoding: .isoLatin1) else {
            return nil
        }
        let lines = headerString.components(separatedBy: "\r\n")
        guard let statusLine = lines.first else { return nil }
        let parts = statusLine.split(separator: " ", maxSplits: 2)
        guard parts.count >= 2, let statusCode = Int(parts[1]) else { return nil }
        let version = String(parts[0])
        let statusMessage = parts.count >= 3 ? String(parts[2]) : ""

        var headers: [HTTPHeader] = []
        for line in lines.dropFirst() where !line.isEmpty {
            let kv = line.split(separator: ":", maxSplits: 1)
            if kv.count == 2 {
                headers.append(HTTPHeader(
                    name: String(kv[0]).trimmingCharacters(in: .whitespaces),
                    value: String(kv[1]).trimmingCharacters(in: .whitespaces)
                ))
            }
        }

        let bodyStart = range.upperBound
        let headerConsumed = bodyStart - buffer.startIndex
        if expectNoBody || statusCode == 204 || statusCode == 304 || (100...199).contains(statusCode) {
            return (ParsedHTTPResponse(version: version, statusCode: statusCode, statusMessage: statusMessage, headers: headers, body: Data()), headerConsumed)
        }

        let remaining = buffer.subdata(in: bodyStart..<buffer.endIndex)
        let isChunked = headers.first(where: { $0.name.lowercased() == "transfer-encoding" })?.value.lowercased().contains("chunked") == true
        if isChunked {
            guard let (decoded, used) = decodeChunked(remaining) else { return nil }
            return (ParsedHTTPResponse(version: version, statusCode: statusCode, statusMessage: statusMessage, headers: headers, body: decoded), headerConsumed + used)
        }

        if let lenStr = headers.first(where: { $0.name.lowercased() == "content-length" })?.value,
           let contentLength = Int(lenStr) {
            guard remaining.count >= contentLength else { return nil }
            return (ParsedHTTPResponse(version: version, statusCode: statusCode, statusMessage: statusMessage, headers: headers, body: Data(remaining.prefix(contentLength))), headerConsumed + contentLength)
        }

        if isEOF {
            return (ParsedHTTPResponse(version: version, statusCode: statusCode, statusMessage: statusMessage, headers: headers, body: remaining), buffer.count)
        }
        return nil
    }

    static func decodeChunked(_ data: Data) -> (body: Data, consumed: Int)? {
        let crlf = Data("\r\n".utf8)
        var cursor = data.startIndex
        var output = Data()

        while true {
            guard let lineEnd = data.range(of: crlf, in: cursor..<data.endIndex) else { return nil }
            let sizeData = data.subdata(in: cursor..<lineEnd.lowerBound)
            guard let sizeLine = String(data: sizeData, encoding: .utf8)?
                .split(separator: ";").first?
                .trimmingCharacters(in: .whitespaces),
                  let chunkSize = Int(sizeLine, radix: 16) else {
                return nil
            }
            cursor = lineEnd.upperBound
            if chunkSize == 0 {
                // Consume trailing CRLF after 0-length chunk
                if let finalEnd = data.range(of: crlf, in: cursor..<data.endIndex) {
                    return (output, finalEnd.upperBound - data.startIndex)
                }
                return nil
            }
            let neededEnd = data.index(cursor, offsetBy: chunkSize + 2, limitedBy: data.endIndex)
            guard let endIdx = neededEnd else { return nil }
            let chunkEnd = data.index(cursor, offsetBy: chunkSize)
            output.append(data.subdata(in: cursor..<chunkEnd))
            cursor = endIdx
        }
    }
}
