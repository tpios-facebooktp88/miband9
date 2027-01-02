import SwiftUI
import MapKit
import CoreLocation
import AVFoundation

// MARK: - Transport & Map Layer Models

enum NavTransportMode: String, CaseIterable, Identifiable {
    case motorcycle = "Xe máy"
    case car = "Ô tô"
    case transit = "Công cộng"
    case walking = "Đi bộ"

    var id: String { rawValue }

    var mkTransportType: MKDirectionsTransportType {
        switch self {
        case .motorcycle, .car: return .automobile
        case .transit: return .transit
        case .walking: return .walking
        }
    }

    var googleMapsMode: String {
        switch self {
        case .motorcycle: return "driving"
        case .car: return "driving"
        case .transit: return "transit"
        case .walking: return "walking"
        }
    }
}

enum GoogleMapLayer: String, CaseIterable {
    case standard = "m"
    case hybrid = "y"
    case terrain = "p"

    var label: String {
        switch self {
        case .standard: return "Mặc định"
        case .hybrid: return "Vệ tinh"
        case .terrain: return "Địa hình"
        }
    }

    mutating func next() {
        let all = Self.allCases
        if let idx = all.firstIndex(of: self) {
            self = all[(idx + 1) % all.count]
        }
    }
}

enum NavTargetDevice: String, CaseIterable {
    case phone = "Điện thoại"
    case watch = "Đồng hồ"
}

struct NavRouteOption: Identifiable {
    let id = UUID()
    let route: MKRoute
    let minutes: Int
    let distanceKm: Double
    let isShortest: Bool
}

struct QuickPlaceCategory: Identifiable {
    let id = UUID()
    let title: String
    let icon: String
    let query: String
}

// MARK: - Location & Navigation Manager

@MainActor
final class NavigationLocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var userLocation: CLLocationCoordinate2D?
    @Published var currentSpeedKmh: Int?
    @Published var heading: CLLocationDirection = 0
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined

    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.distanceFilter = 3
        authorizationStatus = manager.authorizationStatus
    }

    func requestAndStart() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            manager.startUpdatingLocation()
            manager.startUpdatingHeading()
        default:
            break
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                manager.startUpdatingLocation()
                manager.startUpdatingHeading()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        let coord = latest.coordinate
        let spd = latest.speed >= 0 ? Int((latest.speed * 3.6).rounded()) : nil
        Task { @MainActor in
            self.userLocation = coord
            self.currentSpeedKmh = spd
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let h = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        Task { @MainActor in
            self.heading = h
        }
    }
}

// MARK: - Google Maps Tile Overlay + MKMapView Wrapper

final class GoogleMapsTileOverlay: MKTileOverlay {
    let layerType: GoogleMapLayer

    init(layer: GoogleMapLayer) {
        self.layerType = layer
        super.init(urlTemplate: "https://mt1.google.com/vt/lyrs=\(layer.rawValue)&x={x}&y={y}&z={z}&hl=vi")
        self.canReplaceMapContent = true
        self.maximumZ = 20
        self.minimumZ = 2
    }
}

struct GoogleNavMapView: UIViewRepresentable {
    @Binding var region: MKCoordinateRegion
    var mapLayer: GoogleMapLayer
    var is3D: Bool
    var routes: [NavRouteOption]
    var selectedRouteIndex: Int
    var destination: MKMapItem?
    var searchResults: [MKMapItem]
    var recenterTrigger: Int
    var onSelectSearchResult: (MKMapItem) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView()
        mapView.delegate = context.coordinator
        mapView.showsUserLocation = true
        mapView.showsCompass = false
        mapView.showsScale = false
        mapView.setRegion(region, animated: false)

        let overlay = GoogleMapsTileOverlay(layer: mapLayer)
        mapView.addOverlay(overlay, level: .aboveLabels)
        context.coordinator.currentLayer = mapLayer
        return mapView
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        context.coordinator.parent = self

        // Update Google Maps tile layer if changed
        if context.coordinator.currentLayer != mapLayer {
            let oldTiles = mapView.overlays.filter { $0 is GoogleMapsTileOverlay }
            mapView.removeOverlays(oldTiles)
            mapView.addOverlay(GoogleMapsTileOverlay(layer: mapLayer), level: .aboveLabels)
            context.coordinator.currentLayer = mapLayer
        }

