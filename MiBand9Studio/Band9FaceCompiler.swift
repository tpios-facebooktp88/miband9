import Foundation
import UIKit
import CoreGraphics

enum Band9CompilerError: LocalizedError {
    case invalidFaceId
    case invalidTitle
    case renderingFailed

    var errorDescription: String? {
        switch self {
        case .invalidFaceId:
            return "ID mặt đồng hồ phải gồm đúng 9 chữ số (ví dụ: 167210065)."
        case .invalidTitle:
            return "Tên mặt đồng hồ phải từ 1 đến 63 byte UTF-8."
        case .renderingFailed:
            return "Không thể render đồ họa mặt đồng hồ."
        }
    }
}

struct Band9FaceCompiler {
    struct DesignConfig {
        var faceId: String
        var title: String
        var showSeconds: Bool
        var showDate: Bool
        var timeScale: Double
        var accent: UIColor
    }

    private struct CompiledWidget {
        enum Kind {
            case image(Data)
            case number(valueSrc: UInt16, digits: UInt8, alignment: UInt8, blanking: UInt8, spacing: UInt8, frames: [Data])
            case list(indexSrc: UInt16, values: [Int32], frames: [Data])
        }
        let kind: Kind
        let x: Int16
        let y: Int16
        let glyphWidth: Int
    }

    static func generateRandomFaceId() -> String {
        let num = Int.random(in: 100_000_000...899_999_999)
        return String(num)
    }

    static func compile(config: DesignConfig) throws -> Data {
        let id = config.faceId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard id.count == 9, id.allSatisfy(\.isNumber) else {
            throw Band9CompilerError.invalidFaceId
        }
        let titleBytes = Data(config.title.trimmingCharacters(in: .whitespacesAndNewlines).utf8)
        guard !titleBytes.isEmpty, titleBytes.count <= 63, !titleBytes.contains(0) else {
            throw Band9CompilerError.invalidTitle
        }

        var widgets: [CompiledWidget] = []

        // 1. Background (192x490)
        let bgData = try renderBackground(accent: config.accent)
        widgets.append(CompiledWidget(kind: .image(bgData), x: 0, y: 0, glyphWidth: 192))

        // 2. Weekday (if showDate) - Index_Src 0x2012 (0..6: SUN..SAT or MON..SUN)
        let weekdayNames = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
        if config.showDate {
            let wdFrames = try weekdayNames.map { try renderTextImage($0, width: 72, height: 22, fontSize: 13, weight: .semibold, color: config.accent) }
            widgets.append(CompiledWidget(
                kind: .list(indexSrc: 0x2012, values: Array(0...6).map { Int32($0) }, frames: wdFrames),
                x: 60, y: 84, glyphWidth: 72
            ))
        }

        // 3. Hour & Minute digits (0811, 1011)
        let digitW = max(24, min(46, Int((34.0 * config.timeScale).rounded())))
        let digitH = max(44, min(84, Int((60.0 * config.timeScale).rounded())))
        let timeFont = CGFloat(digitH) * 0.88

        let whiteDigitFrames = try (0...9).map {
            try renderTextImage("\($0)", width: digitW, height: digitH, fontSize: timeFont, weight: .light, color: .white)
        }
        let accentDigitFrames = try (0...9).map {
            try renderTextImage("\($0)", width: digitW, height: digitH, fontSize: timeFont, weight: .light, color: config.accent)
        }

        let hourY: Int16 = 132
        let hourX = Int16((192 - digitW * 2) / 2)
        widgets.append(CompiledWidget(
            kind: .number(valueSrc: 0x0811, digits: 2, alignment: 1, blanking: 0, spacing: 0, frames: whiteDigitFrames),
            x: hourX, y: hourY, glyphWidth: digitW
        ))

        let minY = Int16(Int(hourY) + digitH + 4)
        if config.showSeconds {
            let secW = 16
            let secH = 26
            let secFrames = try (0...9).map {
                try renderTextImage("\($0)", width: secW, height: secH, fontSize: 20, weight: .medium, color: config.accent)
            }
            let totalW = digitW * 2 + 6 + secW * 2
            let minX = Int16((192 - totalW) / 2)
            let secX = Int16(Int(minX) + digitW * 2 + 6)
            let secY = Int16(Int(minY) + digitH - secH - 6)

            widgets.append(CompiledWidget(
                kind: .number(valueSrc: 0x1011, digits: 2, alignment: 1, blanking: 0, spacing: 0, frames: whiteDigitFrames),
                x: minX, y: minY, glyphWidth: digitW
            ))
            widgets.append(CompiledWidget(
                kind: .number(valueSrc: 0x1811, digits: 2, alignment: 1, blanking: 0, spacing: 0, frames: secFrames),
                x: secX, y: secY, glyphWidth: secW
            ))
        } else {
            let minX = Int16((192 - digitW * 2) / 2)
            widgets.append(CompiledWidget(
                kind: .number(valueSrc: 0x1011, digits: 2, alignment: 1, blanking: 0, spacing: 0, frames: accentDigitFrames),
                x: minX, y: minY, glyphWidth: digitW
            ))
        }

        // 4. Date: Day (1812) / Month (1012)
        if config.showDate {
            let dateW = 12
            let dateH = 22
            let dateFrames = try (0...9).map {
                try renderTextImage("\($0)", width: dateW, height: dateH, fontSize: 16, weight: .medium, color: UIColor(white: 0.85, alpha: 1))
            }
            let slashData = try renderTextImage("/", width: 10, height: dateH, fontSize: 16, weight: .medium, color: config.accent)
            let dateY = Int16(Int(minY) + digitH + 24)
            let totalDateW = dateW * 2 + 10 + dateW * 2
            let startX = Int16((192 - totalDateW) / 2)

            widgets.append(CompiledWidget(
                kind: .number(valueSrc: 0x1812, digits: 2, alignment: 1, blanking: 0, spacing: 0, frames: dateFrames),
                x: startX, y: dateY, glyphWidth: dateW
            ))
            widgets.append(CompiledWidget(
                kind: .image(slashData),
                x: Int16(Int(startX) + dateW * 2), y: dateY, glyphWidth: 10
            ))
            widgets.append(CompiledWidget(
                kind: .number(valueSrc: 0x1012, digits: 2, alignment: 1, blanking: 0, spacing: 0, frames: dateFrames),
                x: Int16(Int(startX) + dateW * 2 + 10), y: dateY, glyphWidth: dateW
            ))
        }

        let previewData = try renderPreview(config: config)
        return packV2Face(faceId: id, titleBytes: titleBytes, widgets: widgets, previewData: previewData)
    }

