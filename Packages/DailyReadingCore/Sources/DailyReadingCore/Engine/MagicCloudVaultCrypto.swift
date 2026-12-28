import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif
#if canImport(Compression)
import Compression
#endif
#if canImport(Security)
import Security
#endif

// MARK: - Random Bytes Helper

public enum MagicRandom {
    public static func bytes(_ count: Int) -> Data {
        var buf = [UInt8](repeating: 0, count: max(0, count))
        if count == 0 { return Data() }
        #if canImport(Security)
        let status = SecRandomCopyBytes(kSecRandomDefault, count, &buf)
        if status == errSecSuccess {
            return Data(buf)
        }
        #endif
        var rng = SystemRandomNumberGenerator()
        for i in 0..<count {
            buf[i] = UInt8.random(in: 0...255, using: &rng)
        }
        return Data(buf)
    }

    public static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    public static func base64URLDecode(_ string: String) -> Data? {
        var s = string.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = s.count % 4
        if rem > 0 { s += String(repeating: "=", count: 4 - rem) }
        return Data(base64Encoded: s)
    }

    public static func hexEncode(_ data: Data) -> String {
        let chars = Array("0123456789abcdef")
        var out = String()
        out.reserveCapacity(data.count * 2)
        for b in data {
            out.append(chars[Int(b >> 4)])
            out.append(chars[Int(b & 0x0F)])
        }
        return out
    }

    public static func hexDecode(_ string: String) -> Data? {
        let clean = string.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard clean.count % 2 == 0 else { return nil }
        var out = Data(capacity: clean.count / 2)
        var idx = clean.startIndex
        while idx < clean.endIndex {
            let next = clean.index(idx, offsetBy: 2)
            guard let byte = UInt8(clean[idx..<next], radix: 16) else { return nil }
            out.append(byte)
            idx = next
        }
        return out
    }
}

// MARK: - FIPS 180-4 SHA-256 (Pure Swift)

public enum PureSHA256 {
    private static let k: [UInt32] = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
        0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
        0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
        0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
        0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
        0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
        0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
    ]

    public static func hash(_ data: Data) -> Data {
        var bytes = [UInt8](data)
        let bitLen = UInt64(bytes.count) &* 8
        bytes.append(0x80)
        while (bytes.count % 64) != 56 {
            bytes.append(0)
        }
        for shift in stride(from: 56, through: 0, by: -8) {
            bytes.append(UInt8((bitLen >> shift) & 0xFF))
        }

        var h0: UInt32 = 0x6a09e667
        var h1: UInt32 = 0xbb67ae85
        var h2: UInt32 = 0x3c6ef372
        var h3: UInt32 = 0xa54ff53a
        var h4: UInt32 = 0x510e527f
        var h5: UInt32 = 0x9b05688c
        var h6: UInt32 = 0x1f83d9ab
        var h7: UInt32 = 0x5be0cd19

        var w = [UInt32](repeating: 0, count: 64)
        for chunkStart in stride(from: 0, to: bytes.count, by: 64) {
            for i in 0..<16 {
                let j = chunkStart + i * 4
                w[i] = (UInt32(bytes[j]) << 24)
                    | (UInt32(bytes[j + 1]) << 16)
                    | (UInt32(bytes[j + 2]) << 8)
                    | UInt32(bytes[j + 3])
            }
            for i in 16..<64 {
                let s0 = ror(w[i - 15], 7) ^ ror(w[i - 15], 18) ^ (w[i - 15] >> 3)
                let s1 = ror(w[i - 2], 17) ^ ror(w[i - 2], 19) ^ (w[i - 2] >> 10)
                w[i] = w[i - 16] &+ s0 &+ w[i - 7] &+ s1
            }

            var a = h0, b = h1, c = h2, d = h3
            var e = h4, f = h5, g = h6, h = h7

            for i in 0..<64 {
                let S1 = ror(e, 6) ^ ror(e, 11) ^ ror(e, 25)
                let ch = (e & f) ^ ((~e) & g)
                let temp1 = h &+ S1 &+ ch &+ k[i] &+ w[i]
                let S0 = ror(a, 2) ^ ror(a, 13) ^ ror(a, 22)
                let maj = (a & b) ^ (a & c) ^ (b & c)
                let temp2 = S0 &+ maj

                h = g; g = f; f = e; e = d &+ temp1
                d = c; c = b; b = a; a = temp1 &+ temp2
            }

            h0 = h0 &+ a; h1 = h1 &+ b; h2 = h2 &+ c; h3 = h3 &+ d
            h4 = h4 &+ e; h5 = h5 &+ f; h6 = h6 &+ g; h7 = h7 &+ h
        }

        var out = Data(capacity: 32)
        for v in [h0, h1, h2, h3, h4, h5, h6, h7] {
            out.append(UInt8((v >> 24) & 0xFF))
            out.append(UInt8((v >> 16) & 0xFF))
            out.append(UInt8((v >> 8) & 0xFF))
            out.append(UInt8(v & 0xFF))
        }
        return out
    }

    public static func taggedHash(tag: String, message: Data) -> Data {
        let th = hash(Data(tag.utf8))
        var combined = Data(capacity: 64 + message.count)
        combined.append(th)
        combined.append(th)
        combined.append(message)
        return hash(combined)
    }

    @inline(__always)
    private static func ror(_ x: UInt32, _ n: UInt32) -> UInt32 {
        (x >> n) | (x << (32 - n))
    }
}

// MARK: - 256-bit Fixed-Width Arithmetic & Secp256k1 BIP-340 Schnorr

private struct UInt256: Equatable, Comparable {
    // Little-endian limbs: l0 is least significant
    var l0: UInt64
    var l1: UInt64
    var l2: UInt64
    var l3: UInt64

    static let zero = UInt256(l0: 0, l1: 0, l2: 0, l3: 0)
    static let one = UInt256(l0: 1, l1: 0, l2: 0, l3: 0)
    static let two = UInt256(l0: 2, l1: 0, l2: 0, l3: 0)
    static let three = UInt256(l0: 3, l1: 0, l2: 0, l3: 0)
    static let seven = UInt256(l0: 7, l1: 0, l2: 0, l3: 0)

    init(l0: UInt64, l1: UInt64, l2: UInt64, l3: UInt64) {
        self.l0 = l0; self.l1 = l1; self.l2 = l2; self.l3 = l3
    }

    init?(bigEndian data: Data) {
        guard data.count == 32 else { return nil }
        let b = [UInt8](data)
        func rd(_ offset: Int) -> UInt64 {
            var v: UInt64 = 0
            for i in 0..<8 {
                v = (v << 8) | UInt64(b[offset + i])
            }
            return v
        }
        self.l3 = rd(0)
        self.l2 = rd(8)
        self.l1 = rd(16)
        self.l0 = rd(24)
    }

    var bigEndianData: Data {
        var out = Data(capacity: 32)
        for limb in [l3, l2, l1, l0] {
            for s in stride(from: 56, through: 0, by: -8) {
                out.append(UInt8((limb >> s) & 0xFF))
            }
        }
        return out
    }

    var isZero: Bool { l0 == 0 && l1 == 0 && l2 == 0 && l3 == 0 }
    var isOdd: Bool { (l0 & 1) == 1 }

    static func < (lhs: UInt256, rhs: UInt256) -> Bool {
        if lhs.l3 != rhs.l3 { return lhs.l3 < rhs.l3 }
        if lhs.l2 != rhs.l2 { return lhs.l2 < rhs.l2 }
        if lhs.l1 != rhs.l1 { return lhs.l1 < rhs.l1 }
        return lhs.l0 < rhs.l0
    }

