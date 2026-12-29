import Foundation
import SwiftUI

/// Fast attributed-string syntax highlighter for JSON, XML/HTML, HTTP raw messages, GraphQL, and Form data.
enum SyntaxHighlighter {
    static func highlight(_ text: String, contentType: String = "", isDark: Bool = true) -> AttributedString {
        // Keep highlighting responsive for massive payloads
        let capped = text.count > 40_000 ? String(text.prefix(40_000)) + "\n… (truncated for display)" : text
        var attr = AttributedString(capped)
        attr.foregroundColor = isDark ? Color(hex: 0xE2E8F0) : Color(hex: 0x1E293B)

        let ct = contentType.lowercased()
        let trimmed = capped.trimmingCharacters(in: .whitespacesAndNewlines)

        let keyColor = isDark ? Color(hex: 0x38BDF8) : Color(hex: 0x0369A1)
        let stringColor = isDark ? Color(hex: 0x34D399) : Color(hex: 0x047857)
        let numberColor = isDark ? Color(hex: 0xFBBF24) : Color(hex: 0xB45309)
        let keywordColor = isDark ? Color(hex: 0xC084FC) : Color(hex: 0x7E22CE)
        let tagColor = isDark ? Color(hex: 0xFB7185) : Color(hex: 0xBE123C)
        let commentColor = isDark ? Color(hex: 0x64748B) : Color(hex: 0x64748B)

        if ct.contains("json") || trimmed.hasPrefix("{") || trimmed.hasPrefix("[") {
            applyRegex(#"\b(true|false|null)\b"#, color: keywordColor, in: capped, to: &attr)
            applyRegex(#"-?\b\d+(\.\d+)?([eE][+-]?\d+)?\b"#, color: numberColor, in: capped, to: &attr)
            applyRegex(#""(?:\\.|[^"\\])*""#, color: stringColor, in: capped, to: &attr)
            applyRegex(#""(?:\\.|[^"\\])*"(?=\s*:)"#, color: keyColor, in: capped, to: &attr)
        } else if ct.contains("xml") || ct.contains("html") || trimmed.hasPrefix("<") {
            applyRegex(#"</?[A-Za-z0-9:_-]+"#, color: tagColor, in: capped, to: &attr)
            applyRegex(#"\s[A-Za-z0-9:_-]+="#, color: keyColor, in: capped, to: &attr)
            applyRegex(#""[^"]*""#, color: stringColor, in: capped, to: &attr)
            applyRegex(#"<!--[\s\S]*?-->"#, color: commentColor, in: capped, to: &attr)
        } else if ct.contains("graphql") || trimmed.hasPrefix("query") || trimmed.hasPrefix("mutation") {
            applyRegex(#"\b(query|mutation|subscription|fragment|on|type|input|true|false|null)\b"#, color: keywordColor, in: capped, to: &attr)
            applyRegex(#"\$[A-Za-z0-9_]+"#, color: numberColor, in: capped, to: &attr)
            applyRegex(#""(?:\\.|[^"\\])*""#, color: stringColor, in: capped, to: &attr)
            applyRegex(#"#.*$"#, color: commentColor, in: capped, to: &attr, options: [.anchorsMatchLines])
        } else if ct.contains("http") || trimmed.hasPrefix("GET ") || trimmed.hasPrefix("POST ") || trimmed.hasPrefix("HTTP/") {
            applyRegex(#"^[A-Za-z0-9-]+(?=:)"#, color: keyColor, in: capped, to: &attr, options: [.anchorsMatchLines])
            applyRegex(#"\b(GET|POST|PUT|DELETE|PATCH|OPTIONS|HEAD|CONNECT)\b"#, color: keywordColor, in: capped, to: &attr)
            applyRegex(#"HTTP/\d\.\d\s+\d{3}"#, color: stringColor, in: capped, to: &attr)
        }
        return attr
    }

    private static func applyRegex(
        _ pattern: String,
        color: Color,
        in text: String,
        to attributed: inout AttributedString,
        options: NSRegularExpression.Options = []
    ) {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return }
        let nsRange = NSRange(text.startIndex..., in: text)
        for match in regex.matches(in: text, range: nsRange).prefix(600) {
            if let swiftRange = Range(match.range, in: text),
               let attrStart = AttributedString.Index(swiftRange.lowerBound, within: attributed),
               let attrEnd = AttributedString.Index(swiftRange.upperBound, within: attributed) {
                attributed[attrStart..<attrEnd].foregroundColor = color
            }
        }
    }
}