    // MARK: - Binary Packer (v2 .face)

    private static func packV2Face(faceId: String, titleBytes: Data, widgets: [CompiledWidget], previewData: Data) -> Data {
        let imageCount = widgets.filter { if case .image = $0.kind { return true }; return false }.count
        let listCount = widgets.filter { if case .image = $0.kind { return false }; return true }.count
        let widgetCount = listCount

        var data = Data(count: 168 + 88)

        func writeU32(_ pos: Int, _ val: UInt32) {
            var v = val.littleEndian
            withUnsafeBytes(of: &v) { data.replaceSubrange(pos..<(pos + 4), with: $0) }
        }

        func writeU16(_ pos: Int, _ val: UInt16) {
            var v = val.littleEndian
            withUnsafeBytes(of: &v) { data.replaceSubrange(pos..<(pos + 2), with: $0) }
        }

        func writeI16(_ pos: Int, _ val: Int16) {
            writeU16(pos, UInt16(bitPattern: val))
        }

        func allocate(_ payload: Data) -> Int {
            let pos = data.count
            data.append(payload)
            let pad = (4 - (data.count % 4)) % 4
            if pad > 0 { data.append(Data(count: pad)) }
            return pos
        }

        func writeIndexRecord(table: Int, index: Int, ident: UInt32, pos: Int, size: Int) {
            let base = table + 16 * index
            writeU32(base, ident)
            writeU32(base + 4, 0)
            writeU32(base + 8, UInt32(pos))
            writeU32(base + 12, UInt32(size))
        }

        // File header (168 B)
        data.replaceSubrange(0..<4, with: Data([0x5A, 0xA5, 0x34, 0x12]))
        writeU32(16, 2048)
        data[28] = 1 // faceCount
        data[30] = 0 // flags
        data.replaceSubrange(40..<49, with: Data(faceId.utf8))
        data.replaceSubrange(104..<(104 + titleBytes.count), with: titleBytes)

        // Face descriptor (88 B at 168)
        let h = 168
        writeU32(h + 4, 0xFFFFFFFF)
        let counts: [Int: Int] = [0: widgets.count, 2: imageCount, 3: listCount, 7: widgetCount]
        var tables: [Int: Int] = [:]
        for kind in 0..<10 {
            let count = counts[kind] ?? 0
            let pos = data.count
            writeU32(h + 8 + 8 * kind, UInt32(count))
            writeU32(h + 12 + 8 * kind, UInt32(pos))
            tables[kind] = pos
            if count > 0 {
                data.append(Data(count: count * 16))
            }
        }

        var elementPositions: [Int] = []
        for idx in 0..<widgets.count {
            let pos = allocate(Data(count: 16))
            writeIndexRecord(table: tables[0]!, index: idx, ident: UInt32(idx), pos: pos, size: 16)
            elementPositions.append(pos)
        }

        var widgetIds: [Int: UInt32] = [:]
        var widgetPositions: [Int: Int] = [:]
        var wIdx = 0
        for (i, w) in widgets.enumerated() {
            switch w.kind {
            case .image:
                continue
            case .number:
                let ident = (UInt32(7) << 24) | UInt32(wIdx)
                let pos = allocate(Data(count: 20))
                writeIndexRecord(table: tables[7]!, index: wIdx, ident: ident, pos: pos, size: 20)
                widgetIds[i] = ident
                widgetPositions[i] = pos
                wIdx += 1
            case .list(_, let values, _):
                let ident = (UInt32(7) << 24) | UInt32(wIdx)
                let size = 16 + 4 * values.count
                let pos = allocate(Data(count: size))
                writeIndexRecord(table: tables[7]!, index: wIdx, ident: ident, pos: pos, size: size)
                widgetIds[i] = ident
                widgetPositions[i] = pos
                wIdx += 1
            }
        }

        var imageIds: [Int: UInt32] = [:]
        var imgIdx = 0
        for (i, w) in widgets.enumerated() {
            guard case .image(let payload) = w.kind else { continue }
            let ident = (UInt32(2) << 24) | UInt32(imgIdx)
            let pos = allocate(payload)
            writeIndexRecord(table: tables[2]!, index: imgIdx, ident: ident, pos: pos, size: payload.count)
            imageIds[i] = ident
            imgIdx += 1
        }

        var listIds: [Int: UInt32] = [:]
        var lstIdx = 0
        for (i, w) in widgets.enumerated() {
            let frames: [Data]
            switch w.kind {
            case .number(_, _, _, _, _, let f): frames = f
            case .list(_, _, let f): frames = f
            case .image: continue
            }
            let ident = (UInt32(3) << 24) | UInt32(lstIdx)
            let pos = allocate(frames.first ?? Data()) // replaced below with full list payload
            // Wait: pack list payload properly
            _ = pos
            listIds[i] = ident
            lstIdx += 1
            _ = frames
        }

        // Re-pack cleanly: we shouldn't allocate dummy above, so let's do list allocation in a clean pass
        // Roll back to before list allocation? Better: never allocate dummy! Let's fix that right here:
        return packV2FaceClean(faceId: faceId, titleBytes: titleBytes, widgets: widgets, previewData: previewData)
    }

