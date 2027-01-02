import SwiftUI

// MARK: - Persistent Navigation Watch Settings

enum NavDisplayMode: String, Codable, CaseIterable {
    case text = "Chữ"
    case map = "Bản đồ"
}

enum MapSharpness: String, Codable, CaseIterable {
    case eco = "Tiết kiệm"
    case balanced = "Cân bằng"
    case sharp = "Sắc nét"
}

enum MapZoomLevel: String, Codable, CaseIterable {
    case wide = "Rộng"
    case standard = "Chuẩn"
    case close = "Gần"
}

enum MapPositionIcon: String, Codable, CaseIterable, Identifiable {
    case arrow = "Mũi tên"
    case dot = "Chấm tròn"
    case bicycle = "Xe đạp"
    case motorcycle = "Mô tô"

    var id: String { rawValue }
    var systemImage: String {
        switch self {
        case .arrow: return "location.north.fill"
        case .dot: return "record.circle.fill"
        case .bicycle: return "bicycle"
        case .motorcycle: return "figure.outdoor.cycle"
        }
    }
}

enum NavBrightnessMode: String, Codable, CaseIterable {
    case watch = "Theo đồng hồ"
    case auto = "Tự động"
    case manual = "Thủ công"

    var descriptionText: String {
        switch self {
        case .watch: return "Màn hình theo cài đặt của đồng hồ."
        case .auto: return "Tự động điều chỉnh độ sáng theo môi trường."
        case .manual: return "Cố định độ sáng màn hình dẫn đường theo mức bạn chọn."
        }
    }
}

enum NavWristMode: String, Codable, CaseIterable {
    case normal = "Thường"
    case left = "Tay trái"
    case right = "Tay phải"
}

enum NavElementKey: String, Codable, CaseIterable, Identifiable {
    case turnArrow = "Mũi tên rẽ"
    case distance = "Khoảng cách"
    case streetName = "Tên đường"
    case etaDistance = "Giờ đến và quãng đường"
    case bannerBg = "Nền bảng chỉ đường"
    case speed = "Tốc độ"
    case speedLimit = "Biển giới hạn"
    case camera = "Camera"
    case currentTime = "Giờ hiện tại"
    case userLocation = "Vị trí của bạn"

    var id: String { rawValue }

    var defaultScale: Double {
        switch self {
        case .turnArrow: return 1.50
        case .distance: return 1.30
        case .streetName: return 1.30
        case .etaDistance: return 0.90
        case .bannerBg: return 0.60
        case .speed: return 1.20
        case .speedLimit: return 1.45
        case .camera: return 1.00
        case .currentTime: return 1.75
        case .userLocation: return 1.00
        }
    }

    static var group1: [NavElementKey] { [.turnArrow, .distance, .streetName, .etaDistance, .bannerBg] }
    static var group2: [NavElementKey] { [.speed, .speedLimit, .camera, .currentTime, .userLocation] }
}

struct NavPoint: Codable, Equatable {
    var x: Double
    var y: Double
}

@MainActor
final class NavWatchSettings: ObservableObject {
    private static let storageKey = "miband9_nav_watch_settings_v1"

    struct State: Codable, Equatable {
        var displayMode: NavDisplayMode = .map
        var mapSharpness: MapSharpness = .sharp
        var mapZoom: MapZoomLevel = .close
        var routeColorIndex: Int = 0
        var turnArrowColorIndex: Int = 0
        var positionIcon: MapPositionIcon = .arrow

        var showCurrentTime: Bool = true
        var showEtaDistance: Bool = true
        var showSpeedAndLimit: Bool = true
        var showCamera: Bool = true
        var gpsSpeedOffset: Int = 0

        var brightnessMode: NavBrightnessMode = .watch
        var manualBrightness: Double = 0.8

        var vibrateOnTurn: Bool = true
        var vibrateDistanceMeters: Int = 200
        var vibrateOnCameraOrSpeed: Bool = true

        var wristMode: NavWristMode = .normal

        var elementScales: [String: Double] = [:]
        var elementOffsets: [String: NavPoint] = [:]
    }

    @Published var state: State {
        didSet { save() }
    }

    static let routeColors: [Color] = [
        Color(red: 0.08, green: 0.45, blue: 0.96), // Blue
        Color(red: 0.14, green: 0.62, blue: 0.28), // Green
        Color(red: 0.56, green: 0.16, blue: 0.72), // Purple
        Color(red: 0.96, green: 0.54, blue: 0.06), // Orange
        Color(red: 0.86, green: 0.22, blue: 0.18)  // Red
    ]

