import CryptoKit
import Foundation

/// Burp-inspired Decoder/Encoder workbench supporting Base64, URL, Hex, HTML, JWT inspection, hashes, and JSON escaping.
enum TransformType: String, CaseIterable, Identifiable {
    case base64Encode = "Base64 Encode"
    case base64Decode = "Base64 Decode"
    case urlEncode = "URL Encode"
    case urlDecode = "URL Decode"
    case hexEncode = "Hex Encode"
    case hexDecode = "Hex Decode"
    case htmlEncode = "HTML Escape"
    case htmlDecode = "HTML Unescape"
    case jwtDecode = "JWT Decode"
    case sha256 = "SHA-256 Hash"
    case sha1 = "SHA-1 Hash"
    case md5 = "MD5 Hash"
    case jsonPretty = "JSON Pretty"
    case jsonMinify = "JSON Minify"
    case unicodeEscape = "Unicode Escape"

    var id: String { rawValue }
}

enum EncoderDecoder {
    static func transform(_ input: String, using type: TransformType) -> String {
        switch type {
        case .base64Encode:
            return Data(input.utf8).base64EncodedString()
        case .base64Decode:
            let padded = padBase64(input.trimmingCharacters(in: .whitespacesAndNewlines))
            guard let data = Data(base64Encoded: padded, options: .ignoreUnknownCharacters) else {
                return "Invalid Base64 input"
            }
            return String(data: data, encoding: .utf8) ?? data.map { String(format: "%02x", $0) }.joined(separator: " ")
        case .urlEncode:
            var allowed = CharacterSet.alphanumerics
            allowed.insert(charactersIn: "-._~")
            return input.addingPercentEncoding(withAllowedCharacters: allowed) ?? input
        case .urlDecode:
            return input.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? input
        case .hexEncode:
            return Data(input.utf8).map { String(format: "%02x", $0) }.joined()
        case .hexDecode:
            let cleaned = input.filter { !$0.isWhitespace && $0 != ":" && $0 != "-" }
            guard cleaned.count % 2 == 0 else { return "Hex length must be even" }
            var bytes: [UInt8] = []
            var idx = cleaned.startIndex
            while idx < cleaned.endIndex {
                let next = cleaned.index(idx, offsetBy: 2)
                guard let byte = UInt8(cleaned[idx..<next], radix: 16) else {
                    return "Invalid hex character near '\(cleaned[idx..<next])'"
                }
                bytes.append(byte)
                idx = next
            }
            return String(bytes: bytes, encoding: .utf8) ?? Data(bytes).base64EncodedString()
        case .htmlEncode:
            return input
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
                .replacingOccurrences(of: "\"", with: "&quot;")
                .replacingOccurrences(of: "'", with: "&#39;")
        case .htmlDecode:
            return input
                .replacingOccurrences(of: "&quot;", with: "\"")
                .replacingOccurrences(of: "&#39;", with: "'")
                .replacingOccurrences(of: "&lt;", with: "<")
                .replacingOccurrences(of: "&gt;", with: ">")
                .replacingOccurrences(of: "&amp;", with: "&")
        case .jwtDecode:
            return decodeJWT(input)
        case .sha256:
            return SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
        case .sha1:
            return Insecure.SHA1.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
        case .md5:
            return Insecure.MD5.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
        case .jsonPretty:
            guard let data = input.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data),
                  let out = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
                  let str = String(data: out, encoding: .utf8) else {
                return "Invalid JSON"
            }
            return str
        case .jsonMinify:
            guard let data = input.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data),
                  let out = try? JSONSerialization.data(withJSONObject: obj, options: []),
                  let str = String(data: out, encoding: .utf8) else {
                return "Invalid JSON"
            }
            return str
        case .unicodeEscape:
            return input.unicodeScalars.map { scalar in
                scalar.isASCII ? String(scalar) : String(format: "\\u%04x", scalar.value)
            }.joined()
        }
    }

    static func decodeJWT(_ token: String) -> String {
        var raw = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.lowercased().hasPrefix("bearer ") {
            raw = String(raw.dropFirst(7)).trimmingCharacters(in: .whitespaces)
        }
        let segments = raw.split(separator: ".")
        guard segments.count >= 2 else {
            return "Invalid JWT (expected header.payload.signature)"
        }
        func decodePart(_ part: Substring) -> String {
            let base64 = String(part)
                .replacingOccurrences(of: "-", with: "+")
                .replacingOccurrences(of: "_", with: "/")
            guard let data = Data(base64Encoded: padBase64(base64)) else {
                return "(Unable to decode base64url)"
            }
            if let obj = try? JSONSerialization.jsonObject(with: data),
               let pretty = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
               let str = String(data: pretty, encoding: .utf8) {
                return str
            }
            return String(data: data, encoding: .utf8) ?? "(binary)"
        }

        let sig = segments.count >= 3 ? String(segments[2]) : "(none)"
        return """
        // HEADER
        \(decodePart(segments[0]))

        // PAYLOAD
        \(decodePart(segments[1]))

        // SIGNATURE
        \(sig)
        """
    }

    static func padBase64(_ input: String) -> String {
        let remainder = input.count % 4
        if remainder == 0 { return input }
        return input + String(repeating: "=", count: 4 - remainder)
    }
}
