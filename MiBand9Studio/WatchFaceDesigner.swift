import SwiftUI
import PhotosUI
import UIKit
import Combine

struct CodableColor: Codable, Equatable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double

    init(color: Color) {
        let ui = UIColor(color)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        self.red = Double(r)
        self.green = Double(g)
        self.blue = Double(b)
        self.alpha = Double(a)
    }

    init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    var swiftUIColor: Color {
        Color(red: red, green: green, blue: blue, opacity: alpha)
    }

    var uiColor: UIColor {
        UIColor(red: red, green: green, blue: blue, alpha: alpha)
    }
}

enum WatchWidgetKind: String, CaseIterable, Identifiable, Codable {
    case hour
    case minute
    case seconds
    case ampm
    case weekday
    case date
    case lunarDate
    case battery
    case steps
    case heartRate
    case calories
    case distance
    case standing
    case weather
    case bluetooth
    case brandBadge
    case topBatteryArc
    case bottomBatteryArc

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .hour: return "Giờ"
        case .minute: return "Phút"
        case .seconds: return "Giây"
        case .ampm: return "Sáng / Chiều (AM/PM)"
        case .weekday: return "Thứ trong tuần"
        case .date: return "Ngày dương"
        case .lunarDate: return "Lịch âm (ÂL)"
        case .battery: return "Pin (%)"
        case .steps: return "Bước chân"
        case .heartRate: return "Nhịp tim (BPM)"
        case .calories: return "Calo (kcal)"
        case .distance: return "Quãng đường (km)"
        case .standing: return "Giờ đứng / Vận động"
        case .weather: return "Thời tiết (°C)"
        case .bluetooth: return "Trạng thái Bluetooth"
        case .brandBadge: return "Nhãn Mi Band 9"
        case .topBatteryArc: return "Cung pin (trên)"
        case .bottomBatteryArc: return "Cung pin (dưới)"
        }
    }

    var shortLabel: String {
        switch self {
        case .hour: return "Giờ"
        case .minute: return "Phút"
        case .seconds: return "Giây"
        case .ampm: return "AM/PM"
        case .weekday: return "Thứ"
        case .date: return "Ngày"
        case .lunarDate: return "Lịch âm"
        case .battery: return "Pin"
        case .steps: return "Bước"
        case .heartRate: return "Nhịp tim"
        case .calories: return "Calo"
        case .distance: return "Quãng đường"
        case .standing: return "Đứng"
        case .weather: return "Thời tiết"
        case .bluetooth: return "Bluetooth"
        case .brandBadge: return "Nhãn"
        case .topBatteryArc: return "Cung pin trên"
        case .bottomBatteryArc: return "Cung pin dưới"
        }
    }

    var systemImage: String {
        switch self {
        case .hour, .minute, .seconds: return "clock"
        case .ampm: return "sun.horizon"
        case .weekday, .date: return "calendar"
        case .lunarDate: return "moon.stars"
        case .battery: return "battery.75"
        case .steps: return "figure.walk"
        case .heartRate: return "heart.fill"
        case .calories: return "flame.fill"
        case .distance: return "location.north.line"
        case .standing: return "figure.stand"
        case .weather: return "cloud.sun.fill"
        case .bluetooth: return "wave.3.right"
        case .brandBadge: return "tag"
        case .topBatteryArc, .bottomBatteryArc: return "circle.dashed"
        }
    }

    var defaultPosition: CGPoint {
        switch self {
        case .bluetooth: return CGPoint(x: 54, y: 42)
        case .battery: return CGPoint(x: 128, y: 42)
        case .weekday: return CGPoint(x: 96, y: 78)
        case .hour: return CGPoint(x: 96, y: 138)
        case .ampm: return CGPoint(x: 158, y: 120)
        case .minute: return CGPoint(x: 96, y: 204)
        case .seconds: return CGPoint(x: 158, y: 218)
        case .date: return CGPoint(x: 96, y: 262)
        case .lunarDate: return CGPoint(x: 96, y: 288)
        case .steps: return CGPoint(x: 52, y: 344)
        case .heartRate: return CGPoint(x: 140, y: 344)
        case .calories: return CGPoint(x: 52, y: 386)
        case .distance: return CGPoint(x: 140, y: 386)
        case .standing: return CGPoint(x: 52, y: 424)
        case .weather: return CGPoint(x: 140, y: 424)
        case .brandBadge: return CGPoint(x: 96, y: 452)
        case .topBatteryArc: return CGPoint(x: 96, y: 96)
        case .bottomBatteryArc: return CGPoint(x: 96, y: 394)
        }
    }
}

enum VietnameseLunarCalendar {
    private static let calendar: Calendar = {
        var cal = Calendar(identifier: .chinese)
        cal.locale = Locale(identifier: "vi_VN")
        return cal
    }()

    static func shortString(for date: Date = Date()) -> String {
        let comps = calendar.dateComponents([.day, .month], from: date)
        let day = comps.day ?? 1
        let month = comps.month ?? 1
        let leap = (comps.isLeapMonth ?? false) ? "*" : ""
        return "\(day)/\(month)\(leap) ÂL"
    }

    static func detailString(for date: Date = Date()) -> String {
        let comps = calendar.dateComponents([.day, .month], from: date)
        let day = comps.day ?? 1
        let month = comps.month ?? 1
        let leap = (comps.isLeapMonth ?? false) ? " nhuận" : ""
        return "Âm lịch: \(day) tháng \(month)\(leap)"
    }
}

enum LedBorderStyle: String, CaseIterable, Identifiable, Codable {
    case rainbow
    case neon
    case fire
    case cyber

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .rainbow: return "Cầu vồng RGB"
        case .neon: return "Neon Xanh - Tím"
        case .fire: return "Lửa Đỏ - Vàng"
        case .cyber: return "Cyber Cyan - Hồng"
        }
    }

    var uiColors: [UIColor] {
        switch self {
        case .rainbow:
            return [
                UIColor(red: 1.0, green: 0.12, blue: 0.25, alpha: 1),
                UIColor(red: 1.0, green: 0.65, blue: 0.0, alpha: 1),
                UIColor(red: 0.15, green: 0.95, blue: 0.35, alpha: 1),
                UIColor(red: 0.0, green: 0.85, blue: 1.0, alpha: 1),
                UIColor(red: 0.45, green: 0.25, blue: 1.0, alpha: 1),
                UIColor(red: 1.0, green: 0.15, blue: 0.75, alpha: 1),
                UIColor(red: 1.0, green: 0.12, blue: 0.25, alpha: 1)
            ]
        case .neon:
            return [
                UIColor(red: 0.0, green: 0.95, blue: 0.75, alpha: 1),
                UIColor(red: 0.0, green: 0.55, blue: 1.0, alpha: 1),
                UIColor(red: 0.55, green: 0.15, blue: 1.0, alpha: 1),
                UIColor(red: 0.05, green: 0.15, blue: 0.35, alpha: 0.2),
                UIColor(red: 0.0, green: 0.95, blue: 0.75, alpha: 1)
            ]
        case .fire:
            return [
                UIColor(red: 1.0, green: 0.15, blue: 0.05, alpha: 1),
                UIColor(red: 1.0, green: 0.55, blue: 0.0, alpha: 1),
                UIColor(red: 1.0, green: 0.92, blue: 0.25, alpha: 1),
                UIColor(red: 0.35, green: 0.05, blue: 0.0, alpha: 0.2),
                UIColor(red: 1.0, green: 0.15, blue: 0.05, alpha: 1)
            ]
        case .cyber:
            return [
                UIColor(red: 0.0, green: 0.95, blue: 1.0, alpha: 1),
                UIColor(red: 1.0, green: 0.1, blue: 0.65, alpha: 1),
                UIColor(red: 0.65, green: 0.15, blue: 1.0, alpha: 1),
                UIColor(red: 0.05, green: 0.15, blue: 0.25, alpha: 0.2),
                UIColor(red: 0.0, green: 0.95, blue: 1.0, alpha: 1)
            ]
        }
    }

    var swiftUIColors: [Color] {
        uiColors.map { Color($0) }
    }
}