    static let turnArrowColors: [Color] = [
        Color.white,
        Color(red: 1.00, green: 0.84, blue: 0.28), // Yellow
        Color(red: 1.00, green: 0.58, blue: 0.08), // Orange
        Color(red: 0.12, green: 0.88, blue: 0.45), // Green
        Color(red: 1.00, green: 0.18, blue: 0.58)  // Pink-Magenta
    ]

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode(State.self, from: data) {
            self.state = decoded
        } else {
            self.state = State()
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(state) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    var isDefault: Bool { state == State() }

    var isLayoutDefault: Bool {
        state.elementScales.isEmpty && state.elementOffsets.isEmpty
    }

    func resetAll() {
        state = State()
    }

    func resetLayout() {
        state.elementScales.removeAll()
        state.elementOffsets.removeAll()
    }

    func scale(for key: NavElementKey) -> Double {
        state.elementScales[key.rawValue] ?? key.defaultScale
    }

    func setScale(_ value: Double, for key: NavElementKey) {
        state.elementScales[key.rawValue] = value
    }

    func offset(for key: NavElementKey) -> CGSize {
        let p = state.elementOffsets[key.rawValue] ?? NavPoint(x: 0, y: 0)
        return CGSize(width: p.x, height: p.y)
    }

    func setOffset(_ size: CGSize, for key: NavElementKey) {
        state.elementOffsets[key.rawValue] = NavPoint(x: size.width, y: size.height)
    }

    var routeColor: Color {
        Self.routeColors[min(max(0, state.routeColorIndex), Self.routeColors.count - 1)]
    }

    var turnArrowColor: Color {
        Self.turnArrowColors[min(max(0, state.turnArrowColorIndex), Self.turnArrowColors.count - 1)]
    }

    var infoSummary: String {
        var parts: [String] = []
        if state.showCurrentTime { parts.append("Giờ") }
        if state.showEtaDistance { parts.append("Giờ đến") }
        return parts.isEmpty ? "Ẩn" : parts.joined(separator: " · ")
    }

    var speedSummary: String {
        var parts: [String] = []
        if state.showSpeedAndLimit { parts.append("Tốc độ") }
        if state.showCamera { parts.append("Camera") }
        return parts.isEmpty ? "Tắt" : parts.joined(separator: " · ")
    }

    var vibrationSummary: String {
        state.vibrateOnTurn ? "Rung trước \(state.vibrateDistanceMeters) m" : "Tắt"
    }
}

// MARK: - Main Watch Tab (Screenshot 1)

struct WatchNavigationTab: View {
    @ObservedObject var manager: BandBLEManager
    @ObservedObject var session: XiaomiBandSession
    @StateObject private var navSettings = NavWatchSettings()
    let accent: Color
    let onGoToConnect: () -> Void

    @State private var showCustomize = false
    @State private var showAppsSheet = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                StudioHeader(
                    eyebrow: "MI BAND 9 · DẪN ĐƯỜNG",
                    title: "Đồng hồ",
                    isAuthenticated: session.isAuthenticated,
                    isConnected: manager.isConnected,
                    onTapStatus: onGoToConnect
                )

