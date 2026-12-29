import Foundation

/// Recursive JSON tree model powering the interactive collapsible JSON Tree inspector.
struct JSONTreeNode: Identifiable {
    enum ValueKind {
        case object([JSONTreeNode])
        case array([JSONTreeNode])
        case string(String)
        case number(String)
        case bool(Bool)
        case null

        var badge: String {
            switch self {
            case .object(let children): return "{\(children.count)}"
            case .array(let children): return "[\(children.count)]"
            case .string: return "STR"
            case .number: return "NUM"
            case .bool: return "BOOL"
            case .null: return "NULL"
            }
        }
    }

    let id: String
    let key: String
    let kind: ValueKind
    let depth: Int
}

enum JSONTreeBuilder {
    static func build(from data: Data) -> JSONTreeNode? {
        guard let obj = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
            return nil
        }
        return makeNode(key: "root", value: obj, path: "$", depth: 0)
    }

    static func build(from text: String) -> JSONTreeNode? {
        guard let data = text.data(using: .utf8) else { return nil }
        return build(from: data)
    }

    static func prettyPrint(data: Data, contentType: String) -> String {
        let ct = contentType.lowercased()
        guard let raw = String(data: data, encoding: .utf8) else {
            return hexDump(data)
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if ct.contains("json") || trimmed.hasPrefix("{") || trimmed.hasPrefix("[") {
            if let obj = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
               let out = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
               let str = String(data: out, encoding: .utf8) {
                return str
            }
        }
        if ct.contains("xml") || ct.contains("html") || trimmed.hasPrefix("<") {
            return prettyPrintXML(raw)
        }
        if ct.contains("x-www-form-urlencoded") {
            return raw.split(separator: "&").map { pair in
                let decoded = String(pair).replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? String(pair)
                return decoded
            }.joined(separator: "\n")
        }
        return raw
    }

    static func prettyPrintXML(_ xml: String) -> String {
        var result: [String] = []
        var indent = 0
        let tokens = xml.replacingOccurrences(of: ">", with: ">\n")
            .replacingOccurrences(of: "<", with: "\n<")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        for token in tokens {
            if token.hasPrefix("</") {
                indent = max(0, indent - 1)
                result.append(String(repeating: "  ", count: indent) + token)
            } else if token.hasPrefix("<") && !token.hasSuffix("/>") && !token.hasPrefix("<?") && !token.hasPrefix("<!") {
                result.append(String(repeating: "  ", count: indent) + token)
                indent += 1
            } else {
                result.append(String(repeating: "  ", count: indent) + token)
            }
        }
        return result.joined(separator: "\n")
    }

    static func hexDump(_ data: Data, maxBytes: Int = 4096) -> String {
        let bytes = Array(data.prefix(maxBytes))
        var lines: [String] = []
        for offset in stride(from: 0, to: bytes.count, by: 16) {
            let chunk = bytes[offset..<min(offset + 16, bytes.count)]
            let hex = chunk.map { String(format: "%02x", $0) }.joined(separator: " ")
            let ascii = chunk.map { (32...126).contains($0) ? String(UnicodeScalar($0)) : "." }.joined()
            lines.append(String(format: "%08x  %-47@  |%@|", offset, hex as NSString, ascii as NSString))
        }
        if data.count > maxBytes {
            lines.append("… (\(data.count - maxBytes) more bytes)")
        }
        return lines.joined(separator: "\n")
    }

    private static func makeNode(key: String, value: Any, path: String, depth: Int) -> JSONTreeNode {
        if let dict = value as? [String: Any] {
            let children = dict.keys.sorted().map { k in
                makeNode(key: k, value: dict[k] as Any, path: "\(path).\(k)", depth: depth + 1)
            }
            return JSONTreeNode(id: path, key: key, kind: .object(children), depth: depth)
        }
        if let arr = value as? [Any] {
            let children = arr.enumerated().map { idx, item in
                makeNode(key: "[\(idx)]", value: item, path: "\(path)[\(idx)]", depth: depth + 1)
            }
            return JSONTreeNode(id: path, key: key, kind: .array(children), depth: depth)
        }
        if let num = value as? NSNumber {
            if CFGetTypeID(num) == CFBooleanGetTypeID() {
                return JSONTreeNode(id: path, key: key, kind: .bool(num.boolValue), depth: depth)
            }
            return JSONTreeNode(id: path, key: key, kind: .number(num.stringValue), depth: depth)
        }
        if let str = value as? String {
            return JSONTreeNode(id: path, key: key, kind: .string(str), depth: depth)
        }
        return JSONTreeNode(id: path, key: key, kind: .null, depth: depth)
    }
}
