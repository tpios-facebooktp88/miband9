import Foundation
import CryptoKit
import CommonCrypto
import Security

enum MiBandCryptoError: LocalizedError {
    case invalidAuthKeyLength
    case invalidHexString
    case randomGenerationFailed
    case aesFailed(CCCryptorStatus)
    case ccmTagMismatch
    case invalidNonceLength

    var errorDescription: String? {
        switch self {
        case .invalidAuthKeyLength:
            return "Auth key phải có đúng 32 ký tự hex (16 byte)."
        case .invalidHexString:
            return "Chuỗi hex không hợp lệ."
        case .randomGenerationFailed:
            return "Không thể tạo dữ liệu ngẫu nhiên."
        case .aesFailed(let status):
            return "Lỗi mã hóa AES (mã \(status))."
        case .ccmTagMismatch:
            return "Xác thực AES-CCM thất bại (sai tag)."
        case .invalidNonceLength:
            return "Độ dài nonce CCM không hợp lệ."
        }
    }
}

enum MiBandCrypto {
    static func parseAuthKey(_ hex: String) throws -> Data {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("0x") || cleaned.hasPrefix("0X") {
            cleaned = String(cleaned.dropFirst(2))
        }
        cleaned = cleaned.replacingOccurrences(of: " ", with: "")
        guard cleaned.count == 32 else { throw MiBandCryptoError.invalidAuthKeyLength }
        var data = Data(capacity: 16)
        var index = cleaned.startIndex
        for _ in 0..<16 {
            let next = cleaned.index(index, offsetBy: 2)
            guard let byte = UInt8(cleaned[index..<next], radix: 16) else {
                throw MiBandCryptoError.invalidHexString
            }
            data.append(byte)
            index = next
        }
        return data
    }

    static func randomBytes(_ count: Int) throws -> Data {
        var bytes = Data(count: count)
        let status = bytes.withUnsafeMutableBytes { ptr in
            SecRandomCopyBytes(kSecRandomDefault, count, ptr.baseAddress!)
        }
        guard status == errSecSuccess else { throw MiBandCryptoError.randomGenerationFailed }
        return bytes
    }

    static func hmacSHA256(key: Data, data: Data) -> Data {
        let symKey = SymmetricKey(data: key)
        let mac = HMAC<SHA256>.authenticationCode(for: data, using: symKey)
        return Data(mac)
    }

    static func md5(_ data: Data) -> Data {
        Data(Insecure.MD5.hash(data: data))
    }

    static func deriveAuthKeys(secretKey: Data, phoneNonce: Data, watchNonce: Data) -> Data {
        let hk = hmacSHA256(key: phoneNonce + watchNonce, data: secretKey)
        let label = Data("miwear-auth".utf8)
        var out = Data(capacity: 64)
        var prev = Data()
        var counter: UInt8 = 1
        while out.count < 64 {
            var msg = Data()
            msg.append(prev)
            msg.append(label)
            msg.append(counter)
            prev = hmacSHA256(key: hk, data: msg)
            let needed = min(prev.count, 64 - out.count)
            out.append(prev.prefix(needed))
            counter += 1
        }
        return out
    }

    /// AES-128-CTR with full 128-bit big-endian counter (matches Java "AES/CTR/NoPadding").
    static func aesCTR(key: Data, iv: Data, data: Data) throws -> Data {
        guard !data.isEmpty else { return Data() }
        var cryptor: CCCryptorRef?
        let createStatus = key.withUnsafeBytes { keyPtr in
            iv.withUnsafeBytes { ivPtr in
                CCCryptorCreateWithMode(
                    CCOperation(kCCEncrypt),
                    CCMode(kCCModeCTR),
                    CCAlgorithm(kCCAlgorithmAES),
                    CCPadding(ccNoPadding),
                    ivPtr.baseAddress,
                    keyPtr.baseAddress,
                    key.count,
                    nil,
                    0,
                    0,
                    CCModeOptions(kCCModeOptionCTR_BE),
                    &cryptor
                )
            }
        }
        guard createStatus == kCCSuccess, let cryptor else {
            throw MiBandCryptoError.aesFailed(createStatus)
        }
        defer { CCCryptorRelease(cryptor) }

        var out = Data(count: data.count)
        var outLen = 0
        let updateStatus = data.withUnsafeBytes { inPtr in
            out.withUnsafeMutableBytes { outPtr in
                CCCryptorUpdate(
                    cryptor,
                    inPtr.baseAddress,
                    data.count,
                    outPtr.baseAddress,
                    data.count,
                    &outLen
                )
            }
        }
        guard updateStatus == kCCSuccess else {
            throw MiBandCryptoError.aesFailed(updateStatus)
        }
        return out.prefix(outLen)
    }