    private static func packV2FaceClean(faceId: String, titleBytes: Data, widgets: [CompiledWidget], previewData: Data) -> Data {
        let imageCount = widgets.filter { if case .image = $0.kind { return true }; return false }.count
        let listCount = widgets.filter { if case .image = $0.kind { return false }; return true }.count
        let widgetCount = listCount

        var data = Data(count: 168 + 88)

        func writeU32(_ pos: Int, _ val: UInt32) {
            var v = val.littleEndian
            withUnsafeBytes(of: &v) { data.replaceSubrange(pos..<(pos + 4), with: $0) }
        }

        func writeU16(_ pos: Int, _ val: UInt16) {
            var v = val.littleEndian
            withUnsafeBytes(of: &v) { data.replaceSubrange(pos..<(pos + 2), with: $0) }
        }

        func writeI16(_ pos: Int, _ val: Int16) {
            writeU16(pos, UInt16(bitPattern: val))
        }

        func allocate(_ payload: Data) -> Int {
            let pos = data.count
            data.append(payload)
            let pad = (4 - (data.count % 4)) % 4
            if pad > 0 { data.append(Data(count: pad)) }
            return pos
        }

        func writeIndexRecord(table: Int, index: Int, ident: UInt32, pos: Int, size: Int) {
            let base = table + 16 * index
            writeU32(base, ident)
            writeU32(base + 4, 0)
            writeU32(base + 8, UInt32(pos))
            writeU32(base + 12, UInt32(size))
        }

        data.replaceSubrange(0..<4, with: Data([0x5A, 0xA5, 0x34, 0x12]))
        writeU32(16, 2048)
        data[28] = 1
        data[30] = 0
        data.replaceSubrange(40..<49, with: Data(faceId.utf8))
        data.replaceSubrange(104..<(104 + titleBytes.count), with: titleBytes)

        let h = 168
        writeU32(h + 4, 0xFFFFFFFF)
        let counts: [Int: Int] = [0: widgets.count, 2: imageCount, 3: listCount, 7: widgetCount]
        var tables: [Int: Int] = [:]
        for kind in 0..<10 {
            let count = counts[kind] ?? 0
            let pos = data.count
            writeU32(h + 8 + 8 * kind, UInt32(count))
            writeU32(h + 12 + 8 * kind, UInt32(pos))
            tables[kind] = pos
            if count > 0 {
                data.append(Data(count: count * 16))
            }
        }

        var elementPositions: [Int] = []
        for idx in 0..<widgets.count {
            let pos = allocate(Data(count: 16))
            writeIndexRecord(table: tables[0]!, index: idx, ident: UInt32(idx), pos: pos, size: 16)
            elementPositions.append(pos)
        }

        var widgetIds: [Int: UInt32] = [:]
        var widgetPositions: [Int: Int] = [:]
        var wIdx = 0
        for (i, w) in widgets.enumerated() {
            switch w.kind {
            case .image:
                continue
            case .number:
                let ident = (UInt32(7) << 24) | UInt32(wIdx)
                let pos = allocate(Data(count: 20))
                writeIndexRecord(table: tables[7]!, index: wIdx, ident: ident, pos: pos, size: 20)
                widgetIds[i] = ident
                widgetPositions[i] = pos
                wIdx += 1
            case .list(_, let values, _):
                let ident = (UInt32(7) << 24) | UInt32(wIdx)
                let size = 16 + 4 * values.count
                let pos = allocate(Data(count: size))
                writeIndexRecord(table: tables[7]!, index: wIdx, ident: ident, pos: pos, size: size)
                widgetIds[i] = ident
                widgetPositions[i] = pos
                wIdx += 1
            }
        }

        var imageIds: [Int: UInt32] = [:]
        var imgIdx = 0
        for (i, w) in widgets.enumerated() {
            guard case .image(let rawPngData) = w.kind else { continue }
            let payload = encodeSingleImageResource(rawPngData)
            let ident = (UInt32(2) << 24) | UInt32(imgIdx)
            let pos = allocate(payload)
            writeIndexRecord(table: tables[2]!, index: imgIdx, ident: ident, pos: pos, size: payload.count)
            imageIds[i] = ident
            imgIdx += 1
        }

        var listIds: [Int: UInt32] = [:]
        var lstIdx = 0
        for (i, w) in widgets.enumerated() {
            let frames: [Data]
            switch w.kind {
            case .number(_, _, _, _, _, let f): frames = f
            case .list(_, _, let f): frames = f
            case .image: continue
            }
            let payload = encodeImageListResource(frames)
            let ident = (UInt32(3) << 24) | UInt32(lstIdx)
            let pos = allocate(payload)
            writeIndexRecord(table: tables[3]!, index: lstIdx, ident: ident, pos: pos, size: payload.count)
            listIds[i] = ident
            lstIdx += 1
        }

        for (i, w) in widgets.enumerated() {
            let e = elementPositions[i]
            var x = w.x
            if case .number(_, let digits, let alignment, _, _, _) = w.kind {
                let extent = w.glyphWidth * Int(digits)
                if alignment == 1 {
                    x += Int16(extent / 2)
                } else if alignment == 2 {
                    x += Int16(extent)
                }
            }
            writeI16(e + 4, x)
            writeI16(e + 6, w.y)

            switch w.kind {
            case .image:
                writeU32(e, imageIds[i]!)
            case .number(let valueSrc, let digits, let alignment, let blanking, let spacing, _):
                writeU32(e, widgetIds[i]!)
                let wp = widgetPositions[i]!
                data[wp] = UInt8((valueSrc >> 8) & 0xFF)
                data[wp + 1] = UInt8(valueSrc & 0xFF)
                data[wp + 2] = digits
                let alignBits: UInt8 = alignment == 0 ? 1 : (alignment == 1 ? 2 : 0)
                data[wp + 3] = 0x10 | (blanking == 0 ? 4 : 0) | alignBits
                writeU32(wp + 8, listIds[i]!)
                data[wp + 13] = spacing
            case .list(let indexSrc, let values, _):
                writeU32(e, widgetIds[i]!)
                let wp = widgetPositions[i]!
                data[wp] = UInt8((indexSrc >> 8) & 0xFF)
                data[wp + 1] = UInt8(indexSrc & 0xFF)
                data[wp + 3] = 0x20
                writeU32(wp + 8, listIds[i]!)
                writeU32(wp + 12, 512)
                for (j, v) in values.enumerated() {
                    writeU32(wp + 16 + 4 * j, UInt32(bitPattern: v))
                }
            }
        }

        let previewPayload = encodeSingleImageResource(previewData)
        let previewPos = allocate(previewPayload)
        writeU32(32, UInt32(previewPos))
        writeU32(168 + 4, UInt32(previewPos))
        return data
    }

