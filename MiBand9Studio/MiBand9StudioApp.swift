import SwiftUI
import CoreBluetooth

@main
struct MiBand9StudioApp: App {
    var body: some Scene { WindowGroup { StudioView() } }
}

@MainActor
final class FaceSettings: ObservableObject {
    @Published var showSeconds = true
    @Published var showDate = true
    @Published var timeScale = 1.0
    @Published var accent = Color(red: 0.35, green: 0.88, blue: 0.78)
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
        // No service filter: the Mi Band advertising UUID is not yet verified.
        // Duplicate callbacks refresh RSSI and allow a name to arrive later.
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
                status = "Không nhận được quảng bá BLE trong 15 giây. Chưa thể kết luận nguyên nhân từ ứng dụng."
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

        // Prefer the name carried by this advertisement, then fall back to CBPeripheral.name.
        // Ignore empty/whitespace names in the UI, but keep scanning so a later named
        // advertisement from the same peripheral can still add it to the results.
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
            finishGattDiscoveryIfReady()
            return
        }
        let characteristics = service.characteristics ?? []
        characteristicCount += characteristics.count
        for characteristic in characteristics {
            let p = characteristic.properties
            var flags: [String] = []
            if p.contains(.read) { flags.append("Read") }
            if p.contains(.write) { flags.append("Write") }
            if p.contains(.writeWithoutResponse) { flags.append("Write Without Response") }
            if p.contains(.notify) { flags.append("Notify") }
            if p.contains(.indicate) { flags.append("Indicate") }
            if flags.isEmpty { flags.append("Không có thuộc tính đọc/ghi/thông báo phổ biến") }
            gattDetails.append("  • \(characteristic.uuid.uuidString) · Parent service \(service.uuid.uuidString) [\(flags.joined(separator: ", "))]")

            // A read-only probe is safe at the GATT level; never write or enable notifications
            // without a verified Xiaomi protocol/characteristic contract.
            if !hasRequestedRead && p.contains(.read) {
                hasRequestedRead = true
                communicationResult = "Đang đọc \(characteristic.uuid.uuidString) thuộc service \(service.uuid.uuidString)"
                peripheral.readValue(for: characteristic)
            }
        }
        pendingCharacteristicServices.remove(service.uuid.uuidString)
        finishGattDiscoveryIfReady()
    }

    private func finishGattDiscoveryIfReady() {
        guard pendingCharacteristicServices.isEmpty else { return }
        if connectionStage != "Communication Verified" {
            connectionStage = "GATT Ready"
        }
        if !hasRequestedRead {
            communicationResult = "GATT đã sẵn sàng nhưng không có characteristic hỗ trợ Read; chưa xác minh được giao tiếp dữ liệu."
        } else if !hasCompletedRead {
            communicationResult = "Đã gửi yêu cầu đọc; đang chờ phản hồi."
        }
        status = "GATT đã khám phá xong · \(serviceCount) service · \(characteristicCount) characteristic"
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral.identifier == connectedPeripheral?.identifier else { return }
        if let error {
            communicationResult = "Đọc thất bại (\(characteristic.uuid.uuidString)): \(error.localizedDescription)"
            connectionStage = "GATT Ready · Read Failed"
            status = "GATT đã sẵn sàng nhưng đọc dữ liệu thất bại"
            return
        }
        guard let data = characteristic.value else {
            communicationResult = "Có callback đọc nhưng không có payload dữ liệu."
            connectionStage = "GATT Ready · Empty Response"
            return
        }
        hasCompletedRead = true
        readByteCount = data.count
        connectionStage = "Communication Verified"
        communicationResult = "Đọc thành công characteristic \(characteristic.uuid.uuidString) · \(data.count) byte nhận được."
        gattDetails.append("READ OK · \(characteristic.uuid.uuidString) · Parent service \(characteristic.service?.uuid.uuidString ?? "unknown") · \(data.count) byte · \(data.map { String(format: "%02X", $0) }.joined(separator: " "))")
        status = "Đã xác nhận giao tiếp GATT · nhận \(data.count) byte từ thiết bị"
    }
}

