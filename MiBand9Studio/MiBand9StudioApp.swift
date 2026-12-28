import SwiftUI
import CoreBluetooth
import UniformTypeIdentifiers

@main
struct MiBand9StudioApp: App {
    var body: some Scene { WindowGroup { StudioView() } }
}

struct BandDevice: Identifiable {
    let peripheral: CBPeripheral
    var advertisedName: String?
    var rssi: Int
    var name: String {
        let peripheralName = peripheral.name?.trimmingCharacters(in: .whitespacesAndNewlines)
        let storedName = advertisedName?.trimmingCharacters(in: .whitespacesAndNewlines)
        return [storedName, peripheralName].compactMap { $0 }.first(where: { !$0.isEmpty }) ?? ""
    }
    var id: UUID { peripheral.identifier }
    var looksLikeBand9: Bool {
        let value = name.lowercased()
        return value.contains("smart band 9") || value.contains("mi band 9") || value.contains("xiaomi smart band")
    }
}

final class BandBLEManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published private(set) var bluetoothState: CBManagerState = .unknown
    @Published private(set) var devices: [BandDevice] = []
    @Published private(set) var connectedName: String?
    @Published private(set) var status = "Chưa quét thiết bị"
    @Published private(set) var isScanning = false
    @Published private(set) var gattDetails: [String] = []
    @Published private(set) var connectionStage = "Chưa kết nối"
    @Published private(set) var serviceCount = 0
    @Published private(set) var characteristicCount = 0
    @Published private(set) var communicationResult = "Chưa kiểm tra giao tiếp"
    @Published private(set) var readByteCount: Int?
    
    private var pendingCharacteristicServices = Set<String>()
    private var hasRequestedRead = false
    private var hasCompletedRead = false
    private var selectedPeripheralName = "Thiết bị BLE"

    private var central: CBCentralManager!
    private var scanTimeout: DispatchWorkItem?
    private var connectionTimeout: DispatchWorkItem?
    private var connectedPeripheral: CBPeripheral?
    private var receivedAnyAdvertisement = false

    private var fe95NotifyChar: CBCharacteristic?
    private var fe95WriteChar: CBCharacteristic?
    let xiaomiSession = XiaomiBandSession()

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    var isConnected: Bool { connectedPeripheral?.state == .connected }

    func scan() {
        guard central.state == .poweredOn else {
            status = central.state == .poweredOff ? "Bluetooth đang tắt" : "Bluetooth chưa sẵn sàng"
            return
        }
        scanTimeout?.cancel()
        central.stopScan()
        isScanning = false
        devices.removeAll()
        receivedAnyAdvertisement = false
        resetConnectionEvidence()
        status = "Đang quét mọi thiết bị BLE lân cận…"
        isScanning = true
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])

        let timeout = DispatchWorkItem { [weak self] in self?.stopScan(timedOut: true) }
        scanTimeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: timeout)
    }

    func stopScan(timedOut: Bool = false) {
        scanTimeout?.cancel()
        central.stopScan()
        isScanning = false
        if timedOut {
            if !devices.isEmpty {
                status = "Đã quét xong · tìm thấy \(devices.count) thiết bị có tên."
            } else if receivedAnyAdvertisement {
                status = "Có nhận tín hiệu BLE nhưng thiết bị không gửi tên quảng bá."
            } else {
                status = "Không nhận được quảng bá BLE trong 15 giây."
            }
        } else {
            if !devices.isEmpty {
                status = "Đã dừng quét · tìm thấy \(devices.count) thiết bị có tên."
            } else if receivedAnyAdvertisement {
                status = "Đã dừng quét · có tín hiệu BLE nhưng không có tên thiết bị."
            } else {
                status = "Đã dừng quét · chưa nhận được quảng bá BLE."
            }
        }
    }

    func connect(to device: BandDevice) {
        guard central.state == .poweredOn else {
            status = "Hãy bật Bluetooth trên iPhone"
            return
        }
        stopScan()
        status = "Đang kết nối với \(device.name)…"
        resetConnectionEvidence()
        selectedPeripheralName = device.name
        connectionStage = "Đang kết nối"
        communicationResult = "Chưa có dữ liệu giao tiếp"
        connectedPeripheral = device.peripheral
        device.peripheral.delegate = self
        central.connect(device.peripheral, options: nil)
        connectionTimeout?.cancel()
        let timeout = DispatchWorkItem { [weak self, weak peripheral = device.peripheral] in
            guard let self, let peripheral, peripheral.state != .connected else { return }
            self.status = "Hết thời gian chờ kết nối"
            self.central.cancelPeripheralConnection(peripheral)
        }
        connectionTimeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: timeout)
    }

    func disconnect() {
        guard let peripheral = connectedPeripheral else { return }
        connectionStage = "Đang ngắt kết nối"
        status = "Đang ngắt kết nối…"
        Task { @MainActor in xiaomiSession.detach() }
        central.cancelPeripheralConnection(peripheral)
    }

    private func resetConnectionEvidence() {
        gattDetails.removeAll()
        serviceCount = 0
        characteristicCount = 0
        pendingCharacteristicServices.removeAll()
        hasRequestedRead = false
        hasCompletedRead = false
        readByteCount = nil
        fe95NotifyChar = nil
        fe95WriteChar = nil
        Task { @MainActor in xiaomiSession.detach() }
        communicationResult = "Chưa kiểm tra giao tiếp"
        connectionStage = "Chưa kết nối"
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothState = central.state
        switch central.state {
        case .poweredOn:
            status = "Bluetooth đã bật. Có thể quét thiết bị."
        case .poweredOff:
            scanTimeout?.cancel()
            central.stopScan()
            status = "Bluetooth đang tắt"
            isScanning = false
            devices.removeAll()
        case .unauthorized:
            scanTimeout?.cancel()
            central.stopScan()
            status = "Chưa cấp quyền Bluetooth cho ứng dụng"
            isScanning = false
        case .unsupported:
            scanTimeout?.cancel()
            central.stopScan()
            status = "Thiết bị này không hỗ trợ Bluetooth LE"
            isScanning = false
        case .resetting:
            status = "Bluetooth đang khởi động lại…"
        case .unknown:
            status = "Đang kiểm tra trạng thái Bluetooth…"
        @unknown default:
            status = "Trạng thái Bluetooth không xác định"
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        receivedAnyAdvertisement = true
        let localName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let discoveredName = [localName, peripheral.name]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty })

        if let index = devices.firstIndex(where: { $0.id == peripheral.identifier }) {
            if let discoveredName {
                devices[index].advertisedName = discoveredName
            }
            devices[index].rssi = RSSI.intValue
        } else if let discoveredName {
            devices.append(BandDevice(
                peripheral: peripheral,
                advertisedName: discoveredName,
                rssi: RSSI.intValue
            ))
        }

        devices.sort {
            if $0.looksLikeBand9 != $1.looksLikeBand9 { return $0.looksLikeBand9 }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connectionTimeout?.cancel()
        connectedPeripheral = peripheral
        connectedName = peripheral.name ?? selectedPeripheralName
        connectionStage = "BLE Connected"
        communicationResult = "Đang khám phá dịch vụ GATT"
        status = "Đã kết nối BLE · đang khám phá GATT"
        peripheral.delegate = self
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        connectionTimeout?.cancel()
        connectedPeripheral = nil
        connectedName = nil
        connectionStage = "Kết nối thất bại"
        communicationResult = error?.localizedDescription ?? "Không rõ nguyên nhân"
        status = "Kết nối thất bại: \(error?.localizedDescription ?? "không rõ nguyên nhân")"
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        connectionTimeout?.cancel()
        connectedPeripheral = nil
        connectedName = nil
        connectionStage = "Đã ngắt kết nối"
        pendingCharacteristicServices.removeAll()
        Task { @MainActor in xiaomiSession.detach() }
        status = error.map { "Đã mất kết nối: \($0.localizedDescription)" } ?? "Đã ngắt kết nối"
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            connectionStage = "GATT discovery failed"
            communicationResult = "Không khám phá được service: \(error.localizedDescription)"
            gattDetails.append("Lỗi khám phá dịch vụ: \(error.localizedDescription)")
            return
        }
        let services = peripheral.services ?? []
        serviceCount = services.count
        guard !services.isEmpty else {
            connectionStage = "BLE Connected · GATT empty"
            communicationResult = "Không có service để kiểm tra giao tiếp"
            gattDetails.append("Thiết bị không công bố GATT service nào.")
            return
        }
        connectionStage = "Đang khám phá GATT"
        pendingCharacteristicServices = Set(services.map { $0.uuid.uuidString })
        for service in services {
            gattDetails.append("Service · \(service.uuid.uuidString)")
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        if let error {
            gattDetails.append("Lỗi characteristic: \(error.localizedDescription)")
            pendingCharacteristicServices.remove(service.uuid.uuidString)
            finishGattDiscoveryIfReady(peripheral: peripheral)
            return
        }
        let characteristics = service.characteristics ?? []
        characteristicCount += characteristics.count
        let serviceUUID = service.uuid.uuidString.uppercased()
        for characteristic in characteristics {
            let p = characteristic.properties
            var flags: [String] = []
            if p.contains(.read) { flags.append("Read") }
            if p.contains(.write) { flags.append("Write") }
            if p.contains(.writeWithoutResponse) { flags.append("Write Without Response") }
            if p.contains(.notify) { flags.append("Notify") }
            if p.contains(.indicate) { flags.append("Indicate") }
            if flags.isEmpty { flags.append("Khác") }
            gattDetails.append("  • \(characteristic.uuid.uuidString) · Service \(service.uuid.uuidString) [\(flags.joined(separator: ", "))]")

            let charUUID = characteristic.uuid.uuidString.uppercased()
            if serviceUUID == "FE95" || serviceUUID.hasSuffix("FE95") {
                if charUUID == "005E" || charUUID.hasPrefix("0000005E") {
                    fe95NotifyChar = characteristic
                } else if charUUID == "005F" || charUUID.hasPrefix("0000005F") {
                    fe95WriteChar = characteristic
                }
            }

            if !hasRequestedRead && p.contains(.read) {
                hasRequestedRead = true
                communicationResult = "Đang đọc \(characteristic.uuid.uuidString) thuộc service \(service.uuid.uuidString)"
                peripheral.readValue(for: characteristic)
            }
        }
        pendingCharacteristicServices.remove(service.uuid.uuidString)
        finishGattDiscoveryIfReady(peripheral: peripheral)
    }

    private func finishGattDiscoveryIfReady(peripheral: CBPeripheral) {
        guard pendingCharacteristicServices.isEmpty else { return }
        if connectionStage != "Communication Verified" {
            connectionStage = "GATT Ready"
        }
        if !hasRequestedRead {
            communicationResult = "GATT đã sẵn sàng."
        } else if !hasCompletedRead {
            communicationResult = "Đã gửi yêu cầu đọc; đang chờ phản hồi."
        }
        status = "GATT đã khám phá xong · \(serviceCount) service · \(characteristicCount) characteristic"

        if let writeChar = fe95WriteChar, let notifyChar = fe95NotifyChar {
            Task { @MainActor in
                xiaomiSession.attach(peripheral: peripheral, writeChar: writeChar, notifyChar: notifyChar)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        Task { @MainActor in
            xiaomiSession.handleNotifyStateUpdated(characteristic: characteristic, error: error)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral.identifier == connectedPeripheral?.identifier else { return }
        if characteristic.uuid == fe95NotifyChar?.uuid {
            if let data = characteristic.value {
                Task { @MainActor in
                    xiaomiSession.handleIncomingBytes(data)
                }
            }
            return
        }
        if let error {
            communicationResult = "Đọc thất bại (\(characteristic.uuid.uuidString)): \(error.localizedDescription)"
            connectionStage = "GATT Ready · Read Failed"
            return
        }
        guard let data = characteristic.value else { return }
        hasCompletedRead = true
        readByteCount = data.count
        connectionStage = "Communication Verified"
        communicationResult = "Đọc thành công \(characteristic.uuid.uuidString) · \(data.count) byte."
        status = "Đã xác nhận giao tiếp GATT · nhận \(data.count) byte"
    }
}

struct StudioView: View {
    @StateObject private var settings = FaceSettings()
    @StateObject private var bluetooth = BandBLEManager()
    @AppStorage("xiaomi_auth_key") private var authKeyHex = ""
    @AppStorage("xiaomi_device_id") private var deviceId = ""
    @AppStorage("face_title") private var faceTitle = "MiBand9 Studio"
    @AppStorage("face_id") private var faceId = Band9FaceCompiler.generateRandomFaceId()

    enum ActivePicker: String, Identifiable {
        case faceFile
        case manifestFiles
        case fontFile
        case binPreview
        var id: String { rawValue }
    }

    struct ExportedFaceItem: Identifiable {
        let id = UUID()
        let url: URL
    }

    @State private var alertMessage: String?
    @State private var showAlert = false
    @State private var activePicker: ActivePicker?
    @State private var exportedFileItem: ExportedFaceItem?
    @State private var extractedKeys: [ExtractedBandKey] = []
    @State private var showKeyPicker = false
    @State private var manifestFeedback: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("WATCH FACE STUDIO").font(.caption.bold()).tracking(1.5).foregroundStyle(.secondary)
                        Text("Thiết kế & cài mặt đồng hồ").font(.title3.bold())
                        Text("Xiaomi Smart Band 9 · BLE V2").font(.caption).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)

                    WatchFaceStudioPanel(
                        settings: settings,
                        onPickFontFile: { activePicker = .fontFile },
                        onPickBinPreview: { activePicker = .binPreview },
                        onInstallBinData: { data, name in
                            installRawFaceData(data, fileName: name)
                        }
                    )

                    WatchfaceInstallPanel(
                        settings: settings,
                        session: bluetooth.xiaomiSession,
                        faceTitle: $faceTitle,
                        faceId: $faceId,
                        onInstallDesigned: installDesignedWatchface,
                        onExportFace: exportDesignedWatchface,
                        onImportFace: { activePicker = .faceFile }
                    )

                    BluetoothConnectionPanel(
                        manager: bluetooth,
                        session: bluetooth.xiaomiSession,
                        authKeyHex: $authKeyHex,
                        deviceId: $deviceId,
                        manifestFeedback: manifestFeedback,
                        onPickManifest: { activePicker = .manifestFiles },
                        onError: { showMessage($0) }
                    )

                    Text("MiBand 9 Studio · v0.4.0").font(.caption2).foregroundStyle(.tertiary)
                }.padding()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .principal) { Text("MiBand 9 Studio").font(.headline) } }
            .alert("Thông báo", isPresented: $showAlert) {
                Button("Đóng", role: .cancel) { }
            } message: {
                Text(alertMessage ?? "")
            }
            .sheet(item: $activePicker) { picker in
                switch picker {
                case .faceFile:
                    DocumentPickerView(contentTypes: [.item], allowsMultipleSelection: false) { urls in
                        activePicker = nil
                        if let url = urls.first {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                                handleImportedFile(.success(url))
                            }
                        }
                    } onCancel: {
                        activePicker = nil
                    }
                case .manifestFiles:
                    DocumentPickerView(contentTypes: [.item], allowsMultipleSelection: true) { urls in
                        activePicker = nil
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                            handleManifestSelection(urls)
                        }
                    } onCancel: {
                        activePicker = nil
                    }
                case .fontFile:
                    DocumentPickerView(contentTypes: [.item], allowsMultipleSelection: true) { urls in
                        activePicker = nil
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                            handleImportedFonts(urls)
                        }
                    } onCancel: {
                        activePicker = nil
                    }
                case .binPreview:
                    DocumentPickerView(contentTypes: [.item], allowsMultipleSelection: false) { urls in
                        activePicker = nil
                        if let url = urls.first {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                                handleBinPreviewFile(url)
                            }
                        }
                    } onCancel: {
                        activePicker = nil
                    }
                }
            }
            .confirmationDialog("Chọn thiết bị từ manifest.sqlite", isPresented: $showKeyPicker, titleVisibility: .visible) {
                ForEach(extractedKeys) { item in
                    Button("\(item.name)\(item.mac.map { " (\($0))" } ?? "")") {
                        applyExtractedKey(item)
                    }
                }
                Button("Hủy", role: .cancel) {}
            }
            .sheet(item: $exportedFileItem) { item in
                ShareSheet(items: [item.url])
            }
        }.tint(settings.accent)
    }

    private func handleManifestSelection(_ urls: [URL]) {
        do {
            let keys = try MiFitnessManifestParser.extractKeys(from: urls)
            if keys.count == 1, let first = keys.first {
                applyExtractedKey(first)
            } else {
                manifestFeedback = "Tìm thấy \(keys.count) thiết bị trong manifest."
                extractedKeys = keys
                showKeyPicker = true
            }
        } catch {
            manifestFeedback = error.localizedDescription
            showMessage(error.localizedDescription)
        }
    }

    private func applyExtractedKey(_ item: ExtractedBandKey) {
        authKeyHex = item.authKey
        if let pid = item.phoneId {
            deviceId = pid
        }
        let msg = "Đã đọc Auth Key từ \(item.name)\(item.phoneId != nil ? " (kèm Device ID)" : "")! Bấm \"Xác thực Mi Band 9\" để kết nối."
        manifestFeedback = msg
        showMessage(msg)
    }

    private func showMessage(_ text: String) {
        alertMessage = text
        showAlert = true
    }

    private func compileCurrentDesign() throws -> Data {
        let uiColors = settings.widgetColors.mapValues { $0.uiColor }
        let uiStrokeColors = settings.widgetStrokeColors.mapValues { $0.uiColor }
        let config = Band9FaceCompiler.DesignConfig(
            faceId: faceId,
            title: faceTitle,
            showSeconds: settings.showSeconds,
            showAMPM: settings.showAMPM,
            showWeekday: settings.showWeekday,
            showDate: settings.showDate,
            showLunarDate: settings.showLunarDate,
            showBattery: settings.showBattery,
            showSteps: settings.showSteps,
            showHeartRate: settings.showHeartRate,
            showCalories: settings.showCalories,
            showDistance: settings.showDistance,
            showStanding: settings.showStanding,
            showWeather: settings.showWeather,
            showBluetooth: settings.showBluetooth,
            showBrandBadge: settings.showBrandBadge,
            timeScale: settings.timeScale,
            accent: UIColor(settings.accent),
            backgroundColor: UIColor(settings.backgroundColor),
            backgroundImage: settings.backgroundImage,
            backgroundDim: settings.backgroundDim,
            backgroundScale: settings.backgroundScale,
            backgroundOffsetX: settings.backgroundOffsetX,
            backgroundOffsetY: settings.backgroundOffsetY,
            positions: settings.positions,
            widgetScales: settings.widgetScales,
            widgetColors: uiColors,
            widgetFonts: settings.widgetFonts,
            widgetLetterSpacings: settings.widgetLetterSpacings,
            widgetScaleX: settings.widgetScaleX,
            widgetScaleY: settings.widgetScaleY,
            widgetStrokeWidths: settings.widgetStrokeWidths,
            widgetStrokeColors: uiStrokeColors
        )
        return try Band9FaceCompiler.compile(config: config)
    }

    private func installDesignedWatchface() {
        Task {
            do {
                let faceData = try compileCurrentDesign()
                try await bluetooth.xiaomiSession.installWatchface(faceData: faceData)
                showMessage("Đã cài đặt và kích hoạt mặt đồng hồ \"\(faceTitle)\" (ID \(faceId)) lên Mi Band 9!")
            } catch {
                showMessage(error.localizedDescription)
            }
        }
    }

    private func exportDesignedWatchface() {
        do {
            let faceData = try compileCurrentDesign()
            let safeTitle = faceTitle
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: " ", with: "_")
            let baseName = safeTitle.isEmpty ? "MiBand9Face" : safeTitle
            let fileName = "\(baseName)_\(faceId).face"
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
            try faceData.write(to: url, options: .atomic)
            exportedFileItem = ExportedFaceItem(url: url)
        } catch {
            showMessage(error.localizedDescription)
        }
    }

    private func handleImportedFonts(_ urls: [URL]) {
        var added: [FontOption] = []
        var lastError: Error?
        for url in urls {
            do {
                let opt = try CustomFontManager.shared.importFont(from: url)
                added.append(opt)
            } catch {
                lastError = error
            }
        }
        if let first = added.first {
            settings.setFontKey(first.id, for: settings.selectedWidget)
            let names = added.map(\.displayName).joined(separator: ", ")
            showMessage("Đã thêm \(added.count) font (\(names)) và áp dụng cho mục \"\(settings.selectedWidget.shortLabel)\"!")
        } else if let lastError {
            showMessage(lastError.localizedDescription)
        }
    }

    private func handleBinPreviewFile(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let parsed = try Band9FaceParser.parse(data: data, fileName: url.lastPathComponent)
            settings.importedBinPreview = parsed
        } catch {
            showMessage(error.localizedDescription)
        }
    }

    private func installRawFaceData(_ data: Data, fileName: String) {
        Task {
            do {
                try await bluetooth.xiaomiSession.installWatchface(faceData: data)
                showMessage("Đã cài đặt mặt đồng hồ từ file \(fileName) lên Mi Band 9!")
            } catch {
                showMessage(error.localizedDescription)
            }
        }
    }

    private func handleImportedFile(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            showMessage("Không mở được file: \(error.localizedDescription)")
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                installRawFaceData(data, fileName: url.lastPathComponent)
            } catch {
                showMessage("Lỗi đọc file: \(error.localizedDescription)")
            }
        }
    }
}