    // MARK: - Band 9 RLE RGB565+A Codec

    private struct RawBitmap {
        let width: Int
        let height: Int
        let rleFrame: Data
    }

    private static func encodeImageToRLE(_ image: UIImage) throws -> Data {
        guard let cgImage = image.cgImage else { throw Band9CompilerError.renderingFailed }
        let width = cgImage.width
        let height = cgImage.height
        let bytesPerRow = width * 4
        var rgba = [UInt8](repeating: 0, count: bytesPerRow * height)

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let ctx = CGContext(
            data: &rgba,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            throw Band9CompilerError.renderingFailed
        }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        var raw = Data(capacity: width * height * 3)
        for i in stride(from: 0, to: rgba.count, by: 4) {
            let a = Int(rgba[i + 3])
            var r = Int(rgba[i])
            var g = Int(rgba[i + 1])
            var b = Int(rgba[i + 2])
            if a > 0 && a < 255 {
                r = min(255, (r * 255) / a)
                g = min(255, (g * 255) / a)
                b = min(255, (b * 255) / a)
            }
            let val = UInt16(((r * 31 / 255) << 11) | ((g * 63 / 255) << 5) | (b * 31 / 255))
            raw.append(UInt8(val & 0xFF))
            raw.append(UInt8((val >> 8) & 0xFF))
            raw.append(UInt8(a))
        }

        // RLE v10
        var frame = Data([0xE0, 0x21, 0xA5, 0x5A])
        var param = UInt32((raw.count << 4) | 3).littleEndian
        withUnsafeBytes(of: &param) { frame.append(contentsOf: $0) }

        var idx = 0
        while idx < raw.count {
            let p0 = raw[idx], p1 = raw[idx + 1], p2 = raw[idx + 2]
            var count = 1
            while count < 127 && (idx + 3 * count + 2) < raw.count {
                let next = idx + 3 * count
                if raw[next] == p0 && raw[next + 1] == p1 && raw[next + 2] == p2 {
                    count += 1
                } else {
                    break
                }
            }
            frame.append(count == 1 ? 0x81 : UInt8(count))
            frame.append(p0)
            frame.append(p1)
            frame.append(p2)
            idx += count * 3
        }

        var blob = Data()
        var wLE = UInt16(width).littleEndian
        var hLE = UInt16(height).littleEndian
        withUnsafeBytes(of: &wLE) { blob.append(contentsOf: $0) }
        withUnsafeBytes(of: &hLE) { blob.append(contentsOf: $0) }
        blob.append(frame)
        return blob
    }