private struct PersistedFaceDesign: Codable {
    var showSeconds: Bool
    var showAMPM: Bool
    var showWeekday: Bool
    var showDate: Bool
    var showLunarDate: Bool
    var showBattery: Bool
    var showSteps: Bool
    var showHeartRate: Bool
    var showCalories: Bool
    var showDistance: Bool
    var showStanding: Bool
    var showWeather: Bool
    var showBluetooth: Bool
    var showBrandBadge: Bool
    var showTopBatteryArc: Bool?
    var showBottomBatteryArc: Bool?
    var timeScale: Double
    var accent: CodableColor
    var backgroundColor: CodableColor
    var backgroundDim: Double
    var backgroundScale: Double
    var backgroundOffsetX: Double
    var backgroundOffsetY: Double
    var enableLedBorder: Bool?
    var ledBorderStyle: String?
    var ledBorderWidth: Double?
    var ledBorderSpeed: Double?
    var positions: [String: [Double]]
    var widgetScales: [String: Double]
    var widgetColors: [String: CodableColor]
    var widgetFonts: [String: String]
    var widgetLetterSpacings: [String: Double]?
    var widgetScaleX: [String: Double]?
    var widgetScaleY: [String: Double]?
    var widgetStrokeWidths: [String: Double]?
    var widgetStrokeColors: [String: CodableColor]?
}

@MainActor
final class FaceSettings: ObservableObject {
    // Thời gian & Lịch
    @Published var showSeconds = true
    @Published var showAMPM = false
    @Published var showWeekday = true
    @Published var showDate = true
    @Published var showLunarDate = true

    // Sức khỏe & Hệ thống (Chức năng Mi Band 9)
    @Published var showBattery = true
    @Published var showSteps = true
    @Published var showHeartRate = true
    @Published var showCalories = false
    @Published var showDistance = false
    @Published var showStanding = false
    @Published var showWeather = false
    @Published var showBluetooth = false
    @Published var showBrandBadge = true
    @Published var showTopBatteryArc = false
    @Published var showBottomBatteryArc = false

    // Giao diện & Ảnh nền
    @Published var timeScale = 1.0
    @Published var accent = Color(red: 0.35, green: 0.88, blue: 0.78)
    @Published var backgroundColor = Color.black
    @Published var backgroundImage: UIImage?
    @Published var backgroundDim = 0.35
    @Published var backgroundScale = 1.0
    @Published var backgroundOffsetX = 0.0
    @Published var backgroundOffsetY = 0.0

    // Viền LED chạy rượt đuổi
    @Published var enableLedBorder = false
    @Published var ledBorderStyle: LedBorderStyle = .rainbow
    @Published var ledBorderWidth = 4.0
    @Published var ledBorderSpeed = 1.0

    // Tùy chỉnh từng chức năng: Vị trí, Thu phóng, Khoảng cách, Cao/Dài, Viền, Màu sắc, Font chữ
    @Published var selectedWidget: WatchWidgetKind = .hour
    @Published var isDragLocked = false
    @Published var positions: [WatchWidgetKind: CGPoint] = Dictionary(
        uniqueKeysWithValues: WatchWidgetKind.allCases.map { ($0, $0.defaultPosition) }
    )
    @Published var widgetScales: [WatchWidgetKind: Double] = [:]
    @Published var widgetColors: [WatchWidgetKind: CodableColor] = [:]
    @Published var widgetFonts: [WatchWidgetKind: String] = [:]
    @Published var widgetLetterSpacings: [WatchWidgetKind: Double] = [:]
    @Published var widgetScaleX: [WatchWidgetKind: Double] = [:]
    @Published var widgetScaleY: [WatchWidgetKind: Double] = [:]
    @Published var widgetStrokeWidths: [WatchWidgetKind: Double] = [:]
    @Published var widgetStrokeColors: [WatchWidgetKind: CodableColor] = [:]

    // Xem trước file .bin / .face từ iPhone
    @Published var importedBinPreview: ParsedWatchFace?

    private struct FaceSnapshot {
        let positions: [WatchWidgetKind: CGPoint]
        let widgetScales: [WatchWidgetKind: Double]
        let widgetColors: [WatchWidgetKind: CodableColor]
        let widgetFonts: [WatchWidgetKind: String]
        let widgetLetterSpacings: [WatchWidgetKind: Double]
        let widgetScaleX: [WatchWidgetKind: Double]
        let widgetScaleY: [WatchWidgetKind: Double]
        let widgetStrokeWidths: [WatchWidgetKind: Double]
        let widgetStrokeColors: [WatchWidgetKind: CodableColor]
        let timeScale: Double
    }

    @Published private var undoStack: [FaceSnapshot] = []
    var canUndo: Bool { !undoStack.isEmpty }

    private var saveCancellable: AnyCancellable?
    private var isRestoring = false

