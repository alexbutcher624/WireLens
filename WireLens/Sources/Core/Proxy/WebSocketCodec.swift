import Foundation

/// Minimal RFC 6455 WebSocket frame parser for live WebSocket inspection.
enum WebSocketCodec {
    static func parseFrames(from data: Data, direction: WebSocketFrame.Direction) -> [WebSocketFrame] {
        var frames: [WebSocketFrame] = []
        var offset = 0
        let bytes = [UInt8](data)

        while offset + 2 <= bytes.count {
            let b0 = bytes[offset]
            let b1 = bytes[offset + 1]
            let opcodeByte = b0 & 0x0F
            let masked = (b1 & 0x80) != 0
            var payloadLen = Int(b1 & 0x7F)
            var cursor = offset + 2

            if payloadLen == 126 {
                guard cursor + 2 <= bytes.count else { break }
                payloadLen = (Int(bytes[cursor]) << 8) | Int(bytes[cursor + 1])
                cursor += 2
            } else if payloadLen == 127 {
                guard cursor + 8 <= bytes.count else { break }
                var len64: UInt64 = 0
                for i in 0..<8 {
                    len64 = (len64 << 8) | UInt64(bytes[cursor + i])
                }
                payloadLen = Int(min(len64, 1_048_576))
                cursor += 8
            }

            var maskKey: [UInt8] = []
            if masked {
                guard cursor + 4 <= bytes.count else { break }
                maskKey = Array(bytes[cursor..<(cursor + 4)])
                cursor += 4
            }

            guard cursor + payloadLen <= bytes.count else { break }
            var payload = Array(bytes[cursor..<(cursor + payloadLen)])
            if masked && maskKey.count == 4 {
                for i in 0..<payload.count {
                    payload[i] ^= maskKey[i % 4]
                }
            }

            let opcode: WebSocketFrame.Opcode
            switch opcodeByte {
            case 0x1: opcode = .text
            case 0x2: opcode = .binary
            case 0x8: opcode = .close
            case 0x9: opcode = .ping
            case 0xA: opcode = .pong
            default: opcode = .binary
            }

            let text: String
            if opcode == .text {
                text = String(bytes: payload, encoding: .utf8) ?? ""
            } else if payload.isEmpty {
                text = ""
            } else {
                text = payload.prefix(256).map { String(format: "%02x", $0) }.joined(separator: " ")
            }

            frames.append(WebSocketFrame(
                timestamp: Date(),
                direction: direction,
                opcode: opcode,
                payloadText: text,
                payloadSize: payloadLen
            ))
            offset = cursor + payloadLen
        }
        return frames
    }
}