    func bit(_ index: Int) -> Bool {
        let limb: UInt64
        switch index >> 6 {
        case 0: limb = l0
        case 1: limb = l1
        case 2: limb = l2
        case 3: limb = l3
        default: return false
        }
        return ((limb >> (index & 63)) & 1) == 1
    }

    static func addWithCarry(_ a: UInt256, _ b: UInt256) -> (UInt256, Bool) {
        let (r0, c0) = a.l0.addingReportingOverflow(b.l0)
        let (t1, c1a) = a.l1.addingReportingOverflow(b.l1)
        let (r1, c1b) = t1.addingReportingOverflow(c0 ? 1 : 0)
        let c1 = c1a || c1b
        let (t2, c2a) = a.l2.addingReportingOverflow(b.l2)
        let (r2, c2b) = t2.addingReportingOverflow(c1 ? 1 : 0)
        let c2 = c2a || c2b
        let (t3, c3a) = a.l3.addingReportingOverflow(b.l3)
        let (r3, c3b) = t3.addingReportingOverflow(c2 ? 1 : 0)
        return (UInt256(l0: r0, l1: r1, l2: r2, l3: r3), c3a || c3b)
    }

    static func subWithBorrow(_ a: UInt256, _ b: UInt256) -> (UInt256, Bool) {
        let (r0, b0) = a.l0.subtractingReportingOverflow(b.l0)
        let (t1, b1a) = a.l1.subtractingReportingOverflow(b.l1)
        let (r1, b1b) = t1.subtractingReportingOverflow(b0 ? 1 : 0)
        let b1 = b1a || b1b
        let (t2, b2a) = a.l2.subtractingReportingOverflow(b.l2)
        let (r2, b2b) = t2.subtractingReportingOverflow(b1 ? 1 : 0)
        let b2 = b2a || b2b
        let (t3, b3a) = a.l3.subtractingReportingOverflow(b.l3)
        let (r3, b3b) = t3.subtractingReportingOverflow(b2 ? 1 : 0)
        return (UInt256(l0: r0, l1: r1, l2: r2, l3: r3), b3a || b3b)
    }

    static func addMod(_ a: UInt256, _ b: UInt256, mod m: UInt256) -> UInt256 {
        let (s, carry) = addWithCarry(a, b)
        if carry || s >= m {
            return subWithBorrow(s, m).0
        }
        return s
    }

    static func subMod(_ a: UInt256, _ b: UInt256, mod m: UInt256) -> UInt256 {
        let (d, borrow) = subWithBorrow(a, b)
        return borrow ? addWithCarry(d, m).0 : d
    }

    static func mod(_ a: UInt256, _ m: UInt256) -> UInt256 {
        var r = a
        while r >= m {
            r = subWithBorrow(r, m).0
        }
        return r
    }

    /// 256x256 -> 512 bit multiplication (8 limbs, little-endian), reduced modulo `m`
    static func mulMod(_ a: UInt256, _ b: UInt256, mod m: UInt256) -> UInt256 {
        let A = [a.l0, a.l1, a.l2, a.l3]
        let B = [b.l0, b.l1, b.l2, b.l3]
        var prod = [UInt64](repeating: 0, count: 8)
        for i in 0..<4 {
            var carry: UInt64 = 0
            for j in 0..<4 {
                let (hi, lo) = A[i].multipliedFullWidth(by: B[j])
                let (s1, c1) = prod[i + j].addingReportingOverflow(lo)
                let (s2, c2) = s1.addingReportingOverflow(carry)
                prod[i + j] = s2
                carry = hi &+ (c1 ? 1 : 0) &+ (c2 ? 1 : 0)
            }
            prod[i + 4] = prod[i + 4] &+ carry
        }
        // Horner reduction from MSB of prod[7..0] modulo any 256-bit `m`
        var hiAcc = UInt256.zero
        var started = false
        for i in stride(from: 511, through: 0, by: -1) {
            let bVal = ((prod[i >> 6] >> (i & 63)) & 1) == 1
            if !started && !bVal { continue }
            started = true
            hiAcc = addMod(hiAcc, hiAcc, mod: m)
            if bVal {
                hiAcc = addMod(hiAcc, .one, mod: m)
            }
        }
        return hiAcc
    }

    static func powMod(_ base: UInt256, _ exp: UInt256, mod m: UInt256) -> UInt256 {
        var result = UInt256.one
        var b = mod(base, m)
        for i in 0..<256 {
            if exp.bit(i) {
                result = mulMod(result, b, mod: m)
            }
            b = mulMod(b, b, mod: m)
        }
        return result
    }
}

public enum Secp256k1BIP340 {
    // Field prime p = FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEFFFFFC2F
    private static let p = UInt256(l0: 0xFFFFFFFEFFFFFC2F, l1: 0xFFFFFFFFFFFFFFFF, l2: 0xFFFFFFFFFFFFFFFF, l3: 0xFFFFFFFFFFFFFFFF)
    // Group order n = FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141
    private static let n = UInt256(l0: 0xBFD25E8CD0364141, l1: 0xBAAEDCE6AF48A03B, l2: 0xFFFFFFFFFFFFFFFE, l3: 0xFFFFFFFFFFFFFFFF)
    private static let pMinus2 = UInt256(l0: 0xFFFFFFFEFFFFFC2D, l1: 0xFFFFFFFFFFFFFFFF, l2: 0xFFFFFFFFFFFFFFFF, l3: 0xFFFFFFFFFFFFFFFF)
    private static let nMinus2 = UInt256(l0: 0xBFD25E8CD036413F, l1: 0xBAAEDCE6AF48A03B, l2: 0xFFFFFFFFFFFFFFFE, l3: 0xFFFFFFFFFFFFFFFF)
    // (p + 1) / 4 for square root mod p
    private static let pPlus1Div4 = UInt256(l0: 0xFFFFFFFFBFFFFF0C, l1: 0xFFFFFFFFFFFFFFFF, l2: 0xFFFFFFFFFFFFFFFF, l3: 0x3FFFFFFFFFFFFFFF)

    private struct Point {
        let x: UInt256
        let y: UInt256
    }

    private struct JacPoint {
        var x: UInt256
        var y: UInt256
        var z: UInt256
        static let infinity = JacPoint(x: .zero, y: .one, z: .zero)
        var isInfinity: Bool { z.isZero }
    }

    private static let G = Point(
        x: UInt256(l0: 0x59F2815B16F81798, l1: 0x029BFCDB2DCE28D9, l2: 0x55A06295CE870B07, l3: 0x79BE667EF9DCBBAC),
        y: UInt256(l0: 0x9C47D08FFB10D4B8, l1: 0xFD17B448A6855419, l2: 0x5DA4FBFC0E1108A8, l3: 0x483ADA7726A3C465)
    )