        // Update 3D pitch
        if context.coordinator.current3D != is3D {
            context.coordinator.current3D = is3D
            let cam = mapView.camera.copy() as! MKMapCamera
            cam.pitch = is3D ? 55 : 0
            mapView.setCamera(cam, animated: true)
        }

        // Recenter if triggered
        if context.coordinator.lastRecenter != recenterTrigger {
            context.coordinator.lastRecenter = recenterTrigger
            mapView.setRegion(region, animated: true)
        }

        // Update route polylines
        let oldPolylines = mapView.overlays.filter { $0 is MKPolyline }
        mapView.removeOverlays(oldPolylines)
        for (idx, opt) in routes.enumerated() {
            let poly = opt.route.polyline
            poly.title = idx == selectedRouteIndex ? "selected" : "alt"
            mapView.addOverlay(poly, level: .aboveRoads)
        }

        // Fit route if routes just arrived
        if let active = routes[safe: selectedRouteIndex]?.route, context.coordinator.lastFittedRouteID != active.polyline.pointCount {
            context.coordinator.lastFittedRouteID = active.polyline.pointCount
            let rect = active.polyline.boundingMapRect
            mapView.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 100, left: 44, bottom: 320, right: 44), animated: true)
        } else if routes.isEmpty {
            context.coordinator.lastFittedRouteID = nil
        }

        // Update annotations
        let nonUser = mapView.annotations.filter { !($0 is MKUserLocation) }
        mapView.removeAnnotations(nonUser)
        if let dest = destination {
            let ann = MKPointAnnotation()
            ann.coordinate = dest.placemark.coordinate
            ann.title = dest.name
            mapView.addAnnotation(ann)
        } else {
            for item in searchResults.prefix(15) {
                let ann = MKPointAnnotation()
                ann.coordinate = item.placemark.coordinate
                ann.title = item.name
                mapView.addAnnotation(ann)
            }
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: GoogleNavMapView
        var currentLayer: GoogleMapLayer = .standard
        var current3D = false
        var lastRecenter = 0
        var lastFittedRouteID: Int?

        init(_ parent: GoogleNavMapView) {
            self.parent = parent
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let tile = overlay as? MKTileOverlay {
                return MKTileOverlayRenderer(tileOverlay: tile)
            }
            if let poly = overlay as? MKPolyline {
                let renderer = MKPolylineRenderer(polyline: poly)
                if poly.title == "selected" {
                    renderer.strokeColor = UIColor(red: 0.05, green: 0.58, blue: 0.98, alpha: 1)
                    renderer.lineWidth = 7
                } else {
                    renderer.strokeColor = UIColor.systemGray.withAlphaComponent(0.75)
                    renderer.lineWidth = 5
                }
                renderer.lineCap = .round
                renderer.lineJoin = .round
                return renderer
            }
            return MKOverlayRenderer(overlay: overlay)
        }

        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            guard let title = view.annotation?.title ?? nil,
                  let match = parent.searchResults.first(where: { $0.name == title }) else { return }
            parent.onSelectSearchResult(match)
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

// MARK: - Main Navigation Tab (Matches photo-1.jpg & photo-2.jpg)

@MainActor
final class NavigationRunState: ObservableObject {
    static let shared = NavigationRunState()
    @Published var destination: MKMapItem?
    @Published var routes: [NavRouteOption] = []
    @Published var selectedRouteIndex: Int = 0
    @Published var isNavigating: Bool = false
    @Published var currentStepIndex: Int = 0
}

struct NavigationMapTab: View {
    @ObservedObject var manager: BandBLEManager
    @ObservedObject var session: XiaomiBandSession
    let accent: Color
    let onOpenWatchTab: () -> Void

    @StateObject private var locationManager = NavigationLocationManager()

    // Default center: Ho Chi Minh City (Go Vap / Tan Son Nhat, matching photo-1.jpg)
    @State private var region = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 10.8185, longitude: 106.6640),
        span: MKCoordinateSpan(latitudeDelta: 0.045, longitudeDelta: 0.045)
    )
    @State private var mapLayer: GoogleMapLayer = .standard
    @State private var is3D = false
    @State private var isMuted = true
    @State private var recenterTrigger = 0

    // Search & Route state
    @State private var searchText = ""
    @State private var searchDebounceTask: Task<Void, Never>?
    @State private var isSearching = false
    @State private var searchResults: [MKMapItem] = []
    @ObservedObject private var navState = NavigationRunState.shared
    private var destination: MKMapItem? {
        get { navState.destination }
        nonmutating set { navState.destination = newValue }
    }
    @State private var transportMode: NavTransportMode = .motorcycle
    private var routes: [NavRouteOption] {
        get { navState.routes }
        nonmutating set { navState.routes = newValue }
    }
    private var selectedRouteIndex: Int {
        get { navState.selectedRouteIndex }
        nonmutating set { navState.selectedRouteIndex = newValue }
    }
    @State private var targetDevice: NavTargetDevice = .watch
    private var isNavigating: Bool {
        get { navState.isNavigating }
        nonmutating set { navState.isNavigating = newValue }
    }
    private var currentStepIndex: Int {
        get { navState.currentStepIndex }
        nonmutating set { navState.currentStepIndex = newValue }
    }
    @State private var isSheetExpanded = false
    @State private var showWatchMiniPreview = false
    @State private var showContributeAlert = false
    @State private var statusBanner: String?

    private struct SavedNavPlace: Identifiable, Codable, Equatable {
        var id: String { "\(name)|\(String(format: "%.5f,%.5f", latitude, longitude))" }
        let name: String
        let address: String
        let latitude: Double
        let longitude: Double

        func toMKMapItem() -> MKMapItem {
            let placemark = MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude))
            let item = MKMapItem(placemark: placemark)
            item.name = name
            return item
        }
    }

    @AppStorage("nav_recent_places") private var recentPlacesData: Data = Data()
    @AppStorage("nav_saved_places") private var savedPlacesData: Data = Data()

    private var recentPlaces: [SavedNavPlace] {
        (try? JSONDecoder().decode([SavedNavPlace].self, from: recentPlacesData)) ?? []
    }

    private var savedPlaces: [SavedNavPlace] {
        (try? JSONDecoder().decode([SavedNavPlace].self, from: savedPlacesData)) ?? []
    }

    private var selectedRoute: NavRouteOption? {
        routes[safe: selectedRouteIndex]
    }

    private let speechSynthesizer = AVSpeechSynthesizer()

    private let quickCategories: [QuickPlaceCategory] = [
        QuickPlaceCategory(title: "Trạm xăng", icon: "fuelpump.fill", query: "Trạm xăng"),
        QuickPlaceCategory(title: "Trạm sạc", icon: "bolt.car.fill", query: "Trạm sạc xe điện"),
        QuickPlaceCategory(title: "Đổi pin", icon: "battery.100.bolt", query: "Đổi pin"),
        QuickPlaceCategory(title: "Cà phê", icon: "cup.and.saucer.fill", query: "Cà phê"),
        QuickPlaceCategory(title: "Ăn uống", icon: "fork.knife", query: "Quán ăn")
    ]

    var body: some View {
        ZStack(alignment: .bottom) {
            GoogleNavMapView(
                region: $region,
                mapLayer: mapLayer,
                is3D: is3D,
                routes: routes,
                selectedRouteIndex: selectedRouteIndex,
                destination: destination,
                searchResults: searchResults,
                recenterTrigger: recenterTrigger,
                onSelectSearchResult: { item in
                    selectDestination(item)
                }
            )
            .ignoresSafeArea()

            // Floating Map Controls Overlay
            VStack(spacing: 0) {
                topOverlayBar
                    .padding(.horizontal, 14)
                    .padding(.top, 8)

                if isNavigating, let step = activeStep {
                    activeTurnBanner(step: step)
                        .padding(.horizontal, 14)
                        .padding(.top, 8)
                }

                HStack(alignment: .bottom) {
                    leftMapControls
                    Spacer()
                    if showWatchMiniPreview {
                        watchMiniCard
                    }
                    rightMapControls
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
                .frame(maxHeight: .infinity, alignment: .bottom)

                bottomPanel
                    .padding(.bottom, 84)
            }
        }
        .onAppear {
            locationManager.requestAndStart()
        }
        .onChange(of: locationManager.userLocation?.latitude) { _ in
            if destination == nil && searchResults.isEmpty, let loc = locationManager.userLocation {
                region = MKCoordinateRegion(
                    center: loc,
                    span: MKCoordinateSpan(latitudeDelta: 0.035, longitudeDelta: 0.035)
                )
                recenterTrigger += 1
            }
        }
        .alert("Đóng góp bản đồ", isPresented: $showContributeAlert) {
            Button("Báo kẹt xe") { statusBanner = "Đã ghi nhận báo kẹt xe tại vị trí hiện tại." }
            Button("Báo Camera phạt nguội") { statusBanner = "Đã ghi nhận cảnh báo Camera." }
            Button("Hủy", role: .cancel) {}
        } message: {
            Text("Chọn sự cố giao thông để chia sẻ nhanh:")
        }
    }

    // MARK: - Top Overlay (Speed Badge + Refine Address)

    private var topOverlayBar: some View {
        HStack(alignment: .top) {
            if destination != nil || isNavigating {
                VStack(spacing: 0) {
                    Text(locationManager.currentSpeedKmh.map { "\($0)" } ?? "—")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                    Text("km/h")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .frame(width: 52, height: 52)
                .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.white.opacity(0.25), lineWidth: 1))
                .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
            }

            Spacer()

            Button {
                isSheetExpanded = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.caption.bold())
                    Text(destination == nil ? "Tìm địa chỉ chính xác hơn" : mapLayer.label)
                        .font(.caption.bold())
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(.ultraThickMaterial, in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.25), lineWidth: 1))
                .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
            }
            .buttonStyle(.plain)
        }
    }

    private func activeTurnBanner(step: MKRoute.Step) -> some View {
        HStack(spacing: 12) {
            Image(systemName: turnIcon(for: step.instructions))
                .font(.title2.bold())
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
                .background(Color.blue, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(formatDistance(step.distance))
                    .font(.headline.bold())
                Text(step.instructions.isEmpty ? "Đi thẳng theo lộ trình" : step.instructions)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            Button {
                openInGoogleMapsApp()
            } label: {
                Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                    .font(.title3)
                    .foregroundStyle(.blue)
            }
        }
        .padding(12)
        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(.white.opacity(0.25), lineWidth: 1))
        .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
    }

    // MARK: - Left & Right Floating Buttons

    private var leftMapControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            MapCircleButton(icon: "square.3.layers.3d.down.left") {
                mapLayer.next()
            }
            MapTextCircleButton(text: "3D", active: is3D) {
                is3D.toggle()
            }
            MapCircleButton(
                icon: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                tint: isMuted ? .orange : .blue
            ) {
                isMuted.toggle()
            }
            Button {
                showContributeAlert = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                    Text("Đóng góp")
                        .font(.caption.bold())
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.ultraThickMaterial, in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.22), lineWidth: 1))
                .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
            }
            .buttonStyle(.plain)

            Text("GnaviMap · Google")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.blue)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(.ultraThinMaterial, in: Capsule())
        }
    }

    private var rightMapControls: some View {
        VStack(spacing: 10) {
            MapCircleButton(
                icon: "applewatch",
                tint: session.isAuthenticated ? .green : .secondary
            ) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    showWatchMiniPreview.toggle()
                }
            }

            MapCircleButton(icon: "location.fill") {
                if let loc = locationManager.userLocation {
                    region = MKCoordinateRegion(
                        center: loc,
                        span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
                    )
                }
                recenterTrigger += 1
            }

            if !routes.isEmpty {
                MapCircleButton(icon: "point.topleft.down.to.point.bottomright.curvepath") {
                    recalculateRoutes()
                }
                MapCircleButton(icon: "slider.horizontal.3") {
                    onOpenWatchTab()
                }
            }
        }
    }

    private var watchMiniCard: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                Circle()
                    .fill(session.isAuthenticated ? Color.green : Color.orange)
                    .frame(width: 6, height: 6)
                Text(session.isAuthenticated ? "Mi Band 9" : "Chưa xác thực")
                    .font(.system(size: 10, weight: .bold))
            }
            if let step = activeStep {
                Image(systemName: turnIcon(for: step.instructions))
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                Text(formatDistance(step.distance))
                    .font(.caption.bold())
            } else {
                Image(systemName: "location.north.fill")
                    .font(.title3)
                    .foregroundStyle(.blue)
                Text(destination?.name ?? "Sẵn sàng")
                    .font(.caption2.bold())
                    .lineLimit(1)
            }
            Button("Mở tab Đồng hồ") {
                onOpenWatchTab()
            }
            .font(.system(size: 10, weight: .semibold))
            .buttonStyle(.bordered)
            .controlSize(.mini)
        }
        .padding(10)
        .frame(width: 118)
        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(.white.opacity(0.25), lineWidth: 1))
        .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
    }

    // MARK: - Bottom Sheet Panel (photo-1.jpg idle vs photo-2.jpg route preview)

    @ViewBuilder
    private var bottomPanel: some View {
        if let dest = destination {
            routePreviewSheet(dest: dest)
        } else {
            idleSearchSheet
        }
    }

    private var idleSearchSheet: some View {
        VStack(spacing: 12) {
            Capsule()
                .fill(Color.secondary.opacity(0.45))
                .frame(width: 36, height: 4)
                .padding(.top, 8)

            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Tìm địa điểm hoặc địa chỉ", text: $searchText)
                        .submitLabel(.search)
                        .onSubmit { performSearch(query: searchText) }
                        .onChange(of: searchText) { newValue in
                            searchDebounceTask?.cancel()
                            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                            if trimmed.count < 2 {
                                if trimmed.isEmpty { searchResults = [] }
                                return
                            }
                            searchDebounceTask = Task {
                                try? await Task.sleep(nanoseconds: 350_000_000)
                                guard !Task.isCancelled else { return }
                                await MainActor.run { performSearch(query: trimmed) }
                            }
                        }
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                            searchResults = []
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        isSheetExpanded.toggle()
                    }
                } label: {
                    Image(systemName: isSheetExpanded ? "chevron.down" : "chevron.up")
                        .font(.subheadline.bold())
                        .frame(width: 40, height: 40)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(quickCategories) { cat in
                        Button {
                            searchText = cat.query
                            performSearch(query: cat.query)
                        } label: {
                            Label(cat.title, systemImage: cat.icon)
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color.white.opacity(0.09), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
            }

            if isSearching {
                ProgressView("Đang tìm địa điểm…")
                    .font(.caption)
                    .padding(.vertical, 8)
            } else if !searchResults.isEmpty {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(searchResults.prefix(isSheetExpanded ? 10 : 4), id: \.self) { item in
                            HStack(spacing: 8) {
                                Button {
                                    selectDestination(item)
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: "mappin.circle.fill")
                                            .font(.title3)
                                            .foregroundStyle(.red)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.name ?? "Địa điểm")
                                                .font(.subheadline.bold())
                                                .foregroundStyle(.primary)
                                            if let addr = item.placemark.title {
                                                Text(addr)
                                                    .font(.caption)
                                                    .foregroundStyle(.white.opacity(0.85))
                                                    .lineLimit(2)
                                            }
                                        }
                                        Spacer()
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                Button {
                                    toggleSavedPlace(item)
                                } label: {
                                    Image(systemName: isPlaceSaved(item) ? "bookmark.fill" : "bookmark")
                                        .font(.subheadline)
                                        .foregroundStyle(isPlaceSaved(item) ? .yellow : .secondary)
                                        .padding(6)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    .padding(.horizontal, 14)
                }
                .frame(maxHeight: isSheetExpanded ? 260 : 140)
            } else if destination == nil && (!savedPlaces.isEmpty || !recentPlaces.isEmpty) {
                VStack(alignment: .leading, spacing: 6) {
                    if !savedPlaces.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(savedPlaces) { place in
                                    HStack(spacing: 4) {
                                        Button {
                                            selectDestination(place.toMKMapItem())
                                        } label: {
                                            Label(place.name, systemImage: "bookmark.fill")
                                                .font(.caption.bold())
                                                .foregroundStyle(.yellow)
                                        }
                                        .buttonStyle(.plain)
                                        Button {
                                            var list = savedPlaces
                                            list.removeAll { $0.id == place.id }
                                            if let encoded = try? JSONEncoder().encode(list) {
                                                savedPlacesData = encoded
                                            }
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.caption)
                                                .foregroundStyle(.yellow.opacity(0.75))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Color.yellow.opacity(0.14), in: Capsule())
                                }
                            }
                            .padding(.horizontal, 14)
                        }
                    }
                    if !recentPlaces.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(recentPlaces) { place in
                                    Button {
                                        selectDestination(place.toMKMapItem())
                                    } label: {
                                        Label(place.name, systemImage: "clock.arrow.circlepath")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(Color.white.opacity(0.07), in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 14)
                        }
                    }
                }
            }

            if let statusBanner {
                Text(statusBanner)
                    .font(.caption2)
                    .foregroundStyle(.cyan)
                    .padding(.horizontal, 14)
            }
        }
        .padding(.bottom, 14)
        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(.white.opacity(0.18), lineWidth: 1)
        )
        .padding(.horizontal, 10)
        .shadow(color: .black.opacity(0.35), radius: 18, y: 6)
    }

    private func routePreviewSheet(dest: MKMapItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(dest.name ?? "Điểm đến")
                    .font(.headline.bold())
                    .lineLimit(1)
                Spacer()
                Button {
                    withAnimation { isSheetExpanded.toggle() }
                } label: {
                    Label(isSheetExpanded ? "Thu gọn" : "Mở rộng", systemImage: isSheetExpanded ? "chevron.down" : "chevron.up")
                        .font(.caption.bold())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)

                Button {
                    clearNavigation()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 6) {
                Image(systemName: "location.fill")
                    .font(.caption)
                    .foregroundStyle(.blue)
                Text("Điểm đi: Vị trí của bạn")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }

            Picker("Phương tiện", selection: $transportMode) {
                ForEach(NavTransportMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: transportMode) { _ in
                recalculateRoutes()
            }

            if routes.isEmpty {
                HStack {
                    ProgressView().controlSize(.small)
                    Text("Đang tính lộ trình…").font(.caption).foregroundStyle(.secondary)
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(routes.enumerated()), id: \.element.id) { idx, opt in
                            let selected = idx == selectedRouteIndex
                            Button {
                                selectedRouteIndex = idx
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("\(opt.minutes) phút")
                                        .font(.subheadline.bold())
                                        .foregroundStyle(selected ? .blue : .primary)
                                    HStack(spacing: 4) {
                                        Text(String(format: "%.1f km", opt.distanceKm))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                        if opt.isShortest {
                                            Text("Ngắn nhất")
                                                .font(.caption2.bold())
                                                .foregroundStyle(.green)
                                        }
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(
                                    selected ? Color.blue.opacity(0.18) : Color.white.opacity(0.06),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(selected ? Color.blue : .white.opacity(0.1), lineWidth: 1.5)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            HStack(spacing: 10) {
                Button {
                    toggleStartNavigation()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: targetDevice == .watch ? "applewatch" : "location.north.fill")
                        Text(isNavigating ? "Dừng dẫn đường" : "Bắt đầu dẫn đường")
                            .font(.subheadline.bold())
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(isNavigating ? Color.red : Color.blue, in: Capsule())
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)

                Button {
                    openInGoogleMapsApp()
                } label: {
                    Image(systemName: "plus")
                        .font(.subheadline.bold())
                        .frame(width: 44, height: 44)
                        .background(Color.white.opacity(0.1), in: Circle())
                }
                .buttonStyle(.plain)
            }

            Picker("Thiết bị", selection: $targetDevice) {
                ForEach(NavTargetDevice.allCases, id: \.self) { dev in
                    Text(dev.rawValue).tag(dev)
                }
            }
            .pickerStyle(.segmented)
        }
        .padding(16)
        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(.white.opacity(0.18), lineWidth: 1)
        )
        .padding(.horizontal, 10)
        .shadow(color: .black.opacity(0.38), radius: 18, y: 6)
    }

    // MARK: - Search, Routing & Google Maps Helpers

    private var activeStep: MKRoute.Step? {
        guard let route = routes[safe: selectedRouteIndex]?.route else { return nil }
        return route.steps.first(where: { !$0.instructions.isEmpty }) ?? route.steps.first
    }

    private func performSearch(query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSearching = true
        statusBanner = nil
        let req = MKLocalSearch.Request()
        req.naturalLanguageQuery = trimmed
        req.region = region
        MKLocalSearch(request: req).start { response, error in
            isSearching = false
            if let error {
                statusBanner = "Lỗi tìm kiếm: \(error.localizedDescription)"
                return
            }
            searchResults = response?.mapItems ?? []
            if let first = searchResults.first {
                region = MKCoordinateRegion(
                    center: first.placemark.coordinate,
                    span: MKCoordinateSpan(latitudeDelta: 0.03, longitudeDelta: 0.03)
                )
                recenterTrigger += 1
            } else {
                statusBanner = "Không tìm thấy kết quả cho \"\(trimmed)\"."
            }
        }
    }

    private func makeSavedPlace(from item: MKMapItem) -> SavedNavPlace {
        SavedNavPlace(
            name: item.name ?? "Địa điểm",
            address: item.placemark.title ?? "",
            latitude: item.placemark.coordinate.latitude,
            longitude: item.placemark.coordinate.longitude
        )
    }

    private func isPlaceSaved(_ item: MKMapItem) -> Bool {
        let p = makeSavedPlace(from: item)
        return savedPlaces.contains(where: { $0.id == p.id })
    }

    private func toggleSavedPlace(_ item: MKMapItem) {
        let p = makeSavedPlace(from: item)
        var list = savedPlaces
        if let idx = list.firstIndex(where: { $0.id == p.id }) {
            list.remove(at: idx)
        } else {
            list.insert(p, at: 0)
        }
        if let encoded = try? JSONEncoder().encode(list) {
            savedPlacesData = encoded
        }
    }

    private func recordRecentPlace(_ item: MKMapItem) {
        let p = makeSavedPlace(from: item)
        var list = recentPlaces.filter { $0.id != p.id }
        list.insert(p, at: 0)
        if list.count > 8 {
            list = Array(list.prefix(8))
        }
        if let encoded = try? JSONEncoder().encode(list) {
            recentPlacesData = encoded
        }
    }

    private func selectDestination(_ item: MKMapItem) {
        recordRecentPlace(item)
        destination = item
        searchResults = []
        isNavigating = false
        recalculateRoutes()
    }

    private func recalculateRoutes() {
        guard let dest = destination else { return }
        routes = []
        selectedRouteIndex = 0

        let srcCoord = locationManager.userLocation ?? region.center
        let srcItem = MKMapItem(placemark: MKPlacemark(coordinate: srcCoord))
        let req = MKDirections.Request()
        req.source = srcItem
        req.destination = dest
        req.transportType = transportMode.mkTransportType
        req.requestsAlternateRoutes = true

        MKDirections(request: req).calculate { response, error in
            if let error {
                statusBanner = "Không tính được lộ trình: \(error.localizedDescription)"
                return
            }
            let raw = response?.routes ?? []
            let minDist = raw.map(\.distance).min() ?? 0
            routes = raw.prefix(3).map { r in
                NavRouteOption(
                    route: r,
                    minutes: max(1, Int((r.expectedTravelTime / 60).rounded())),
                    distanceKm: r.distance / 1000.0,
                    isShortest: abs(r.distance - minDist) < 50
                )
            }
        }
    }

    private func toggleStartNavigation() {
        isNavigating.toggle()
        if isNavigating {
            if targetDevice == .watch {
                showWatchMiniPreview = true
                pushCurrentStepToWatch(launchIfNeeded: true)
            }
            if !isMuted, let step = activeStep {
                speakInstruction(step.instructions)
            }
        } else {
            speechSynthesizer.stopSpeaking(at: .immediate)
            if targetDevice == .watch {
                Task { await session.sendNavigationStop() }
            }
        }
    }

    private func pushCurrentStepToWatch(launchIfNeeded: Bool) {
        guard session.isAuthenticated else {
            statusBanner = "Chưa xác thực Mi Band 9 (vào tab Kết nối để xác thực)."
            return
        }
        let step = activeStep
        let instr = (step?.instructions ?? "").lowercased()
        let dir: String
        if instr.contains("trái") || instr.contains("left") {
            dir = instr.contains("chếch") || instr.contains("slight") ? "slight-left" : "left"
        } else if instr.contains("phải") || instr.contains("right") {
            dir = instr.contains("chếch") || instr.contains("slight") ? "slight-right" : "right"
        } else if instr.contains("quay đầu") || instr.contains("u-turn") {
            dir = "uturn"
        } else if instr.contains("vòng xuyến") || instr.contains("roundabout") {
            dir = "roundabout"
        } else if instr.contains("đến") || instr.contains("arrive") {
            dir = "arrived"
        } else {
            dir = "straight"
        }
        let distMeters = Int((step?.distance ?? 0).rounded())
        let distText = distMeters >= 1000
            ? String(format: "%.1f km", Double(distMeters) / 1000.0)
            : "\(max(10, distMeters)) m"
        let roadText = step?.instructions.isEmpty == false ? step!.instructions : (destination?.name ?? "Theo tuyến đường")
        let etaText = selectedRoute.map { "Còn \(String(format: "%.1f", $0.distanceKm)) km · \($0.minutes)p" } ?? "Đang dẫn đường"

        let watchState = NavWatchSettings().state
        let rawSpeed = max(0, (locationManager.currentSpeedKmh ?? 0) + watchState.gpsSpeedOffset)
        let speedText = "\(rawSpeed) km/h"
        let arrowColors = ["#0a84ff", "#30d158", "#ff9f0a", "#ff453a", "#bf5af2", "#ffffff"]
        let arrowHex = arrowColors[min(max(0, watchState.turnArrowColorIndex), arrowColors.count - 1)]

        Task {
            do {
                try await session.sendNavigationUpdate(
                    dir: dir,
                    dist: distText,
                    road: roadText,
                    eta: etaText,
                    speed: speedText,
                    speedLimit: "50",
                    showTime: watchState.showCurrentTime,
                    showEta: watchState.showEtaDistance,
                    showSpeed: watchState.showSpeedAndLimit,
                    showCamera: watchState.showCamera,
                    vibrate: watchState.vibrateOnTurn,
                    arrowColor: arrowHex,
                    launchIfNeeded: launchIfNeeded
                )
            } catch {
                statusBanner = "Không mở được app Dẫn đường trên đồng hồ: \(error.localizedDescription)"
            }
        }
    }

    private func clearNavigation() {
        isNavigating = false
        destination = nil
        routes = []
        searchResults = []
        speechSynthesizer.stopSpeaking(at: .immediate)
    }

    private func openInGoogleMapsApp() {
        guard let dest = destination else { return }
        let lat = dest.placemark.coordinate.latitude
        let lng = dest.placemark.coordinate.longitude
        let mode = transportMode.googleMapsMode
        if let appURL = URL(string: "comgooglemaps://?daddr=\(lat),\(lng)&directionsmode=\(mode)"),
           UIApplication.shared.canOpenURL(appURL) {
            UIApplication.shared.open(appURL)
        } else if let webURL = URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(lat),\(lng)&travelmode=\(mode)") {
            UIApplication.shared.open(webURL)
        }
    }

    private func speakInstruction(_ text: String) {
        let msg = text.isEmpty ? "Bắt đầu dẫn đường" : text
        let utterance = AVSpeechUtterance(string: msg)
        utterance.voice = AVSpeechSynthesisVoice(language: "vi-VN")
        speechSynthesizer.speak(utterance)
    }

    private func formatDistance(_ meters: CLLocationDistance) -> String {
        if meters >= 1000 {
            return String(format: "%.1f km", meters / 1000.0)
        }
        return "\(Int(meters.rounded())) m"
    }

    private func turnIcon(for instruction: String) -> String {
        let lower = instruction.lowercased()
        if lower.contains("trái") || lower.contains("left") { return "arrow.turn.up.left" }
        if lower.contains("phải") || lower.contains("right") { return "arrow.turn.up.right" }
        if lower.contains("quay") || lower.contains("u-turn") { return "arrow.uturn.left" }
        return "arrow.up"
    }
}

private struct MapCircleButton: View {
    let icon: String
    var tint: Color = .primary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 42, height: 42)
                .background(.ultraThickMaterial, in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.22), lineWidth: 1))
                .shadow(color: .black.opacity(0.2), radius: 6, y: 3)
        }
        .buttonStyle(.plain)
    }
}

private struct MapTextCircleButton: View {
    let text: String
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(active ? .blue : .primary)
                .frame(width: 42, height: 42)
                .background(.ultraThickMaterial, in: Circle())
                .overlay(Circle().stroke(active ? Color.blue.opacity(0.6) : .white.opacity(0.22), lineWidth: 1))
                .shadow(color: .black.opacity(0.2), radius: 6, y: 3)
        }
        .buttonStyle(.plain)
    }
}