    private var saveDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("SavedDesign", isDirectory: true)
    }

    private var settingsURL: URL { saveDirectory.appendingPathComponent("settings.json") }
    private var bgImageURL: URL { saveDirectory.appendingPathComponent("background.png") }

    init() {
        try? FileManager.default.createDirectory(at: saveDirectory, withIntermediateDirectories: true)
        loadState()
        saveCancellable = objectWillChange
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                self?.saveState()
            }
    }

    func recordUndo() {
        let snap = FaceSnapshot(
            positions: positions,
            widgetScales: widgetScales,
            widgetColors: widgetColors,
            widgetFonts: widgetFonts,
            widgetLetterSpacings: widgetLetterSpacings,
            widgetScaleX: widgetScaleX,
            widgetScaleY: widgetScaleY,
            widgetStrokeWidths: widgetStrokeWidths,
            widgetStrokeColors: widgetStrokeColors,
            timeScale: timeScale
        )
        undoStack.append(snap)
        if undoStack.count > 40 {
            undoStack.removeFirst(undoStack.count - 40)
        }
    }

    func undo() {
        guard let prev = undoStack.popLast() else { return }
        positions = prev.positions
        widgetScales = prev.widgetScales
        widgetColors = prev.widgetColors
        widgetFonts = prev.widgetFonts
        widgetLetterSpacings = prev.widgetLetterSpacings
        widgetScaleX = prev.widgetScaleX
        widgetScaleY = prev.widgetScaleY
        widgetStrokeWidths = prev.widgetStrokeWidths
        widgetStrokeColors = prev.widgetStrokeColors
        timeScale = prev.timeScale
    }

    func position(for kind: WatchWidgetKind) -> CGPoint {
        positions[kind] ?? kind.defaultPosition
    }

    func setPosition(_ point: CGPoint, for kind: WatchWidgetKind) {
        let clampedX = min(max(point.x, 12), 180)
        let clampedY = min(max(point.y, 12), 478)
        positions[kind] = CGPoint(x: clampedX.rounded(), y: clampedY.rounded())
    }

    func nudge(_ kind: WatchWidgetKind, dx: CGFloat, dy: CGFloat) {
        recordUndo()
        let current = position(for: kind)
        setPosition(CGPoint(x: current.x + dx, y: current.y + dy), for: kind)
    }

    func scale(for kind: WatchWidgetKind) -> Double {
        widgetScales[kind] ?? 1.0
    }

    func setScale(_ scale: Double, for kind: WatchWidgetKind) {
        widgetScales[kind] = min(max(scale, 0.5), 3.0)
    }

    func customColor(for kind: WatchWidgetKind) -> Color? {
        widgetColors[kind]?.swiftUIColor
    }

    func resolvedColor(for kind: WatchWidgetKind) -> Color {
        if let custom = widgetColors[kind] {
            return custom.swiftUIColor
        }
        switch kind {
        case .hour, .steps, .calories, .distance, .standing, .weather:
            return .white
        case .minute:
            return showSeconds ? .white : accent
        case .seconds, .ampm, .weekday, .lunarDate, .bluetooth:
            return accent
        case .date:
            return Color.white.opacity(0.88)
        case .battery:
            return .white
        case .topBatteryArc:
            return Color(red: 0.22, green: 0.92, blue: 0.48)
        case .bottomBatteryArc:
            return Color(red: 0.16, green: 0.56, blue: 1.0)
        case .heartRate:
            return .white
        case .brandBadge:
            return Color.white.opacity(0.65)
        }
    }

    func resolvedUIColor(for kind: WatchWidgetKind) -> UIColor {
        if let custom = widgetColors[kind] {
            return custom.uiColor
        }
        return UIColor(resolvedColor(for: kind))
    }

    func setColor(_ color: Color?, for kind: WatchWidgetKind) {
        if let color {
            widgetColors[kind] = CodableColor(color: color)
        } else {
            widgetColors.removeValue(forKey: kind)
        }
    }

    func letterSpacing(for kind: WatchWidgetKind) -> Double {
        widgetLetterSpacings[kind] ?? 0.0
    }

    func setLetterSpacing(_ spacing: Double, for kind: WatchWidgetKind) {
        widgetLetterSpacings[kind] = min(max(spacing, -8.0), 16.0)
    }

    func scaleX(for kind: WatchWidgetKind) -> Double {
        widgetScaleX[kind] ?? 1.0
    }

    func setScaleX(_ val: Double, for kind: WatchWidgetKind) {
        widgetScaleX[kind] = min(max(val, 0.5), 2.0)
    }

    func scaleY(for kind: WatchWidgetKind) -> Double {
        widgetScaleY[kind] ?? 1.0
    }

    func setScaleY(_ val: Double, for kind: WatchWidgetKind) {
        widgetScaleY[kind] = min(max(val, 0.5), 2.0)
    }

    func strokeWidth(for kind: WatchWidgetKind) -> Double {
        widgetStrokeWidths[kind] ?? 0.0
    }

    func setStrokeWidth(_ width: Double, for kind: WatchWidgetKind) {
        widgetStrokeWidths[kind] = min(max(width, 0.0), 10.0)
    }

    func strokeColor(for kind: WatchWidgetKind) -> Color {
        widgetStrokeColors[kind]?.swiftUIColor ?? .black
    }

    func setStrokeColor(_ color: Color, for kind: WatchWidgetKind) {
        widgetStrokeColors[kind] = CodableColor(color: color)
    }

    func fontKey(for kind: WatchWidgetKind) -> String {
        widgetFonts[kind] ?? "system-rounded"
    }

    func setFontKey(_ key: String, for kind: WatchWidgetKind) {
        widgetFonts[kind] = key
    }

    func applyFontToAll(_ key: String) {
        for kind in WatchWidgetKind.allCases {
            widgetFonts[kind] = key
        }
    }

    func resetPositions() {
        for kind in WatchWidgetKind.allCases {
            positions[kind] = kind.defaultPosition
        }
    }

    func resetPosition(for kind: WatchWidgetKind) {
        positions[kind] = kind.defaultPosition
    }

    func resetStyle(for kind: WatchWidgetKind) {
        positions[kind] = kind.defaultPosition
        widgetScales[kind] = 1.0
        widgetLetterSpacings[kind] = 0.0
        widgetScaleX[kind] = 1.0
        widgetScaleY[kind] = 1.0
        widgetStrokeWidths[kind] = 0.0
        widgetStrokeColors.removeValue(forKey: kind)
    }

    func resetBackgroundTransform() {
        backgroundScale = 1.0
        backgroundOffsetX = 0.0
        backgroundOffsetY = 0.0
    }

    func isVisible(_ kind: WatchWidgetKind) -> Bool {
        switch kind {
        case .hour, .minute: return true
        case .seconds: return showSeconds
        case .ampm: return showAMPM
        case .weekday: return showWeekday
        case .date: return showDate
        case .lunarDate: return showLunarDate
        case .battery: return showBattery
        case .steps: return showSteps
        case .heartRate: return showHeartRate
        case .calories: return showCalories
        case .distance: return showDistance
        case .standing: return showStanding
        case .weather: return showWeather
        case .bluetooth: return showBluetooth
        case .brandBadge: return showBrandBadge
        case .topBatteryArc: return showTopBatteryArc
        case .bottomBatteryArc: return showBottomBatteryArc
        }
    }

    func saveBackgroundImage(_ image: UIImage?) {
        if let image, let png = image.pngData() {
            try? png.write(to: bgImageURL, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: bgImageURL)
        }
    }

    func saveState() {
        guard !isRestoring else { return }
        let posMap = Dictionary(uniqueKeysWithValues: positions.map { ($0.key.rawValue, [Double($0.value.x), Double($0.value.y)]) })
        let scaleMap = Dictionary(uniqueKeysWithValues: widgetScales.map { ($0.key.rawValue, $0.value) })
        let colorMap = Dictionary(uniqueKeysWithValues: widgetColors.map { ($0.key.rawValue, $0.value) })
        let fontMap = Dictionary(uniqueKeysWithValues: widgetFonts.map { ($0.key.rawValue, $0.value) })
        let spacingMap = Dictionary(uniqueKeysWithValues: widgetLetterSpacings.map { ($0.key.rawValue, $0.value) })
        let scaleXMap = Dictionary(uniqueKeysWithValues: widgetScaleX.map { ($0.key.rawValue, $0.value) })
        let scaleYMap = Dictionary(uniqueKeysWithValues: widgetScaleY.map { ($0.key.rawValue, $0.value) })
        let strokeWMap = Dictionary(uniqueKeysWithValues: widgetStrokeWidths.map { ($0.key.rawValue, $0.value) })
        let strokeCMap = Dictionary(uniqueKeysWithValues: widgetStrokeColors.map { ($0.key.rawValue, $0.value) })

        let payload = PersistedFaceDesign(
            showSeconds: showSeconds,
            showAMPM: showAMPM,
            showWeekday: showWeekday,
            showDate: showDate,
            showLunarDate: showLunarDate,
            showBattery: showBattery,
            showSteps: showSteps,
            showHeartRate: showHeartRate,
            showCalories: showCalories,
            showDistance: showDistance,
            showStanding: showStanding,
            showWeather: showWeather,
            showBluetooth: showBluetooth,
            showBrandBadge: showBrandBadge,
            showTopBatteryArc: showTopBatteryArc,
            showBottomBatteryArc: showBottomBatteryArc,
            timeScale: timeScale,
            accent: CodableColor(color: accent),
            backgroundColor: CodableColor(color: backgroundColor),
            backgroundDim: backgroundDim,
            backgroundScale: backgroundScale,
            backgroundOffsetX: backgroundOffsetX,
            backgroundOffsetY: backgroundOffsetY,
            enableLedBorder: enableLedBorder,
            ledBorderStyle: ledBorderStyle.rawValue,
            ledBorderWidth: ledBorderWidth,
            ledBorderSpeed: ledBorderSpeed,
            positions: posMap,
            widgetScales: scaleMap,
            widgetColors: colorMap,
            widgetFonts: fontMap,
            widgetLetterSpacings: spacingMap,
            widgetScaleX: scaleXMap,
            widgetScaleY: scaleYMap,
            widgetStrokeWidths: strokeWMap,
            widgetStrokeColors: strokeCMap
        )
        if let data = try? JSONEncoder().encode(payload) {
            try? data.write(to: settingsURL, options: .atomic)
        }
    }

    private func loadState() {
        isRestoring = true
        defer { isRestoring = false }

        if FileManager.default.fileExists(atPath: bgImageURL.path),
           let img = UIImage(contentsOfFile: bgImageURL.path) {
            backgroundImage = img
        }

        guard let data = try? Data(contentsOf: settingsURL),
              let saved = try? JSONDecoder().decode(PersistedFaceDesign.self, from: data) else {
            return
        }

        showSeconds = saved.showSeconds
        showAMPM = saved.showAMPM
        showWeekday = saved.showWeekday
        showDate = saved.showDate
        showLunarDate = saved.showLunarDate
        showBattery = saved.showBattery
        showSteps = saved.showSteps
        showHeartRate = saved.showHeartRate
        showCalories = saved.showCalories
        showDistance = saved.showDistance
        showStanding = saved.showStanding
        showWeather = saved.showWeather
        showBluetooth = saved.showBluetooth
        showBrandBadge = saved.showBrandBadge
        showTopBatteryArc = saved.showTopBatteryArc ?? false
        showBottomBatteryArc = saved.showBottomBatteryArc ?? false
        timeScale = saved.timeScale
        accent = saved.accent.swiftUIColor
        backgroundColor = saved.backgroundColor.swiftUIColor
        backgroundDim = saved.backgroundDim
        backgroundScale = max(1.0, saved.backgroundScale)
        backgroundOffsetX = saved.backgroundOffsetX
        backgroundOffsetY = saved.backgroundOffsetY
        enableLedBorder = saved.enableLedBorder ?? false
        if let styleRaw = saved.ledBorderStyle, let style = LedBorderStyle(rawValue: styleRaw) {
            ledBorderStyle = style
        }
        ledBorderWidth = saved.ledBorderWidth ?? 4.0
        ledBorderSpeed = saved.ledBorderSpeed ?? 1.0

        for (raw, coords) in saved.positions where coords.count == 2 {
            if let kind = WatchWidgetKind(rawValue: raw) {
                positions[kind] = CGPoint(x: coords[0], y: coords[1])
            }
        }
        for (raw, val) in saved.widgetScales {
            if let kind = WatchWidgetKind(rawValue: raw) {
                widgetScales[kind] = val
            }
        }
        for (raw, col) in saved.widgetColors {
            if let kind = WatchWidgetKind(rawValue: raw) {
                widgetColors[kind] = col
            }
        }
        for (raw, fKey) in saved.widgetFonts {
            if let kind = WatchWidgetKind(rawValue: raw) {
                widgetFonts[kind] = fKey
            }
        }
        for (raw, val) in saved.widgetLetterSpacings ?? [:] {
            if let kind = WatchWidgetKind(rawValue: raw) {
                widgetLetterSpacings[kind] = val
            }
        }
        for (raw, val) in saved.widgetScaleX ?? [:] {
            if let kind = WatchWidgetKind(rawValue: raw) {
                widgetScaleX[kind] = val
            }
        }
        for (raw, val) in saved.widgetScaleY ?? [:] {
            if let kind = WatchWidgetKind(rawValue: raw) {
                widgetScaleY[kind] = val
            }
        }
        for (raw, val) in saved.widgetStrokeWidths ?? [:] {
            if let kind = WatchWidgetKind(rawValue: raw) {
                widgetStrokeWidths[kind] = val
            }
        }
        for (raw, col) in saved.widgetStrokeColors ?? [:] {
            if let kind = WatchWidgetKind(rawValue: raw) {
                widgetStrokeColors[kind] = col
            }
        }
    }
}