    private static func jacDouble(_ a: JacPoint) -> JacPoint {
        if a.isInfinity || a.y.isZero { return .infinity }
        let y2 = UInt256.mulMod(a.y, a.y, mod: p)
        let s = UInt256.mulMod(UInt256(l0: 4, l1: 0, l2: 0, l3: 0), UInt256.mulMod(a.x, y2, mod: p), mod: p)
        let x2 = UInt256.mulMod(a.x, a.x, mod: p)
        let m = UInt256.mulMod(.three, x2, mod: p)
        let x3 = UInt256.subMod(UInt256.mulMod(m, m, mod: p), UInt256.addMod(s, s, mod: p), mod: p)
        let y4 = UInt256.mulMod(y2, y2, mod: p)
        let eightY4 = UInt256.mulMod(UInt256(l0: 8, l1: 0, l2: 0, l3: 0), y4, mod: p)
        let y3 = UInt256.subMod(UInt256.mulMod(m, UInt256.subMod(s, x3, mod: p), mod: p), eightY4, mod: p)
        let z3 = UInt256.mulMod(.two, UInt256.mulMod(a.y, a.z, mod: p), mod: p)
        return JacPoint(x: x3, y: y3, z: z3)
    }

    private static func jacAdd(_ a: JacPoint, _ b: JacPoint) -> JacPoint {
        if a.isInfinity { return b }
        if b.isInfinity { return a }
        let z1z1 = UInt256.mulMod(a.z, a.z, mod: p)
        let z2z2 = UInt256.mulMod(b.z, b.z, mod: p)
        let u1 = UInt256.mulMod(a.x, z2z2, mod: p)
        let u2 = UInt256.mulMod(b.x, z1z1, mod: p)
        let s1 = UInt256.mulMod(a.y, UInt256.mulMod(b.z, z2z2, mod: p), mod: p)
        let s2 = UInt256.mulMod(b.y, UInt256.mulMod(a.z, z1z1, mod: p), mod: p)
        if u1 == u2 {
            return s1 == s2 ? jacDouble(a) : .infinity
        }
        let h = UInt256.subMod(u2, u1, mod: p)
        let r = UInt256.subMod(s2, s1, mod: p)
        let h2 = UInt256.mulMod(h, h, mod: p)
        let h3 = UInt256.mulMod(h, h2, mod: p)
        let u1h2 = UInt256.mulMod(u1, h2, mod: p)
        let x3 = UInt256.subMod(UInt256.subMod(UInt256.mulMod(r, r, mod: p), h3, mod: p), UInt256.addMod(u1h2, u1h2, mod: p), mod: p)
        let y3 = UInt256.subMod(UInt256.mulMod(r, UInt256.subMod(u1h2, x3, mod: p), mod: p), UInt256.mulMod(s1, h3, mod: p), mod: p)
        let z3 = UInt256.mulMod(h, UInt256.mulMod(a.z, b.z, mod: p), mod: p)
        return JacPoint(x: x3, y: y3, z: z3)
    }

    private static func mul(_ point: Point, _ scalar: UInt256) -> Point? {
        var acc = JacPoint.infinity
        let base = JacPoint(x: point.x, y: point.y, z: .one)
        for i in stride(from: 255, through: 0, by: -1) {
            if !acc.isInfinity { acc = jacDouble(acc) }
            if scalar.bit(i) {
                acc = jacAdd(acc, base)
            }
        }
        if acc.isInfinity { return nil }
        let zInv = UInt256.powMod(acc.z, pMinus2, mod: p)
        let zInv2 = UInt256.mulMod(zInv, zInv, mod: p)
        let zInv3 = UInt256.mulMod(zInv2, zInv, mod: p)
        return Point(
            x: UInt256.mulMod(acc.x, zInv2, mod: p),
            y: UInt256.mulMod(acc.y, zInv3, mod: p)
        )
    }

    private static func liftX(_ x: UInt256) -> Point? {
        guard x < p else { return nil }
        let x2 = UInt256.mulMod(x, x, mod: p)
        let c = UInt256.addMod(UInt256.mulMod(x2, x, mod: p), .seven, mod: p)
        let y = UInt256.powMod(c, pPlus1Div4, mod: p)
        guard UInt256.mulMod(y, y, mod: p) == c else { return nil }
        let evenY = y.isOdd ? UInt256.subWithBorrow(p, y).0 : y
        return Point(x: x, y: evenY)
    }

    public static func publicKey(for privateKey32: Data) -> Data? {
        guard let d0 = UInt256(bigEndian: privateKey32), !d0.isZero, d0 < n,
              let pt = mul(G, d0) else {
            return nil
        }
        return pt.x.bigEndianData
    }

    public static func sign(message32: Data, privateKey32: Data, auxRand32: Data? = nil) -> Data? {
        guard message32.count == 32,
              let d0 = UInt256(bigEndian: privateKey32), !d0.isZero, d0 < n,
              let pt = mul(G, d0) else {
            return nil
        }
        let d = pt.y.isOdd ? UInt256.subWithBorrow(n, d0).0 : d0
        let pxData = pt.x.bigEndianData
        let aux = (auxRand32?.count == 32) ? auxRand32! : MagicRandom.bytes(32)
        let auxHash = PureSHA256.taggedHash(tag: "BIP0340/aux", message: aux)
        let dBytes = [UInt8](d.bigEndianData)
        let aBytes = [UInt8](auxHash)
        var t = Data(capacity: 32)
        for i in 0..<32 { t.append(dBytes[i] ^ aBytes[i]) }

        var nonceInput = Data(capacity: 96)
        nonceInput.append(t)
        nonceInput.append(pxData)
        nonceInput.append(message32)
        guard let kRaw = UInt256(bigEndian: PureSHA256.taggedHash(tag: "BIP0340/nonce", message: nonceInput)) else {
            return nil
        }
        let k0 = UInt256.mod(kRaw, n)
        guard !k0.isZero, let rPt = mul(G, k0) else { return nil }
        let k = rPt.y.isOdd ? UInt256.subWithBorrow(n, k0).0 : k0
        let rxData = rPt.x.bigEndianData

        var chalInput = Data(capacity: 96)
        chalInput.append(rxData)
        chalInput.append(pxData)
        chalInput.append(message32)
        guard let eRaw = UInt256(bigEndian: PureSHA256.taggedHash(tag: "BIP0340/challenge", message: chalInput)) else {
            return nil
        }
        let e = UInt256.mod(eRaw, n)
        let s = UInt256.addMod(k, UInt256.mulMod(e, d, mod: n), mod: n)

        var sig = Data(capacity: 64)
        sig.append(rxData)
        sig.append(s.bigEndianData)
        return verify(signature64: sig, message32: message32, publicKey32: pxData) ? sig : nil
    }

    public static func verify(signature64: Data, message32: Data, publicKey32: Data) -> Bool {
        guard signature64.count == 64, message32.count == 32, publicKey32.count == 32 else { return false }
        let sigBytes = [UInt8](signature64)
        let rxData = Data(sigBytes[0..<32])
        let sData = Data(sigBytes[32..<64])
        guard let px = UInt256(bigEndian: publicKey32),
              let pPt = liftX(px),
              let r = UInt256(bigEndian: rxData), r < p,
              let s = UInt256(bigEndian: sData), s < n else {
            return false
        }
        var chalInput = Data(capacity: 96)
        chalInput.append(rxData)
        chalInput.append(publicKey32)
        chalInput.append(message32)
        guard let eRaw = UInt256(bigEndian: PureSHA256.taggedHash(tag: "BIP0340/challenge", message: chalInput)) else {
            return false
        }
        let e = UInt256.mod(eRaw, n)
        let negE = e.isZero ? UInt256.zero : UInt256.subWithBorrow(n, e).0
        guard let sG = mul(G, s) else { return false }
        let R: Point?
        if negE.isZero {
            R = sG
        } else {
            guard let neP = mul(pPt, negE) else { return false }
            let sum = jacAdd(
                JacPoint(x: sG.x, y: sG.y, z: .one),
                JacPoint(x: neP.x, y: neP.y, z: .one)
            )
            if sum.isInfinity { return false }
            let zInv = UInt256.powMod(sum.z, pMinus2, mod: p)
            let zInv2 = UInt256.mulMod(zInv, zInv, mod: p)
            let zInv3 = UInt256.mulMod(zInv2, zInv, mod: p)
            R = Point(x: UInt256.mulMod(sum.x, zInv2, mod: p), y: UInt256.mulMod(sum.y, zInv3, mod: p))
        }
        guard let finalR = R, !finalR.y.isOdd, finalR.x == r else { return false }
        return true
    }

