import SwiftUI
import PhotosUI
import UIKit

enum WatchWidgetKind: String, CaseIterable, Identifiable {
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
        }
    }

    var defaultPosition: CGPoint {
        switch self {
        case .bluetooth: return CGPoint(x: 34, y: 34)
        case .battery: return CGPoint(x: 138, y: 34)
        case .weekday: return CGPoint(x: 96, y: 76)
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
        case .standing: return CGPoint(x: 52, y: 426)
        case .weather: return CGPoint(x: 140, y: 426)
        case .brandBadge: return CGPoint(x: 96, y: 462)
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
        let comps = calendar.dateComponents([.day, .month, .isLeapMonth], from: date)
        let day = comps.day ?? 1
        let month = comps.month ?? 1
        let leap = (comps.isLeapMonth ?? false) ? "*" : ""
        return "\(day)/\(month)\(leap) ÂL"
    }

    static func detailString(for date: Date = Date()) -> String {
        let comps = calendar.dateComponents([.day, .month, .isLeapMonth], from: date)
        let day = comps.day ?? 1
        let month = comps.month ?? 1
        let leap = (comps.isLeapMonth ?? false) ? " nhuận" : ""
        return "Âm lịch: \(day) tháng \(month)\(leap)"
    }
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

    // Giao diện & Ảnh nền
    @Published var timeScale = 1.0
    @Published var accent = Color(red: 0.35, green: 0.88, blue: 0.78)
    @Published var backgroundColor = Color.black
    @Published var backgroundImage: UIImage?
    @Published var backgroundDim = 0.35

    // Chỉnh sửa vị trí trực tiếp trên mặt đồng hồ
    @Published var selectedWidget: WatchWidgetKind = .hour
    @Published var isDragLocked = false
    @Published var positions: [WatchWidgetKind: CGPoint] = Dictionary(
        uniqueKeysWithValues: WatchWidgetKind.allCases.map { ($0, $0.defaultPosition) }
    )

    func position(for kind: WatchWidgetKind) -> CGPoint {
        positions[kind] ?? kind.defaultPosition
    }

    func setPosition(_ point: CGPoint, for kind: WatchWidgetKind) {
        let clampedX = min(max(point.x, 18), 174)
        let clampedY = min(max(point.y, 18), 472)
        positions[kind] = CGPoint(x: clampedX.rounded(), y: clampedY.rounded())
    }

    func resetPositions() {
        for kind in WatchWidgetKind.allCases {
            positions[kind] = kind.defaultPosition
        }
    }

    func resetPosition(for kind: WatchWidgetKind) {
        positions[kind] = kind.defaultPosition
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
        }
    }
}