struct WatchFaceStudioPanel: View {
    @ObservedObject var settings: FaceSettings
    var toolAccent: Color = Color(red: 0.35, green: 0.88, blue: 0.78)
    @ObservedObject var fontManager = CustomFontManager.shared
    let onPickFontFile: () -> Void
    let onPickBinPreview: () -> Void
    let onInstallBinData: (Data, String) -> Void

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var activeTab = 0
    @State private var nudgeStep: CGFloat = 2

    private let tabs: [(id: Int, title: String, icon: String)] = [
        (0, "Nền", "photo"),
        (1, "Mục", "checklist"),
        (2, "Vị trí", "arrow.up.and.down.and.arrow.left.and.right"),
        (3, "Font", "textformat")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Label("THIẾT KẾ MẶT ĐỒNG HỒ", systemImage: "paintbrush.pointed")
                    .font(.caption.bold())
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    onPickBinPreview()
                } label: {
                    Label("Mở .bin/.face", systemImage: "doc.viewfinder")
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
                .tint(toolAccent)
                .contentShape(Rectangle())
            }

            // Thanh 4 tab rộng toàn chiều ngang, dễ bấm trên iPhone
            HStack(spacing: 6) {
                ForEach(tabs, id: \.id) { tab in
                    Button {
                        activeTab = tab.id
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: tab.icon)
                                .font(.caption2)
                            Text(tab.title)
                                .font(.caption.bold())
                        }
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(activeTab == tab.id ? toolAccent : Color(uiColor: .tertiarySystemBackground))
                        )
                        .foregroundStyle(activeTab == tab.id ? Color.black : Color.primary)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(alignment: .top, spacing: 12) {
                // BÊN TRÁI: Chức năng thiết kế cuộn độc lập để đồng hồ bên phải luôn cố định
                ScrollView(showsIndicators: false) {
                    leftDesignerColumn
                        .padding(.bottom, 12)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .zIndex(2)

                // BÊN PHẢI: Đồng hồ Mi Band 9 xem trước cố định 1 chỗ + kéo thả vị trí
                rightWatchPreviewColumn
                    .zIndex(1)
            }
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22))
        .onChange(of: selectedPhotoItem) { newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let img = UIImage(data: data) {
                    await MainActor.run {
                        settings.importedBinPreview = nil
                        settings.backgroundImage = img
                        settings.saveBackgroundImage(img)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var leftDesignerColumn: some View {
        switch activeTab {
        case 0:
            backgroundAndStyleTab
        case 1:
            watchFunctionsTab
        case 2:
            positionAndScaleTab
        default:
            fontManagerTab
        }
    }

    private var backgroundAndStyleTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ẢNH NỀN TỪ ĐIỆN THOẠI").font(.caption2.bold()).foregroundStyle(.secondary)

            PhotosPicker(selection: $selectedPhotoItem, matching: .images, photoLibrary: .shared()) {
                Label(settings.backgroundImage == nil ? "Chọn ảnh từ iPhone" : "Đổi ảnh nền", systemImage: "photo.on.rectangle.angled")
                    .font(.caption.bold())
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .tint(settings.accent)

            if settings.backgroundImage != nil {
                HStack(spacing: 6) {
                    Button(role: .destructive) {
                        settings.backgroundImage = nil
                        settings.saveBackgroundImage(nil)
                        selectedPhotoItem = nil
                    } label: {
                        Label("Xóa ảnh", systemImage: "trash")
                            .font(.caption2.bold())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)

                    Button {
                        settings.resetBackgroundTransform()
                    } label: {
                        Label("Khớp khung", systemImage: "arrow.up.left.and.arrow.down.right")
                            .font(.caption2.bold())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text("Thu phóng nền").font(.caption2)
                        Spacer()
                        Text("\(Int(settings.backgroundScale * 100))%")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $settings.backgroundScale, in: 1.0...3.0, step: 0.05)
                        .tint(settings.accent)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text("Dịch ngang / dọc").font(.caption2)
                        Spacer()
                        Text("\(Int(settings.backgroundOffsetX)), \(Int(settings.backgroundOffsetY))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $settings.backgroundOffsetX, in: -96...96, step: 2)
                        .tint(settings.accent)
                    Slider(value: $settings.backgroundOffsetY, in: -245...245, step: 2)
                        .tint(settings.accent)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text("Làm tối ảnh").font(.caption2)
                        Spacer()
                        Text("\(Int(settings.backgroundDim * 100))%")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $settings.backgroundDim, in: 0...0.85, step: 0.05)
                        .tint(settings.accent)
                }
            } else {
                ColorPicker("Màu nền", selection: $settings.backgroundColor, supportsOpacity: false)
                    .font(.caption)
            }

            Divider()

            Text("MẶT ĐỒNG HỒ XEM TRƯỚC").font(.caption2.bold()).foregroundStyle(.secondary)
            ColorPicker("Màu nhấn mặt đồng hồ", selection: $settings.accent, supportsOpacity: false)
                .font(.caption)

            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("Cỡ giờ & phút chung").font(.caption2)
                    Spacer()
                    Text("\(Int(settings.timeScale * 100))%")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $settings.timeScale, in: 0.7...1.35, step: 0.05)
                    .tint(settings.accent)
            }

            Toggle("Nhãn MI BAND 9", isOn: $settings.showBrandBadge)
                .font(.caption)
                .tint(settings.accent)

            Divider()

            Text("VIỀN LED CHẠY RƯỢT ĐUỔI").font(.caption2.bold()).foregroundStyle(.secondary)
            Toggle("Bật viền LED RGB", isOn: $settings.enableLedBorder)
                .font(.caption)
                .tint(settings.accent)

            if settings.enableLedBorder {
                Picker("Kiểu màu LED", selection: $settings.ledBorderStyle) {
                    ForEach(LedBorderStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                .pickerStyle(.menu)
                .font(.caption)

                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text("Độ dày viền").font(.caption2)
                        Spacer()
                        Text("\(Int(settings.ledBorderWidth))px")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $settings.ledBorderWidth, in: 2...8, step: 1)
                        .tint(settings.accent)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text("Tốc độ chạy").font(.caption2)
                        Spacer()
                        Text(String(format: "%.1fx", settings.ledBorderSpeed))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $settings.ledBorderSpeed, in: 0.5...2.5, step: 0.25)
                        .tint(settings.accent)
                }
            }
        }
        .padding(10)
        .background(Color(uiColor: .tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private var watchFunctionsTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Group {
                Text("THỜI GIAN & LỊCH").font(.caption2.bold()).foregroundStyle(.secondary)
                widgetAlwaysOnRow("Giờ", kind: .hour)
                widgetAlwaysOnRow("Phút", kind: .minute)
                widgetToggleRow("Giây", kind: .seconds, isOn: $settings.showSeconds)
                widgetToggleRow("AM / PM", kind: .ampm, isOn: $settings.showAMPM)
                widgetToggleRow("Thứ", kind: .weekday, isOn: $settings.showWeekday)
                widgetToggleRow("Ngày dương", kind: .date, isOn: $settings.showDate)
                widgetToggleRow("Lịch âm (ÂL)", kind: .lunarDate, isOn: $settings.showLunarDate)
            }

            Divider()

            Group {
                Text("SỨC KHỎE & VẬN ĐỘNG").font(.caption2.bold()).foregroundStyle(.secondary)
                widgetToggleRow("Bước chân", kind: .steps, isOn: $settings.showSteps)
                widgetToggleRow("Nhịp tim", kind: .heartRate, isOn: $settings.showHeartRate)
                widgetToggleRow("Calo (kcal)", kind: .calories, isOn: $settings.showCalories)
                widgetToggleRow("Quãng đường", kind: .distance, isOn: $settings.showDistance)
                widgetToggleRow("Giờ đứng", kind: .standing, isOn: $settings.showStanding)
            }

            Divider()

            Group {
                Text("HỆ THỐNG & TIỆN ÍCH").font(.caption2.bold()).foregroundStyle(.secondary)
                widgetToggleRow("Pin (%)", kind: .battery, isOn: $settings.showBattery)
                widgetToggleRow("Cung pin (trên)", kind: .topBatteryArc, isOn: $settings.showTopBatteryArc)
                widgetToggleRow("Cung pin (dưới)", kind: .bottomBatteryArc, isOn: $settings.showBottomBatteryArc)
                widgetToggleRow("Thời tiết", kind: .weather, isOn: $settings.showWeather)
                widgetToggleRow("Bluetooth", kind: .bluetooth, isOn: $settings.showBluetooth)
            }
        }
        .padding(10)
        .background(Color(uiColor: .tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private func widgetAlwaysOnRow(_ title: String, kind: WatchWidgetKind) -> some View {
        Button {
            settings.selectedWidget = kind
        } label: {
            HStack(spacing: 6) {
                Image(systemName: kind.systemImage)
                    .font(.caption2)
                    .foregroundStyle(settings.selectedWidget == kind ? settings.accent : .secondary)
                    .frame(width: 16)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(settings.selectedWidget == kind ? settings.accent : .primary)
                Spacer()
                Text("Luôn bật")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func widgetToggleRow(_ title: String, kind: WatchWidgetKind, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 6) {
                Image(systemName: kind.systemImage)
                    .font(.caption2)
                    .foregroundStyle(settings.selectedWidget == kind ? settings.accent : .secondary)
                    .frame(width: 16)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
        }
        .tint(settings.accent)
        .onChange(of: isOn.wrappedValue) { enabled in
            if enabled {
                settings.selectedWidget = kind
            }
        }
    }

    private var positionAndScaleTab: some View {
        let kind = settings.selectedWidget
        let currentPos = settings.position(for: kind)
        let currentScale = settings.scale(for: kind)

        return VStack(alignment: .leading, spacing: 10) {
            Text("CHỌN MỤC ĐỂ CHỈNH").font(.caption2.bold()).foregroundStyle(.secondary)

            widgetSelectorMenu

            // D-pad mũi tên Lên / Xuống / Trái / Phải
            VStack(spacing: 6) {
                HStack {
                    Text("Di chuyển").font(.caption2.bold()).foregroundStyle(.secondary)
                    Spacer()
                    Picker("Bước", selection: $nudgeStep) {
                        Text("1px").tag(CGFloat(1))
                        Text("2px").tag(CGFloat(2))
                        Text("5px").tag(CGFloat(5))
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 108)
                    .controlSize(.mini)
                }

                VStack(spacing: 4) {
                    Button {
                        settings.nudge(kind, dx: 0, dy: -nudgeStep)
                    } label: {
                        Image(systemName: "arrow.up")
                            .frame(width: 42, height: 28)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    HStack(spacing: 10) {
                        Button {
                            settings.nudge(kind, dx: -nudgeStep, dy: 0)
                        } label: {
                            Image(systemName: "arrow.left")
                                .frame(width: 42, height: 28)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Text("\(Int(currentPos.x)),\(Int(currentPos.y))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 42)

                        Button {
                            settings.nudge(kind, dx: nudgeStep, dy: 0)
                        } label: {
                            Image(systemName: "arrow.right")
                                .frame(width: 42, height: 28)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Button {
                        settings.nudge(kind, dx: 0, dy: nudgeStep)
                    } label: {
                        Image(systemName: "arrow.down")
                            .frame(width: 42, height: 28)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .frame(maxWidth: .infinity)
            }

            Divider()

            // Thu phóng từng chức năng
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Thu phóng mục").font(.caption2)
                    Spacer()
                    Text("\(Int(currentScale * 100))%")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: Binding(
                        get: { settings.scale(for: kind) },
                        set: { settings.setScale($0, for: kind) }
                    ),
                    in: 0.5...3.0,
                    step: 0.05
                )
                .tint(settings.accent)
            }

            // Khoảng cách chữ, Cao / Thấp, Dài / Ngắn
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Khoảng cách chữ").font(.caption2)
                    Spacer()
                    Text("\(settings.letterSpacing(for: kind), specifier: "%.1f")px")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: Binding(
                        get: { settings.letterSpacing(for: kind) },
                        set: { settings.setLetterSpacing($0, for: kind) }
                    ),
                    in: -8.0...16.0,
                    step: 0.5
                )
                .tint(settings.accent)

                HStack {
                    Text("Cao / Thấp").font(.caption2)
                    Spacer()
                    Text("\(Int(settings.scaleY(for: kind) * 100))%")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: Binding(
                        get: { settings.scaleY(for: kind) },
                        set: { settings.setScaleY($0, for: kind) }
                    ),
                    in: 0.5...2.0,
                    step: 0.05
                )
                .tint(settings.accent)

                HStack {
                    Text("Dài / Ngắn").font(.caption2)
                    Spacer()
                    Text("\(Int(settings.scaleX(for: kind) * 100))%")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: Binding(
                        get: { settings.scaleX(for: kind) },
                        set: { settings.setScaleX($0, for: kind) }
                    ),
                    in: 0.5...2.0,
                    step: 0.05
                )
                .tint(settings.accent)
            }

            Divider()

            // Đổi màu từng chức năng
            HStack {
                ColorPicker(
                    "Màu mục",
                    selection: Binding(
                        get: { settings.resolvedColor(for: kind) },
                        set: { settings.setColor($0, for: kind) }
                    ),
                    supportsOpacity: false
                )
                .font(.caption)

                if settings.customColor(for: kind) != nil {
                    Button("Mặc định") {
                        settings.setColor(nil, for: kind)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }

            // Viền chữ & màu viền
            VStack(alignment: .leading, spacing: 4) {
                Toggle(
                    "Viền chữ",
                    isOn: Binding(
                        get: { settings.strokeWidth(for: kind) > 0 },
                        set: { enabled in
                            settings.setStrokeWidth(enabled ? max(1.5, settings.strokeWidth(for: kind)) : 0.0, for: kind)
                        }
                    )
                )
                .font(.caption)
                .tint(settings.accent)

                if settings.strokeWidth(for: kind) > 0 {
                    ColorPicker(
                        "Màu viền",
                        selection: Binding(
                            get: { settings.strokeColor(for: kind) },
                            set: { settings.setStrokeColor($0, for: kind) }
                        ),
                        supportsOpacity: false
                    )
                    .font(.caption)

                    HStack {
                        Text("Độ dày viền").font(.caption2)
                        Spacer()
                        Text("\(settings.strokeWidth(for: kind), specifier: "%.1f")px")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(
                        value: Binding(
                            get: { settings.strokeWidth(for: kind) },
                            set: { settings.setStrokeWidth($0, for: kind) }
                        ),
                        in: 0.5...10.0,
                        step: 0.5
                    )
                    .tint(settings.accent)
                }
            }

            HStack(spacing: 6) {
                Button("Đặt lại mục") {
                    settings.resetStyle(for: kind)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Button("Đặt lại hết") {
                    settings.resetPositions()
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
        }
        .padding(10)
        .background(Color(uiColor: .tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private var fontManagerTab: some View {
        let kind = settings.selectedWidget
        let activeFontKey = settings.fontKey(for: kind)

        return VStack(alignment: .leading, spacing: 10) {
            Text("CHỌN MỤC ĐỂ ĐỔI FONT").font(.caption2.bold()).foregroundStyle(.secondary)
            widgetSelectorMenu

            Button {
                onPickFontFile()
            } label: {
                Label("Thêm font (.ttf / .otf)", systemImage: "textformat.alt")
                    .font(.caption.bold())
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .tint(settings.accent)

            Button("Áp dụng cho tất cả mục") {
                settings.applyFontToAll(activeFontKey)
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
            .frame(maxWidth: .infinity)

            Divider()

            Text("DANH SÁCH FONT (\(fontManager.allOptions.count))")
                .font(.caption2.bold())
                .foregroundStyle(.secondary)

            ForEach(fontManager.allOptions) { option in
                HStack(spacing: 6) {
                    Button {
                        settings.setFontKey(option.id, for: kind)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: activeFontKey == option.id ? "checkmark.circle.fill" : "circle")
                                .font(.caption)
                                .foregroundStyle(activeFontKey == option.id ? settings.accent : .secondary)
                            Text(option.displayName)
                                .font(CustomFontManager.swiftUIFont(for: option.id, size: 12, weight: .medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if option.isCustom {
                        Button(role: .destructive) {
                            fontManager.deleteFont(option)
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption2)
                                .padding(4)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.red)
                    }
                }
            }
        }
        .padding(10)
        .background(Color(uiColor: .tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private var widgetSelectorMenu: some View {
        Menu {
            ForEach(WatchWidgetKind.allCases.filter { settings.isVisible($0) }) { item in
                Button {
                    settings.selectedWidget = item
                } label: {
                    Label(item.displayName, systemImage: item.systemImage)
                }
            }
        } label: {
            HStack {
                Image(systemName: settings.selectedWidget.systemImage)
                Text(settings.selectedWidget.shortLabel)
                    .lineLimit(1)
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2)
            }
            .font(.caption.bold())
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
    }

    private var rightWatchPreviewColumn: some View {
        let selectedPos = settings.position(for: settings.selectedWidget)
        let previewW: CGFloat = 156
        let previewH: CGFloat = 398
        let screenCornerRadius: CGFloat = previewW / 2
        let bezelCornerRadius: CGFloat = (previewW + 14) / 2
        return VStack(spacing: 6) {
            ZStack {
                if let binFace = settings.importedBinPreview {
                    Image(uiImage: binFace.previewImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: previewW, height: previewH)
                        .clipShape(RoundedRectangle(cornerRadius: screenCornerRadius, style: .continuous))
                } else {
                    InteractiveWatchFacePreview(settings: settings)
                        .frame(width: previewW, height: previewH)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: screenCornerRadius, style: .continuous)
                    .stroke(Color.white.opacity(0.14), lineWidth: 0.8)
            )
            .padding(7)
            .background(
                RoundedRectangle(cornerRadius: bezelCornerRadius, style: .continuous)
                    .fill(Color(white: 0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: bezelCornerRadius, style: .continuous)
                    .stroke(Color.white.opacity(0.24), lineWidth: 1.2)
            )
            .shadow(color: .black.opacity(0.45), radius: 10, y: 5)

            if let binFace = settings.importedBinPreview {
                VStack(spacing: 3) {
                    Text(binFace.title)
                        .font(.caption2.bold())
                        .foregroundStyle(settings.accent)
                        .lineLimit(1)
                    Text("ID: \(binFace.faceId)")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 4) {
                        Button("Cài") {
                            onInstallBinData(binFace.rawData, binFace.fileName)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.mini)
                        .tint(settings.accent)

                        Button("Thoát") {
                            settings.importedBinPreview = nil
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }
            } else {
                VStack(spacing: 2) {
                    Text(settings.selectedWidget.shortLabel)
                        .font(.caption2.bold())
                        .foregroundStyle(settings.accent)
                    Text("X:\(Int(selectedPos.x)) Y:\(Int(selectedPos.y))")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 6) {
                    Button {
                        settings.isDragLocked.toggle()
                    } label: {
                        Image(systemName: settings.isDragLocked ? "lock.fill" : "hand.draw")
                            .font(.caption2)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .tint(settings.isDragLocked ? .orange : settings.accent)

                    Button {
                        settings.undo()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.caption2)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .disabled(!settings.canUndo)
                }
            }
        }
        .frame(width: 174)
        .clipped()
        .contentShape(Rectangle())
    }
}

private struct SelectedWidgetFrameKey: PreferenceKey {
    static var defaultValue: CGRect? = nil
    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        value = nextValue() ?? value
    }
}

struct InteractiveWatchFacePreview: View {
    @ObservedObject var settings: FaceSettings
    @State private var dragStartPositions: [WatchWidgetKind: CGPoint] = [:]
    @State private var dragStartScales: [WatchWidgetKind: Double] = [:]
    @State private var activeDragKind: WatchWidgetKind?
    @State private var selectedFrame: CGRect?

    private let screenWidth: CGFloat = 156
    private let screenHeight: CGFloat = 398

    private var scale: CGFloat { screenWidth / 192.0 }
    private var fontScale: CGFloat { screenWidth / 132.0 }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let date = timeline.date
            ZStack {
                // Nền đồng hồ (màu hoặc ảnh từ iPhone có thu phóng & dịch chuyển)
                if let bgImage = settings.backgroundImage {
                    Image(uiImage: bgImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: screenWidth, height: screenHeight)
                        .scaleEffect(settings.backgroundScale)
                        .offset(
                            x: settings.backgroundOffsetX * scale,
                            y: settings.backgroundOffsetY * scale
                        )
                        .frame(width: screenWidth, height: screenHeight)
                        .clipped()
                        .contentShape(Rectangle())
                        .overlay(Color.black.opacity(settings.backgroundDim))
                } else {
                    settings.backgroundColor
                }

                // Khung cung pin trên & dưới bám sát viền cong màn hình thực tế
                if settings.showTopBatteryArc {
                    let arcW = screenWidth - 14 * scale
                    let strokeW = 7.5 * scale
                    let color = settings.resolvedColor(for: .topBatteryArc)
                    ZStack {
                        Circle()
                            .trim(from: 0.54, to: 0.96)
                            .stroke(Color.white.opacity(0.22), style: StrokeStyle(lineWidth: strokeW, lineCap: .round))
                        Circle()
                            .trim(from: 0.54, to: 0.54 + (0.96 - 0.54) * 0.86)
                            .stroke(color, style: StrokeStyle(lineWidth: strokeW, lineCap: .round))
                    }
                    .frame(width: arcW, height: arcW)
                    .position(x: screenWidth / 2, y: screenWidth / 2)
                    .onTapGesture { settings.selectedWidget = .topBatteryArc }
                }

                if settings.showBottomBatteryArc {
                    let arcW = screenWidth - 14 * scale
                    let strokeW = 7.5 * scale
                    let color = settings.resolvedColor(for: .bottomBatteryArc)
                    ZStack {
                        Circle()
                            .trim(from: 0.04, to: 0.46)
                            .stroke(Color.white.opacity(0.22), style: StrokeStyle(lineWidth: strokeW, lineCap: .round))
                        Circle()
                            .trim(from: 0.46 - (0.46 - 0.04) * 0.86, to: 0.46)
                            .stroke(color, style: StrokeStyle(lineWidth: strokeW, lineCap: .round))
                    }
                    .frame(width: arcW, height: arcW)
                    .position(x: screenWidth / 2, y: screenHeight - screenWidth / 2)
                    .onTapGesture { settings.selectedWidget = .bottomBatteryArc }
                }

                // Viền LED chạy rượt đuổi (xem trước trực tiếp)
                if settings.enableLedBorder {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { animTimeline in
                        let angleDeg = (animTimeline.date.timeIntervalSinceReferenceDate * 180.0 * settings.ledBorderSpeed)
                            .truncatingRemainder(dividingBy: 360.0)
                        let strokeW = CGFloat(settings.ledBorderWidth) * scale
                        RoundedRectangle(cornerRadius: screenWidth / 2, style: .continuous)
                            .inset(by: strokeW / 2)
                            .stroke(
                                AngularGradient(
                                    colors: settings.ledBorderStyle.swiftUIColors,
                                    center: .center,
                                    angle: .degrees(angleDeg)
                                ),
                                lineWidth: strokeW
                            )
                            .shadow(color: settings.ledBorderStyle.swiftUIColors.first?.opacity(0.6) ?? .clear, radius: 2)
                    }
                    .allowsHitTesting(false)
                }

                // Các thành phần kéo thả, thu phóng, khoảng cách, kéo dãn, viền chữ, đổi màu, đổi font
                draggableWidget(.bluetooth) { color, fKey, wScale, _ in
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(CustomFontManager.swiftUIFont(for: fKey, size: 8 * fontScale * wScale, weight: .semibold))
                        .foregroundStyle(color)
                }

                draggableWidget(.battery) { color, fKey, wScale, spacing in
                    Text("86%")
                        .font(CustomFontManager.swiftUIFont(for: fKey, size: 8.5 * fontScale * wScale, weight: .semibold))
                        .monospacedDigit()
                        .kerning(spacing)
                        .foregroundStyle(color)
                }

                draggableWidget(.weekday) { color, fKey, wScale, spacing in
                    let wdIndex = Calendar.current.component(.weekday, from: date) // 1 = CN, 2 = Thứ hai...
                    let vnWeekdays = ["Chủ nhật", "Thứ hai", "Thứ ba", "Thứ tư", "Thứ năm", "Thứ sáu", "Thứ bảy"]
                    let wdText = vnWeekdays[(wdIndex - 1) % 7]
                    Text(wdText)
                        .font(CustomFontManager.swiftUIFont(for: fKey, size: 8.5 * fontScale * wScale, weight: .semibold))
                        .kerning(spacing)
                        .foregroundStyle(color)
                }

                draggableWidget(.hour) { color, fKey, wScale, spacing in
                    Text(date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted))))
                        .font(CustomFontManager.swiftUIFont(for: fKey, size: 32 * fontScale * settings.timeScale * wScale, weight: .light))
                        .monospacedDigit()
                        .kerning(spacing)
                        .foregroundStyle(color)
                }

                draggableWidget(.ampm) { color, fKey, wScale, spacing in
                    let hour = Calendar.current.component(.hour, from: date)
                    Text(hour < 12 ? "AM" : "PM")
                        .font(CustomFontManager.swiftUIFont(for: fKey, size: 7.5 * fontScale * wScale, weight: .bold))
                        .kerning(spacing)
                        .foregroundStyle(color)
                }

                draggableWidget(.minute) { color, fKey, wScale, spacing in
                    Text(date.formatted(.dateTime.minute(.twoDigits)))
                        .font(CustomFontManager.swiftUIFont(for: fKey, size: 32 * fontScale * settings.timeScale * wScale, weight: .light))
                        .monospacedDigit()
                        .kerning(spacing)
                        .foregroundStyle(color)
                }

                draggableWidget(.seconds) { color, fKey, wScale, spacing in
                    Text(date.formatted(.dateTime.second(.twoDigits)))
                        .font(CustomFontManager.swiftUIFont(for: fKey, size: 12 * fontScale * wScale, weight: .medium))
                        .monospacedDigit()
                        .kerning(spacing)
                        .foregroundStyle(color)
                }

                draggableWidget(.date) { color, fKey, wScale, spacing in
                    let comps = Calendar.current.dateComponents([.day, .month], from: date)
                    let dateStr = String(format: "%02d/%02d", comps.day ?? 1, comps.month ?? 1)
                    Text(dateStr)
                        .font(CustomFontManager.swiftUIFont(for: fKey, size: 9.5 * fontScale * wScale, weight: .medium))
                        .monospacedDigit()
                        .kerning(spacing)
                        .foregroundStyle(color)
                }

                draggableWidget(.lunarDate) { color, fKey, wScale, spacing in
                    Text(VietnameseLunarCalendar.shortString(for: date))
                        .font(CustomFontManager.swiftUIFont(for: fKey, size: 8.5 * fontScale * wScale, weight: .semibold))
                        .kerning(spacing)
                        .foregroundStyle(color)
                }

                draggableWidget(.steps) { color, fKey, wScale, spacing in
                    HStack(spacing: 2) {
                        Image(systemName: "figure.walk")
                            .font(.system(size: 7.5 * fontScale * wScale))
                            .foregroundStyle(settings.accent)
                        Text("6842")
                            .font(CustomFontManager.swiftUIFont(for: fKey, size: 8.5 * fontScale * wScale, weight: .semibold))
                            .monospacedDigit()
                            .kerning(spacing)
                            .foregroundStyle(color)
                    }
                }

                draggableWidget(.heartRate) { color, fKey, wScale, spacing in
                    HStack(spacing: 2) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 7.5 * fontScale * wScale))
                            .foregroundStyle(.red)
                        Text("74")
                            .font(CustomFontManager.swiftUIFont(for: fKey, size: 8.5 * fontScale * wScale, weight: .semibold))
                            .monospacedDigit()
                            .kerning(spacing)
                            .foregroundStyle(color)
                    }
                }

                draggableWidget(.calories) { color, fKey, wScale, spacing in
                    HStack(spacing: 2) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 7.5 * fontScale * wScale))
                            .foregroundStyle(.orange)
                        Text("248")
                            .font(CustomFontManager.swiftUIFont(for: fKey, size: 8.5 * fontScale * wScale, weight: .semibold))
                            .monospacedDigit()
                            .kerning(spacing)
                            .foregroundStyle(color)
                    }
                }

                draggableWidget(.distance) { color, fKey, wScale, spacing in
                    HStack(spacing: 2) {
                        Image(systemName: "location.north.line")
                            .font(.system(size: 7.5 * fontScale * wScale))
                            .foregroundStyle(.cyan)
                        Text("4.6km")
                            .font(CustomFontManager.swiftUIFont(for: fKey, size: 8 * fontScale * wScale, weight: .semibold))
                            .monospacedDigit()
                            .kerning(spacing)
                            .foregroundStyle(color)
                    }
                }

                draggableWidget(.standing) { color, fKey, wScale, spacing in
                    HStack(spacing: 2) {
                        Image(systemName: "figure.stand")
                            .font(.system(size: 7.5 * fontScale * wScale))
                            .foregroundStyle(.yellow)
                        Text("8/12")
                            .font(CustomFontManager.swiftUIFont(for: fKey, size: 8.5 * fontScale * wScale, weight: .semibold))
                            .monospacedDigit()
                            .kerning(spacing)
                            .foregroundStyle(color)
                    }
                }

                draggableWidget(.weather) { color, fKey, wScale, spacing in
                    HStack(spacing: 2) {
                        Image(systemName: "cloud.sun.fill")
                            .font(.system(size: 7.5 * fontScale * wScale))
                            .foregroundStyle(.yellow)
                        Text("28°")
                            .font(CustomFontManager.swiftUIFont(for: fKey, size: 8.5 * fontScale * wScale, weight: .semibold))
                            .monospacedDigit()
                            .kerning(spacing)
                            .foregroundStyle(color)
                    }
                }

                draggableWidget(.brandBadge) { color, fKey, wScale, spacing in
                    HStack(spacing: 3) {
                        Circle().fill(settings.accent).frame(width: 3.5 * fontScale * wScale, height: 3.5 * fontScale * wScale)
                        Text("MI BAND 9")
                            .font(CustomFontManager.swiftUIFont(for: fKey, size: 5.5 * fontScale * wScale, weight: .semibold))
                            .tracking(1.2 + spacing)
                            .foregroundStyle(color)
                    }
                }

                // Đường dẫn hướng khi đang kéo: đỏ = vị trí hiện tại, xanh = canh giữa ngang/dọc
                if let draggingKind = activeDragKind {
                    let pos = settings.position(for: draggingKind)
                    let px = pos.x * scale
                    let py = pos.y * scale
                    let isCenteredX = abs(pos.x - 96) <= 3
                    let isCenteredY = abs(pos.y - 245) <= 3

                    Rectangle()
                        .fill(Color.red.opacity(0.85))
                        .frame(width: 1, height: screenHeight)
                        .position(x: px, y: screenHeight / 2)
                        .allowsHitTesting(false)

                    Rectangle()
                        .fill(Color.red.opacity(0.85))
                        .frame(width: screenWidth, height: 1)
                        .position(x: screenWidth / 2, y: py)
                        .allowsHitTesting(false)

                    if isCenteredX {
                        Rectangle()
                            .fill(Color.green.opacity(0.95))
                            .frame(width: 1.5, height: screenHeight)
                            .position(x: screenWidth / 2, y: screenHeight / 2)
                            .allowsHitTesting(false)
                    }

                    if isCenteredY {
                        Rectangle()
                            .fill(Color.green.opacity(0.95))
                            .frame(width: screenWidth, height: 1.5)
                            .position(x: screenWidth / 2, y: screenHeight / 2)
                            .allowsHitTesting(false)
                    }
                }

                // Nút kéo phóng to/thu nhỏ đặt ở layer riêng trên cùng để không bị gesture di chuyển chặn
                if !settings.isDragLocked, let frame = selectedFrame {
                    let kind = settings.selectedWidget
                    Circle()
                        .fill(Color.white)
                        .frame(width: 14, height: 14)
                        .overlay(Circle().stroke(settings.accent, lineWidth: 2))
                        .shadow(color: .black.opacity(0.4), radius: 2)
                        .frame(width: 32, height: 32)
                        .contentShape(Circle())
                        .position(x: frame.minX, y: frame.maxY)
                        .highPriorityGesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    if dragStartScales[kind] == nil {
                                        settings.recordUndo()
                                        dragStartScales[kind] = settings.scale(for: kind)
                                    }
                                    let base = dragStartScales[kind] ?? 1.0
                                    let delta = (-value.translation.width + value.translation.height) / 50.0
                                    settings.setScale(base + Double(delta), for: kind)
                                }
                                .onEnded { _ in
                                    dragStartScales[kind] = nil
                                }
                        )
                }
            }
            .coordinateSpace(name: "watchPreview")
            .onPreferenceChange(SelectedWidgetFrameKey.self) { frame in
                selectedFrame = frame
            }
            .frame(width: screenWidth, height: screenHeight)
            .clipShape(RoundedRectangle(cornerRadius: screenWidth / 2, style: .continuous))
        }
    }

    @ViewBuilder
    private func draggableWidget<Content: View>(
        _ kind: WatchWidgetKind,
        @ViewBuilder content: (Color, String, CGFloat, CGFloat) -> Content
    ) -> some View {
        if settings.isVisible(kind) {
            let pos = settings.position(for: kind)
            let isSelected = settings.selectedWidget == kind
            let color = settings.resolvedColor(for: kind)
            let fKey = settings.fontKey(for: kind)
            let wScale = CGFloat(settings.scale(for: kind))
            let spacing = CGFloat(settings.letterSpacing(for: kind)) * scale
            let sx = CGFloat(settings.scaleX(for: kind))
            let sy = CGFloat(settings.scaleY(for: kind))
            let strokeW = CGFloat(settings.strokeWidth(for: kind)) * scale
            let strokeColor = settings.strokeColor(for: kind)

            ZStack {
                if strokeW > 0.05 {
                    let strokeView = content(strokeColor, fKey, wScale, spacing)
                    let r = strokeW
                    let d = r * 0.7071
                    strokeView.offset(x: r, y: 0)
                    strokeView.offset(x: -r, y: 0)
                    strokeView.offset(x: 0, y: r)
                    strokeView.offset(x: 0, y: -r)
                    strokeView.offset(x: d, y: d)
                    strokeView.offset(x: -d, y: d)
                    strokeView.offset(x: d, y: -d)
                    strokeView.offset(x: -d, y: -d)
                    if strokeW > 2.0 {
                        let a = r * 0.9239
                        let b = r * 0.3827
                        strokeView.offset(x: a, y: b)
                        strokeView.offset(x: a, y: -b)
                        strokeView.offset(x: -a, y: b)
                        strokeView.offset(x: -a, y: -b)
                        strokeView.offset(x: b, y: a)
                        strokeView.offset(x: -b, y: a)
                        strokeView.offset(x: b, y: -a)
                        strokeView.offset(x: -b, y: -a)
                    }
                }
                content(color, fKey, wScale, spacing)
            }
            .scaleEffect(x: sx, y: sy)
            .padding(.horizontal, 3)
            .padding(.vertical, 1.5)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(
                        isSelected ? settings.accent : Color.clear,
                        style: StrokeStyle(lineWidth: 1.0, dash: [3, 2])
                    )
            )
            .background(
                GeometryReader { geo in
                    Color.clear.preference(
                        key: SelectedWidgetFrameKey.self,
                        value: isSelected ? geo.frame(in: .named("watchPreview")) : nil
                    )
                }
            )
            .contentShape(Rectangle())
            .position(x: pos.x * scale, y: pos.y * scale)
            .onTapGesture {
                settings.selectedWidget = kind
            }
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard !settings.isDragLocked else { return }
                        settings.selectedWidget = kind
                        activeDragKind = kind
                        if dragStartPositions[kind] == nil {
                            settings.recordUndo()
                            dragStartPositions[kind] = pos
                        }
                        let start = dragStartPositions[kind] ?? pos
                        let next = CGPoint(
                            x: start.x + value.translation.width / scale,
                            y: start.y + value.translation.height / scale
                        )
                        settings.setPosition(next, for: kind)
                    }
                    .onEnded { _ in
                        dragStartPositions[kind] = nil
                        activeDragKind = nil
                    }
            )
        }
    }
}