    // Silence unused constant warning on Linux/macOS
    private static func _keep() -> UInt256 { nMinus2 }
}

// MARK: - AES-256-GCM (CryptoKit on Apple, Pure-Swift FIPS 197 + SP 800-38D on Linux)

public enum MagicCryptoError: Error, LocalizedError {
    case invalidKey
    case invalidPayload
    case authenticationFailed
    case payloadTooLarge

    public var errorDescription: String? {
        switch self {
        case .invalidKey: return "Invalid encryption key."
        case .invalidPayload: return "Corrupted encrypted sync packet."
        case .authenticationFailed: return "Wrong pairing code or tampered sync packet."
        case .payloadTooLarge: return "Sync data exceeded relay size limit."
        }
    }
}

public enum MagicAESGCM {
    public static func sealBase64(plaintext: Data, key32: Data, nonce12: Data? = nil) throws -> String {
        guard key32.count == 32 else { throw MagicCryptoError.invalidKey }
        let nonceBytes = (nonce12?.count == 12) ? nonce12! : MagicRandom.bytes(12)

        #if canImport(CryptoKit)
        let symKey = SymmetricKey(data: key32)
        let nonce = try AES.GCM.Nonce(data: nonceBytes)
        let sealed = try AES.GCM.seal(plaintext, using: symKey, nonce: nonce)
        var combined = Data(capacity: 12 + sealed.ciphertext.count + 16)
        combined.append(nonceBytes)
        combined.append(sealed.ciphertext)
        combined.append(sealed.tag)
        return combined.base64EncodedString()
        #else
        return PureAES256GCM.seal(plaintext: [UInt8](plaintext), key: [UInt8](key32), nonce: [UInt8](nonceBytes)).base64EncodedString()
        #endif
    }

    public static func openBase64(_ base64: String, key32: Data) throws -> Data {
        guard key32.count == 32 else { throw MagicCryptoError.invalidKey }
        guard let combined = Data(base64Encoded: base64), combined.count >= 28 else {
            throw MagicCryptoError.invalidPayload
        }
        #if canImport(CryptoKit)
        let box = try AES.GCM.SealedBox(combined: combined)
        let symKey = SymmetricKey(data: key32)
        do {
            return try AES.GCM.open(box, using: symKey)
        } catch {
            throw MagicCryptoError.authenticationFailed
        }
        #else
        return try PureAES256GCM.open(combined: [UInt8](combined), key: [UInt8](key32))
        #endif
    }
}

#if !canImport(CryptoKit)
private enum PureAES256GCM {
    private static let sbox: [UInt8] = [
        0x63,0x7c,0x77,0x7b,0xf2,0x6b,0x6f,0xc5,0x30,0x01,0x67,0x2b,0xfe,0xd7,0xab,0x76,
        0xca,0x82,0xc9,0x7d,0xfa,0x59,0x47,0xf0,0xad,0xd4,0xa2,0xaf,0x9c,0xa4,0x72,0xc0,
        0xb7,0xfd,0x93,0x26,0x36,0x3f,0xf7,0xcc,0x34,0xa5,0xe5,0xf1,0x71,0xd8,0x31,0x15,
        0x04,0xc7,0x23,0xc3,0x18,0x96,0x05,0x9a,0x07,0x12,0x80,0xe2,0xeb,0x27,0xb2,0x75,
        0x09,0x83,0x2c,0x1a,0x1b,0x6e,0x5a,0xa0,0x52,0x3b,0xd6,0xb3,0x29,0xe3,0x2f,0x84,
        0x53,0xd1,0x00,0xed,0x20,0xfc,0xb1,0x5b,0x6a,0xcb,0xbe,0x39,0x4a,0x4c,0x58,0xcf,
        0xd0,0xef,0xaa,0xfb,0x43,0x4d,0x33,0x85,0x45,0xf9,0x02,0x7f,0x50,0x3c,0x9f,0xa8,
        0x51,0xa3,0x40,0x8f,0x92,0x9d,0x38,0xf5,0xbc,0xb6,0xda,0x21,0x10,0xff,0xf3,0xd2,
        0xcd,0x0c,0x13,0xec,0x5f,0x97,0x44,0x17,0xc4,0xa7,0x7e,0x3d,0x64,0x5d,0x19,0x73,
        0x60,0x81,0x4f,0xdc,0x22,0x2a,0x90,0x88,0x46,0xee,0xb8,0x14,0xde,0x5e,0x0b,0xdb,
        0xe0,0x32,0x3a,0x0a,0x49,0x06,0x24,0x5c,0xc2,0xd3,0xac,0x62,0x91,0x95,0xe4,0x79,
        0xe7,0xc8,0x37,0x6d,0x8d,0xd5,0x4e,0xa9,0x6c,0x56,0xf4,0xea,0x65,0x7a,0xae,0x08,
        0xba,0x78,0x25,0x2e,0x1c,0xa6,0xb4,0xc6,0xe8,0xdd,0x74,0x1f,0x4b,0xbd,0x8b,0x8a,
        0x70,0x3e,0xb5,0x66,0x48,0x03,0xf6,0x0e,0x61,0x35,0x57,0xb9,0x86,0xc1,0x1d,0x9e,
        0xe1,0xf8,0x98,0x11,0x69,0xd9,0x8e,0x94,0x9b,0x1e,0x87,0xe9,0xce,0x55,0x28,0xdf,
        0x8c,0xa1,0x89,0x0d,0xbf,0xe6,0x42,0x68,0x41,0x99,0x2d,0x0f,0xb0,0x54,0xbb,0x16
    ]
    private static let rcon: [UInt8] = [0x00,0x01,0x02,0x04,0x08,0x10,0x20,0x40]

    @inline(__always)
    private static func xtime(_ x: UInt8) -> UInt8 {
        ((x << 1) ^ (((x >> 7) & 1) * 0x1b))
    }

    private static func expandKey(_ key: [UInt8]) -> [UInt8] {
        var rk = key
        rk.reserveCapacity(240)
        var i = 8
        while rk.count < 240 {
            var temp = [rk[rk.count - 4], rk[rk.count - 3], rk[rk.count - 2], rk[rk.count - 1]]
            if i % 8 == 0 {
                temp = [sbox[Int(temp[1])] ^ rcon[i / 8], sbox[Int(temp[2])], sbox[Int(temp[3])], sbox[Int(temp[0])]]
            } else if i % 8 == 4 {
                temp = [sbox[Int(temp[0])], sbox[Int(temp[1])], sbox[Int(temp[2])], sbox[Int(temp[3])]]
            }
            for k in 0..<4 { rk.append(rk[rk.count - 32] ^ temp[k]) }
            i += 1
        }
        return rk
    }