struct WatchfaceInstallPanel: View {
    @ObservedObject var settings: FaceSettings
    @ObservedObject var session: XiaomiBandSession
    @Binding var faceTitle: String
    @Binding var faceId: String
    let onInstallDesigned: () -> Void
    let onExportFace: () -> Void
    let onImportFace: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("BIÊN DỊCH & CÀI ĐẶT (.FACE)", systemImage: "arrow.down.circle")
                .font(.caption.bold()).tracking(1)

            VStack(alignment: .leading, spacing: 8) {
                TextField("Tên mặt đồng hồ", text: $faceTitle)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    TextField("ID 9 chữ số", text: $faceId)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numberPad)
                        .font(.system(.body, design: .monospaced))
                    Button("ID mới") {
                        faceId = Band9FaceCompiler.generateRandomFaceId()
                    }.buttonStyle(.bordered)
                }
            }

            if session.isBusy {
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: session.installProgress)
                    Text("\(session.installStage) (\(Int(session.installProgress * 100))%)")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            Button(action: onInstallDesigned) {
                Label("Cài mặt đồng hồ này lên Mi Band 9", systemImage: "applewatch.radiowaves.left.and.right")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(settings.accent)
            .disabled(!session.isAuthenticated || session.isBusy)

            HStack(spacing: 10) {
                Button(action: onExportFace) {
                    Label("Xuất .face", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button(action: onImportFace) {
                    Label("Cài file .face", systemImage: "doc.badge.plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(!session.isAuthenticated || session.isBusy)
            }

            if !session.isAuthenticated {
                Text("Hãy kết nối BLE và xác thực Auth Key ở bảng trên để bật nút cài đặt trực tiếp lên đồng hồ.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22))
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct DocumentPickerView: UIViewControllerRepresentable {
    let contentTypes: [UTType]
    let allowsMultipleSelection: Bool
    let onPick: ([URL]) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick, onCancel: onCancel)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: contentTypes, asCopy: true)
        picker.allowsMultipleSelection = allowsMultipleSelection
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: ([URL]) -> Void
        let onCancel: () -> Void

        init(onPick: @escaping ([URL]) -> Void, onCancel: @escaping () -> Void) {
            self.onPick = onPick
            self.onCancel = onCancel
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onPick(urls)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCancel()
        }
    }
}

struct BluetoothConnectionPanel: View {
    @ObservedObject var manager: BandBLEManager
    @ObservedObject var session: XiaomiBandSession
    @Binding var authKeyHex: String
    @Binding var deviceId: String
    let manifestFeedback: String?
    let onPickManifest: () -> Void
    let onError: (String) -> Void

    @State private var showGatt = false
    @State private var showLogs = false
    @State private var isAuthenticating = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("KẾT NỐI ĐỒNG HỒ", systemImage: "dot.radiowaves.left.and.right")
                    .font(.caption.bold()).tracking(1)
                Spacer()
                Circle()
                    .fill(session.isAuthenticated ? Color.green : (manager.isConnected ? Color.orange : Color.secondary))
                    .frame(width: 8, height: 8)
                Text(session.isAuthenticated ? "AUTHENTICATED" : manager.connectionStage.uppercased())
                    .font(.caption2.bold()).foregroundStyle(.secondary).lineLimit(1)
            }

            Text(manager.status).font(.subheadline).foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Button {
                    manager.scan()
                } label: {
                    Label(manager.isScanning ? "Đang quét…" : "Quét thiết bị", systemImage: "magnifyingglass")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(manager.bluetoothState != .poweredOn || manager.isScanning || manager.isConnected)

                if manager.isScanning {
                    Button("Dừng") { manager.stopScan() }.buttonStyle(.bordered)
                }
                if manager.isConnected {
                    Button("Ngắt kết nối", role: .destructive) { manager.disconnect() }.buttonStyle(.bordered)
                }
            }

            if let connectedName = manager.connectedName {
                Label(connectedName, systemImage: "watchface.applewatch.case")
                    .font(.subheadline.bold()).foregroundStyle(.green)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("XÁC THỰC XIAOMI (AUTH KEY)").font(.caption2.bold()).foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            onPickManifest()
                        } label: {
                            Label("Chọn manifest.sqlite", systemImage: "doc.text.magnifyingglass")
                                .font(.caption2.bold())
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }

                    if let manifestFeedback {
                        Text(manifestFeedback)
                            .font(.caption2)
                            .foregroundStyle(.blue)
                    }

                    SecureField("Auth Key 32 ký tự hex (ví dụ: 0123abcd...)", text: $authKeyHex)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.caption, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Device ID / phone_id (tùy chọn nếu bị NO_BOUND)", text: $deviceId)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.caption, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button {
                        isAuthenticating = true
                        Task {
                            do {
                                try await session.authenticate(authKeyHex: authKeyHex, deviceId: deviceId)
                            } catch {
                                onError(error.localizedDescription)
                            }
                            isAuthenticating = false
                        }
                    } label: {
                        HStack {
                            if isAuthenticating { ProgressView().controlSize(.small) }
                            Text(session.isAuthenticated ? "Xác thực lại" : "Xác thực Mi Band 9")
                        }.frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!session.isSessionReady || isAuthenticating || authKeyHex.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Text(session.sessionStatus).font(.caption2).foregroundStyle(session.isAuthenticated ? .green : .secondary)
                }
                .padding(10)
                .background(Color(uiColor: .tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 12))

                if session.isAuthenticated {
                    VStack(alignment: .leading, spacing: 4) {
                        if let model = session.modelName { Text("Thiết bị: \(model)") }
                        if let fw = session.firmwareVersion { Text("Firmware: \(fw)") }
                        if let bat = session.batteryLevel { Text("Pin: \(bat)%") }
                        if let used = session.storageUsed, let total = session.storageTotal, total > 0 {
                            let freeMB = Double(total - used) / (1024 * 1024)
                            Text(String(format: "Bộ nhớ trống: %.1f MB", freeMB))
                        }
                        if !session.watchfaces.isEmpty {
                            Divider().padding(.vertical, 2)
                            Text("MẶT ĐỒNG HỒ TRÊN VÒNG (\(session.watchfaces.count))").font(.caption2.bold())
                            ForEach(session.watchfaces) { wf in
                                HStack {
                                    Text(wf.name).lineLimit(1)
                                    if wf.active {
                                        Text("Đang dùng").font(.caption2.bold()).foregroundStyle(.green)
                                    }
                                    Spacer()
                                    if !wf.active {
                                        Button("Dùng") {
                                            Task { try? await session.activateWatchface(id: wf.id) }
                                        }.font(.caption2)
                                    }
                                    if wf.canDelete && !wf.active {
                                        Button("Xóa", role: .destructive) {
                                            Task { try? await session.deleteWatchface(id: wf.id) }
                                        }.font(.caption2)
                                    }
                                }
                            }
                        }
                    }
                    .font(.caption2).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(Color(uiColor: .tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
                }
            }

            if !manager.devices.isEmpty && !manager.isConnected {
                Divider()
                Text("THIẾT BỊ TÌM THẤY").font(.caption2.bold()).foregroundStyle(.secondary)
                ForEach(manager.devices) { device in
                    Button {
                        manager.connect(to: device)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: device.looksLikeBand9 ? "watchface.applewatch.case" : "wave.3.right")
                                .foregroundStyle(device.looksLikeBand9 ? .green : .secondary)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(device.name).font(.subheadline.bold()).foregroundStyle(.primary)
                                Text(device.looksLikeBand9 ? "Xiaomi Smart Band 9" : "Thiết bị BLE lân cận")
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("\(device.rssi) dBm").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            if !session.logs.isEmpty {
                DisclosureGroup("Log giao thức (\(session.logs.count))", isExpanded: $showLogs) {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(session.logs.enumerated()), id: \.offset) { item in
                            Text(item.element)
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .font(.caption2)
            }

            if !manager.gattDetails.isEmpty {
                DisclosureGroup("GATT Services & Characteristics (\(manager.serviceCount)/\(manager.characteristicCount))", isExpanded: $showGatt) {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(manager.gattDetails.enumerated()), id: \.offset) { item in
                            Text(item.element)
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .font(.caption2)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22))
    }
}