    private static func aesECBBlock(key: Data, block: Data) throws -> Data {
        var out = Data(count: 16)
        var outLen = 0
        let status = key.withUnsafeBytes { keyPtr in
            block.withUnsafeBytes { inPtr in
                out.withUnsafeMutableBytes { outPtr in
                    CCCrypt(
                        CCOperation(kCCEncrypt),
                        CCAlgorithm(kCCAlgorithmAES128),
                        CCOptions(kCCOptionECBMode),
                        keyPtr.baseAddress,
                        key.count,
                        nil,
                        inPtr.baseAddress,
                        16,
                        outPtr.baseAddress,
                        16,
                        &outLen
                    )
                }
            }
        }
        guard status == kCCSuccess else { throw MiBandCryptoError.aesFailed(status) }
        return out
    }

    /// AES-CCM (RFC 3610) with 4-byte tag (used in CompanionDevice encryption during auth step 2).
    static func ccmEncrypt(key: Data, nonce: Data, plain: Data, tagLen: Int = 4) throws -> Data {
        let l = 15 - nonce.count
        guard l >= 2 && l <= 8 else { throw MiBandCryptoError.invalidNonceLength }

        func ctrBlock(_ i: UInt32) -> Data {
            var b = Data(count: 16)
            b[0] = UInt8(l - 1)
            b.replaceSubrange(1..<(1 + nonce.count), with: nonce)
            for k in 0..<min(l, 4) {
                b[15 - k] = UInt8((i >> (8 * k)) & 0xff)
            }
            return b
        }

        // CBC-MAC
        var b0 = Data(count: 16)
        b0[0] = UInt8((((tagLen - 2) / 2) << 3) | (l - 1))
        b0.replaceSubrange(1..<(1 + nonce.count), with: nonce)
        var remLen = plain.count
        for k in 0..<l {
            b0[15 - k] = UInt8(remLen & 0xff)
            remLen >>= 8
        }

        var x = try aesECBBlock(key: key, block: b0)
        var offset = 0
        while offset < plain.count {
            var blk = Data(count: 16)
            let chunkLen = min(16, plain.count - offset)
            for k in 0..<chunkLen {
                blk[k] = plain[offset + k] ^ x[k]
            }
            if chunkLen < 16 {
                for k in chunkLen..<16 {
                    blk[k] = x[k]
                }
            }
            x = try aesECBBlock(key: key, block: blk)
            offset += 16
        }

        var cipher = Data(capacity: plain.count + tagLen)
        var i: UInt32 = 1
        offset = 0
        while offset < plain.count {
            let s = try aesECBBlock(key: key, block: ctrBlock(i))
            let chunkLen = min(16, plain.count - offset)
            for k in 0..<chunkLen {
                cipher.append(plain[offset + k] ^ s[k])
            }
            offset += 16
            i += 1
        }

        let s0 = try aesECBBlock(key: key, block: ctrBlock(0))
        for k in 0..<tagLen {
            cipher.append(x[k] ^ s0[k])
        }
        return cipher
    }

    /// CRC-16/ARC (poly 0xA001, init 0) for BLE V2 / SPP V2 framing.
    static func crc16ARC(_ data: Data) -> UInt16 {
        var crc: UInt16 = 0
        for b in data {
            crc ^= UInt16(b)
            for _ in 0..<8 {
                crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xA001 : (crc >> 1)
            }
        }
        return crc
    }

    private static let crc32Table: [UInt32] = {
        (0..<256).map { n in
            var c = UInt32(n)
            for _ in 0..<8 {
                c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1)
            }
            return c
        }
    }()

    /// Standard CRC-32 for DataUpload payload verification.
    static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for b in data {
            let idx = Int((crc ^ UInt32(b)) & 0xFF)
            crc = crc32Table[idx] ^ (crc >> 8)
        }
        return crc ^ 0xFFFFFFFF
    }
}