    private static func encryptBlock(_ input: [UInt8], roundKeys rk: [UInt8]) -> [UInt8] {
        var s = input
        for i in 0..<16 { s[i] ^= rk[i] }
        for r in 1...14 {
            for i in 0..<16 { s[i] = sbox[Int(s[i])] }
            // ShiftRows
            let t1 = s[1]; s[1] = s[5]; s[5] = s[9]; s[9] = s[13]; s[13] = t1
            let t2 = s[2]; let t6 = s[6]; s[2] = s[10]; s[6] = s[14]; s[10] = t2; s[14] = t6
            let t15 = s[15]; s[15] = s[11]; s[11] = s[7]; s[7] = s[3]; s[3] = t15
            // MixColumns (except round 14)
            if r < 14 {
                for c in stride(from: 0, to: 16, by: 4) {
                    let a0 = s[c], a1 = s[c + 1], a2 = s[c + 2], a3 = s[c + 3]
                    let xr = a0 ^ a1 ^ a2 ^ a3
                    s[c]     ^= xr ^ xtime(a0 ^ a1)
                    s[c + 1] ^= xr ^ xtime(a1 ^ a2)
                    s[c + 2] ^= xr ^ xtime(a2 ^ a3)
                    s[c + 3] ^= xr ^ xtime(a3 ^ a0)
                }
            }
            let off = r * 16
            for i in 0..<16 { s[i] ^= rk[off + i] }
        }
        return s
    }

    private static func gfMul(_ x: [UInt8], _ y: [UInt8]) -> [UInt8] {
        var z = [UInt8](repeating: 0, count: 16)
        var v = y
        for i in 0..<128 {
            if ((x[i >> 3] >> (7 - (i & 7))) & 1) == 1 {
                for j in 0..<16 { z[j] ^= v[j] }
            }
            let lsb = (v[15] & 1) == 1
            for j in stride(from: 15, through: 1, by: -1) {
                v[j] = (v[j] >> 1) | ((v[j - 1] & 1) << 7)
            }
            v[0] >>= 1
            if lsb { v[0] ^= 0xe1 }
        }
        return z
    }

    private static func ghash(_ h: [UInt8], ciphertext: [UInt8]) -> [UInt8] {
        var y = [UInt8](repeating: 0, count: 16)
        var i = 0
        while i < ciphertext.count {
            let end = min(i + 16, ciphertext.count)
            for j in 0..<(end - i) { y[j] ^= ciphertext[i + j] }
            y = gfMul(y, h)
            i += 16
        }
        // Lengths block: 0 bits AAD, len(ciphertext)*8 bits
        let cBits = UInt64(ciphertext.count) &* 8
        for j in 0..<8 {
            y[8 + j] ^= UInt8((cBits >> (56 - j * 8)) & 0xFF)
        }
        return gfMul(y, h)
    }

    private static func inc32(_ block: inout [UInt8]) {
        for i in stride(from: 15, through: 12, by: -1) {
            block[i] = block[i] &+ 1
            if block[i] != 0 { break }
        }
    }

    private static func ctr(_ input: [UInt8], j0: [UInt8], rk: [UInt8]) -> [UInt8] {
        var cb = j0
        var out = [UInt8](repeating: 0, count: input.count)
        var off = 0
        while off < input.count {
            inc32(&cb)
            let ks = encryptBlock(cb, roundKeys: rk)
            let n = min(16, input.count - off)
            for j in 0..<n { out[off + j] = input[off + j] ^ ks[j] }
            off += n
        }
        return out
    }

    static func seal(plaintext: [UInt8], key: [UInt8], nonce: [UInt8]) -> Data {
        let rk = expandKey(key)
        let h = encryptBlock([UInt8](repeating: 0, count: 16), roundKeys: rk)
        var j0 = [UInt8](repeating: 0, count: 16)
        for i in 0..<12 { j0[i] = nonce[i] }
        j0[15] = 1
        let ct = ctr(plaintext, j0: j0, rk: rk)
        let s = ghash(h, ciphertext: ct)
        let ej0 = encryptBlock(j0, roundKeys: rk)
        var tag = [UInt8](repeating: 0, count: 16)
        for i in 0..<16 { tag[i] = s[i] ^ ej0[i] }
        var out = Data(capacity: 12 + ct.count + 16)
        out.append(contentsOf: nonce)
        out.append(contentsOf: ct)
        out.append(contentsOf: tag)
        return out
    }

    static func open(combined: [UInt8], key: [UInt8]) throws -> Data {
        let nonce = Array(combined[0..<12])
        let ct = Array(combined[12..<(combined.count - 16)])
        let tag = Array(combined[(combined.count - 16)..<combined.count])
        let rk = expandKey(key)
        let h = encryptBlock([UInt8](repeating: 0, count: 16), roundKeys: rk)
        var j0 = [UInt8](repeating: 0, count: 16)
        for i in 0..<12 { j0[i] = nonce[i] }
        j0[15] = 1
        let s = ghash(h, ciphertext: ct)
        let ej0 = encryptBlock(j0, roundKeys: rk)
        var diff: UInt8 = 0
        for i in 0..<16 { diff |= (s[i] ^ ej0[i]) ^ tag[i] }
        guard diff == 0 else { throw MagicCryptoError.authenticationFailed }
        return Data(ctr(ct, j0: j0, rk: rk))
    }
}
#endif

// MARK: - Vault Keys & 6-Digit Pairing Channel

public struct MagicVaultKeys: Hashable, Sendable {
    public let vaultSecret: String
    public let nostrPrivKey: Data
    public let nostrPubKeyHex: String
    public let vaultAESKey: Data
    public let persistentLanToken: String

    public static func generateSecret() -> String {
        MagicRandom.base64URLEncode(MagicRandom.bytes(32))
    }

    public init?(vaultSecret: String) {
        let clean = vaultSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let secretBytes = MagicRandom.base64URLDecode(clean), secretBytes.count >= 16 else {
            return nil
        }
        func derive(_ label: String) -> Data {
            var d = Data(label.utf8)
            d.append(secretBytes)
            return PureSHA256.hash(d)
        }
        let priv = derive("DailyReading-NostrKey-v1:")
        guard let pub = Secp256k1BIP340.publicKey(for: priv) else { return nil }
        self.vaultSecret = clean
        self.nostrPrivKey = priv
        self.nostrPubKeyHex = MagicRandom.hexEncode(pub)
        self.vaultAESKey = derive("DailyReading-VaultAES-v1:")
        self.persistentLanToken = MagicRandom.hexEncode(derive("DailyReading-LanToken-v1:").prefix(16))
    }
}

public struct MagicPairingChannel: Hashable, Sendable {
    public let privKey: Data
    public let pubKeyHex: String
    public let aesKey: Data
    public let dTag: String
}