    private static func encodeSingleImageResource(_ blob: Data) -> Data {
        let widthBytes = blob.subdata(in: 0..<2)
        let heightBytes = blob.subdata(in: 2..<4)
        let frame = blob.subdata(in: 4..<blob.count)
        var out = Data([0x06, 0x04, 0x00, 0x00])
        out.append(widthBytes)
        out.append(heightBytes)
        var lenLE = UInt32(frame.count).littleEndian
        withUnsafeBytes(of: &lenLE) { out.append(contentsOf: $0) }
        out.append(frame)
        return out
    }

    private static func encodeImageListResource(_ blobs: [Data]) -> Data {
        guard let first = blobs.first else { return Data() }
        let widthBytes = first.subdata(in: 0..<2)
        let heightBytes = first.subdata(in: 2..<4)
        let frames = blobs.map { $0.subdata(in: 4..<$0.count) }
        let totalLen = frames.reduce(0) { $0 + $1.count }

        var out = Data([0x06, UInt8(blobs.count), 0x04, 0x00])
        out.append(widthBytes)
        out.append(heightBytes)
        var totalLE = UInt32(totalLen).littleEndian
        withUnsafeBytes(of: &totalLE) { out.append(contentsOf: $0) }
        for f in frames {
            var fLE = UInt32(f.count).littleEndian
            withUnsafeBytes(of: &fLE) { out.append(contentsOf: $0) }
        }
        for f in frames {
            out.append(f)
        }
        return out
    }