                // Device Name & Status Row
                HStack {
                    Text(manager.connectedName ?? "Xiaomi Smart Band 9")
                        .font(.subheadline.bold())
                    Spacer()
                    HStack(spacing: 6) {
                        Circle()
                            .fill(session.isAuthenticated ? Color.green : (manager.isConnected ? Color.orange : Color.secondary))
                            .frame(width: 7, height: 7)
                        Text(session.isAuthenticated ? "Đã kết nối" : (manager.isConnected ? "Chờ xác thực" : "Chưa kết nối"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 4)

                // Main 2-column layout (Preview on left, 2x2 Bento Grid on right — matching Screenshot 1)
                HStack(alignment: .top, spacing: 14) {
                    NavWatchBezelPreview(
                        settings: navSettings,
                        width: 132,
                        interactive: false,
                        selectedElement: .constant(nil)
                    )
                    .onTapGesture { showCustomize = true }

                    VStack(spacing: 12) {
                        HStack(spacing: 12) {
                            WatchBentoCard(
                                icon: "battery.100",
                                iconColor: .green,
                                title: "Pin",
                                value: session.batteryLevel.map { "\($0)%" } ?? "—",
                                showChevron: false
                            )

                            Button {
                                showCustomize = true
                            } label: {
                                WatchBentoCard(
                                    icon: "paintbrush.fill",
                                    iconColor: .orange,
                                    title: nil,
                                    value: "Tùy chỉnh\ngiao diện",
                                    showChevron: true,
                                    compactValue: true
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        HStack(spacing: 12) {
                            Button {
                                showAppsSheet = true
                            } label: {
                                WatchBentoCard(
                                    icon: "square.grid.2x2.fill",
                                    iconColor: .blue,
                                    title: "Ứng dụng",
                                    value: session.isAuthenticated ? "\(session.watchfaces.count)" : "—",
                                    showChevron: true
                                )
                            }
                            .buttonStyle(.plain)

                            WatchBentoCard(
                                icon: "internaldrive.fill",
                                iconColor: .purple,
                                title: "Bộ nhớ",
                                value: {
                                    if let u = session.storageUsed, let t = session.storageTotal, t > 0 {
                                        return "\(Int(u / (1024 * 1024))) / \(Int(t / (1024 * 1024))) MB"
                                    }
                                    return "—"
                                }(),
                                showChevron: false,
                                compactValue: true
                            )
                        }
                    }
                }

                // Quick Navigation Mode Summary Card
                GlassCard {
                    HStack {
                        Label("CHẾ ĐỘ DẪN ĐƯỜNG", systemImage: "location.north.circle.fill")
                            .font(.caption.bold()).tracking(1.1).foregroundStyle(.secondary)
                        Spacer()
                        Text(navSettings.state.displayMode.rawValue)
                            .font(.caption.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(accent.opacity(0.22), in: Capsule())
                    }

                    Text("Chạm vào mặt đồng hồ hoặc \"Tùy chỉnh giao diện\" để chỉnh bản đồ, cỡ & vị trí, tốc độ GPS, độ sáng, rung và tay đeo.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button {
                        showCustomize = true
                    } label: {
                        Label("Mở Tùy chỉnh giao diện", systemImage: "slider.horizontal.3")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accent)
                }

                Color.clear.frame(height: 86)
            }
            .padding()
        }
        .sheet(isPresented: $showCustomize) {
            NavCustomizeMainView(
                settings: navSettings,
                deviceName: manager.connectedName ?? "Xiaomi Smart Band 9",
                accent: accent
            )
        }
        .sheet(isPresented: $showAppsSheet) {
            NavigationStack {
                ScrollView {
                    VStack(spacing: 14) {
                        if session.isAuthenticated {
                            InstalledAppsCard(session: session)
                            InstalledWatchfacesCard(session: session)
                        } else {
                            GlassCard {
                                Text("Hãy kết nối và xác thực Mi Band 9 ở tab Kết nối để xem danh sách mặt đồng hồ / ứng dụng trên vòng.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding()
                }
                .background(Color.black.ignoresSafeArea())
                .navigationTitle("Ứng dụng & Mặt đồng hồ")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Đóng") { showAppsSheet = false }
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
    }
}

struct InstalledAppsCard: View {
    @ObservedObject var session: XiaomiBandSession
    @State private var isRefreshing = false
    @State private var statusText: String?

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("ỨNG DỤNG ĐÃ CÀI TRÊN VÒNG (\(session.installedApps.count))")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        isRefreshing = true
                        statusText = nil
                        Task {
                            do {
                                try await session.refreshApps()
                            } catch {
                                statusText = error.localizedDescription
                            }
                            isRefreshing = false
                        }
                    } label: {
                        if isRefreshing {
                            ProgressView().controlSize(.small)
                        } else {
                            Label("Làm mới", systemImage: "arrow.clockwise")
                                .font(.caption.bold())
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(isRefreshing)
                }

                if let statusText {
                    Text(statusText)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                if session.installedApps.isEmpty {
                    Text("Chưa có ứng dụng RPK nào trên đồng hồ (hoặc bấm Làm mới để tải lại danh sách).")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                } else {
                    ForEach(session.installedApps) { app in
                        HStack(spacing: 10) {
                            Image(systemName: app.id == "com.miband9studio.nav" ? "location.north.circle.fill" : "app.badge.fill")
                                .foregroundStyle(app.id == "com.miband9studio.nav" ? .green : .blue)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(app.id == "com.miband9studio.nav" ? "Dẫn đường (DanDuong.rpk)" : app.id)
                                    .font(.subheadline.bold())
                                    .lineLimit(1)
                                Text(app.id)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button("Mở") {
                                Task {
                                    do {
                                        try await session.launchApp(packageName: app.id, sha: app.sha)
                                    } catch {
                                        statusText = error.localizedDescription
                                    }
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Button(role: .destructive) {
                                Task { try? await session.deleteApp(app) }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .onAppear {
            if session.installedApps.isEmpty {
                Task { try? await session.refreshApps() }
            }
        }
    }
}

struct WatchBentoCard: View {
    let icon: String
    let iconColor: Color
    let title: String?
    let value: String
    let showChevron: Bool
    var compactValue: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                ZStack {
                    Circle()
                        .fill(iconColor)
                        .frame(width: 34, height: 34)
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                }
                Spacer()
                if showChevron {
                    Image(systemName: "chevron.right")
                        .font(.caption.bold())
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 2) {
                if let title {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(value)
                    .font(.system(size: compactValue ? 15 : 20, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.03)))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(.white.opacity(0.14), lineWidth: 1)
        )
    }
}

// MARK: - Tùy chỉnh giao diện (Screenshots 2 & 3)

enum NavDetailSheet: String, Identifiable {
    case map
    case sizeAndPosition
    case info
    case speed
    case brightness
    case vibration
    case wrist

    var id: String { rawValue }
}

struct NavCustomizeMainView: View {
    @ObservedObject var settings: NavWatchSettings
    let deviceName: String
    let accent: Color
    @Environment(\.dismiss) private var dismiss

    @State private var activeDetail: NavDetailSheet?

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.04, green: 0.05, blue: 0.08).ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        // Segmented: Chữ | Bản đồ
                        Picker("Chế độ", selection: $settings.state.displayMode) {
                            ForEach(NavDisplayMode.allCases, id: \.self) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)

                        HStack(alignment: .top, spacing: 14) {
                            NavWatchBezelPreview(
                                settings: settings,
                                width: 136,
                                interactive: false,
                                selectedElement: .constant(nil)
                            )

                            VStack(spacing: 10) {
                                if settings.state.displayMode == .map {
                                    NavMenuRow(
                                        icon: "map.fill",
                                        iconColor: .blue,
                                        title: "Bản đồ",
                                        subtitle: "\(settings.state.mapSharpness.rawValue) · \(settings.state.mapZoom.rawValue)"
                                    ) { activeDetail = .map }
                                }

                                NavMenuRow(
                                    icon: "textformat.size",
                                    iconColor: .orange,
                                    title: "Cỡ & vị trí",
                                    subtitle: settings.isLayoutDefault ? "Mặc định" : "Tùy chỉnh"
                                ) { activeDetail = .sizeAndPosition }

                                NavMenuRow(
                                    icon: "clock.fill",
                                    iconColor: .teal,
                                    title: "Thông tin",
                                    subtitle: settings.infoSummary
                                ) { activeDetail = .info }

                                NavMenuRow(
                                    icon: "speedometer",
                                    iconColor: .red,
                                    title: "Tốc độ",
                                    subtitle: settings.speedSummary
                                ) { activeDetail = .speed }

                                NavMenuRow(
                                    icon: "sun.max.fill",
                                    iconColor: .orange,
                                    title: "Độ sáng",
                                    subtitle: settings.state.brightnessMode.rawValue
                                ) { activeDetail = .brightness }

                                NavMenuRow(
                                    icon: "waveform",
                                    iconColor: .pink,
                                    title: "Rung",
                                    subtitle: settings.vibrationSummary
                                ) { activeDetail = .vibration }

                                NavMenuRow(
                                    icon: "applewatch.side.right",
                                    iconColor: .purple,
                                    title: "Tay đeo",
                                    subtitle: settings.state.wristMode.rawValue
                                ) { activeDetail = .wrist }
                            }
                        }

                        Button {
                            withAnimation { settings.resetAll() }
                        } label: {
                            Text("Khôi phục mặc định")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(settings.isDefault ? Color.secondary : Color.red)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(.white.opacity(0.12), lineWidth: 1)
                                )
                        }
                        .disabled(settings.isDefault)
                    }
                    .padding()
                }
            }
            .navigationTitle("Tùy chỉnh giao diện")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                    }
                }
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 1) {
                        Text("Tùy chỉnh giao diện").font(.headline)
                        Text(deviceName).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            .sheet(item: $activeDetail) { sheet in
                switch sheet {
                case .map:
                    NavMapSettingsSheet(settings: settings)
                case .sizeAndPosition:
                    NavSizePositionSheet(settings: settings, accent: accent)
                case .info:
                    NavInfoSettingsSheet(settings: settings)
                case .speed:
                    NavSpeedSettingsSheet(settings: settings)
                case .brightness:
                    NavBrightnessSettingsSheet(settings: settings)
                case .vibration:
                    NavVibrationSettingsSheet(settings: settings)
                case .wrist:
                    NavWristSettingsSheet(settings: settings)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct NavMenuRow: View {
    let icon: String
    let iconColor: Color
    let title: String
    let subtitle: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(iconColor)
                        .frame(width: 32, height: 32)
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.bold())
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption2.bold())
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(.white.opacity(0.12), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Sub-Sheet 4.1: Bản đồ

struct NavMapSettingsSheet: View {
    @ObservedObject var settings: NavWatchSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    NavWatchBezelPreview(settings: settings, width: 112, interactive: false, selectedElement: .constant(nil))

                    GlassCard {
                        Text("Độ nét bản đồ").font(.subheadline.bold())
                        Picker("Độ nét", selection: $settings.state.mapSharpness) {
                            ForEach(MapSharpness.allCases, id: \.self) { item in
                                Text(item.rawValue).tag(item)
                            }
                        }
                        .pickerStyle(.segmented)

                        Divider().opacity(0.25)

                        Text("Mức zoom").font(.subheadline.bold())
                        Picker("Zoom", selection: $settings.state.mapZoom) {
                            ForEach(MapZoomLevel.allCases, id: \.self) { item in
                                Text(item.rawValue).tag(item)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    GlassCard {
                        Text("Trên bản đồ").font(.caption.bold()).foregroundStyle(.secondary)

                        Text("Đường đi").font(.subheadline.bold())
                        HStack(spacing: 14) {
                            ForEach(0..<NavWatchSettings.routeColors.count, id: \.self) { idx in
                                Button {
                                    settings.state.routeColorIndex = idx
                                } label: {
                                    Circle()
                                        .fill(NavWatchSettings.routeColors[idx])
                                        .frame(width: 34, height: 34)
                                        .overlay(
                                            Circle()
                                                .stroke(.white, lineWidth: settings.state.routeColorIndex == idx ? 3 : 0)
                                                .padding(-3)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer()
                        }

                        Divider().opacity(0.25)

                        Text("Mũi tên ở cua").font(.subheadline.bold())
                        HStack(spacing: 14) {
                            ForEach(0..<NavWatchSettings.turnArrowColors.count, id: \.self) { idx in
                                Button {
                                    settings.state.turnArrowColorIndex = idx
                                } label: {
                                    Circle()
                                        .fill(NavWatchSettings.turnArrowColors[idx])
                                        .frame(width: 34, height: 34)
                                        .overlay(
                                            Circle()
                                                .stroke(.blue, lineWidth: settings.state.turnArrowColorIndex == idx ? 3 : 1)
                                                .padding(settings.state.turnArrowColorIndex == idx ? -3 : 0)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer()
                        }
                    }

                    GlassCard {
                        Text("Biểu tượng vị trí").font(.subheadline.bold())
                        HStack(spacing: 10) {
                            ForEach(MapPositionIcon.allCases) { item in
                                let selected = settings.state.positionIcon == item
                                Button {
                                    settings.state.positionIcon = item
                                } label: {
                                    VStack(spacing: 6) {
                                        Image(systemName: item.systemImage)
                                            .font(.title3)
                                            .foregroundStyle(selected ? .blue : .secondary)
                                        Text(item.rawValue)
                                            .font(.caption2.bold())
                                            .foregroundStyle(selected ? .primary : .secondary)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(
                                        selected ? Color.blue.opacity(0.22) : Color.white.opacity(0.05),
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(selected ? Color.blue.opacity(0.6) : .clear, lineWidth: 1)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding()
            }
            .background(Color(red: 0.04, green: 0.05, blue: 0.08).ignoresSafeArea())
            .navigationTitle("Bản đồ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Sub-Sheet 5.1 & 5.2: Cỡ & vị trí

struct NavSizePositionSheet: View {
    @ObservedObject var settings: NavWatchSettings
    let accent: Color
    @Environment(\.dismiss) private var dismiss
    @State private var selectedElement: NavElementKey? = .turnArrow

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    NavWatchBezelPreview(
                        settings: settings,
                        width: 124,
                        interactive: true,
                        selectedElement: $selectedElement
                    )

                    Text("Chạm một mục trên hình để chọn, kéo để di chuyển.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    if let sel = selectedElement {
                        GlassCard {
                            HStack {
                                Text(sel.rawValue).font(.subheadline.bold())
                                Spacer()
                                Text("\(Int(settings.scale(for: sel) * 100))%")
                                    .font(.caption.bold().monospacedDigit())
                                    .foregroundStyle(accent)
                            }
                            Slider(
                                value: Binding(
                                    get: { settings.scale(for: sel) },
                                    set: { settings.setScale($0, for: sel) }
                                ),
                                in: 0.5...2.0,
                                step: 0.05
                            )
                            .tint(accent)
                        }
                    }

                    GlassCard {
                        ForEach(NavElementKey.group1) { key in
                            NavSizeRow(
                                title: key.rawValue,
                                percent: Int(settings.scale(for: key) * 100),
                                isSelected: selectedElement == key
                            ) { selectedElement = key }
                            if key != NavElementKey.group1.last { Divider().opacity(0.25) }
                        }
                    }

                    GlassCard {
                        ForEach(NavElementKey.group2) { key in
                            NavSizeRow(
                                title: key.rawValue,
                                percent: Int(settings.scale(for: key) * 100),
                                isSelected: selectedElement == key
                            ) { selectedElement = key }
                            if key != NavElementKey.group2.last { Divider().opacity(0.25) }
                        }
                    }

                    Button {
                        withAnimation { settings.resetLayout() }
                    } label: {
                        Text("Khôi phục mặc định")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(settings.isLayoutDefault ? Color.secondary : Color.red)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .disabled(settings.isLayoutDefault)
                }
                .padding()
            }
            .background(Color(red: 0.04, green: 0.05, blue: 0.08).ignoresSafeArea())
            .navigationTitle("Cỡ & vị trí")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "chevron.left") }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct NavSizeRow: View {
    let title: String
    let percent: Int
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(isSelected ? .cyan : .primary)
                Spacer()
                Text("\(percent)%")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Sub-Sheet 6: Thông tin

struct NavInfoSettingsSheet: View {
    @ObservedObject var settings: NavWatchSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    NavWatchBezelPreview(settings: settings, width: 112, interactive: false, selectedElement: .constant(nil))

                    GlassCard {
                        Toggle("Giờ hiện tại", isOn: $settings.state.showCurrentTime)
                        Divider().opacity(0.25)
                        Toggle("Giờ đến và quãng đường", isOn: $settings.state.showEtaDistance)
                    }
                }
                .padding()
            }
            .background(Color(red: 0.04, green: 0.05, blue: 0.08).ignoresSafeArea())
            .navigationTitle("Thông tin")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Sub-Sheet 7: Tốc độ

struct NavSpeedSettingsSheet: View {
    @ObservedObject var settings: NavWatchSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    NavWatchBezelPreview(settings: settings, width: 112, interactive: false, selectedElement: .constant(nil))

                    GlassCard {
                        Toggle("Tốc độ và biển giới hạn", isOn: $settings.state.showSpeedAndLimit)
                        Divider().opacity(0.25)
                        Toggle("Camera", isOn: $settings.state.showCamera)
                    }

                    GlassCard {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Hiệu chỉnh tốc độ GPS").font(.subheadline.bold())
                                let offset = settings.state.gpsSpeedOffset
                                let sign = offset > 0 ? "+\(offset)" : "\(offset)"
                                Text("\(sign) km/h · GPS 50 km/h → đồng hồ hiện \(50 + offset) km/h")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Stepper("", value: $settings.state.gpsSpeedOffset, in: -15...15)
                                .labelsHidden()
                        }

                        Text("So tốc độ trên đồng hồ với đồng hồ xe khi chạy đều. Đồng hồ hiện cao hơn xe (ví dụ 52 khi xe chỉ 50): bấm − cho đến khi khớp. Đồng hồ hiện thấp hơn xe: bấm +. Cảnh báo quá tốc độ dùng tốc độ đã hiệu chỉnh.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding()
            }
            .background(Color(red: 0.04, green: 0.05, blue: 0.08).ignoresSafeArea())
            .navigationTitle("Tốc độ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Sub-Sheet 8: Độ sáng

struct NavBrightnessSettingsSheet: View {
    @ObservedObject var settings: NavWatchSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    GlassCard {
                        Picker("Độ sáng", selection: $settings.state.brightnessMode) {
                            ForEach(NavBrightnessMode.allCases, id: \.self) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)

                        if settings.state.brightnessMode == .manual {
                            HStack {
                                Image(systemName: "sun.min")
                                Slider(value: $settings.state.manualBrightness, in: 0.1...1.0, step: 0.05)
                                Image(systemName: "sun.max.fill")
                            }
                            .padding(.top, 6)
                        }
                    }

                    Text(settings.state.brightnessMode.descriptionText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }
                .padding()
            }
            .background(Color(red: 0.04, green: 0.05, blue: 0.08).ignoresSafeArea())
            .navigationTitle("Độ sáng")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Sub-Sheet 9: Rung

struct NavVibrationSettingsSheet: View {
    @ObservedObject var settings: NavWatchSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    GlassCard {
                        Toggle("Rung khi sắp đến khúc rẽ", isOn: $settings.state.vibrateOnTurn)

                        if settings.state.vibrateOnTurn {
                            Divider().opacity(0.25)
                            Text("Khoảng cách báo rung").font(.caption.bold()).foregroundStyle(.secondary)
                            Picker("Khoảng cách", selection: $settings.state.vibrateDistanceMeters) {
                                Text("100 m").tag(100)
                                Text("200 m").tag(200)
                                Text("300 m").tag(300)
                                Text("500 m").tag(500)
                            }
                            .pickerStyle(.segmented)
                        }

                        Divider().opacity(0.25)
                        Toggle("Rung cảnh báo Camera / Quá tốc độ", isOn: $settings.state.vibrateOnCameraOrSpeed)
                    }
                }
                .padding()
            }
            .background(Color(red: 0.04, green: 0.05, blue: 0.08).ignoresSafeArea())
            .navigationTitle("Rung")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Sub-Sheet 10.1 & 10.2: Tay đeo

struct NavWristSettingsSheet: View {
    @ObservedObject var settings: NavWatchSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    NavWatchBezelPreview(settings: settings, width: 120, interactive: false, selectedElement: .constant(nil))

                    GlassCard {
                        Picker("Tay đeo", selection: $settings.state.wristMode) {
                            ForEach(NavWristMode.allCases, id: \.self) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    Text("Chữ và bản đồ nằm ngang theo cổ tay, đọc thẳng khi tay đang cầm lái.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }
                .padding()
            }
            .background(Color(red: 0.04, green: 0.05, blue: 0.08).ignoresSafeArea())
            .navigationTitle("Tay đeo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Live Navigation Watch Preview (Vertical / Landscape + Map / Text + Interactive Drag)

struct NavWatchBezelPreview: View {
    @ObservedObject var settings: NavWatchSettings
    let width: CGFloat
    let interactive: Bool
    @Binding var selectedElement: NavElementKey?

    var isLandscape: Bool { settings.state.wristMode != .normal }

    var body: some View {
        let screenW: CGFloat = isLandscape ? width * 1.95 : width
        let screenH: CGFloat = isLandscape ? width * 0.86 : width * (490.0 / 192.0)

        ZStack {
            RoundedRectangle(cornerRadius: screenH * (isLandscape ? 0.44 : 0.18), style: .continuous)
                .fill(Color(white: 0.18))
                .frame(width: screenW + 8, height: screenH + 8)
                .shadow(color: .black.opacity(0.55), radius: 14, y: 6)

            Group {
                if settings.state.displayMode == .text {
                    textModeContent(w: screenW, h: screenH)
                } else if isLandscape {
                    landscapeMapContent(w: screenW, h: screenH)
                } else {
                    portraitMapContent(w: screenW, h: screenH)
                }
            }
            .frame(width: screenW, height: screenH)
            .clipShape(RoundedRectangle(cornerRadius: screenH * (isLandscape ? 0.42 : 0.17), style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: screenH * (isLandscape ? 0.42 : 0.17), style: .continuous)
                    .stroke(.white.opacity(0.18), lineWidth: 1)
            )
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.82), value: isLandscape)
    }

    @ViewBuilder
    private func portraitMapContent(w: CGFloat, h: CGFloat) -> some View {
        ZStack {
            // Stylized light map canvas matching Screenshot 1
            Color(red: 0.96, green: 0.94, blue: 0.90)
            Path { p in
                p.move(to: CGPoint(x: w * 0.72, y: 0))
                p.addLine(to: CGPoint(x: w, y: 0))
                p.addLine(to: CGPoint(x: w, y: h * 0.62))
                p.addLine(to: CGPoint(x: w * 0.72, y: h * 0.62))
                p.closeSubpath()
            }
            .fill(Color(red: 0.95, green: 0.84, blue: 0.84))

            // Route line
            Path { p in
                p.move(to: CGPoint(x: w * 0.62, y: h * 0.72))
                p.addLine(to: CGPoint(x: w * 0.62, y: h * 0.38))
                p.addLine(to: CGPoint(x: w * 0.30, y: h * 0.38))
            }
            .stroke(settings.routeColor, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))

            // Turn arrow highlight
            Path { p in
                p.move(to: CGPoint(x: w * 0.62, y: h * 0.44))
                p.addLine(to: CGPoint(x: w * 0.62, y: h * 0.38))
                p.addLine(to: CGPoint(x: w * 0.42, y: h * 0.38))
            }
            .stroke(settings.turnArrowColor, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))

            // Top Time
            if settings.state.showCurrentTime {
                draggable(.currentTime) {
                    Text("10:24")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.65), in: Capsule())
                }
                .position(x: w * 0.5, y: h * 0.06)
            }

            // Speed limit + current speed
            if settings.state.showSpeedAndLimit {
                draggable(.speedLimit) {
                    Text("50")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.black)
                        .frame(width: 22, height: 22)
                        .background(Color.white, in: Circle())
                        .overlay(Circle().stroke(Color.red, lineWidth: 2.5))
                }
                .position(x: w * 0.22, y: h * 0.19)

                draggable(.speed) {
                    VStack(spacing: -1) {
                        Text("\(34 + settings.state.gpsSpeedOffset)")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                        Text("km/h")
                            .font(.system(size: 6, weight: .medium))
                    }
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(Color.blue, in: Circle())
                }
                .position(x: w * 0.22, y: h * 0.31)
            }

            // Position icon
            draggable(.userLocation) {
                Image(systemName: settings.state.positionIcon.systemImage)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.blue)
                    .padding(5)
                    .background(Color.white, in: Circle())
                    .shadow(radius: 2)
            }
            .position(x: w * 0.62, y: h * 0.62)

            // Camera pill
            if settings.state.showCamera {
                draggable(.camera) {
                    Text("Camera 350 m")
                        .font(.system(size: 7, weight: .bold, design: .rounded))
                        .foregroundStyle(.yellow)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.85), in: Capsule())
                        .overlay(Capsule().stroke(Color.yellow.opacity(0.6), lineWidth: 0.8))
                }
                .position(x: w * 0.56, y: h * 0.72)
            }

            // Bottom Banner
            VStack(spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.turn.up.left")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                    Text("150 m")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                Text("Nguyễn Huệ")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                if settings.state.showEtaDistance {
                    Text("2.4 km · Đến 10:31")
                        .font(.system(size: 7, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(Color.black.opacity(0.78))
            .position(x: w * 0.5, y: h * 0.87)
        }
    }

    @ViewBuilder
    private func landscapeMapContent(w: CGFloat, h: CGFloat) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "arrow.turn.up.left")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                Text("150 m")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.yellow)
                Text("Nguyễn Huệ")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
                if settings.state.showEtaDistance {
                    Text("2.4 km · Đến 10:31")
                        .font(.system(size: 7))
                        .foregroundStyle(.white.opacity(0.75))
                }
            }
            .padding(10)
            .frame(width: w * 0.44, height: h, alignment: .leading)
            .background(Color(white: 0.14))

            ZStack {
                Color(red: 0.96, green: 0.94, blue: 0.90)
                Path { p in
                    p.move(to: CGPoint(x: w * 0.25, y: h))
                    p.addLine(to: CGPoint(x: w * 0.25, y: 0))
                }
                .stroke(settings.routeColor, lineWidth: 5)

                if settings.state.showCurrentTime {
                    Text("10:24")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.65), in: Capsule())
                        .position(x: w * 0.25, y: 12)
                }

                Image(systemName: settings.state.positionIcon.systemImage)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.blue)
                    .padding(4)
                    .background(Color.white, in: Circle())
                    .position(x: w * 0.25, y: h * 0.65)

                if settings.state.showSpeedAndLimit {
                    Text("50")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 20, height: 20)
                        .background(Color.white, in: Circle())
                        .overlay(Circle().stroke(Color.red, lineWidth: 2))
                        .position(x: w * 0.44, y: h * 0.34)

                    Text("\(34 + settings.state.gpsSpeedOffset)")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(Color.blue, in: Circle())
                        .position(x: w * 0.44, y: h * 0.66)
                }
            }
            .frame(width: w * 0.56, height: h)
        }
    }

    @ViewBuilder
    private func textModeContent(w: CGFloat, h: CGFloat) -> some View {
        ZStack {
            Color.black
            VStack(spacing: 8) {
                if settings.state.showCurrentTime {
                    Text("10:24")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                Spacer(minLength: 2)
                Image(systemName: "arrow.turn.up.left")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(.white)
                Text("150 m")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("Nguyễn Huệ")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                if settings.state.showSpeedAndLimit {
                    HStack(spacing: 12) {
                        Text("50")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 24, height: 24)
                            .overlay(Circle().stroke(Color.red, lineWidth: 2.5))
                        VStack(spacing: 0) {
                            Text("\(34 + settings.state.gpsSpeedOffset)")
                                .font(.system(size: 13, weight: .bold))
                            Text("km/h")
                                .font(.system(size: 7))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                if settings.state.showCamera {
                    HStack(spacing: 4) {
                        Image(systemName: "camera.circle.fill")
                            .foregroundStyle(.orange)
                        Text("350 m")
                            .font(.system(size: 9, weight: .bold))
                    }
                }
                if settings.state.showEtaDistance {
                    Text("7 ph · 2.4 km · 10:31")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.green)
                }
                Spacer(minLength: 4)
            }
            .padding(.vertical, 12)
        }
    }

    @ViewBuilder
    private func draggable<Content: View>(_ key: NavElementKey, @ViewBuilder content: () -> Content) -> some View {
        let off = settings.offset(for: key)
        let isSel = interactive && selectedElement == key
        content()
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(Color.cyan, lineWidth: isSel ? 1.5 : 0)
                    .padding(-2)
            )
            .offset(off)
            .onTapGesture {
                if interactive { selectedElement = key }
            }
            .gesture(
                DragGesture()
                    .onChanged { value in
                        guard interactive else { return }
                        selectedElement = key
                        settings.setOffset(value.translation, for: key)
                    }
            )
    }
}