public enum MagicPairingCode {
    public static func generateSixDigitCode() -> String {
        let raw = MagicRandom.bytes(4)
        let n = raw.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) } % 1_000_000
        return String(format: "%06u", n)
    }

    public static func normalize(_ raw: String) -> String? {
        let digits = raw.filter { $0.isNumber }
        return digits.count == 6 ? digits : nil
    }

    public static func format(_ raw: String) -> String {
        guard let clean = normalize(raw) else { return raw }
        let idx = clean.index(clean.startIndex, offsetBy: 3)
        return "\(clean[..<idx]) \(clean[idx...])"
    }

    public static func currentBucket(unixSeconds: Int64 = Int64(Date().timeIntervalSince1970)) -> Int64 {
        unixSeconds / 300
    }

    public static func deriveChannel(code: String, bucket: Int64) -> MagicPairingChannel? {
        guard let clean = normalize(code) else { return nil }
        let priv = PureSHA256.hash(Data("DailyReading-PairKey-v1:\(clean):\(bucket)".utf8))
        guard let pub = Secp256k1BIP340.publicKey(for: priv) else { return nil }
        let aes = PureSHA256.hash(Data("DailyReading-PairAES-v1:\(clean):\(bucket)".utf8))
        let tagHash = PureSHA256.hash(Data("DailyReading-PairTag-v1:\(clean):\(bucket)".utf8))
        let dTag = "dr-pair-" + MagicRandom.hexEncode(tagHash.prefix(12))
        return MagicPairingChannel(
            privKey: priv,
            pubKeyHex: MagicRandom.hexEncode(pub),
            aesKey: aes,
            dTag: dTag
        )
    }
}

// MARK: - NIP-01 / NIP-78 Event

public struct NostrEvent: Codable, Hashable, Sendable {
    public let id: String
    public let pubkey: String
    public let created_at: Int64
    public let kind: Int
    public let tags: [[String]]
    public let content: String
    public let sig: String

    public static let defaultRelays: [String] = [
        "wss://offchain.pub",
        "wss://relay.primal.net",
        "wss://nos.lol",
        "wss://nostr.mom",
        "wss://relay.snort.social",
        "wss://nostr.bitcoiner.social",
        "wss://relay.nostr.wirednet.jp",
        "wss://nostr-01.yakihonne.com"
    ]
    public static let vaultDTag = "daily-reading-vault-v1"
    public static let maxRelayContentBytes = 44_000

    private static func escapeJSONString(_ str: String) -> String {
        var out = "\""
        for scalar in str.unicodeScalars {
            switch scalar.value {
            case 0x22: out += "\\\""
            case 0x5C: out += "\\\\"
            case 0x08: out += "\\b"
            case 0x0C: out += "\\f"
            case 0x0A: out += "\\n"
            case 0x0D: out += "\\r"
            case 0x09: out += "\\t"
            case 0x00..<0x20:
                out += String(format: "\\u%04x", scalar.value)
            default:
                out.unicodeScalars.append(scalar)
            }
        }
        out += "\""
        return out
    }

    public static func canonicalSerialize(
        pubkey: String,
        createdAt: Int64,
        kind: Int,
        tags: [[String]],
        content: String
    ) -> Data {
        let tagsJSON = "[" + tags.map { row in
            "[" + row.map(escapeJSONString).joined(separator: ",") + "]"
        }.joined(separator: ",") + "]"
        let raw = "[0,\(escapeJSONString(pubkey)),\(createdAt),\(kind),\(tagsJSON),\(escapeJSONString(content))]"
        return Data(raw.utf8)
    }

    public static func signAndBuild(
        privateKey32: Data,
        kind: Int = 30078,
        tags: [[String]],
        content: String,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970),
        auxRand32: Data? = nil
    ) -> NostrEvent? {
        guard let pubData = Secp256k1BIP340.publicKey(for: privateKey32) else { return nil }
        let pubHex = MagicRandom.hexEncode(pubData)
        let idBytes = PureSHA256.hash(canonicalSerialize(
            pubkey: pubHex,
            createdAt: createdAt,
            kind: kind,
            tags: tags,
            content: content
        ))
        guard let sigData = Secp256k1BIP340.sign(message32: idBytes, privateKey32: privateKey32, auxRand32: auxRand32) else {
            return nil
        }
        return NostrEvent(
            id: MagicRandom.hexEncode(idBytes),
            pubkey: pubHex,
            created_at: createdAt,
            kind: kind,
            tags: tags,
            content: content,
            sig: MagicRandom.hexEncode(sigData)
        )
    }

    public func encodeWireJSON() -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        guard let data = try? encoder.encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func makeAuthEvent(
        privateKey32: Data,
        relay: String,
        challenge: String,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> NostrEvent? {
        signAndBuild(
            privateKey32: privateKey32,
            kind: 22242,
            tags: [["relay", relay], ["challenge", challenge]],
            content: "",
            createdAt: createdAt
        )
    }

    public func verifySignature() -> Bool {
        let expectedID = PureSHA256.hash(Self.canonicalSerialize(
            pubkey: pubkey,
            createdAt: created_at,
            kind: kind,
            tags: tags,
            content: content
        ))
        guard MagicRandom.hexEncode(expectedID) == id.lowercased(),
              let pubBytes = MagicRandom.hexDecode(pubkey),
              let sigBytes = MagicRandom.hexDecode(sig) else {
            return false
        }
        return Secp256k1BIP340.verify(signature64: sigBytes, message32: expectedID, publicKey32: pubBytes)
    }
}

// MARK: - Encrypted AI Config, Pairing Bundle & Compact Delta

public struct SyncedAIConfig: Codable, Hashable, Sendable {
    public var provider: String
    public var endpointURL: String
    public var modelName: String
    public var apiKey: String
    public var enableGoogleSearchGrounding: Bool
    public var updatedAtISO: String

    public init(
        provider: String,
        endpointURL: String,
        modelName: String,
        apiKey: String,
        enableGoogleSearchGrounding: Bool,
        updatedAtISO: String
    ) {
        self.provider = provider
        self.endpointURL = endpointURL
        self.modelName = modelName
        self.apiKey = apiKey
        self.enableGoogleSearchGrounding = enableGoogleSearchGrounding
        self.updatedAtISO = updatedAtISO
    }
}

public struct MagicPairingBundle: Codable, Hashable, Sendable {
    public var v: Int
    public var vaultSecret: String
    public var deviceName: String
    public var lanURL: String?
    public var lanToken: String?
    public var aiConfig: SyncedAIConfig?
    public var createdAtISO: String

    public init(
        v: Int = 1,
        vaultSecret: String,
        deviceName: String,
        lanURL: String? = nil,
        lanToken: String? = nil,
        aiConfig: SyncedAIConfig? = nil,
        createdAtISO: String = DailyReadingSyncCoder.isoString(from: Date())
    ) {
        self.v = v
        self.vaultSecret = vaultSecret
        self.deviceName = deviceName
        self.lanURL = lanURL
        self.lanToken = lanToken
        self.aiConfig = aiConfig
        self.createdAtISO = createdAtISO
    }
}

public struct CompactVocabState: Codable, Hashable, Sendable {
    public var word: String
    public var mastered: Bool?
    public var reviewCount: Int?
    public var nextReviewDateBJT: String?
}

public struct CompactReadingProgress: Codable, Hashable, Sendable {
    public var dayNumber: Int
    public var completed: Bool
    public var completedAtISO: String?
    public var userAnswers: [String: String]?
    public var score: Int?
    public var personalReflection: String?
    public var vocabStates: [CompactVocabState]
}

public struct CompactAssessmentProgress: Codable, Hashable, Sendable {
    public var number: Int
    public var status: AssessmentStatus
    public var userAnswers: [String: String]?
    public var score: Int?
    public var notes: String?
}

public struct DailyReadingCompactDelta: Codable, Hashable, Sendable {
    public var v: Int
    public var schemaVersion: Int
    public var updatedAtISO: String
    public var lastResetAtISO: String?
    public var deviceLabel: String
    public var edits: [String: Int64]
    public var readingProgress: [CompactReadingProgress]
    public var customReadings: [ReadingEntryDTO]
    public var craftCompleted: [String: Bool]
    public var customCraftNotes: [CraftNoteDTO]
    public var weeklyProgress: [CompactAssessmentProgress]
    public var monthlyProgress: [CompactAssessmentProgress]
    public var scholarMemory: ScholarMemoryProfile
    public var seminarHistoryByDay: [String: [SeminarDialogueTurn]]
    public var preferences: ReaderPreferences
    public var aiConfig: SyncedAIConfig?