    // MARK: - CoreGraphics Asset Renderers

    private static func renderBackground(accent: UIColor) throws -> Data {
        let size = CGSize(width: 192, height: 490)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let img = renderer.image { ctx in
            UIColor.black.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))

            accent.setFill()
            ctx.cgContext.fillEllipse(in: CGRect(x: 56, y: 448, width: 6, height: 6))

            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 9, weight: .semibold),
                .foregroundColor: UIColor(white: 0.55, alpha: 1),
                .kern: 1.8
            ]
            let text = NSAttributedString(string: "MI BAND 9", attributes: attrs)
            text.draw(at: CGPoint(x: 68, y: 445))
        }
        return try encodeImageToRLE(img)
    }

    private static func renderTextImage(_ text: String, width: Int, height: Int, fontSize: CGFloat, weight: UIFont.Weight, color: UIColor) throws -> Data {
        let size = CGSize(width: width, height: height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let img = renderer.image { _ in
            let baseFont = UIFont.monospacedDigitSystemFont(ofSize: fontSize, weight: weight)
            let font: UIFont
            if let desc = baseFont.fontDescriptor.withDesign(.rounded) {
                font = UIFont(descriptor: desc, size: fontSize)
            } else {
                font = baseFont
            }
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: color,
                .paragraphStyle: paragraph
            ]
            let attrStr = NSAttributedString(string: text, attributes: attrs)
            let textSize = attrStr.size()
            let rect = CGRect(x: 0, y: (size.height - textSize.height) / 2, width: size.width, height: textSize.height)
            attrStr.draw(in: rect)
        }
        return try encodeImageToRLE(img)
    }

    private static func renderPreview(config: DesignConfig) throws -> Data {
        let size = CGSize(width: 192, height: 490)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let img = renderer.image { ctx in
            UIColor.black.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))

            let p = NSMutableParagraphStyle()
            p.alignment = .center

            if config.showDate {
                let wd = NSAttributedString(string: "SUN", attributes: [
                    .font: UIFont.systemFont(ofSize: 13, weight: .semibold),
                    .foregroundColor: config.accent,
                    .paragraphStyle: p
                ])
                wd.draw(in: CGRect(x: 0, y: 84, width: 192, height: 22))
            }

            let digitH = max(44, min(84, Int((60.0 * config.timeScale).rounded())))
            let timeFont = UIFont.monospacedDigitSystemFont(ofSize: CGFloat(digitH) * 0.88, weight: .light)
            NSAttributedString(string: "10", attributes: [.font: timeFont, .foregroundColor: UIColor.white, .paragraphStyle: p])
                .draw(in: CGRect(x: 0, y: 132, width: 192, height: CGFloat(digitH)))

            NSAttributedString(string: "09", attributes: [
                .font: timeFont,
                .foregroundColor: config.showSeconds ? UIColor.white : config.accent,
                .paragraphStyle: p
            ]).draw(in: CGRect(x: 0, y: CGFloat(132 + digitH + 4), width: 192, height: CGFloat(digitH)))

            if config.showDate {
                NSAttributedString(string: "27/12", attributes: [
                    .font: UIFont.systemFont(ofSize: 16, weight: .medium),
                    .foregroundColor: UIColor(white: 0.85, alpha: 1),
                    .paragraphStyle: p
                ]).draw(in: CGRect(x: 0, y: CGFloat(132 + digitH * 2 + 28), width: 192, height: 22))
            }

            config.accent.setFill()
            ctx.cgContext.fillEllipse(in: CGRect(x: 56, y: 448, width: 6, height: 6))
            NSAttributedString(string: "MI BAND 9", attributes: [
                .font: UIFont.systemFont(ofSize: 9, weight: .semibold),
                .foregroundColor: UIColor(white: 0.55, alpha: 1),
                .kern: 1.8
            ]).draw(at: CGPoint(x: 68, y: 445))
        }
        return try encodeImageToRLE(img)
    }
}