struct WatchFaceStudioPanel: View {
    @ObservedObject var settings: FaceSettings
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var activeTab = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("THIẾT KẾ MẶT ĐỒNG HỒ", systemImage: "paintbrush.pointed")
                    .font(.caption.bold())
                    .tracking(1)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("192 × 490")
                    .font(.caption2.monospacedDigit().bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color(uiColor: .tertiarySystemBackground), in: Capsule())
                    .foregroundStyle(.secondary)
            }

            HStack(alignment: .top, spacing: 12) {
                // BÊN TRÁI: Chức năng thiết kế mặt đồng hồ
                leftDesignerColumn
                    .frame(maxWidth: .infinity, alignment: .topLeading)

                // BÊN PHẢI: Đồng hồ Mi Band 9 xem trước thu nhỏ đúng tỷ lệ + kéo thả vị trí
                rightWatchPreviewColumn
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
                        settings.backgroundImage = img
                    }
                }
            }
        }
    }

    private var leftDesignerColumn: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Tab", selection: $activeTab) {
                Text("Nền").tag(0)
                Text("Tính năng").tag(1)
                Text("Vị trí").tag(2)
            }
            .pickerStyle(.segmented)
            .controlSize(.small)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 10) {
                    if activeTab == 0 {
                        backgroundAndStyleTab
                    } else if activeTab == 1 {
                        watchFunctionsTab
                    } else {
                        positionEditorTab
                    }
                }
                .padding(.trailing, 2)
            }
            .frame(height: 318)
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
                Button(role: .destructive) {
                    settings.backgroundImage = nil
                    selectedPhotoItem = nil
                } label: {
                    Label("Xóa ảnh nền", systemImage: "trash")
                        .font(.caption2.bold())
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text("Làm tối ảnh").font(.caption2)
                        Spacer()
                        Text("\(Int(settings.backgroundDim * 100))%")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $settings.backgroundDim, in: 0...0.8, step: 0.05)
                        .tint(settings.accent)
                }
            } else {
                ColorPicker("Màu nền", selection: $settings.backgroundColor, supportsOpacity: false)
                    .font(.caption)
            }

            Divider()

            Text("KIỂU CHỮ & MÀU SẮC").font(.caption2.bold()).foregroundStyle(.secondary)
            ColorPicker("Màu nhấn", selection: $settings.accent, supportsOpacity: false)
                .font(.caption)

            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("Cỡ chữ giờ").font(.caption2)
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
                .toggleStyle(.switch)
                .controlSize(.mini)
        }
        .padding(10)
        .background(Color(uiColor: .tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private var watchFunctionsTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Group {
                Text("THỜI GIAN & LỊCH").font(.caption2.bold()).foregroundStyle(.secondary)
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
                widgetToggleRow("Thời tiết", kind: .weather, isOn: $settings.showWeather)
                widgetToggleRow("Bluetooth", kind: .bluetooth, isOn: $settings.showBluetooth)
            }
        }
        .padding(10)
        .background(Color(uiColor: .tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private func widgetToggleRow(_ title: String, kind: WatchWidgetKind, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 6) {
            Button {
                settings.selectedWidget = kind
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: kind.systemImage)
                        .font(.caption2)
                        .foregroundStyle(settings.selectedWidget == kind ? settings.accent : .secondary)
                        .frame(width: 14)
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            Toggle("", isOn: isOn)
                .labelsHidden()
                .controlSize(.mini)
                .tint(settings.accent)
                .onChange(of: isOn.wrappedValue) { enabled in
                    if enabled {
                        settings.selectedWidget = kind
                    }
                }
        }
    }

    private var positionEditorTab: some View {
        let currentPos = settings.position(for: settings.selectedWidget)
        return VStack(alignment: .leading, spacing: 10) {
            Text("CHỈNH VỊ TRÍ PHẦN TỬ").font(.caption2.bold()).foregroundStyle(.secondary)

            Text("Chạm & kéo trực tiếp từng phần trên mặt đồng hồ bên phải để đổi vị trí.")
                .font(.caption2)
                .foregroundStyle(.secondary)

            Menu {
                ForEach(WatchWidgetKind.allCases.filter { settings.isVisible($0) }) { kind in
                    Button {
                        settings.selectedWidget = kind
                    } label: {
                        Label(kind.displayName, systemImage: kind.systemImage)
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
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Trục X").font(.caption2)
                    Spacer()
                    Text("\(Int(currentPos.x)) / 192")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: Binding(
                        get: { Double(settings.position(for: settings.selectedWidget).x) },
                        set: { newX in
                            let old = settings.position(for: settings.selectedWidget)
                            settings.setPosition(CGPoint(x: newX, y: old.y), for: settings.selectedWidget)
                        }
                    ),
                    in: 18...174,
                    step: 1
                )
                .tint(settings.accent)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Trục Y").font(.caption2)
                    Spacer()
                    Text("\(Int(currentPos.y)) / 490")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: Binding(
                        get: { Double(settings.position(for: settings.selectedWidget).y) },
                        set: { newY in
                            let old = settings.position(for: settings.selectedWidget)
                            settings.setPosition(CGPoint(x: old.x, y: newY), for: settings.selectedWidget)
                        }
                    ),
                    in: 18...472,
                    step: 1
                )
                .tint(settings.accent)
            }

            Toggle("Khóa kéo trên đồng hồ", isOn: $settings.isDragLocked)
                .font(.caption2)
                .toggleStyle(.switch)
                .controlSize(.mini)

            HStack(spacing: 6) {
                Button("Đặt lại mục này") {
                    settings.resetPosition(for: settings.selectedWidget)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Button("Mặc định tất cả") {
                    settings.resetPositions()
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
        }
        .padding(10)
        .background(Color(uiColor: .tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private var rightWatchPreviewColumn: some View {
        let selectedPos = settings.position(for: settings.selectedWidget)
        return VStack(spacing: 6) {
            // Kích thước thật thu nhỏ đúng tỷ lệ Mi Band 9 (192:490 -> 114x291 pt)
            InteractiveWatchFacePreview(settings: settings)
                .frame(width: 114, height: 291)
                .padding(4)
                .background(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(Color(white: 0.14))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(Color.white.opacity(0.22), lineWidth: 1.2)
                )
                .shadow(color: .black.opacity(0.35), radius: 10, y: 5)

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
                    settings.resetPositions()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.caption2)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
        }
        .frame(width: 126)
    }
}

struct InteractiveWatchFacePreview: View {
    @ObservedObject var settings: FaceSettings
    @State private var dragStartPositions: [WatchWidgetKind: CGPoint] = [:]

    private let screenWidth: CGFloat = 114
    private let screenHeight: CGFloat = 291

    private var scale: CGFloat { screenWidth / 192.0 }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let date = timeline.date
            ZStack {
                // Nền đồng hồ (màu hoặc ảnh từ iPhone)
                if let bgImage = settings.backgroundImage {
                    Image(uiImage: bgImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: screenWidth, height: screenHeight)
                        .clipped()
                        .overlay(Color.black.opacity(settings.backgroundDim))
                } else {
                    settings.backgroundColor
                }

                // Các thành phần kéo thả được
                draggableWidget(.bluetooth) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(settings.accent)
                }

                draggableWidget(.battery) {
                    HStack(spacing: 2) {
                        Image(systemName: "battery.75")
                            .font(.system(size: 8))
                            .foregroundStyle(.green)
                        Text("86%")
                            .font(.system(size: 8, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                }

                draggableWidget(.weekday) {
                    Text(date.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "en_US"))).uppercased())
                        .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(settings.accent)
                }

                draggableWidget(.hour) {
                    Text(date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted))))
                        .font(.system(size: 32 * settings.timeScale, weight: .light, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }

                draggableWidget(.ampm) {
                    let hour = Calendar.current.component(.hour, from: date)
                    Text(hour < 12 ? "AM" : "PM")
                        .font(.system(size: 7.5, weight: .bold, design: .rounded))
                        .foregroundStyle(settings.accent)
                }

                draggableWidget(.minute) {
                    Text(date.formatted(.dateTime.minute(.twoDigits)))
                        .font(.system(size: 32 * settings.timeScale, weight: .light, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(settings.showSeconds ? .white : settings.accent)
                }

                draggableWidget(.seconds) {
                    Text(date.formatted(.dateTime.second(.twoDigits)))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(settings.accent)
                }

                draggableWidget(.date) {
                    Text(date.formatted(.dateTime.day(.twoDigits).month(.twoDigits)))
                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.88))
                }

                draggableWidget(.lunarDate) {
                    Text(VietnameseLunarCalendar.shortString(for: date))
                        .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(settings.accent.opacity(0.95))
                }

                draggableWidget(.steps) {
                    HStack(spacing: 2) {
                        Image(systemName: "figure.walk")
                            .font(.system(size: 7.5))
                            .foregroundStyle(settings.accent)
                        Text("6842")
                            .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                }

                draggableWidget(.heartRate) {
                    HStack(spacing: 2) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 7.5))
                            .foregroundStyle(.red)
                        Text("74")
                            .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                }

                draggableWidget(.calories) {
                    HStack(spacing: 2) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 7.5))
                            .foregroundStyle(.orange)
                        Text("248")
                            .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                }

                draggableWidget(.distance) {
                    HStack(spacing: 2) {
                        Image(systemName: "location.north.line")
                            .font(.system(size: 7.5))
                            .foregroundStyle(.cyan)
                        Text("4.6km")
                            .font(.system(size: 8, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                }

                draggableWidget(.standing) {
                    HStack(spacing: 2) {
                        Image(systemName: "figure.stand")
                            .font(.system(size: 7.5))
                            .foregroundStyle(.yellow)
                        Text("8/12")
                            .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                }

                draggableWidget(.weather) {
                    HStack(spacing: 2) {
                        Image(systemName: "cloud.sun.fill")
                            .font(.system(size: 7.5))
                            .foregroundStyle(.yellow)
                        Text("28°")
                            .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                }

                draggableWidget(.brandBadge) {
                    HStack(spacing: 3) {
                        Circle().fill(settings.accent).frame(width: 3.5, height: 3.5)
                        Text("MI BAND 9")
                            .font(.system(size: 5.5, weight: .semibold, design: .rounded))
                            .tracking(1.2)
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
            }
            .frame(width: screenWidth, height: screenHeight)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }

    @ViewBuilder
    private func draggableWidget<Content: View>(_ kind: WatchWidgetKind, @ViewBuilder content: () -> Content) -> some View {
        if settings.isVisible(kind) {
            let pos = settings.position(for: kind)
            let isSelected = settings.selectedWidget == kind
            content()
                .padding(.horizontal, 3)
                .padding(.vertical, 1.5)
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(
                            isSelected ? settings.accent : Color.clear,
                            style: StrokeStyle(lineWidth: 0.9, dash: [2.5, 2])
                        )
                )
                .contentShape(Rectangle())
                .position(x: pos.x * scale, y: pos.y * scale)
                .onTapGesture {
                    settings.selectedWidget = kind
                }
                .gesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { value in
                            guard !settings.isDragLocked else { return }
                            settings.selectedWidget = kind
                            if dragStartPositions[kind] == nil {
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
                        }
                )
        }
    }
}