    public static func pack(
        envelope: DailyReadingSyncEnvelope,
        aiConfig: SyncedAIConfig? = nil
    ) -> DailyReadingCompactDelta {
        var progress: [CompactReadingProgress] = []
        var customReadings: [ReadingEntryDTO] = []

        for r in envelope.readings {
            if r.dayNumber > 28 || r.isSpecialEdition {
                customReadings.append(r)
            } else {
                let vocab = r.vocabulary.compactMap { v -> CompactVocabState? in
                    let hasProgress = (v.mastered == true) || ((v.reviewCount ?? 0) > 0) || (v.nextReviewDateBJT != nil)
                    guard hasProgress else { return nil }
                    return CompactVocabState(
                        word: v.word,
                        mastered: v.mastered,
                        reviewCount: v.reviewCount,
                        nextReviewDateBJT: v.nextReviewDateBJT
                    )
                }
                let hasAny = r.completed || r.userAnswers != nil || r.score != nil
                    || !(r.personalReflection ?? "").isEmpty || !vocab.isEmpty
                if hasAny {
                    progress.append(CompactReadingProgress(
                        dayNumber: r.dayNumber,
                        completed: r.completed,
                        completedAtISO: r.completedAtISO,
                        userAnswers: r.userAnswers,
                        score: r.score,
                        personalReflection: r.personalReflection,
                        vocabStates: vocab
                    ))
                }
            }
        }

        var craftCompleted: [String: Bool] = [:]
        var customCraft: [CraftNoteDTO] = []
        for n in envelope.craftNotes {
            if n.noteNumber > 24 {
                customCraft.append(n)
            } else if n.readCompleted {
                craftCompleted[String(n.noteNumber)] = true
            }
        }

        let weekly = envelope.weeklyQuizzes.compactMap { q -> CompactAssessmentProgress? in
            if q.status == .pending && q.userAnswers == nil && q.score == nil && (q.notes ?? "").isEmpty {
                return nil
            }
            return CompactAssessmentProgress(
                number: q.weekNumber,
                status: q.status,
                userAnswers: q.userAnswers,
                score: q.score,
                notes: q.notes
            )
        }

        let monthly = envelope.monthlyExams.compactMap { e -> CompactAssessmentProgress? in
            if e.status == .pending && e.userAnswers == nil && e.score == nil && (e.notes ?? "").isEmpty {
                return nil
            }
            return CompactAssessmentProgress(
                number: e.examNumber,
                status: e.status,
                userAnswers: e.userAnswers,
                score: e.score,
                notes: e.notes
            )
        }

        return DailyReadingCompactDelta(
            v: 1,
            schemaVersion: envelope.schemaVersion,
            updatedAtISO: envelope.updatedAtISO,
            lastResetAtISO: envelope.lastResetAtISO,
            deviceLabel: envelope.deviceLabel,
            edits: envelope.edits,
            readingProgress: progress,
            customReadings: customReadings,
            craftCompleted: craftCompleted,
            customCraftNotes: customCraft,
            weeklyProgress: weekly,
            monthlyProgress: monthly,
            scholarMemory: envelope.scholarMemory,
            seminarHistoryByDay: envelope.seminarHistoryByDay,
            preferences: envelope.preferences,
            aiConfig: aiConfig
        )
    }

