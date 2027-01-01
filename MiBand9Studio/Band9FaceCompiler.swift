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
        var showTopBatteryArc: Bool = false
        var showBottomBatteryArc: Bool = false
        var timeScale: Double
        var accent: UIColor
        var backgroundColor: UIColor = .black
        var backgroundImage: UIImage? = nil
        var backgroundDim: Double = 0.35
        var backgroundScale: Double = 1.0
        var backgroundOffsetX: Double = 0.0
        var backgroundOffsetY: Double = 0.0
        var enableLedBorder: Bool = false
        var ledBorderStyle: LedBorderStyle = .rainbow
        var ledBorderWidth: Double = 4.0
        var ledBorderSpeed: Double = 1.0
        var positions: [WatchWidgetKind: CGPoint] = [:]
        var widgetScales: [WatchWidgetKind: Double] = [:]
        var widgetColors: [WatchWidgetKind: UIColor] = [:]
        var widgetFonts: [WatchWidgetKind: String] = [:]
        var widgetLetterSpacings: [WatchWidgetKind: Double] = [:]
        var widgetScaleX: [WatchWidgetKind: Double] = [:]
        var widgetScaleY: [WatchWidgetKind: Double] = [:]
        var widgetStrokeWidths: [WatchWidgetKind: Double] = [:]
        var widgetStrokeColors: [WatchWidgetKind: UIColor] = [:]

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

        func letterSpacing(for kind: WatchWidgetKind) -> CGFloat {
            CGFloat(widgetLetterSpacings[kind] ?? 0.0)
        }

        func scaleX(for kind: WatchWidgetKind) -> CGFloat {
            CGFloat(widgetScaleX[kind] ?? 1.0)
        }

        func scaleY(for kind: WatchWidgetKind) -> CGFloat {
            CGFloat(widgetScaleY[kind] ?? 1.0)
        }

        func strokeWidth(for kind: WatchWidgetKind) -> CGFloat {
            CGFloat(widgetStrokeWidths[kind] ?? 0.0)
        }

        func strokeColor(for kind: WatchWidgetKind) -> UIColor {
            widgetStrokeColors[kind] ?? .black
        }
    }

    private struct CompiledWidget {
        enum Kind {
            case image(Data)
            case number(valueSrc: UInt16, digits: UInt8, alignment: UInt8, blanking: UInt8, spacing: UInt8, frames: [Data])
            case list(indexSrc: UInt16, values: [Int32], frames: [Data])
            case animation(delayMs: UInt16, repeatCount: UInt16, frames: [Data])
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

    private static func measureTextSize(_ text: String, font: UIFont, kern: CGFloat = 0) -> CGSize {
        var attrs: [NSAttributedString.Key: Any] = [.font: font]
        if abs(kern) > 0.01 {
            attrs[.kern] = kern
        }
        let s = NSAttributedString(string: text, attributes: attrs).size()
        return CGSize(width: ceil(s.width), height: ceil(s.height))
    }

    private static func measureMaxDigitSize(font: UIFont) -> CGSize {
        var maxW: CGFloat = 4
        var maxH: CGFloat = 8
        for d in 0...9 {
            let s = measureTextSize("\(d)", font: font)
            maxW = max(maxW, s.width)
            maxH = max(maxH, s.height)
        }
        return CGSize(width: maxW, height: maxH)
    }

    private static func digitMetrics(font: UIFont, scaleX: CGFloat, scaleY: CGFloat, letterSpacing: CGFloat, strokeWidth: CGFloat) -> (width: Int, height: Int, spacing: UInt8) {
        let natural = measureMaxDigitSize(font: font)
        let padX = strokeWidth > 0.05 ? Int((strokeWidth * 1.5).rounded(.up)) : 0
        let padY = Int((strokeWidth * 2).rounded(.up))
        let baseW = max(4, Int((natural.width * scaleX).rounded(.up)) + padX)
        let baseH = max(8, Int((natural.height * scaleY).rounded(.up)) + padY)
        let spInt = Int(letterSpacing.rounded())
        if spInt >= 0 {
            return (baseW, baseH, UInt8(min(127, spInt)))
        } else {
            return (max(4, baseW + spInt), baseH, 0)
        }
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

        // 1b. Chasing LED Border Animation (kind 4)
        if config.enableLedBorder {
            let frameCount = 12
            let frames = try (0..<frameCount).map { idx in
                try renderLedBorderFrame(
                    style: config.ledBorderStyle,
                    lineWidth: CGFloat(config.ledBorderWidth),
                    phase: Double(idx) / Double(frameCount)
                )
            }
            let delayMs = UInt16(max(40, min(200, Int((90.0 / max(0.5, config.ledBorderSpeed)).rounded()))))
            widgets.append(CompiledWidget(
                kind: .animation(delayMs: delayMs, repeatCount: 0, frames: frames),
                x: 0,
                y: 0,
                glyphWidth: 192
            ))
        }

        // 2. Weekday (Index_Src 0x2012)
        if config.showWeekday {
            let s = config.scale(for: .weekday)
            let sx = config.scaleX(for: .weekday)
            let sy = config.scaleY(for: .weekday)
            let sp = config.letterSpacing(for: .weekday)
            let sw = config.strokeWidth(for: .weekday)
            let sc = config.strokeColor(for: .weekday)
            let wdFont = config.fontKey(for: .weekday)
            let wdFontSize = 12.4 * s
            let wdUIFont = CustomFontManager.uiFont(for: wdFont, size: wdFontSize, weight: .semibold)
            let weekdayNames = ["Chủ nhật", "Thứ hai", "Thứ ba", "Thứ tư", "Thứ năm", "Thứ sáu", "Thứ bảy"]
            let maxMeasuredW = weekdayNames.map { measureTextSize($0, font: wdUIFont, kern: sp).width }.max() ?? 60
            let pad = Int((sw * 2).rounded(.up)) + 4
            let wdW = max(36, Int((maxMeasuredW * sx).rounded(.up)) + pad)
            let wdH = max(14, Int((22 * s * sy).rounded(.up)) + pad)
            let wdColor = config.color(for: .weekday, fallback: config.accent)
            let wdFrames = try weekdayNames.map {
                try renderTextImage($0, width: wdW, height: wdH, fontSize: wdFontSize, weight: .semibold, color: wdColor, fontKey: wdFont, scaleX: sx, scaleY: sy, kern: sp, strokeColor: sc, strokeWidth: sw)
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
        let hourFontSize = max(CGFloat(24), min(CGFloat(160), 46.5 * CGFloat(config.timeScale) * hourScale))
        let hourUIFont = CustomFontManager.uiFont(for: config.fontKey(for: .hour), size: hourFontSize, weight: .light)
        let hourSX = config.scaleX(for: .hour)
        let hourSY = config.scaleY(for: .hour)
        let hourSP = config.letterSpacing(for: .hour)
        let hourSW = config.strokeWidth(for: .hour)
        let hourSC = config.strokeColor(for: .hour)
        let hourM = digitMetrics(font: hourUIFont, scaleX: hourSX, scaleY: hourSY, letterSpacing: hourSP, strokeWidth: hourSW)
        let hourColor = config.color(for: .hour, fallback: .white)
        let hourFrames = try (0...9).map {
            try renderTextImage("\($0)", width: hourM.width, height: hourM.height, fontSize: hourFontSize, weight: .light, color: hourColor, fontKey: config.fontKey(for: .hour), scaleX: hourSX, scaleY: hourSY, strokeColor: hourSC, strokeWidth: hourSW)
        }
        let hourCenter = config.center(for: .hour)
        widgets.append(CompiledWidget(
            kind: .number(valueSrc: 0x0811, digits: 2, alignment: 1, blanking: 0, spacing: hourM.spacing, frames: hourFrames),
            x: Int16(Int(hourCenter.x.rounded()) - hourM.width),
            y: Int16(Int(hourCenter.y.rounded()) - hourM.height / 2),
            glyphWidth: hourM.width
        ))

        let minScale = config.scale(for: .minute)
        let minFontSize = max(CGFloat(24), min(CGFloat(160), 46.5 * CGFloat(config.timeScale) * minScale))
        let minUIFont = CustomFontManager.uiFont(for: config.fontKey(for: .minute), size: minFontSize, weight: .light)
        let minSX = config.scaleX(for: .minute)
        let minSY = config.scaleY(for: .minute)
        let minSP = config.letterSpacing(for: .minute)
        let minSW = config.strokeWidth(for: .minute)
        let minSC = config.strokeColor(for: .minute)
        let minM = digitMetrics(font: minUIFont, scaleX: minSX, scaleY: minSY, letterSpacing: minSP, strokeWidth: minSW)
        let minFallback: UIColor = config.showSeconds ? .white : config.accent
        let minColor = config.color(for: .minute, fallback: minFallback)
        let minFrames = try (0...9).map {
            try renderTextImage("\($0)", width: minM.width, height: minM.height, fontSize: minFontSize, weight: .light, color: minColor, fontKey: config.fontKey(for: .minute), scaleX: minSX, scaleY: minSY, strokeColor: minSC, strokeWidth: minSW)
        }
        let minCenter = config.center(for: .minute)
        widgets.append(CompiledWidget(
            kind: .number(valueSrc: 0x1011, digits: 2, alignment: 1, blanking: 0, spacing: minM.spacing, frames: minFrames),
            x: Int16(Int(minCenter.x.rounded()) - minM.width),
            y: Int16(Int(minCenter.y.rounded()) - minM.height / 2),
            glyphWidth: minM.width
        ))

        if config.showSeconds {
            let s = config.scale(for: .seconds)
            let secFontSize = 17.5 * s
            let secUIFont = CustomFontManager.uiFont(for: config.fontKey(for: .seconds), size: secFontSize, weight: .medium)
            let secSX = config.scaleX(for: .seconds)
            let secSY = config.scaleY(for: .seconds)
            let secSP = config.letterSpacing(for: .seconds)
            let secSW = config.strokeWidth(for: .seconds)
            let secSC = config.strokeColor(for: .seconds)
            let secM = digitMetrics(font: secUIFont, scaleX: secSX, scaleY: secSY, letterSpacing: secSP, strokeWidth: secSW)
            let secColor = config.color(for: .seconds, fallback: config.accent)
            let secFrames = try (0...9).map {
                try renderTextImage("\($0)", width: secM.width, height: secM.height, fontSize: secFontSize, weight: .medium, color: secColor, fontKey: config.fontKey(for: .seconds), scaleX: secSX, scaleY: secSY, strokeColor: secSC, strokeWidth: secSW)
            }
            let secCenter = config.center(for: .seconds)
            widgets.append(CompiledWidget(
                kind: .number(valueSrc: 0x1811, digits: 2, alignment: 1, blanking: 0, spacing: secM.spacing, frames: secFrames),
                x: Int16(Int(secCenter.x.rounded()) - secM.width),
                y: Int16(Int(secCenter.y.rounded()) - secM.height / 2),
                glyphWidth: secM.width
            ))
        }

        if config.showAMPM {
            let s = config.scale(for: .ampm)
            let sx = config.scaleX(for: .ampm)
            let sy = config.scaleY(for: .ampm)
            let sp = config.letterSpacing(for: .ampm)
            let sw = config.strokeWidth(for: .ampm)
            let sc = config.strokeColor(for: .ampm)
            let pad = Int((sw * 2).rounded(.up)) + 4
            let ampmW = max(24, Int((36 * s * sx).rounded(.up)) + pad)
            let ampmH = max(12, Int((18 * s * sy).rounded(.up)) + pad)
            let ampmColor = config.color(for: .ampm, fallback: config.accent)
            let ampmFrames = try ["AM", "PM"].map {
                try renderTextImage($0, width: ampmW, height: ampmH, fontSize: 11 * s, weight: .bold, color: ampmColor, fontKey: config.fontKey(for: .ampm), scaleX: sx, scaleY: sy, kern: sp, strokeColor: sc, strokeWidth: sw)
            }
            let c = config.center(for: .ampm)
            widgets.append(CompiledWidget(
                kind: .list(indexSrc: 0x2011, values: [0, 1], frames: ampmFrames),
                x: Int16(Int(c.x.rounded()) - ampmW / 2),
                y: Int16(Int(c.y.rounded()) - ampmH / 2),
                glyphWidth: ampmW
            ))
        }

        // 4. Date: Day (1812) / Month (1012) - left aligned to prevent horizontal jump
        if config.showDate {
            let s = config.scale(for: .date)
            let sx = config.scaleX(for: .date)
            let sy = config.scaleY(for: .date)
            let sp = config.letterSpacing(for: .date)
            let sw = config.strokeWidth(for: .date)
            let sc = config.strokeColor(for: .date)
            let dateFont = config.fontKey(for: .date)
            let dateFontSize = 13.8 * s
            let dateUIFont = CustomFontManager.uiFont(for: dateFont, size: dateFontSize, weight: .medium)
            let dm = digitMetrics(font: dateUIFont, scaleX: sx, scaleY: sy, letterSpacing: sp, strokeWidth: sw)
            let slashNatural = measureTextSize("/", font: dateUIFont)
            let slashPad = sw > 0.05 ? Int((sw * 1.2).rounded(.up)) : 0
            let slashW = max(4, Int((slashNatural.width * sx).rounded(.up)) + slashPad)
            let dateColor = config.color(for: .date, fallback: UIColor(white: 0.88, alpha: 1))
            let dateFrames = try (0...9).map {
                try renderTextImage("\($0)", width: dm.width, height: dm.height, fontSize: dateFontSize, weight: .medium, color: dateColor, fontKey: dateFont, scaleX: sx, scaleY: sy, strokeColor: sc, strokeWidth: sw)
            }
            let slashData = try renderTextImage("/", width: slashW, height: dm.height, fontSize: dateFontSize, weight: .medium, color: dateColor, fontKey: dateFont, scaleX: sx, scaleY: sy, strokeColor: sc, strokeWidth: sw)

            let c = config.center(for: .date)
            let spGap = Int(dm.spacing)
            let dayTotalW = dm.width * 2 + spGap
            let slashStepW = slashW + spGap
            let monthTotalW = dm.width * 2 + spGap
            let totalDateW = dayTotalW + slashStepW + monthTotalW
            let startX = Int16(Int(c.x.rounded()) - totalDateW / 2)
            let dateY = Int16(Int(c.y.rounded()) - dm.height / 2)

            widgets.append(CompiledWidget(
                kind: .number(valueSrc: 0x1812, digits: 2, alignment: 0, blanking: 0, spacing: dm.spacing, frames: dateFrames),
                x: startX, y: dateY, glyphWidth: dm.width
            ))
            widgets.append(CompiledWidget(
                kind: .image(slashData),
                x: Int16(Int(startX) + dayTotalW), y: dateY, glyphWidth: slashW
            ))
            widgets.append(CompiledWidget(
                kind: .number(valueSrc: 0x1012, digits: 2, alignment: 0, blanking: 0, spacing: dm.spacing, frames: dateFrames),
                x: Int16(Int(startX) + dayTotalW + slashStepW), y: dateY, glyphWidth: dm.width
            ))
        }

        // 5. Vietnamese Lunar Date (Lịch âm)
        if config.showLunarDate {
            let s = config.scale(for: .lunarDate)
            let sx = config.scaleX(for: .lunarDate)
            let sy = config.scaleY(for: .lunarDate)
            let sp = config.letterSpacing(for: .lunarDate)
            let sw = config.strokeWidth(for: .lunarDate)
            let sc = config.strokeColor(for: .lunarDate)
            let lunarText = VietnameseLunarCalendar.shortString()
            let lunarFontSize = 12.4 * s
            let lunarUIFont = CustomFontManager.uiFont(for: config.fontKey(for: .lunarDate), size: lunarFontSize, weight: .semibold)
            let measuredW = measureTextSize(lunarText, font: lunarUIFont, kern: sp).width
            let pad = Int((sw * 2).rounded(.up)) + 4
            let lw = max(48, Int((measuredW * sx).rounded(.up)) + pad)
            let lh = max(14, Int((20 * s * sy).rounded(.up)) + pad)
            let lunarColor = config.color(for: .lunarDate, fallback: config.accent)
            let lunarData = try renderTextImage(lunarText, width: lw, height: lh, fontSize: lunarFontSize, weight: .semibold, color: lunarColor, fontKey: config.fontKey(for: .lunarDate), scaleX: sx, scaleY: sy, kern: sp, strokeColor: sc, strokeWidth: sw)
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
            let sx = config.scaleX(for: kind)
            let sy = config.scaleY(for: kind)
            let sp = config.letterSpacing(for: kind)
            let sw = config.strokeWidth(for: kind)
            let sc = config.strokeColor(for: kind)
            let fKey = config.fontKey(for: kind)
            let metricFontSize = 12.4 * s
            let metricUIFont = CustomFontManager.uiFont(for: fKey, size: metricFontSize, weight: .semibold)
            let mm = digitMetrics(font: metricUIFont, scaleX: sx, scaleY: sy, letterSpacing: sp, strokeWidth: sw)
            let pad = Int((sw * 2).rounded(.up))
            let labelW = max(14, Int((22 * s * sx).rounded(.up)) + pad)
            let textColor = config.color(for: kind, fallback: .white)

            let numFrames = try (0...9).map {
                try renderTextImage("\($0)", width: mm.width, height: mm.height, fontSize: metricFontSize, weight: .semibold, color: textColor, fontKey: fKey, scaleX: sx, scaleY: sy, strokeColor: sc, strokeWidth: sw)
            }
            let c = config.center(for: kind)
            let totalW = labelW + mm.width * Int(digits) + Int(mm.spacing) * max(0, Int(digits) - 1)
            let startX = Int(c.x.rounded()) - totalW / 2
            let topY = Int16(Int(c.y.rounded()) - mm.height / 2)

            let badge = try renderTextImage(label, width: labelW, height: mm.height, fontSize: 10.5 * s, weight: .bold, color: badgeColor, fontKey: fKey, scaleX: sx, scaleY: sy, strokeColor: sc, strokeWidth: sw)
            widgets.append(CompiledWidget(kind: .image(badge), x: Int16(startX), y: topY, glyphWidth: labelW))
            widgets.append(CompiledWidget(
                kind: .number(valueSrc: valueSrc, digits: digits, alignment: 0, blanking: 1, spacing: mm.spacing, frames: numFrames),
                x: Int16(startX + labelW),
                y: topY,
                glyphWidth: mm.width
            ))
        }

        if config.showBattery {
            let s = config.scale(for: .battery)
            let sx = config.scaleX(for: .battery)
            let sy = config.scaleY(for: .battery)
            let sp = config.letterSpacing(for: .battery)
            let sw = config.strokeWidth(for: .battery)
            let sc = config.strokeColor(for: .battery)
            let fKey = config.fontKey(for: .battery)
            let batFontSize = 11.6 * s
            let batUIFont = CustomFontManager.uiFont(for: fKey, size: batFontSize, weight: .semibold)
            let bm = digitMetrics(font: batUIFont, scaleX: sx, scaleY: sy, letterSpacing: sp, strokeWidth: sw)
            let pctNatural = measureTextSize("%", font: batUIFont)
            let pctPad = sw > 0.05 ? Int((sw * 1.5).rounded(.up)) : 0
            let pctW = max(7, Int((pctNatural.width * sx).rounded(.up)) + pctPad)
            let textColor = config.color(for: .battery, fallback: .white)

            let numFrames = try (0...9).map {
                try renderTextImage("\($0)", width: bm.width, height: bm.height, fontSize: batFontSize, weight: .semibold, color: textColor, fontKey: fKey, scaleX: sx, scaleY: sy, strokeColor: sc, strokeWidth: sw)
            }
            let pctData = try renderTextImage("%", width: pctW, height: bm.height, fontSize: batFontSize, weight: .semibold, color: textColor, fontKey: fKey, scaleX: sx, scaleY: sy, strokeColor: sc, strokeWidth: sw)

            let c = config.center(for: .battery)
            let numTotalW = bm.width * 3 + Int(bm.spacing) * 2
            let totalW = numTotalW + pctW
            let startX = Int(c.x.rounded()) - totalW / 2
            let topY = Int16(Int(c.y.rounded()) - bm.height / 2)

            widgets.append(CompiledWidget(
                kind: .number(valueSrc: 0x0841, digits: 3, alignment: 2, blanking: 1, spacing: bm.spacing, frames: numFrames),
                x: Int16(startX),
                y: topY,
                glyphWidth: bm.width
            ))
            widgets.append(CompiledWidget(kind: .image(pctData), x: Int16(startX + numTotalW), y: topY, glyphWidth: pctW))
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
            let sx = config.scaleX(for: .bluetooth)
            let sy = config.scaleY(for: .bluetooth)
            let sw = config.strokeWidth(for: .bluetooth)
            let sc = config.strokeColor(for: .bluetooth)
            let c = config.center(for: .bluetooth)
            let bw = max(14, Int((22 * s * sx).rounded(.up)) + Int((sw * 2).rounded(.up)))
            let bh = max(12, Int((16 * s * sy).rounded(.up)) + Int((sw * 2).rounded(.up)))
            let btColor = config.color(for: .bluetooth, fallback: config.accent)
            let btFrames = try ["", "BT"].map {
                try renderTextImage($0, width: bw, height: bh, fontSize: 10 * s, weight: .bold, color: btColor, fontKey: config.fontKey(for: .bluetooth), scaleX: sx, scaleY: sy, strokeColor: sc, strokeWidth: sw)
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
            case .image, .animation:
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
            case .animation(_, _, let f): frames = f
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
        let animCount = widgets.filter { if case .animation = $0.kind { return true }; return false }.count
        let listCount = widgets.filter { if case .image = $0.kind { return false }; return true }.count
        let widgetCount = widgets.filter {
            switch $0.kind {
            case .number, .list: return true
            case .image, .animation: return false
            }
        }.count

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
        let counts: [Int: Int] = [0: widgets.count, 2: imageCount, 3: listCount, 4: animCount, 7: widgetCount]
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
        var animIds: [Int: UInt32] = [:]
        var animPositions: [Int: Int] = [:]
        var aIdx = 0
        for (i, w) in widgets.enumerated() {
            switch w.kind {
            case .image:
                continue
            case .animation:
                let ident = (UInt32(4) << 24) | UInt32(aIdx)
                let pos = allocate(Data(count: 12))
                writeIndexRecord(table: tables[4]!, index: aIdx, ident: ident, pos: pos, size: 12)
                animIds[i] = ident
                animPositions[i] = pos
                aIdx += 1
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
            case .animation(_, _, let f): frames = f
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
            case .animation(let delayMs, let repeatCount, _):
                writeU32(e, animIds[i]!)
                let ap = animPositions[i]!
                writeU32(ap, listIds[i]!)
                writeU16(ap + 6, delayMs)
                writeU16(ap + 8, repeatCount)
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

        if config.showTopBatteryArc {
            let cg = ctx.cgContext
            let center = CGPoint(x: size.width / 2, y: size.width / 2)
            let radius = (size.width - 14) / 2
            let lineW: CGFloat = 7.5
            let startAngle = CGFloat.pi * 1.08
            let endAngle = CGFloat.pi * 1.92
            cg.saveGState()
            cg.setLineWidth(lineW)
            cg.setLineCap(.round)
            cg.setStrokeColor(UIColor.white.withAlphaComponent(0.22).cgColor)
            cg.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
            cg.strokePath()
            cg.setStrokeColor(config.color(for: .topBatteryArc, fallback: UIColor(red: 0.22, green: 0.92, blue: 0.48, alpha: 1)).cgColor)
            cg.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: startAngle + (endAngle - startAngle) * 0.86, clockwise: false)
            cg.strokePath()
            cg.restoreGState()
        }

        if config.showBottomBatteryArc {
            let cg = ctx.cgContext
            let center = CGPoint(x: size.width / 2, y: size.height - size.width / 2)
            let radius = (size.width - 14) / 2
            let lineW: CGFloat = 7.5
            let startAngle = CGFloat.pi * 0.08
            let endAngle = CGFloat.pi * 0.92
            cg.saveGState()
            cg.setLineWidth(lineW)
            cg.setLineCap(.round)
            cg.setStrokeColor(UIColor.white.withAlphaComponent(0.22).cgColor)
            cg.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
            cg.strokePath()
            cg.setStrokeColor(config.color(for: .bottomBatteryArc, fallback: UIColor(red: 0.16, green: 0.56, blue: 1.0, alpha: 1)).cgColor)
            cg.addArc(center: center, radius: radius, startAngle: endAngle - (endAngle - startAngle) * 0.86, endAngle: endAngle, clockwise: false)
            cg.strokePath()
            cg.restoreGState()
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

    private static func drawAttributedText(
        _ text: String,
        in rect: CGRect,
        font: UIFont,
        color: UIColor,
        kern: CGFloat,
        strokeColor: UIColor,
        strokeWidth: CGFloat,
        paragraph: NSParagraphStyle
    ) {
        if strokeWidth > 0.05 {
            var strokeAttrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: strokeColor,
                .paragraphStyle: paragraph
            ]
            if abs(kern) > 0.01 { strokeAttrs[.kern] = kern }
            let strokeStr = NSAttributedString(string: text, attributes: strokeAttrs)
            let steps = strokeWidth > 2.0 ? 16 : 8
            for idx in 0..<steps {
                let angle = (Double(idx) / Double(steps)) * (.pi * 2)
                let dx = strokeWidth * CGFloat(cos(angle))
                let dy = strokeWidth * CGFloat(sin(angle))
                strokeStr.draw(in: rect.offsetBy(dx: dx, dy: dy))
            }
        }
        var fillAttrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraph
        ]
        if abs(kern) > 0.01 { fillAttrs[.kern] = kern }
        NSAttributedString(string: text, attributes: fillAttrs).draw(in: rect)
    }

    private static func renderTextImage(
        _ text: String,
        width: Int,
        height: Int,
        fontSize: CGFloat,
        weight: UIFont.Weight,
        color: UIColor,
        fontKey: String? = nil,
        scaleX: CGFloat = 1.0,
        scaleY: CGFloat = 1.0,
        kern: CGFloat = 0.0,
        strokeColor: UIColor = .black,
        strokeWidth: CGFloat = 0.0
    ) throws -> Data {
        let size = CGSize(width: width, height: height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let img = renderer.image { ctx in
            let font = CustomFontManager.uiFont(for: fontKey, size: fontSize, weight: weight)
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center

            let sx = max(0.25, scaleX)
            let sy = max(0.25, scaleY)
            ctx.cgContext.saveGState()
            ctx.cgContext.scaleBy(x: sx, y: sy)

            let unscaledW = size.width / sx
            let unscaledH = size.height / sy
            var measureAttrs: [NSAttributedString.Key: Any] = [.font: font]
            if abs(kern) > 0.01 { measureAttrs[.kern] = kern }
            let textSize = NSAttributedString(string: text, attributes: measureAttrs).size()
            let rect = CGRect(x: 0, y: (unscaledH - textSize.height) / 2, width: unscaledW, height: textSize.height)
            let adjStroke = strokeWidth / max(0.5, (sx + sy) / 2)

            drawAttributedText(
                text,
                in: rect,
                font: font,
                color: color,
                kern: kern,
                strokeColor: strokeColor,
                strokeWidth: adjStroke,
                paragraph: paragraph
            )
            ctx.cgContext.restoreGState()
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

    private static func interpolatedColor(in palette: [UIColor], at t: Double) -> UIColor {
        guard palette.count >= 2 else { return palette.first ?? .white }
        let wrapped = t - floor(t)
        let scaled = wrapped * Double(palette.count - 1)
        let idx = min(palette.count - 2, max(0, Int(scaled)))
        let frac = CGFloat(scaled - Double(idx))
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 1
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 1
        palette[idx].getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        palette[idx + 1].getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(
            red: r1 + (r2 - r1) * frac,
            green: g1 + (g2 - g1) * frac,
            blue: b1 + (b2 - b1) * frac,
            alpha: a1 + (a2 - a1) * frac
        )
    }

    private static func drawLedBorder(in cgCtx: CGContext, size: CGSize, style: LedBorderStyle, lineWidth: CGFloat, phase: Double) {
        let inset = lineWidth / 2
        let rect = CGRect(x: inset, y: inset, width: size.width - lineWidth, height: size.height - lineWidth)
        let path = UIBezierPath(roundedRect: rect, cornerRadius: max(4, (size.width / 2) - inset))

        cgCtx.saveGState()
        cgCtx.addPath(path.cgPath)
        cgCtx.setLineWidth(lineWidth)
        cgCtx.replacePathWithStrokedPath()
        cgCtx.clip()

        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let radius = hypot(size.width / 2, size.height / 2) + 8
        let segments = 60
        let palette = style.uiColors

        for i in 0..<segments {
            let a0 = CGFloat(i) * (2 * .pi / CGFloat(segments))
            let a1 = CGFloat(i + 1) * (2 * .pi / CGFloat(segments)) + 0.015
            let t = (Double(i) / Double(segments)) - phase
            let col = interpolatedColor(in: palette, at: t)

            cgCtx.setFillColor(col.cgColor)
            cgCtx.beginPath()
            cgCtx.move(to: center)
            cgCtx.addLine(to: CGPoint(x: center.x + cos(a0) * radius, y: center.y + sin(a0) * radius))
            cgCtx.addLine(to: CGPoint(x: center.x + cos(a1) * radius, y: center.y + sin(a1) * radius))
            cgCtx.closePath()
            cgCtx.fillPath()
        }
        cgCtx.restoreGState()
    }

    private static func renderLedBorderFrame(style: LedBorderStyle, lineWidth: CGFloat, phase: Double) throws -> Data {
        let size = CGSize(width: 192, height: 490)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let img = renderer.image { ctx in
            drawLedBorder(in: ctx.cgContext, size: size, style: style, lineWidth: lineWidth, phase: phase)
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
            if config.enableLedBorder {
                drawLedBorder(in: ctx.cgContext, size: size, style: config.ledBorderStyle, lineWidth: CGFloat(config.ledBorderWidth), phase: 0)
            }

            let p = NSMutableParagraphStyle()
            p.alignment = .center

            func drawCentered(_ text: String, kind: WatchWidgetKind, font: UIFont, color: UIColor, width: CGFloat = 150, height: CGFloat = 28) {
                let center = config.center(for: kind)
                let sx = max(0.25, config.scaleX(for: kind))
                let sy = max(0.25, config.scaleY(for: kind))
                let sp = config.letterSpacing(for: kind)
                let sw = config.strokeWidth(for: kind)
                let sc = config.strokeColor(for: kind)

                ctx.cgContext.saveGState()
                ctx.cgContext.translateBy(x: center.x, y: center.y)
                ctx.cgContext.scaleBy(x: sx, y: sy)
                let rect = CGRect(x: -width / 2, y: -height / 2, width: width, height: height)
                drawAttributedText(text, in: rect, font: font, color: color, kern: sp, strokeColor: sc, strokeWidth: sw, paragraph: p)
                ctx.cgContext.restoreGState()
            }

            if config.showWeekday {
                let s = config.scale(for: .weekday)
                drawCentered(
                    "Chủ nhật",
                    kind: .weekday,
                    font: CustomFontManager.uiFont(for: config.fontKey(for: .weekday), size: 12.4 * s, weight: .semibold),
                    color: config.color(for: .weekday, fallback: config.accent)
                )
            }

            let hourFontSize = max(CGFloat(24), min(CGFloat(160), 46.5 * CGFloat(config.timeScale) * config.scale(for: .hour)))
            drawCentered(
                "10",
                kind: .hour,
                font: CustomFontManager.uiFont(for: config.fontKey(for: .hour), size: hourFontSize, weight: .light),
                color: config.color(for: .hour, fallback: .white),
                width: 140,
                height: hourFontSize * 1.2
            )

            let minFontSize = max(CGFloat(24), min(CGFloat(160), 46.5 * CGFloat(config.timeScale) * config.scale(for: .minute)))
            drawCentered(
                "09",
                kind: .minute,
                font: CustomFontManager.uiFont(for: config.fontKey(for: .minute), size: minFontSize, weight: .light),
                color: config.color(for: .minute, fallback: config.showSeconds ? .white : config.accent),
                width: 140,
                height: minFontSize * 1.2
            )

            if config.showSeconds {
                let s = config.scale(for: .seconds)
                drawCentered(
                    "30",
                    kind: .seconds,
                    font: CustomFontManager.uiFont(for: config.fontKey(for: .seconds), size: 17.5 * s, weight: .medium),
                    color: config.color(for: .seconds, fallback: config.accent),
                    width: 70,
                    height: 28 * s
                )
            }
            if config.showAMPM {
                let s = config.scale(for: .ampm)
                drawCentered(
                    "AM",
                    kind: .ampm,
                    font: CustomFontManager.uiFont(for: config.fontKey(for: .ampm), size: 11 * s, weight: .bold),
                    color: config.color(for: .ampm, fallback: config.accent)
                )
            }
            if config.showDate {
                let s = config.scale(for: .date)
                drawCentered(
                    "28/12",
                    kind: .date,
                    font: CustomFontManager.uiFont(for: config.fontKey(for: .date), size: 13.8 * s, weight: .medium),
                    color: config.color(for: .date, fallback: UIColor(white: 0.88, alpha: 1))
                )
            }
            if config.showLunarDate {
                let s = config.scale(for: .lunarDate)
                drawCentered(
                    VietnameseLunarCalendar.shortString(),
                    kind: .lunarDate,
                    font: CustomFontManager.uiFont(for: config.fontKey(for: .lunarDate), size: 12.4 * s, weight: .semibold),
                    color: config.color(for: .lunarDate, fallback: config.accent)
                )
            }

            func drawMetric(_ text: String, kind: WatchWidgetKind, fallback: UIColor) {
                let s = config.scale(for: kind)
                drawCentered(
                    text,
                    kind: kind,
                    font: CustomFontManager.uiFont(for: config.fontKey(for: kind), size: 12 * s, weight: .semibold),
                    color: config.color(for: kind, fallback: fallback)
                )
            }

            if config.showBattery { drawMetric("86%", kind: .battery, fallback: .white) }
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
