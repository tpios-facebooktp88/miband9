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
        var showAMPM: Bool = false
        var showWeekday: Bool = true
        var showDate: Bool
        var showLunarDate: Bool = true
        var showBattery: Bool = true
        var showSteps: Bool = true
        var showHeartRate: Bool = true
        var showCalories: Bool = false
        var showDistance: Bool = false
        var showStanding: Bool = false
        var showWeather: Bool = false
        var showBluetooth: Bool = false
        var showBrandBadge: Bool = true
        var timeScale: Double
        var accent: UIColor
        var backgroundColor: UIColor = .black
        var backgroundImage: UIImage? = nil
        var backgroundDim: Double = 0.35
        var backgroundScale: Double = 1.0
        var backgroundOffsetX: Double = 0.0
        var backgroundOffsetY: Double = 0.0
        var positions: [WatchWidgetKind: CGPoint] = [:]
        var widgetScales: [WatchWidgetKind: Double] = [:]
        var widgetColors: [WatchWidgetKind: UIColor] = [:]
        var widgetFonts: [WatchWidgetKind: String] = [:]

        func center(for kind: WatchWidgetKind) -> CGPoint {
            positions[kind] ?? kind.defaultPosition
        }

        func scale(for kind: WatchWidgetKind) -> CGFloat {
            CGFloat(widgetScales[kind] ?? 1.0)
        }

        func color(for kind: WatchWidgetKind, fallback: UIColor) -> UIColor {
            widgetColors[kind] ?? fallback
        }

        func fontKey(for kind: WatchWidgetKind) -> String? {
            widgetFonts[kind]
        }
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
        let bgData = try renderBackground(config: config)
        widgets.append(CompiledWidget(kind: .image(bgData), x: 0, y: 0, glyphWidth: 192))

        // 2. Weekday (Index_Src 0x2012)
        if config.showWeekday {
            let s = config.scale(for: .weekday)
            let weekdayNames = ["Chủ nhật", "Thứ 2", "Thứ 3", "Thứ 4", "Thứ 5", "Thứ 6", "Thứ 7"]
            let wdW = max(44, Int((84 * s).rounded()))
            let wdH = max(14, Int((22 * s).rounded()))
            let wdColor = config.color(for: .weekday, fallback: config.accent)
            let wdFont = config.fontKey(for: .weekday)
            let wdFrames = try weekdayNames.map {
                try renderTextImage($0, width: wdW, height: wdH, fontSize: 13 * s, weight: .semibold, color: wdColor, fontKey: wdFont)
            }
            let c = config.center(for: .weekday)
            widgets.append(CompiledWidget(
                kind: .list(indexSrc: 0x2012, values: Array(0...6).map { Int32($0) }, frames: wdFrames),
                x: Int16(Int(c.x.rounded()) - wdW / 2),
                y: Int16(Int(c.y.rounded()) - wdH / 2),
                glyphWidth: wdW
            ))
        }

        // 3. Hour & Minute & Seconds & AM/PM
        let hourScale = config.scale(for: .hour)
        let hourW = max(18, min(64, Int((34.0 * config.timeScale * hourScale).rounded())))
        let hourH = max(32, min(110, Int((60.0 * config.timeScale * hourScale).rounded())))
        let hourColor = config.color(for: .hour, fallback: .white)
        let hourFrames = try (0...9).map {
            try renderTextImage("\($0)", width: hourW, height: hourH, fontSize: CGFloat(hourH) * 0.88, weight: .light, color: hourColor, fontKey: config.fontKey(for: .hour))
        }
        let hourCenter = config.center(for: .hour)
        widgets.append(CompiledWidget(
            kind: .number(valueSrc: 0x0811, digits: 2, alignment: 1, blanking: 0, spacing: 0, frames: hourFrames),
            x: Int16(Int(hourCenter.x.rounded()) - hourW),
            y: Int16(Int(hourCenter.y.rounded()) - hourH / 2),
            glyphWidth: hourW
        ))

        let minScale = config.scale(for: .minute)
        let minW = max(18, min(64, Int((34.0 * config.timeScale * minScale).rounded())))
        let minH = max(32, min(110, Int((60.0 * config.timeScale * minScale).rounded())))
        let minFallback: UIColor = config.showSeconds ? .white : config.accent
        let minColor = config.color(for: .minute, fallback: minFallback)
        let minFrames = try (0...9).map {
            try renderTextImage("\($0)", width: minW, height: minH, fontSize: CGFloat(minH) * 0.88, weight: .light, color: minColor, fontKey: config.fontKey(for: .minute))
        }
        let minCenter = config.center(for: .minute)
        widgets.append(CompiledWidget(
            kind: .number(valueSrc: 0x1011, digits: 2, alignment: 1, blanking: 0, spacing: 0, frames: minFrames),
            x: Int16(Int(minCenter.x.rounded()) - minW),
            y: Int16(Int(minCenter.y.rounded()) - minH / 2),
            glyphWidth: minW
        ))

        if config.showSeconds {
            let s = config.scale(for: .seconds)
            let secW = max(10, Int((16 * s).rounded()))
            let secH = max(16, Int((26 * s).rounded()))
            let secColor = config.color(for: .seconds, fallback: config.accent)
            let secFrames = try (0...9).map {
                try renderTextImage("\($0)", width: secW, height: secH, fontSize: 20 * s, weight: .medium, color: secColor, fontKey: config.fontKey(for: .seconds))
            }
            let secCenter = config.center(for: .seconds)
            widgets.append(CompiledWidget(
                kind: .number(valueSrc: 0x1811, digits: 2, alignment: 1, blanking: 0, spacing: 0, frames: secFrames),
                x: Int16(Int(secCenter.x.rounded()) - secW),
                y: Int16(Int(secCenter.y.rounded()) - secH / 2),
                glyphWidth: secW
            ))
        }

        if config.showAMPM {
            let s = config.scale(for: .ampm)
            let ampmW = max(24, Int((36 * s).rounded()))
            let ampmH = max(12, Int((18 * s).rounded()))
            let ampmColor = config.color(for: .ampm, fallback: config.accent)
            let ampmFrames = try ["AM", "PM"].map {
                try renderTextImage($0, width: ampmW, height: ampmH, fontSize: 12 * s, weight: .bold, color: ampmColor, fontKey: config.fontKey(for: .ampm))
            }
            let c = config.center(for: .ampm)
            widgets.append(CompiledWidget(
                kind: .list(indexSrc: 0x2011, values: [0, 1], frames: ampmFrames),
                x: Int16(Int(c.x.rounded()) - ampmW / 2),
                y: Int16(Int(c.y.rounded()) - ampmH / 2),
                glyphWidth: ampmW
            ))
        }

        // 4. Date: Day (1812) / Month (1012)
        if config.showDate {
            let s = config.scale(for: .date)
            let dateW = max(8, Int((12 * s).rounded()))
            let dateH = max(14, Int((22 * s).rounded()))
            let slashW = max(6, Int((10 * s).rounded()))
            let dateColor = config.color(for: .date, fallback: UIColor(white: 0.88, alpha: 1))
            let dateFont = config.fontKey(for: .date)
            let dateFrames = try (0...9).map {
                try renderTextImage("\($0)", width: dateW, height: dateH, fontSize: 16 * s, weight: .medium, color: dateColor, fontKey: dateFont)
            }
            let slashData = try renderTextImage("/", width: slashW, height: dateH, fontSize: 16 * s, weight: .medium, color: config.accent, fontKey: dateFont)
            let c = config.center(for: .date)
            let totalDateW = dateW * 2 + slashW + dateW * 2
            let startX = Int16(Int(c.x.rounded()) - totalDateW / 2)
            let dateY = Int16(Int(c.y.rounded()) - dateH / 2)

            widgets.append(CompiledWidget(
                kind: .number(valueSrc: 0x1812, digits: 2, alignment: 1, blanking: 0, spacing: 0, frames: dateFrames),
                x: startX, y: dateY, glyphWidth: dateW
            ))
            widgets.append(CompiledWidget(
                kind: .image(slashData),
                x: Int16(Int(startX) + dateW * 2), y: dateY, glyphWidth: slashW
            ))
            widgets.append(CompiledWidget(
                kind: .number(valueSrc: 0x1012, digits: 2, alignment: 1, blanking: 0, spacing: 0, frames: dateFrames),
                x: Int16(Int(startX) + dateW * 2 + slashW), y: dateY, glyphWidth: dateW
            ))
        }

        // 5. Vietnamese Lunar Date (Lịch âm)
        if config.showLunarDate {
            let s = config.scale(for: .lunarDate)
            let lunarText = VietnameseLunarCalendar.shortString()
            let lw = max(56, Int((86 * s).rounded()))
            let lh = max(14, Int((20 * s).rounded()))
            let lunarColor = config.color(for: .lunarDate, fallback: config.accent)
            let lunarData = try renderTextImage(lunarText, width: lw, height: lh, fontSize: 13 * s, weight: .semibold, color: lunarColor, fontKey: config.fontKey(for: .lunarDate))
            let c = config.center(for: .lunarDate)
            widgets.append(CompiledWidget(
                kind: .image(lunarData),
                x: Int16(Int(c.x.rounded()) - lw / 2),
                y: Int16(Int(c.y.rounded()) - lh / 2),
                glyphWidth: lw
            ))
        }

        // 6. Health & System Metrics
        func addMetric(kind: WatchWidgetKind, valueSrc: UInt16, digits: UInt8, label: String, badgeColor: UIColor) throws {
            let s = config.scale(for: kind)
            let metricW = max(7, Int((10 * s).rounded()))
            let metricH = max(12, Int((18 * s).rounded()))
            let labelW = max(16, Int((24 * s).rounded()))
            let textColor = config.color(for: kind, fallback: .white)
            let fKey = config.fontKey(for: kind)

            let numFrames = try (0...9).map {
                try renderTextImage("\($0)", width: metricW, height: metricH, fontSize: 14 * s, weight: .semibold, color: textColor, fontKey: fKey)
            }
            let c = config.center(for: kind)
            let totalW = labelW + metricW * Int(digits)
            let startX = Int(c.x.rounded()) - totalW / 2
            let topY = Int16(Int(c.y.rounded()) - metricH / 2)

            let badge = try renderTextImage(label, width: labelW, height: metricH, fontSize: 11 * s, weight: .bold, color: badgeColor, fontKey: fKey)
            widgets.append(CompiledWidget(kind: .image(badge), x: Int16(startX), y: topY, glyphWidth: labelW))
            widgets.append(CompiledWidget(
                kind: .number(valueSrc: valueSrc, digits: digits, alignment: 0, blanking: 1, spacing: 0, frames: numFrames),
                x: Int16(startX + labelW),
                y: topY,
                glyphWidth: metricW
            ))
        }

        if config.showBattery {
            let s = config.scale(for: .battery)
            let iconW = max(14, Int((20 * s).rounded()))
            let metricW = max(7, Int((10 * s).rounded()))
            let pctW = max(8, Int((11 * s).rounded()))
            let metricH = max(12, Int((18 * s).rounded()))
            let textColor = config.color(for: .battery, fallback: .white)
            let fKey = config.fontKey(for: .battery)

            let iconData = try renderBatteryIconImage(width: iconW, height: metricH, color: .systemGreen)
            let numFrames = try (0...9).map {
                try renderTextImage("\($0)", width: metricW, height: metricH, fontSize: 13 * s, weight: .semibold, color: textColor, fontKey: fKey)
            }
            let pctData = try renderTextImage("%", width: pctW, height: metricH, fontSize: 12 * s, weight: .semibold, color: textColor, fontKey: fKey)

            let c = config.center(for: .battery)
            let totalW = iconW + metricW * 3 + pctW
            let startX = Int(c.x.rounded()) - totalW / 2
            let topY = Int16(Int(c.y.rounded()) - metricH / 2)

            widgets.append(CompiledWidget(kind: .image(iconData), x: Int16(startX), y: topY, glyphWidth: iconW))
            widgets.append(CompiledWidget(
                kind: .number(valueSrc: 0x0841, digits: 3, alignment: 2, blanking: 1, spacing: 0, frames: numFrames),
                x: Int16(startX + iconW),
                y: topY,
                glyphWidth: metricW
            ))
            widgets.append(CompiledWidget(kind: .image(pctData), x: Int16(startX + iconW + metricW * 3), y: topY, glyphWidth: pctW))
        }
        if config.showSteps {
            try addMetric(kind: .steps, valueSrc: 0x0821, digits: 5, label: "STP", badgeColor: config.accent)
        }
        if config.showHeartRate {
            try addMetric(kind: .heartRate, valueSrc: 0x0822, digits: 3, label: "HR", badgeColor: .systemRed)
        }
        if config.showCalories {
            try addMetric(kind: .calories, valueSrc: 0x0823, digits: 4, label: "CAL", badgeColor: .systemOrange)
        }
        if config.showDistance {
            try addMetric(kind: .distance, valueSrc: 0x0824, digits: 4, label: "KM", badgeColor: .systemCyan)
        }
        if config.showStanding {
            try addMetric(kind: .standing, valueSrc: 0x0825, digits: 2, label: "STD", badgeColor: .systemYellow)
        }
        if config.showWeather {
            try addMetric(kind: .weather, valueSrc: 0x0831, digits: 2, label: "°C", badgeColor: .systemYellow)
        }
        if config.showBluetooth {
            let s = config.scale(for: .bluetooth)
            let c = config.center(for: .bluetooth)
            let bw = max(14, Int((22 * s).rounded()))
            let bh = max(12, Int((16 * s).rounded()))
            let btColor = config.color(for: .bluetooth, fallback: config.accent)
            let btFrames = try ["", "BT"].map {
                try renderTextImage($0, width: bw, height: bh, fontSize: 10 * s, weight: .bold, color: btColor, fontKey: config.fontKey(for: .bluetooth))
            }
            widgets.append(CompiledWidget(
                kind: .list(indexSrc: 0x0842, values: [0, 1], frames: btFrames),
                x: Int16(Int(c.x.rounded()) - bw / 2),
                y: Int16(Int(c.y.rounded()) - bh / 2),
                glyphWidth: bw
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

    private static func drawBackgroundLayer(in ctx: UIGraphicsImageRendererContext, size: CGSize, config: DesignConfig) {
        if let bgImage = config.backgroundImage {
            let imgSize = bgImage.size
            let baseScale = max(size.width / max(imgSize.width, 1), size.height / max(imgSize.height, 1))
            let totalScale = baseScale * CGFloat(max(1.0, config.backgroundScale))
            let drawW = imgSize.width * totalScale
            let drawH = imgSize.height * totalScale
            let rect = CGRect(
                x: (size.width - drawW) / 2 + CGFloat(config.backgroundOffsetX),
                y: (size.height - drawH) / 2 + CGFloat(config.backgroundOffsetY),
                width: drawW,
                height: drawH
            )
            bgImage.draw(in: rect)
            if config.backgroundDim > 0 {
                UIColor.black.withAlphaComponent(CGFloat(config.backgroundDim)).setFill()
                ctx.fill(CGRect(origin: .zero, size: size))
            }
        } else {
            config.backgroundColor.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
        }

        if config.showBrandBadge {
            let s = config.scale(for: .brandBadge)
            let c = config.center(for: .brandBadge)
            let dotSize = 6 * s
            config.accent.setFill()
            ctx.cgContext.fillEllipse(in: CGRect(x: c.x - 36 * s, y: c.y - dotSize / 2, width: dotSize, height: dotSize))

            let badgeFont = CustomFontManager.uiFont(for: config.fontKey(for: .brandBadge), size: 9 * s, weight: .semibold)
            let badgeColor = config.color(for: .brandBadge, fallback: UIColor(white: 0.65, alpha: 1))
            let attrs: [NSAttributedString.Key: Any] = [
                .font: badgeFont,
                .foregroundColor: badgeColor,
                .kern: 1.8
            ]
            let text = NSAttributedString(string: "MI BAND 9", attributes: attrs)
            text.draw(at: CGPoint(x: c.x - 24 * s, y: c.y - 6 * s))
        }
    }

    private static func renderBackground(config: DesignConfig) throws -> Data {
        let size = CGSize(width: 192, height: 490)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let img = renderer.image { ctx in
            drawBackgroundLayer(in: ctx, size: size, config: config)
        }
        return try encodeImageToRLE(img)
    }

    private static func renderTextImage(_ text: String, width: Int, height: Int, fontSize: CGFloat, weight: UIFont.Weight, color: UIColor, fontKey: String? = nil) throws -> Data {
        let size = CGSize(width: width, height: height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let img = renderer.image { _ in
            let font = CustomFontManager.uiFont(for: fontKey, size: fontSize, weight: weight)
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

    private static func renderBatteryIconImage(width: Int, height: Int, color: UIColor) throws -> Data {
        let size = CGSize(width: width, height: height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let img = renderer.image { _ in
            let cfg = UIImage.SymbolConfiguration(pointSize: CGFloat(height) * 0.72, weight: .semibold)
            if let sym = UIImage(systemName: "battery.75", withConfiguration: cfg)?.withTintColor(color, renderingMode: .alwaysOriginal) {
                let s = sym.size
                let rect = CGRect(x: (size.width - s.width) / 2, y: (size.height - s.height) / 2, width: s.width, height: s.height)
                sym.draw(in: rect)
            }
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
            drawBackgroundLayer(in: ctx, size: size, config: config)

            let p = NSMutableParagraphStyle()
            p.alignment = .center

            func drawCentered(_ text: String, at center: CGPoint, font: UIFont, color: UIColor, width: CGFloat = 140, height: CGFloat = 28) {
                let attr = NSAttributedString(string: text, attributes: [
                    .font: font,
                    .foregroundColor: color,
                    .paragraphStyle: p
                ])
                attr.draw(in: CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height))
            }

            if config.showWeekday {
                let s = config.scale(for: .weekday)
                drawCentered(
                    "Chủ nhật",
                    at: config.center(for: .weekday),
                    font: CustomFontManager.uiFont(for: config.fontKey(for: .weekday), size: 13 * s, weight: .semibold),
                    color: config.color(for: .weekday, fallback: config.accent)
                )
            }

            let hourH = CGFloat(max(32, min(110, Int((60.0 * config.timeScale * Double(config.scale(for: .hour))).rounded()))))
            drawCentered(
                "10",
                at: config.center(for: .hour),
                font: CustomFontManager.uiFont(for: config.fontKey(for: .hour), size: hourH * 0.88, weight: .light),
                color: config.color(for: .hour, fallback: .white),
                width: 130,
                height: hourH
            )

            let minH = CGFloat(max(32, min(110, Int((60.0 * config.timeScale * Double(config.scale(for: .minute))).rounded()))))
            drawCentered(
                "09",
                at: config.center(for: .minute),
                font: CustomFontManager.uiFont(for: config.fontKey(for: .minute), size: minH * 0.88, weight: .light),
                color: config.color(for: .minute, fallback: config.showSeconds ? .white : config.accent),
                width: 130,
                height: minH
            )

            if config.showSeconds {
                let s = config.scale(for: .seconds)
                drawCentered(
                    "30",
                    at: config.center(for: .seconds),
                    font: CustomFontManager.uiFont(for: config.fontKey(for: .seconds), size: 20 * s, weight: .medium),
                    color: config.color(for: .seconds, fallback: config.accent),
                    width: 60,
                    height: 30 * s
                )
            }
            if config.showAMPM {
                let s = config.scale(for: .ampm)
                drawCentered(
                    "AM",
                    at: config.center(for: .ampm),
                    font: CustomFontManager.uiFont(for: config.fontKey(for: .ampm), size: 12 * s, weight: .bold),
                    color: config.color(for: .ampm, fallback: config.accent)
                )
            }
            if config.showDate {
                let s = config.scale(for: .date)
                drawCentered(
                    "27/12",
                    at: config.center(for: .date),
                    font: CustomFontManager.uiFont(for: config.fontKey(for: .date), size: 16 * s, weight: .medium),
                    color: config.color(for: .date, fallback: UIColor(white: 0.88, alpha: 1))
                )
            }
            if config.showLunarDate {
                let s = config.scale(for: .lunarDate)
                drawCentered(
                    VietnameseLunarCalendar.shortString(),
                    at: config.center(for: .lunarDate),
                    font: CustomFontManager.uiFont(for: config.fontKey(for: .lunarDate), size: 13 * s, weight: .semibold),
                    color: config.color(for: .lunarDate, fallback: config.accent)
                )
            }

            func drawMetric(_ text: String, kind: WatchWidgetKind, fallback: UIColor) {
                let s = config.scale(for: kind)
                drawCentered(
                    text,
                    at: config.center(for: kind),
                    font: CustomFontManager.uiFont(for: config.fontKey(for: kind), size: 12 * s, weight: .semibold),
                    color: config.color(for: kind, fallback: fallback)
                )
            }

            if config.showBattery {
                let s = config.scale(for: .battery)
                let c = config.center(for: .battery)
                let textColor = config.color(for: .battery, fallback: .white)
                let font = CustomFontManager.uiFont(for: config.fontKey(for: .battery), size: 12 * s, weight: .semibold)
                let symCfg = UIImage.SymbolConfiguration(pointSize: 12 * s, weight: .semibold)
                let sym = UIImage(systemName: "battery.75", withConfiguration: symCfg)?.withTintColor(.systemGreen, renderingMode: .alwaysOriginal)
                let textAttr = NSAttributedString(string: "86%", attributes: [.font: font, .foregroundColor: textColor])
                let textSize = textAttr.size()
                let iconSize = sym?.size ?? .zero
                let gap: CGFloat = 2 * s
                let totalW = iconSize.width + gap + textSize.width
                let startX = c.x - totalW / 2
                if let sym {
                    sym.draw(in: CGRect(x: startX, y: c.y - iconSize.height / 2, width: iconSize.width, height: iconSize.height))
                }
                textAttr.draw(at: CGPoint(x: startX + iconSize.width + gap, y: c.y - textSize.height / 2))
            }
            if config.showSteps { drawMetric("STP 6842", kind: .steps, fallback: .white) }
            if config.showHeartRate { drawMetric("HR 74", kind: .heartRate, fallback: .systemRed) }
            if config.showCalories { drawMetric("CAL 248", kind: .calories, fallback: .systemOrange) }
            if config.showDistance { drawMetric("KM 4.6", kind: .distance, fallback: .systemCyan) }
            if config.showStanding { drawMetric("STD 8", kind: .standing, fallback: .systemYellow) }
            if config.showWeather { drawMetric("28°C", kind: .weather, fallback: .systemYellow) }
            if config.showBluetooth { drawMetric("BT", kind: .bluetooth, fallback: config.accent) }
        }
        return try encodeImageToRLE(img)
    }
}