    public func unpack(onto base: DailyReadingSyncEnvelope) -> (envelope: DailyReadingSyncEnvelope, aiConfig: SyncedAIConfig?) {
        var readings = base.readings
        let progByDay = Dictionary(readingProgress.map { ($0.dayNumber, $0) }, uniquingKeysWith: { a, _ in a })

        for i in readings.indices {
            let day = readings[i].dayNumber
            guard day <= 28 && !readings[i].isSpecialEdition else { continue }
            if let p = progByDay[day] {
                readings[i].completed = p.completed
                readings[i].completedAtISO = p.completedAtISO
                readings[i].userAnswers = p.userAnswers
                readings[i].score = p.score
                readings[i].personalReflection = p.personalReflection
                let vMap = Dictionary(p.vocabStates.map { ($0.word.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
                for j in readings[i].vocabulary.indices {
                    if let vs = vMap[readings[i].vocabulary[j].word.lowercased()] {
                        readings[i].vocabulary[j].mastered = vs.mastered
                        readings[i].vocabulary[j].reviewCount = vs.reviewCount
                        readings[i].vocabulary[j].nextReviewDateBJT = vs.nextReviewDateBJT
                    } else {
                        readings[i].vocabulary[j].mastered = false
                        readings[i].vocabulary[j].reviewCount = 0
                        readings[i].vocabulary[j].nextReviewDateBJT = nil
                    }
                }
            } else {
                // Days absent from delta carry clean default progress
                readings[i].completed = false
                readings[i].completedAtISO = nil
                readings[i].userAnswers = nil
                readings[i].score = nil
                readings[i].personalReflection = nil
                for j in readings[i].vocabulary.indices {
                    readings[i].vocabulary[j].mastered = false
                    readings[i].vocabulary[j].reviewCount = 0
                    readings[i].vocabulary[j].nextReviewDateBJT = nil
                }
            }
        }

        var existingDays = Set(readings.map(\.dayNumber))
        for custom in customReadings {
            if let idx = readings.firstIndex(where: { $0.dayNumber == custom.dayNumber }) {
                readings[idx] = custom
            } else if !existingDays.contains(custom.dayNumber) {
                readings.append(custom)
                existingDays.insert(custom.dayNumber)
            }
        }
        readings.sort { $0.dayNumber < $1.dayNumber }

        var notes = base.craftNotes
        for i in notes.indices where notes[i].noteNumber <= 24 {
            notes[i].readCompleted = craftCompleted[String(notes[i].noteNumber)] ?? false
        }
        let existingNotes = Set(notes.map(\.noteNumber))
        for cn in customCraftNotes where !existingNotes.contains(cn.noteNumber) {
            notes.append(cn)
        }
        notes.sort { $0.noteNumber < $1.noteNumber }

        var weekly = base.weeklyQuizzes
        let wMap = Dictionary(weeklyProgress.map { ($0.number, $0) }, uniquingKeysWith: { a, _ in a })
        for i in weekly.indices {
            if let wp = wMap[weekly[i].weekNumber] {
                weekly[i].status = wp.status
                weekly[i].userAnswers = wp.userAnswers
                weekly[i].score = wp.score
                weekly[i].notes = wp.notes
            } else {
                weekly[i].status = .pending
                weekly[i].userAnswers = nil
                weekly[i].score = nil
                weekly[i].notes = nil
            }
        }

        var monthly = base.monthlyExams
        let mMap = Dictionary(monthlyProgress.map { ($0.number, $0) }, uniquingKeysWith: { a, _ in a })
        for i in monthly.indices {
            if let mp = mMap[monthly[i].examNumber] {
                monthly[i].status = mp.status
                monthly[i].userAnswers = mp.userAnswers
                monthly[i].score = mp.score
                monthly[i].notes = mp.notes
            } else {
                monthly[i].status = .pending
                monthly[i].userAnswers = nil
                monthly[i].score = nil
                monthly[i].notes = nil
            }
        }

        var env = DailyReadingSyncEnvelope(
            schemaVersion: schemaVersion,
            updatedAtISO: updatedAtISO,
            deviceLabel: deviceLabel,
            readings: readings,
            craftNotes: notes,
            weeklyQuizzes: weekly,
            monthlyExams: monthly,
            scholarMemory: scholarMemory,
            seminarHistoryByDay: seminarHistoryByDay,
            preferences: preferences,
            lastResetAtISO: lastResetAtISO
        )
        env.edits = edits
        return (env, aiConfig)
    }

    // MARK: - Framed Compression + Encryption

    private static func makeEncoder() -> JSONEncoder {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        enc.dateEncodingStrategy = .custom { date, encoder in
            var c = encoder.singleValueContainer()
            try c.encode(DailyReadingSyncCoder.isoString(from: date))
        }
        return enc
    }

    private static func makeDecoder() -> JSONDecoder {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .custom { decoder in
            let c = try decoder.singleValueContainer()
            guard let d = DailyReadingSyncCoder.parseISO(try c.decode(String.self)) else {
                throw DecodingError.dataCorruptedError(in: c, debugDescription: "Invalid sync date")
            }
            return d
        }
        return dec
    }

    private static func framePayload(_ json: Data) -> Data {
        #if canImport(Compression)
        if json.count >= 16_000 {
            let dstCap = json.count + 256
            var dst = [UInt8](repeating: 0, count: dstCap)
            let compressedSize = json.withUnsafeBytes { srcPtr -> Int in
                guard let base = srcPtr.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_encode_buffer(&dst, dstCap, base, json.count, nil, COMPRESSION_ZLIB)
            }
            if compressedSize > 0 && compressedSize + 1 < json.count {
                var framed = Data(capacity: 1 + compressedSize)
                framed.append(0x01)
                framed.append(contentsOf: dst.prefix(compressedSize))
                return framed
            }
        }
        #endif
        var framed = Data(capacity: 1 + json.count)
        framed.append(0x00)
        framed.append(json)
        return framed
    }

    private static func unframePayload(_ framed: Data) throws -> Data {
        guard let flag = framed.first else { throw MagicCryptoError.invalidPayload }
        let body = Data(framed.dropFirst())
        if flag == 0x00 {
            return body
        }
        if flag == 0x01 {
            #if canImport(Compression)
            var dstCap = max(65_536, body.count * 8)
            for _ in 0..<4 {
                var dst = [UInt8](repeating: 0, count: dstCap)
                let decodedSize = body.withUnsafeBytes { srcPtr -> Int in
                    guard let base = srcPtr.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                    return compression_decode_buffer(&dst, dstCap, base, body.count, nil, COMPRESSION_ZLIB)
                }
                if decodedSize > 0 && decodedSize < dstCap {
                    return Data(dst.prefix(decodedSize))
                }
                dstCap *= 2
            }
            #endif
            throw MagicCryptoError.invalidPayload
        }
        throw MagicCryptoError.invalidPayload
    }

    public static func sealDelta(
        _ delta: DailyReadingCompactDelta,
        keys: MagicVaultKeys
    ) throws -> String {
        var mutable = delta
        let encoder = makeEncoder()
        var json = try encoder.encode(mutable)
        var sealed = try MagicAESGCM.sealBase64(plaintext: framePayload(json), key32: keys.vaultAESKey)

        // Trim oldest chat turns only if payload ever exceeds public relay limits
        var trimRound = 0
        while sealed.utf8.count > NostrEvent.maxRelayContentBytes && trimRound < 8 {
            trimRound += 1
            let sortedDays = mutable.seminarHistoryByDay.keys.compactMap(Int.init).sorted()
            var removedAny = false
            for day in sortedDays {
                let k = String(day)
                if let turns = mutable.seminarHistoryByDay[k], turns.count > 2 {
                    mutable.seminarHistoryByDay[k] = Array(turns.dropFirst(max(2, turns.count / 3)))
                    removedAny = true
                    break
                }
            }
            if !removedAny {
                for k in mutable.seminarHistoryByDay.keys {
                    mutable.seminarHistoryByDay[k] = mutable.seminarHistoryByDay[k]?.map {
                        SeminarDialogueTurn(id: $0.id, role: $0.role, text: $0.text, citations: [], searchQueries: [], createdAt: $0.createdAt, modelUsed: $0.modelUsed)
                    }
                }
                if trimRound > 2 { break }
            }
            json = try encoder.encode(mutable)
            sealed = try MagicAESGCM.sealBase64(plaintext: framePayload(json), key32: keys.vaultAESKey)
        }
        return sealed
    }

    public static func openDelta(
        _ base64: String,
        keys: MagicVaultKeys
    ) throws -> DailyReadingCompactDelta {
        let framed = try MagicAESGCM.openBase64(base64, key32: keys.vaultAESKey)
        let json = try unframePayload(framed)
        return try makeDecoder().decode(DailyReadingCompactDelta.self, from: json)
    }
}

// MARK: - Smart AI Key Auto-Detector

public struct DetectedAIConfig: Hashable, Sendable {
    public let provider: AIProviderKind
    public let endpointURL: String
    public let modelName: String
    public let apiKey: String
    public let enableGoogleSearchGrounding: Bool
    public let friendlyName: String
    public let badgeSummary: String
}

public enum AIKeyAutoDetector {
    public static func detect(from rawInput: String) -> DetectedAIConfig? {
        let candidate = extractKeyToken(from: rawInput)
        guard !candidate.isEmpty else { return nil }

        if candidate.hasPrefix("AIza"), candidate.count >= 25 {
            return DetectedAIConfig(
                provider: .googleGemini,
                endpointURL: AICompanionConfiguration.defaultGeminiBaseURL,
                modelName: AICompanionConfiguration.defaultGeminiModel,
                apiKey: candidate,
                enableGoogleSearchGrounding: true,
                friendlyName: "Google Gemini",
                badgeSummary: "Google Gemini · Free Tutor + Search + Royal Voice"
            )
        }

        if candidate.hasPrefix("gsk_"), candidate.count >= 20 {
            return DetectedAIConfig(
                provider: .openAICompatible,
                endpointURL: "https://api.groq.com/openai/v1/chat/completions",
                modelName: "openai/gpt-oss-120b",
                apiKey: candidate,
                enableGoogleSearchGrounding: false,
                friendlyName: "Groq Cloud",
                badgeSummary: "Groq Cloud · Fast Free Chat (gpt-oss-120b)"
            )
        }

        if candidate.hasPrefix("sk-"), !candidate.hasPrefix("sk-ant-"), candidate.count >= 20 {
            return DetectedAIConfig(
                provider: .openAICompatible,
                endpointURL: "https://api.openai.com/v1/chat/completions",
                modelName: "gpt-4.1-mini",
                apiKey: candidate,
                enableGoogleSearchGrounding: false,
                friendlyName: "OpenAI",
                badgeSummary: "OpenAI · GPT-4.1 mini"
            )
        }

        return nil
    }

    private static func extractKeyToken(from rawInput: String) -> String {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let separators = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'`;,="))
        let parts = trimmed.components(separatedBy: separators).filter { !$0.isEmpty }
        for part in parts {
            if part.hasPrefix("AIza") || part.hasPrefix("gsk_") || part.hasPrefix("sk-") {
                return part
            }
        }
        return trimmed
    }
}
