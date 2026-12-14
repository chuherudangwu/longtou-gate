import Foundation

enum Crypto {

    // MARK: - RC4

    /// 生成 RC4 密钥流（与 keystream 等价，长度 = 明文字节数）
    static func rc4Stream(key: String, count: Int) -> [UInt8] {
        let k = Array(key.utf8)
        var s = [UInt8](repeating: 0, count: 256)
        for i in 0..<256 { s[i] = UInt8(i) }
        var j = 0
        for i in 0..<256 {
            j = (j + Int(s[i]) + Int(k[i % k.count])) & 0xFF
            s.swapAt(i, j)
        }
        var i = 0, jj = 0
        var out = [UInt8]()
        out.reserveCapacity(count)
        for _ in 0..<count {
            i = (i + 1) & 0xFF
            jj = (jj + Int(s[i])) & 0xFF
            s.swapAt(i, jj)
            out.append(s[(Int(s[i]) + Int(s[jj])) & 0xFF])
        }
        return out
    }

    /// RC4 加解密（同一函数，异或对称）
    static func rc4(_ data: [UInt8], key: String) -> [UInt8] {
        let ks = rc4Stream(key: key, count: data.count)
        var out = [UInt8](repeating: 0, count: data.count)
        for i in 0..<data.count { out[i] = data[i] ^ ks[i] }
        return out
    }

    // MARK: - 编解码

    static func hex(_ bytes: [UInt8], uppercase: Bool = true) -> String {
        let fmt = uppercase ? "%02X" : "%02x"
        var s = ""
        s.reserveCapacity(bytes.count * 2)
        for b in bytes { s += String(format: fmt, b) }
        return s
    }

    static func unhex(_ hex: String) -> [UInt8]? {
        let chars = Array(hex.utf8)
        guard chars.count % 2 == 0 else { return nil }
        var out = [UInt8]()
        out.reserveCapacity(chars.count / 2)
        var i = 0
        while i < chars.count {
            guard let h = nibble(chars[i]), let l = nibble(chars[i + 1]) else { return nil }
            out.append(h << 4 | l)
            i += 2
        }
        return out
    }

    private static func nibble(_ c: UInt8) -> UInt8? {
        switch c {
        case 48...57: return c - 48
        case 65...70: return c - 55
        case 97...102: return c - 87
        default: return nil
        }
    }

    // MARK: - MD5

    struct MD5 {
        private var a0: UInt32 = 0x67452301
        private var b0: UInt32 = 0xefcdab89
        private var c0: UInt32 = 0x98badcfe
        private var d0: UInt32 = 0x10325476
        private var buffer = [UInt8]()
        private var length: UInt64 = 0

        private static let s: [UInt32] = [
            7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
            5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
            4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
            6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21
        ]

        private static let k: [UInt32] = [
            0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee, 0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
            0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be, 0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
            0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa, 0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
            0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed, 0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
            0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c, 0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
            0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05, 0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
            0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039, 0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
            0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1, 0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391
        ]

        mutating func update(_ bytes: [UInt8]) {
            length &+= UInt64(bytes.count) * 8
            buffer.append(contentsOf: bytes)
            while buffer.count >= 64 {
                process(Array(buffer[0..<64]))
                buffer.removeFirst(64)
            }
        }

        mutating func finalize() -> [UInt8] {
            let bitLen = length
            buffer.append(0x80)
            while buffer.count % 64 != 56 { buffer.append(0) }
            var l = bitLen
            for _ in 0..<8 {
                buffer.append(UInt8(l & 0xFF))
                l >>= 8
            }
            var idx = 0
            while idx < buffer.count {
                process(Array(buffer[idx..<idx + 64]))
                idx += 64
            }
            var out = [UInt8]()
            for v in [a0, b0, c0, d0] {
                out.append(UInt8(v & 0xFF))
                out.append(UInt8((v >> 8) & 0xFF))
                out.append(UInt8((v >> 16) & 0xFF))
                out.append(UInt8((v >> 24) & 0xFF))
            }
            return out
        }

        private mutating func process(_ chunk: [UInt8]) {
            var m = [UInt32](repeating: 0, count: 16)
            for i in 0..<16 {
                m[i] = UInt32(chunk[i * 4])
                    | (UInt32(chunk[i * 4 + 1]) << 8)
                    | (UInt32(chunk[i * 4 + 2]) << 16)
                    | (UInt32(chunk[i * 4 + 3]) << 24)
            }
            var a = a0, b = b0, c = c0, d = d0
            for i in 0..<64 {
                var f: UInt32
                var g: Int
                switch i {
                case 0..<16:
                    f = (b & c) | (~b & d); g = i
                case 16..<32:
                    f = (d & b) | (~d & c); g = (5 * i + 1) % 16
                case 32..<48:
                    f = b ^ c ^ d; g = (3 * i + 5) % 16
                default:
                    f = c ^ (b | ~d); g = (7 * i) % 16
                }
                let tmp = d
                d = c
                c = b
                let sum = a &+ f &+ MD5.k[i] &+ m[g]
                b = b &+ rotl(sum, MD5.s[i])
                a = tmp
            }
            a0 = a0 &+ a; b0 = b0 &+ b; c0 = c0 &+ c; d0 = d0 &+ d
        }

        private func rotl(_ x: UInt32, _ n: UInt32) -> UInt32 {
            (x << n) | (x >> (32 - n))
        }
    }

    static func md5Hex(_ string: String) -> String {
        var h = MD5()
        h.update(Array(string.utf8))
        return hex(h.finalize(), uppercase: false)
    }

    static func md5Hex(data: [UInt8]) -> String {
        var h = MD5()
        h.update(data)
        return hex(h.finalize(), uppercase: false)
    }

    // MARK: - 签名

    /// 签名 = MD5(前缀 + data + 中缀 + key + 后缀)，模板形如 123[data]456[key]789
    static func sign(data: String, key: String, template: String) -> String {
        var s = template
        s = s.replacingOccurrences(of: "[data]", with: data)
        s = s.replacingOccurrences(of: "[key]", with: key)
        return md5Hex(s)
    }
}
