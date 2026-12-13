import Foundation
import Compression

/// Just enough of the ZIP format to read what ChatGPT hands out: stored or deflated
/// entries, located through the central directory (so data descriptors are fine).
enum ZipArchive {
    /// Entry name → contents, or nil when this isn't a zip.
    static func read(_ data: Data) -> [String: Data]? {
        let b = [UInt8](data)
        guard b.count >= 22 else { return nil }
        func u16(_ o: Int) -> Int { Int(b[o]) | Int(b[o + 1]) << 8 }
        func u32(_ o: Int) -> Int { u16(o) | u16(o + 2) << 16 }

        // End of central directory: the last 22+ bytes, after an optional comment.
        var eocd = -1
        var i = b.count - 22
        let stop = max(0, b.count - 22 - 65_535)
        while i >= stop {
            if u32(i) == 0x0605_4b50 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { return nil }
        let count = u16(eocd + 10)
        var p = u32(eocd + 16)
        var out: [String: Data] = [:]
        for _ in 0..<count {
            guard p + 46 <= b.count, u32(p) == 0x0201_4b50 else { break }
            let method = u16(p + 10)
            let csize = u32(p + 20), usize = u32(p + 24)
            let nameLen = u16(p + 28), extraLen = u16(p + 30), commentLen = u16(p + 32)
            let local = u32(p + 42)
            guard p + 46 + nameLen <= b.count else { break }
            let name = String(decoding: b[(p + 46)..<(p + 46 + nameLen)], as: UTF8.self)
            p += 46 + nameLen + extraLen + commentLen
            guard !name.hasSuffix("/"), local + 30 <= b.count, u32(local) == 0x0403_4b50 else { continue }
            let start = local + 30 + u16(local + 26) + u16(local + 28)
            // Zip64 and absurd sizes aren't for us (a forged size would ask for gigabytes).
            guard start + csize <= b.count, usize <= 256 << 20 else { continue }
            let raw = Data(b[start..<(start + csize)])
            switch method {
            case 0: out[name] = raw
            case 8: if let d = inflate(raw, size: usize) { out[name] = d }
            default: continue
            }
        }
        return out
    }

    /// Raw DEFLATE (what zip uses) is what Compression calls ZLIB.
    private static func inflate(_ src: Data, size: Int) -> Data? {
        guard size > 0 else { return Data() }
        guard !src.isEmpty else { return nil }
        var dst = Data(count: size)
        let n = dst.withUnsafeMutableBytes { (d: UnsafeMutableRawBufferPointer) -> Int in
            src.withUnsafeBytes { (s: UnsafeRawBufferPointer) -> Int in
                guard let dp = d.bindMemory(to: UInt8.self).baseAddress,
                      let sp = s.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(dp, size, sp, src.count, nil, COMPRESSION_ZLIB)
            }
        }
        return n == size ? dst : nil
    }
}
