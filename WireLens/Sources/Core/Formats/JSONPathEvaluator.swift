import Foundation

/// Lightweight JSONPath evaluator supporting $, dot paths, array indices, and [*] wildcards.
/// Example: $.services[*].name  or  $.metrics.p95_ms
enum JSONPathEvaluator {
    static func evaluate(path: String, in data: Data) -> String {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let root = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
            return "Invalid JSON or empty query."
        }

        let normalized = trimmed.hasPrefix("$.") ? String(trimmed.dropFirst(2))
            : (trimmed.hasPrefix("$") ? String(trimmed.dropFirst()) : trimmed)
        if normalized.isEmpty {
            return stringify(root)
        }

        let tokens = tokenize(normalized)
        var current: [Any] = [root]

        for token in tokens {
            var next: [Any] = []
            for item in current {
                switch token {
                case .key(let k):
                    if let dict = item as? [String: Any], let val = dict[k] {
                        next.append(val)
                    }
                case .index(let idx):
                    if let arr = item as? [Any], idx >= 0 && idx < arr.count {
                        next.append(arr[idx])
                    }
                case .wildcard:
                    if let arr = item as? [Any] {
                        next.append(contentsOf: arr)
                    } else if let dict = item as? [String: Any] {
                        next.append(contentsOf: dict.values)
                    }
                }
            }
            current = next
            if current.isEmpty { return "No matches for '\(trimmed)'" }
        }

        if current.count == 1 {
            return stringify(current[0])
        }
        return stringify(current)
    }

    private enum Token {
        case key(String)
        case index(Int)
        case wildcard
    }

    private static func tokenize(_ path: String) -> [Token] {
        var tokens: [Token] = []
        var buf = ""
        let chars = Array(path)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if ch == "." {
                if !buf.isEmpty { tokens.append(.key(buf)); buf = "" }
            } else if ch == "[" {
                if !buf.isEmpty { tokens.append(.key(buf)); buf = "" }
                if let close = chars[(i + 1)...].firstIndex(of: "]") {
                    let inside = String(chars[(i + 1)..<close]).trimmingCharacters(in: .whitespaces)
                    if inside == "*" {
                        tokens.append(.wildcard)
                    } else if let idx = Int(inside) {
                        tokens.append(.index(idx))
                    } else {
                        let unquoted = inside.trimmingCharacters(in: CharacterSet(charactersIn: "'\""))
                        tokens.append(.key(unquoted))
                    }
                    i = close
                }
            } else {
                buf.append(ch)
            }
            i += 1
        }
        if !buf.isEmpty { tokens.append(.key(buf)) }
        return tokens
    }

    private static func stringify(_ value: Any) -> String {
        if let str = value as? String { return "\"\(str)\"" }
        if let num = value as? NSNumber {
            if CFGetTypeID(num) == CFBooleanGetTypeID() { return num.boolValue ? "true" : "false" }
            return num.stringValue
        }
        if value is NSNull { return "null" }
        if let data = try? JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys]),
           let out = String(data: data, encoding: .utf8) {
            return out
        }
        return "\(value)"
    }
}
