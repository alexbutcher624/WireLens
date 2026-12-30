import CommonCrypto
import Foundation

/// ProxyPin-inspired AES-CBC / AES-ECB decryption helper for inspecting encrypted API payloads.
enum AESCryptoHelper {
    enum Mode: String, CaseIterable, Identifiable {
        case cbc = "AES-CBC"
        case ecb = "AES-ECB"
        var id: String { rawValue }
    }

    static func decryptBase64(cipherBase64: String, keyString: String, ivString: String, mode: Mode) -> String {
        guard let cipherData = Data(base64Encoded: EncoderDecoder.padBase64(cipherBase64.trimmingCharacters(in: .whitespacesAndNewlines))) else {
            return "Invalid Base64 ciphertext."
        }
        let keyBytes = paddedKey(keyString)
        let ivBytes = Array(ivString.utf8.prefix(kCCBlockSizeAES128)) + Array(repeating: 0, count: max(0, kCCBlockSizeAES128 - ivString.utf8.count))

        var outLength = 0
        let bufferSize = cipherData.count + kCCBlockSizeAES128
        var buffer = Data(count: bufferSize)

        let options: CCOptions = mode == .ecb
            ? CCOptions(kCCOptionPKCS7Padding | kCCOptionECBMode)
            : CCOptions(kCCOptionPKCS7Padding)

        let status = buffer.withUnsafeMutableBytes { outPtr in
            cipherData.withUnsafeBytes { inPtr in
                keyBytes.withUnsafeBytes { keyPtr in
                    ivBytes.withUnsafeBytes { ivPtr in
                        CCCrypt(
                            CCOperation(kCCDecrypt),
                            CCAlgorithm(kCCAlgorithmAES),
                            options,
                            keyPtr.baseAddress,
                            keyBytes.count,
                            mode == .ecb ? nil : ivPtr.baseAddress,
                            inPtr.baseAddress,
                            cipherData.count,
                            outPtr.baseAddress,
                            bufferSize,
                            &outLength
                        )
                    }
                }
            }
        }

        guard status == kCCSuccess else {
            return "AES decrypt failed (status \(status)). Check key length (16/24/32 bytes), IV, and mode."
        }
        buffer.count = outLength
        return String(data: buffer, encoding: .utf8) ?? buffer.map { String(format: "%02x", $0) }.joined(separator: " ")
    }

    private static func paddedKey(_ raw: String) -> [UInt8] {
        let bytes = Array(raw.utf8)
        if bytes.count <= 16 { return bytes + Array(repeating: 0, count: 16 - bytes.count) }
        if bytes.count <= 24 { return bytes + Array(repeating: 0, count: 24 - bytes.count) }
        if bytes.count <= 32 { return bytes + Array(repeating: 0, count: 32 - bytes.count) }
        return Array(bytes.prefix(32))
    }
}