struct StudioView: View {
    @StateObject private var settings = FaceSettings()
    @StateObject private var bluetooth = BandBLEManager()
    @State private var showExportNotice = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("WATCH FACE STUDIO").font(.caption.bold()).tracking(1.5).foregroundStyle(.secondary)
                        Text("Thiết kế mặt đồng hồ").font(.title2.bold())
                        Text("Bản thử nghiệm · Xiaomi Smart Band 9").font(.subheadline).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)

                    BluetoothConnectionPanel(manager: bluetooth)

                    VStack(spacing: 12) {
                        Text("XEM TRƯỚC · 192 × 490").font(.caption.bold()).foregroundStyle(.secondary)
                        WatchFacePreview(settings: settings)
                            .aspectRatio(192.0 / 490.0, contentMode: .fit)
                            .frame(maxWidth: 190)
                            .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
                        Text("Mô phỏng theo tỷ lệ màn hình thật; thời gian cập nhật mỗi giây.")
                            .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 18)
                    .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22))

                    VStack(alignment: .leading, spacing: 16) {
                        Text("THÀNH PHẦN").font(.caption.bold()).tracking(1.2).foregroundStyle(.secondary)
                        Toggle("Hiển thị giây", isOn: $settings.showSeconds)
                        Toggle("Hiển thị ngày dương", isOn: $settings.showDate)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Kích thước giờ")
                                Spacer()
                                Text("\(Int(settings.timeScale * 100))%").monospacedDigit().foregroundStyle(.secondary)
                            }
                            Slider(value: $settings.timeScale, in: 0.7...1.35, step: 0.05).tint(settings.accent)
                        }
                        ColorPicker("Màu nhấn", selection: $settings.accent, supportsOpacity: false)
                    }
                    .padding(18).background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22))

                    VStack(alignment: .leading, spacing: 10) {
                        Label("Xuất mặt đồng hồ", systemImage: "square.and.arrow.up").font(.headline)
                        Text("Trạng thái: chưa có bộ biên dịch .face trong ứng dụng. Bản hiện tại chỉ thiết kế và xem trước; chưa tạo được file cài đặt cho vòng tay.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Button { showExportNotice = true } label: {
                            Label("Xem điều kiện còn thiếu", systemImage: "info.circle").frame(maxWidth: .infinity)
                        }.buttonStyle(.borderedProminent).tint(settings.accent)
                    }
                    .padding(18).background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22))

                    Text("MiBand 9 Studio · v0.2.5 (7)").font(.caption2).foregroundStyle(.tertiary)
                }.padding()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .principal) { Text("MiBand 9 Studio").font(.headline) } }
            .alert("Chưa có bộ xuất Watch Face", isPresented: $showExportNotice) {
                Button("Đã hiểu", role: .cancel) { }
            } message: {
                Text("Bản hiện tại mới có giao diện thiết kế và Preview trên iPhone. Chưa có mã biên dịch/đóng gói định dạng .face, chưa có file mẫu hợp lệ được dùng để kiểm thử đầu ra, và chưa xác minh cơ chế xác thực cùng truyền gói tới Mi Band 9. Vì vậy ứng dụng chưa thể tạo file cài đặt hoặc cài mặt đồng hồ. Trạng thái Bluetooth/GATT không làm thay đổi các điều kiện này.")
            }
        }.tint(settings.accent)
    }
}

struct BluetoothConnectionPanel: View {
    @ObservedObject var manager: BandBLEManager

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("KẾT NỐI ĐỒNG HỒ", systemImage: "dot.radiowaves.left.and.right")
                    .font(.caption.bold()).tracking(1)
                Spacer()
                Circle()
                    .fill(manager.isConnected ? Color.green : (manager.bluetoothState == .poweredOn ? Color.orange : Color.secondary))
                    .frame(width: 8, height: 8)
                Text(manager.connectionStage.uppercased())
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
                VStack(alignment: .leading, spacing: 5) {
                    Text("BLE: \(manager.isConnected ? "đã kết nối theo callback iOS" : "chưa xác nhận")")
                    Text("GATT: \(manager.serviceCount) service · \(manager.characteristicCount) characteristic")
                    Text("Giao tiếp: \(manager.communicationResult)")
                }
                .font(.caption2).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(Color(uiColor: .tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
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
                                Text(device.looksLikeBand9 ? "Tên quảng bá phù hợp · cần xác minh GATT" : "Thiết bị BLE lân cận")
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

            if !manager.gattDetails.isEmpty {
                Divider()
                Text("GATT SERVICES & CHARACTERISTICS").font(.caption2.bold()).foregroundStyle(.secondary)
                ForEach(Array(manager.gattDetails.enumerated()), id: \.offset) { item in
                    Text(item.element)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            Text("Ứng dụng chỉ nhận quảng bá BLE, kết nối và khám phá GATT. Nếu vòng không phát quảng bá khi đang được Mi Fitness kết nối, iOS không thể liệt kê vòng chỉ bằng thao tác quét. Không cần hủy ghép đôi để thử.")
                .font(.caption2).foregroundStyle(.tertiary)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22))
    }
}

struct WatchFacePreview: View {
    @ObservedObject var settings: FaceSettings

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let date = timeline.date
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                Text(date.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "en_US"))).uppercased())
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .tracking(2.2).foregroundStyle(settings.accent.opacity(0.9)).padding(.bottom, 16)
                VStack(spacing: -2) {
                    Text(date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted))))
                    HStack(spacing: 5) {
                        Text(date.formatted(.dateTime.minute(.twoDigits)))
                        if settings.showSeconds {
                            Text(date.formatted(.dateTime.second(.twoDigits)))
                                .font(.system(size: 18, weight: .medium, design: .rounded))
                                .foregroundStyle(settings.accent).padding(.top, 12)
                        }
                    }
                }
                .font(.system(size: 47 * settings.timeScale, weight: .light, design: .rounded))
                .monospacedDigit().minimumScaleFactor(0.5).lineLimit(1).foregroundStyle(.white)
                if settings.showDate {
                    Text(date.formatted(.dateTime.day().month(.abbreviated).year()))
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.82)).padding(.top, 18)
                }
                Spacer(minLength: 0)
                HStack(spacing: 5) {
                    Circle().fill(settings.accent).frame(width: 5, height: 5)
                    Text("MI BAND 9").font(.system(size: 8, weight: .semibold, design: .rounded))
                        .tracking(2).foregroundStyle(.white.opacity(0.55))
                }.padding(.bottom, 24)
            }
            .padding(.horizontal, 10).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black).clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 34, style: .continuous).stroke(.white.opacity(0.16), lineWidth: 1))
        }
    }
}
