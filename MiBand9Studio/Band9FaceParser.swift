import Foundation
import UIKit
import CoreGraphics

struct ParsedWatchFace: Identifiable {
    let id = UUID()
    let fileName: String
    let faceId: String
    let title: String
    let previewImage: UIImage
    let rawData: Data
}

enum Band9FaceParserError: LocalizedError {
    case unsupportedFormat
    case previewNotFound
    case decodeFailed

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat:
            return "File không đúng định dạng mặt đồng hồ Band 9 (.face / .bin v2)."
        case .previewNotFound:
            return "Không tìm thấy ảnh xem trước bên trong file .bin/.face."
        case .decodeFailed:
            return "Không thể giải mã đồ họa RLE từ file này."
        }
    }
}

enum Band9FaceParser {
    static func parse(data: Data, fileName: String) throws -> ParsedWatchFace {
        guard data.count >= 256 else {
            throw Band9FaceParserError.unsupportedFormat
        }
        // Check magic 5A A5 34 12
        let magic = [data[0], data[1], data[2], data[3]]
        guard magic == [0x5A, 0xA5, 0x34, 0x12] else {
            // Also check if the file itself is a direct image
            if let directImg = UIImage(data: data) {
                return ParsedWatchFace(
                    fileName: fileName,
                    faceId: "000000000",
                    title: (fileName as NSString).deletingPathExtension,
                    previewImage: directImg,
                    rawData: data
                )
            }
            throw Band9FaceParserError.unsupportedFormat
        }

        let faceIdData = data.subdata(in: 40..<49)
        let faceId = String(data: faceIdData, encoding: .utf8)?
            .trimmingCharacters(in: CharacterSet(charactersIn: "\0 ")) ?? "000000000"

        let titleSlice = data.subdata(in: 104..<min(167, data.count))
        let nullIdx = titleSlice.firstIndex(of: 0) ?? titleSlice.endIndex
        let title = String(data: titleSlice.prefix(upTo: nullIdx), encoding: .utf8) ?? fileName

        // Try preview offset at 32, then 168 + 4
        let previewPos1 = Int(readU32(data, at: 32))
        let previewPos2 = Int(readU32(data, at: 172))

        for pos in [previewPos1, previewPos2] where pos > 0 && pos < data.count {
            if let img = try? decodeSingleImageResource(data: data, offset: pos) {
                return ParsedWatchFace(
                    fileName: fileName,
                    faceId: faceId,
                    title: title,
                    previewImage: img,
                    rawData: data
                )
            }
        }

        // Fallback: scan kind=2 image resource table at offset 168 + 8 + 8 * 2 = 192
        let imgCount = Int(readU32(data, at: 168 + 8 + 16))
        let imgTablePos = Int(readU32(data, at: 168 + 12 + 16))
        if imgCount > 0 && imgCount < 512 && imgTablePos > 0 && imgTablePos + imgCount * 16 <= data.count {
            var bestImage: UIImage?
            var bestArea = 0
            for idx in 0..<imgCount {
                let recBase = imgTablePos + idx * 16
                let resPos = Int(readU32(data, at: recBase + 8))
                if let img = try? decodeSingleImageResource(data: data, offset: resPos) {
                    let area = Int(img.size.width * img.size.height)
                    if area > bestArea {
                        bestArea = area
                        bestImage = img
                    }
                }
            }
            if let bestImage {
                return ParsedWatchFace(
                    fileName: fileName,
                    faceId: faceId,
                    title: title,
                    previewImage: bestImage,
                    rawData: data
                )
            }
        }

        throw Band9FaceParserError.previewNotFound
    }

    private static func decodeSingleImageResource(data: Data, offset: Int) throws -> UIImage {
        guard offset + 12 <= data.count else { throw Band9FaceParserError.decodeFailed }
        // Header: 0x06, 0x04, 0x00, 0x00 (or similar single image marker)
        let width = Int(readU16(data, at: offset + 4))
        let height = Int(readU16(data, at: offset + 6))
        let frameLen = Int(readU32(data, at: offset + 8))
        guard width > 0, width <= 600, height > 0, height <= 1000,
              frameLen > 8, offset + 12 + frameLen <= data.count else {
            throw Band9FaceParserError.decodeFailed
        }

        let frame = data.subdata(in: (offset + 12)..<(offset + 12 + frameLen))
        // If embedded PNG/JPEG
        if let direct = UIImage(data: frame) {
            return direct
        }

        // Check RLE v10 magic: E0 21 A5 5A
        guard frame.count >= 8,
              frame[frame.startIndex] == 0xE0,
              frame[frame.startIndex + 1] == 0x21,
              frame[frame.startIndex + 2] == 0xA5,
              frame[frame.startIndex + 3] == 0x5A else {
            throw Band9FaceParserError.decodeFailed
        }

        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        let totalPixels = width * height
        var pixelIndex = 0
        var idx = frame.startIndex + 8

        while idx + 3 < frame.endIndex && pixelIndex < totalPixels {
            let header = frame[idx]
            let p0 = frame[idx + 1]
            let p1 = frame[idx + 2]
            let alpha = frame[idx + 3]
            idx += 4

            let rgb565 = UInt16(p0) | (UInt16(p1) << 8)
            let r = UInt8(min(255, ((Int(rgb565 >> 11) & 0x1F) * 255) / 31))
            let g = UInt8(min(255, ((Int(rgb565 >> 5) & 0x3F) * 255) / 63))
            let b = UInt8(min(255, ((Int(rgb565) & 0x1F) * 255) / 31))

            let runCount: Int
            if header == 0x81 {
                runCount = 1
            } else if (header & 0x80) != 0 {
                runCount = max(1, Int(header & 0x7F))
            } else {
                runCount = max(1, Int(header))
            }

            for _ in 0..<runCount {
                if pixelIndex >= totalPixels { break }
                let out = pixelIndex * 4
                rgba[out] = r
                rgba[out + 1] = g
                rgba[out + 2] = b
                rgba[out + 3] = alpha
                pixelIndex += 1
            }
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.last.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let provider = CGDataProvider(data: Data(rgba) as CFData),
              let cgImage = CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
                provider: provider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
              ) else {
            throw Band9FaceParserError.decodeFailed
        }
        return UIImage(cgImage: cgImage)
    }

    private static func readU16(_ data: Data, at offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private static func readU32(_ data: Data, at offset: Int) -> UInt32 {
        UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }
}
