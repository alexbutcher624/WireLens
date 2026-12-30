import Compression
import Foundation
import zlib

/// Real HTTP body decompression for gzip, deflate (zlib + raw), and Brotli (br) using native iOS frameworks.
enum HTTPCompression {
    static func decompress(_ data: Data, contentEncoding: String) -> Data {
        guard !data.isEmpty else { return data }
        let enc = contentEncoding.lowercased().trimmingCharacters(in: .whitespaces)
        if enc.contains("gzip") || isGzipMagic(data) {
            return gunzip(data) ?? data
        }
        if enc.contains("br") {
            return decodeBrotli(data) ?? data
        }
        if enc.contains("deflate") {
            return inflateZlib(data, raw: false) ?? inflateZlib(data, raw: true) ?? data
        }
        return data
    }

    static func isGzipMagic(_ data: Data) -> Bool {
        data.count >= 2 && data[data.startIndex] == 0x1F && data[data.index(after: data.startIndex)] == 0x8B
    }

    static func gunzip(_ data: Data) -> Data? {
        guard !data.isEmpty else { return Data() }
        var stream = z_stream()
        // 15 + 32 enables automatic zlib/gzip header detection
        guard inflateInit2_(&stream, 15 + 32, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
            return nil
        }
        defer { inflateEnd(&stream) }
        return runInflate(data, stream: &stream)
    }

    static func inflateZlib(_ data: Data, raw: Bool) -> Data? {
        guard !data.isEmpty else { return Data() }
        var stream = z_stream()
        let windowBits: Int32 = raw ? -15 : 15
        guard inflateInit2_(&stream, windowBits, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
            return nil
        }
        defer { inflateEnd(&stream) }
        return runInflate(data, stream: &stream)
    }

    private static func runInflate(_ data: Data, stream: inout z_stream) -> Data? {
        var output = Data(capacity: min(max(data.count * 3, 4096), 8 * 1024 * 1024))
        let chunkSize = 16_384
        let status: Int32 = data.withUnsafeBytes { inputPtr in
            guard let base = inputPtr.bindMemory(to: Bytef.self).baseAddress else { return Z_DATA_ERROR }
            stream.next_in = UnsafeMutablePointer<Bytef>(mutating: base)
            stream.avail_in = uInt(data.count)

            var temp = [UInt8](repeating: 0, count: chunkSize)
            var result: Int32 = Z_OK
            repeat {
                result = temp.withUnsafeMutableBytes { outPtr -> Int32 in
                    guard let outBase = outPtr.bindMemory(to: Bytef.self).baseAddress else { return Z_MEM_ERROR }
                    stream.next_out = outBase
                    stream.avail_out = uInt(chunkSize)
                    return zlib.inflate(&stream, Z_NO_FLUSH)
                }
                let produced = chunkSize - Int(stream.avail_out)
                if produced > 0 {
                    output.append(contentsOf: temp[0..<produced])
                }
                if output.count > 16 * 1024 * 1024 { break }
            } while result == Z_OK
            return result
        }
        return (status == Z_STREAM_END || !output.isEmpty) ? output : nil
    }

    static func decodeBrotli(_ data: Data) -> Data? {
        guard !data.isEmpty else { return Data() }
        var dstCapacity = min(max(data.count * 4, 8192), 16 * 1024 * 1024)
        for _ in 0..<4 {
            var dst = Data(count: dstCapacity)
            let decodedSize = dst.withUnsafeMutableBytes { dstPtr in
                data.withUnsafeBytes { srcPtr in
                    guard let dstBase = dstPtr.bindMemory(to: UInt8.self).baseAddress,
                          let srcBase = srcPtr.bindMemory(to: UInt8.self).baseAddress else {
                        return 0
                    }
                    return compression_decode_buffer(
                        dstBase,
                        dstCapacity,
                        srcBase,
                        data.count,
                        nil,
                        COMPRESSION_BROTLI
                    )
                }
            }
            if decodedSize > 0 && decodedSize < dstCapacity {
                dst.count = decodedSize
                return dst
            }
            if decodedSize == 0 { return nil }
            dstCapacity = min(dstCapacity * 2, 24 * 1024 * 1024)
        }
        return nil
    }
}
