import Foundation
import CoreBluetooth
import UIKit
import Compression

enum XiaomiBandError: LocalizedError {
    case missingBleV2Characteristics
    case notAuthenticated
    case authFailed(String)
    case wrongAuthKey
    case commandTimeout(String)
    case watchfaceRejected(UInt32)
    case watchfaceAlreadyExists(String)
    case uploadRefused(UInt32)
    case invalidWatchfaceFile(String)
    case invalidRpkFile(String)
    case rpkRejected(UInt32)
    case appNotInstalled(String)
    case connectionLost

    var errorDescription: String? {
        switch self {
        case .missingBleV2Characteristics:
            return "Thiết bị không có service FE95 với characteristic 005E (Notify) và 005F (Write)."
        case .notAuthenticated:
            return "Chưa xác thực phiên Xiaomi với đồng hồ."
        case .authFailed(let msg):
            return "Xác thực thất bại: \(msg)"
        case .wrongAuthKey:
            return "Auth key không khớp với đồng hồ (sai HMAC)."
        case .commandTimeout(let what):
            return "Hết thời gian chờ phản hồi từ đồng hồ (\(what))."
        case .watchfaceRejected(let status):
            return "Đồng hồ từ chối cài mặt đồng hồ (mã \(status))."
        case .watchfaceAlreadyExists(let id):
            return "Mặt đồng hồ ID \(id) đã tồn tại trên đồng hồ. Hãy đổi ID hoặc xóa mặt cũ trước."
        case .uploadRefused(let errno):
            return "Đồng hồ từ chối nhận file DataUpload (errno \(errno))."
        case .invalidWatchfaceFile(let reason):
            return "File .face không hợp lệ: \(reason)"
        case .invalidRpkFile(let reason):
            return "File .rpk không hợp lệ: \(reason)"
        case .rpkRejected(let status):
            return status == 2
                ? "Đồng hồ từ chối chữ ký .rpk (VERIFY_FAILED)."
                : "Đồng hồ từ chối cài app .rpk (mã \(status))."
        case .appNotInstalled(let pkg):
            return "Chưa cài app \(pkg) (DanDuong.rpk) trên đồng hồ. Hãy vào tab Ứng dụng để cài trước khi dẫn đường."
        case .connectionLost:
            return "Mất kết nối Bluetooth trong khi truyền dữ liệu."
        }
    }
}

@MainActor
final class XiaomiBandSession: ObservableObject {
    @Published private(set) var isSessionReady = false
    @Published private(set) var isAuthenticated = false
    @Published private(set) var isBusy = false
    @Published private(set) var sessionStatus = "Chưa khởi tạo phiên Xiaomi"
    @Published private(set) var installProgress: Double = 0
    @Published private(set) var installStage = ""
    @Published private(set) var logs: [String] = []

    @Published private(set) var modelName: String?
    @Published private(set) var firmwareVersion: String?
    @Published private(set) var batteryLevel: UInt32?
    @Published private(set) var storageUsed: UInt64?
    @Published private(set) var storageTotal: UInt64?
    @Published private(set) var watchfaces: [XiaomiWatchfaceItem] = []
    @Published private(set) var installedApps: [XiaomiAppItem] = []

    nonisolated init() {}

    private weak var peripheral: CBPeripheral?
    private var writeChar: CBCharacteristic?
    private var notifyChar: CBCharacteristic?

    // V2 framing state
    private var rxBuffer = Data()
    private var nextSeq: UInt8 = 0
    private var unacked: [(seq: UInt8, frame: Data)] = []
    private var txWindow = 32
    private var resendTimer: Timer?
    private var timeoutsWithoutAck = 0
    private var windowWaiters: [CheckedContinuation<Void, Never>] = []

    // Auth state
    private var authKey = Data()
    private var authDeviceId = ""
    private var phoneNonce = Data()
    private var encKey = Data()
    private var decKey = Data()
    private var encNonce = Data()
    private var decNonce = Data()
    private var authAttempts: [AuthAttempt] = []
    private var authAttemptIndex = 0
    private var useIosSessionProfile = false
    private var authContinuation: CheckedContinuation<Void, Error>?

    private struct AuthAttempt {
        let id: String
        let deviceId: String?
        let checkDynamicCode: Bool
        let iosProfile: Bool
    }

    // Pending request waiters
    private var commandWaiters: [(id: UUID, match: (XiaomiCommand) -> Bool, continuation: CheckedContinuation<XiaomiCommand, Error>)] = []

    func log(_ message: String) {
        let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        logs.append("[\(timestamp)] \(message)")
        if logs.count > 120 {
            logs.removeFirst(logs.count - 120)
        }
    }

    func attach(peripheral: CBPeripheral, writeChar: CBCharacteristic, notifyChar: CBCharacteristic) {
        self.peripheral = peripheral
        self.writeChar = writeChar
        self.notifyChar = notifyChar
        resetSessionState()
        log("Đã tìm thấy BLE V2 (FE95 / 005E / 005F). Đang bật Notify…")
        sessionStatus = "Đang bật Notify 005E…"
        peripheral.setNotifyValue(true, for: notifyChar)
    }

    func detach() {
        peripheral = nil
        writeChar = nil
        notifyChar = nil
        failAllWaiters(XiaomiBandError.connectionLost)
        resetSessionState()
    }

    private func resetSessionState() {
        isSessionReady = false
        isAuthenticated = false
        isBusy = false
        rxBuffer.removeAll()
        resetV2Window()
        modelName = nil
        firmwareVersion = nil
        batteryLevel = nil
        storageUsed = nil
        storageTotal = nil
        watchfaces = []
        installedApps = []
        sessionStatus = "Chưa khởi tạo phiên Xiaomi"
    }

    private func resetV2Window() {
        nextSeq = 0
        unacked.removeAll()
        timeoutsWithoutAck = 0
        resendTimer?.invalidate()
        resendTimer = nil
        let waiters = windowWaiters
        windowWaiters.removeAll()
        waiters.forEach { $0.resume() }
    }

    private func failAllWaiters(_ error: Error) {
        authContinuation?.resume(throwing: error)
        authContinuation = nil
        let waiters = commandWaiters
        commandWaiters.removeAll()
        waiters.forEach { $0.continuation.resume(throwing: error) }
        let wWaiters = windowWaiters
        windowWaiters.removeAll()
        wWaiters.forEach { $0.resume() }
    }

    func handleNotifyStateUpdated(characteristic: CBCharacteristic, error: Error?) {
        guard characteristic.uuid == notifyChar?.uuid else { return }
        if let error {
            sessionStatus = "Lỗi bật Notify: \(error.localizedDescription)"
            log("Lỗi Notify: \(error.localizedDescription)")
            return
        }
        if characteristic.isNotifying {
            log("Notify 005E đã bật. Sẵn sàng gửi Session Config.")
            isSessionReady = true
            sessionStatus = "Sẵn sàng xác thực (BLE V2)"
        }
    }

    // MARK: - V2 Framing

    private func encodeV2Frame(type: UInt8, seq: UInt8, payload: Data) -> Data {
        var frame = Data(capacity: 8 + payload.count)
        frame.append(0xA5)
        frame.append(0xA5)
        frame.append(type & 0x0F)
        frame.append(seq)
        var len = UInt16(payload.count).littleEndian
        withUnsafeBytes(of: &len) { frame.append(contentsOf: $0) }
        var crc = MiBandCrypto.crc16ARC(payload).littleEndian
        withUnsafeBytes(of: &crc) { frame.append(contentsOf: $0) }
        frame.append(payload)
        return frame
    }

    private func sessionConfigPayload(iosProfile: Bool) -> Data {
        if iosProfile {
            let os = ProcessInfo.processInfo.operatingSystemVersion
            let name = Data(UIDevice.current.name.utf8.prefix(64))
            var p = Data([
                0x01,
                0x01, 0x03, 0x00, 0x01, 0x00, 0x00,
                0x07, 0x03, 0x00, UInt8(os.majorVersion & 0xFF), UInt8(os.minorVersion & 0xFF), UInt8(os.patchVersion & 0xFF),
                0x02, 0x02, 0x00, 0xFF, 0xFF,
                0x05, 0x01, 0x00, 0x01,
                0x06, UInt8(name.count & 0xFF), UInt8((name.count >> 8) & 0xFF)
            ])
            p.append(name)
            p.append(contentsOf: [
                0x03, 0x02, 0x00, 0x10, 0x00,
                0x04, 0x02, 0x00, 0x98, 0x3A
            ])
            return p
        }
        return Data([
            0x01,
            0x01, 0x03, 0x00, 0x01, 0x00, 0x00,
            0x02, 0x02, 0x00, 0x00, 0xFC,
            0x03, 0x02, 0x00, 0x20, 0x00,
            0x04, 0x02, 0x00, 0x10, 0x27
        ])
    }

    private func writeRawToBand(_ data: Data) {
        guard let peripheral, let writeChar else { return }
        let writeType: CBCharacteristicWriteType = writeChar.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        let mtu = max(20, peripheral.maximumWriteValueLength(for: writeType))
        var offset = 0
        while offset < data.count {
            let end = min(offset + mtu, data.count)
            let chunk = data.subdata(in: offset..<end)
            peripheral.writeValue(chunk, for: writeChar, type: writeType)
            offset = end
        }
    }

    private func sendSessionConfig(iosProfile: Bool) {
        resetV2Window()
        rxBuffer.removeAll()
        let payload = sessionConfigPayload(iosProfile: iosProfile)
        log("→ Gửi V2 Session Config (\(iosProfile ? "iOS" : "chuẩn"), \(payload.count) B)")
        writeRawToBand(encodeV2Frame(type: 2, seq: 0, payload: payload))
    }

    func handleIncomingBytes(_ data: Data) {
        rxBuffer.append(data)
        while rxBuffer.count >= 8 {
            if rxBuffer[0] != 0xA5 || rxBuffer[1] != 0xA5 {
                if let next = rxBuffer.dropFirst().firstIndex(of: 0xA5) {
                    rxBuffer.removeSubrange(0..<next)
                } else {
                    rxBuffer.removeAll()
                }
                continue
            }
            let len = Int(rxBuffer[4]) | (Int(rxBuffer[5]) << 8)
            let totalSize = 8 + len
            guard rxBuffer.count >= totalSize else { return }

            let type = rxBuffer[2] & 0x0F
            let seq = rxBuffer[3]
            let expectedCRC = UInt16(rxBuffer[6]) | (UInt16(rxBuffer[7]) << 8)
            let payload = rxBuffer.subdata(in: 8..<totalSize)
            rxBuffer.removeSubrange(0..<totalSize)

            guard MiBandCrypto.crc16ARC(payload) == expectedCRC else {
                log("⚠ Lỗi CRC16 frame, bỏ qua")
                continue
            }
            handleV2Packet(type: type, seq: seq, payload: payload)
        }
    }

    private func handleV2Packet(type: UInt8, seq: UInt8, payload: Data) {
        switch type {
        case 2: // SESSION_CONFIG
            if payload.count >= 4 {
                // Parse txWindow if present
                var off = 1
                while payload.count - off >= 3 {
                    let key = payload[off]
                    let sz = Int(payload[off + 1]) | (Int(payload[off + 2]) << 8)
                    off += 3
                    guard payload.count - off >= sz else { break }
                    if key == 3 && sz == 2 {
                        let win = Int(payload[off]) | (Int(payload[off + 1]) << 8)
                        txWindow = max(1, min(32, win))
                    }
                    off += sz
                }
            }
            log("← Nhận Session Config (window=\(txWindow))")
            sendAuthStep1CurrentAttempt()
        case 3: // DATA
            writeRawToBand(encodeV2Frame(type: 1, seq: seq, payload: Data()))
            guard payload.count >= 2 else { return }
            let channel = payload[0] & 0x0F
            let opCode = payload[1]
            var body = payload.subdata(in: 2..<payload.count)
            if opCode == 2 {
                guard !decKey.isEmpty else { return }
                do {
                    body = try MiBandCrypto.aesCTR(key: decKey, iv: decKey, data: body)
                } catch {
                    log("⚠ Lỗi giải mã AES-CTR: \(error.localizedDescription)")
                    return
                }
            }
            if channel == 1 {
                handleProtoCommand(body)
            }
        case 1: // ACK
            onAck(seq: seq)
        case 0: // NACK
            onNack(expected: seq)
        default:
            break
        }
    }

    private func onAck(seq: UInt8) {
        guard let idx = unacked.firstIndex(where: { $0.seq == seq }) else { return }
        unacked.removeSubrange(0...idx)
        timeoutsWithoutAck = 0
        resendTimer?.invalidate()
        resendTimer = nil
        if !unacked.isEmpty { armResend() }
        let waiters = windowWaiters
        windowWaiters.removeAll()
        waiters.forEach { $0.resume() }
    }

    private func onNack(expected: UInt8) {
        onAck(seq: expected &- 1)
        guard unacked.first?.seq == expected else { return }
        log("⚠ Đồng hồ yêu cầu gửi lại từ seq \(expected)")
        resendAll()
    }

    private func resendAll() {
        for item in unacked {
            writeRawToBand(item.frame)
        }
        armResend()
    }

    private func armResend() {
        guard resendTimer == nil else { return }
        resendTimer = Timer.scheduledTimer(withTimeInterval: 10.0, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.resendTimer = nil
                guard !self.unacked.isEmpty else { return }
                self.timeoutsWithoutAck += 1
                if self.timeoutsWithoutAck >= 3 {
                    self.log("⚠ Đồng hồ không phản hồi ACK sau 3 lần thử")
                    self.failAllWaiters(XiaomiBandError.commandTimeout("ACK"))
                    return
                }
                self.log("⚠ Timeout ACK seq \(self.unacked[0].seq), gửi lại…")
                self.resendAll()
            }
        }
    }

    private func sendV2(channel: UInt8, body: Data, encrypt: Bool) async throws {
        while unacked.count >= txWindow {
            await withCheckedContinuation { cont in
                windowWaiters.append(cont)
            }
        }
        var finalBody = body
        if encrypt {
            guard !encKey.isEmpty else { throw XiaomiBandError.notAuthenticated }
            finalBody = try MiBandCrypto.aesCTR(key: encKey, iv: encKey, data: body)
        }
        let opCode: UInt8 = encrypt ? 2 : 1
        var payload = Data([channel & 0x0F, opCode])
        payload.append(finalBody)

        let seq = nextSeq
        nextSeq = nextSeq &+ 1
        let frame = encodeV2Frame(type: 3, seq: seq, payload: payload)
        unacked.append((seq: seq, frame: frame))
        writeRawToBand(frame)
        armResend()
    }

    // MARK: - Auth Handshake

    func authenticate(authKeyHex: String, deviceId: String = "") async throws {
        guard isSessionReady else { throw XiaomiBandError.missingBleV2Characteristics }
        let keyData = try MiBandCrypto.parseAuthKey(authKeyHex)
        self.authKey = keyData
        self.authDeviceId = deviceId.trimmingCharacters(in: .whitespacesAndNewlines)
        self.isAuthenticated = false
        self.encKey = Data()
        self.decKey = Data()

        var attempts: [AuthAttempt] = [
            AuthAttempt(id: "nonce", deviceId: nil, checkDynamicCode: false, iosProfile: false)
        ]
        if !authDeviceId.isEmpty {
            attempts.append(AuthAttempt(id: "deviceId", deviceId: authDeviceId, checkDynamicCode: false, iosProfile: false))
            if let head = authDeviceId.split(separator: "_").first, UUID(uuidString: String(head)) != nil {
                attempts.append(AuthAttempt(id: "uuid-upper", deviceId: String(head).uppercased(), checkDynamicCode: false, iosProfile: false))
                attempts.append(AuthAttempt(id: "uuid-lower", deviceId: String(head).lowercased(), checkDynamicCode: false, iosProfile: false))
            }
            attempts.append(AuthAttempt(id: "ios+deviceId", deviceId: authDeviceId, checkDynamicCode: false, iosProfile: true))
        }
        attempts.append(AuthAttempt(id: "ios+nonce", deviceId: nil, checkDynamicCode: false, iosProfile: true))

        self.authAttempts = attempts
        self.authAttemptIndex = 0
        self.useIosSessionProfile = false
        self.sessionStatus = "Đang xác thực với Mi Band 9…"

        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            self.authContinuation = cont
            self.sendSessionConfig(iosProfile: false)
        }

        try? await refreshDeviceInfo()
        try? await refreshWatchfaces()
    }

    private func sendAuthStep1CurrentAttempt() {
        guard authContinuation != nil, authAttemptIndex < authAttempts.count else { return }
        let attempt = authAttempts[authAttemptIndex]
        if attempt.iosProfile != useIosSessionProfile {
            useIosSessionProfile = attempt.iosProfile
            sendSessionConfig(iosProfile: useIosSessionProfile)
            return
        }
        do {
            phoneNonce = try MiBandCrypto.randomBytes(16)
            log("→ Auth bước 1 (\(attempt.id))")
            let cmd = XiaomiCommand(
                type: 1,
                subtype: 26,
                auth: .init(appVerify: .init(nonce: phoneNonce, deviceId: attempt.deviceId, checkDynamicCode: attempt.checkDynamicCode ? true : nil))
            )
            Task {
                try? await self.sendV2(channel: 1, body: cmd.encode(), encrypt: false)
            }
        } catch {
            authContinuation?.resume(throwing: error)
            authContinuation = nil
        }
    }

    private func handleProtoCommand(_ data: Data) {
        guard let cmd = XiaomiCommand.decode(data) else {
            log("⚠ Không giải mã được protobuf (\(data.count) B)")
            return
        }

        // Auth flow
        if cmd.type == 1 && cmd.subtype == 26 {
            if let dv = cmd.auth?.deviceVerify {
                handleAuthStep2(watchNonce: dv.nonce, watchHmac: dv.hmac)
            } else if let errCode = cmd.auth?.errorCode {
                log("← Auth bước 1 bị từ chối: errorCode=\(errCode)")
                authAttemptIndex += 1
                if authAttemptIndex < authAttempts.count {
                    sendAuthStep1CurrentAttempt()
                } else {
                    let msg = errCode == 4 ? "NO_BOUND (4) — Đồng hồ chưa nhận diện thiết bị này hoặc sai auth key/device ID." : "Mã lỗi \(errCode)"
                    sessionStatus = "Xác thực thất bại"
                    authContinuation?.resume(throwing: XiaomiBandError.authFailed(msg))
                    authContinuation = nil
                }
            }
            return
        }

        if cmd.type == 1 && cmd.subtype == 27 {
            if cmd.auth?.authStep4 != nil || cmd.status == nil || cmd.status == 0 {
                isAuthenticated = true
                sessionStatus = "Đã xác thực Xiaomi · Sẵn sàng cài mặt đồng hồ"
                log("✓ Xác thực Xiaomi thành công!")
                authContinuation?.resume()
                authContinuation = nil
            } else {
                let err = XiaomiBandError.authFailed("Bước 2 thất bại (status \(cmd.status ?? 0))")
                authContinuation?.resume(throwing: err)
                authContinuation = nil
            }
            return
        }

        // Passive updates
        if cmd.type == 2 && cmd.subtype == 2, let sys = cmd.system {
            modelName = sys.model ?? modelName
            firmwareVersion = sys.firmware ?? firmwareVersion
        } else if cmd.type == 2 && cmd.subtype == 1, let bat = cmd.system?.batteryLevel {
            batteryLevel = bat
        } else if cmd.type == 2 && cmd.subtype == 62, let sys = cmd.system {
            storageUsed = sys.storageUsed
            storageTotal = sys.storageTotal
        } else if cmd.type == 4 && cmd.subtype == 0, let wf = cmd.watchface {
            watchfaces = wf.list
        } else if cmd.type == 20 && cmd.subtype == 0, let rpk = cmd.rpk {
            installedApps = rpk.appList
        }

        // Resolve matching waiter
        if let idx = commandWaiters.firstIndex(where: { $0.match(cmd) }) {
            let waiter = commandWaiters.remove(at: idx)
            waiter.continuation.resume(returning: cmd)
        }
    }

    private func handleAuthStep2(watchNonce: Data, watchHmac: Data) {
        let derived = MiBandCrypto.deriveAuthKeys(secretKey: authKey, phoneNonce: phoneNonce, watchNonce: watchNonce)
        decKey = derived.subdata(in: 0..<16)
        encKey = derived.subdata(in: 16..<32)
        decNonce = derived.subdata(in: 32..<36)
        encNonce = derived.subdata(in: 36..<40)

        let expectedHmac = MiBandCrypto.hmacSHA256(key: decKey, data: watchNonce + phoneNonce)
        guard expectedHmac == watchHmac else {
            log("✗ HMAC không khớp — Auth key sai!")
            sessionStatus = "Sai Auth key"
            authContinuation?.resume(throwing: XiaomiBandError.wrongAuthKey)
            authContinuation = nil
            return
        }

        do {
            let region = Locale.current.region?.identifier ?? "VN"
            let deviceInfo = XiaomiCommand.CompanionDevice(
                deviceType: 1, // iOS
                phoneApiLevel: 18,
                phoneName: "MiBand9Studio",
                unknown3: 224,
                region: region
            ).encode()
            var ccmNonce = Data(capacity: 12)
            ccmNonce.append(encNonce)
            ccmNonce.append(contentsOf: [0, 0, 0, 0, 0, 0, 0, 0])
            let encryptedDeviceInfo = try MiBandCrypto.ccmEncrypt(key: encKey, nonce: ccmNonce, plain: deviceInfo, tagLen: 4)
            let encryptedNonces = MiBandCrypto.hmacSHA256(key: encKey, data: phoneNonce + watchNonce)

            log("→ Auth bước 2 (gửi appConfirm)")
            let cmd = XiaomiCommand(
                type: 1,
                subtype: 27,
                auth: .init(appConfirm: .init(encryptedNonces: encryptedNonces, encryptedDeviceInfo: encryptedDeviceInfo))
            )
            Task {
                try? await self.sendV2(channel: 1, body: cmd.encode(), encrypt: false)
            }
        } catch {
            authContinuation?.resume(throwing: error)
            authContinuation = nil
        }
    }

    // MARK: - Commands

    private func sendRequest(_ cmd: XiaomiCommand, what: String, timeout: TimeInterval = 12.0, match: @escaping (XiaomiCommand) -> Bool) async throws -> XiaomiCommand {
        guard isAuthenticated else { throw XiaomiBandError.notAuthenticated }
        let id = UUID()
        return try await withCheckedThrowingContinuation { cont in
            commandWaiters.append((id: id, match: match, continuation: cont))
            Task {
                do {
                    try await self.sendV2(channel: 1, body: cmd.encode(), encrypt: true)
                } catch {
                    if let idx = self.commandWaiters.firstIndex(where: { $0.id == id }) {
                        let w = self.commandWaiters.remove(at: idx)
                        w.continuation.resume(throwing: error)
                    }
                }
            }
            Task {
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                if let idx = self.commandWaiters.firstIndex(where: { $0.id == id }) {
                    let w = self.commandWaiters.remove(at: idx)
                    w.continuation.resume(throwing: XiaomiBandError.commandTimeout(what))
                }
            }
        }
    }

    private func waitForCommand(what: String, timeout: TimeInterval = 15.0, match: @escaping (XiaomiCommand) -> Bool) async throws -> XiaomiCommand {
        let id = UUID()
        return try await withCheckedThrowingContinuation { cont in
            commandWaiters.append((id: id, match: match, continuation: cont))
            Task {
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                if let idx = self.commandWaiters.firstIndex(where: { $0.id == id }) {
                    let w = self.commandWaiters.remove(at: idx)
                    w.continuation.resume(throwing: XiaomiBandError.commandTimeout(what))
                }
            }
        }
    }

    func refreshDeviceInfo() async throws {
        _ = try? await sendRequest(XiaomiCommand(type: 2, subtype: 2), what: "DeviceInfo", timeout: 5) { $0.type == 2 && $0.subtype == 2 }
        _ = try? await sendRequest(XiaomiCommand(type: 2, subtype: 1), what: "Battery", timeout: 5) { $0.type == 2 && $0.subtype == 1 }
        _ = try? await sendRequest(XiaomiCommand(type: 2, subtype: 62), what: "Storage", timeout: 5) { $0.type == 2 && $0.subtype == 62 }
        _ = try? await refreshApps()
    }

    func refreshApps() async throws {
        _ = try await sendRequest(XiaomiCommand(type: 20, subtype: 0), what: "AppList", timeout: 8) { $0.type == 20 && $0.subtype == 0 }
    }

    func launchApp(packageName: String, sha: Data? = nil, uri: String = "pages/index") async throws {
        guard isAuthenticated else { throw XiaomiBandError.notAuthenticated }
        if installedApps.isEmpty {
            try? await refreshApps()
        }
        let fingerprint = sha ?? installedApps.first(where: { $0.id == packageName })?.sha ?? Data()
        if fingerprint.isEmpty {
            log("⚠ Không tìm thấy app \(packageName) trong danh sách đồng hồ (\(installedApps.count) app). Hãy cài DanDuong.rpk trước khi mở.")
            throw XiaomiBandError.appNotInstalled(packageName)
        } else {
            log("→ Mở app trên đồng hồ: \(packageName) (\(uri))")
        }
        let cmd = XiaomiCommand(
            type: 20,
            subtype: 4,
            rpk: .init(launchInfo: (packageName: packageName, fingerprint: fingerprint, uri: uri))
        )
        if let resp = try? await sendRequest(cmd, what: "LaunchApp", timeout: 3, match: { $0.type == 20 && $0.subtype == 4 }) {
            let st = resp.status ?? 0
            log("← LaunchApp(\(uri)) status=\(st)")
            if st != 0 && !uri.isEmpty {
                let fallbackCmd = XiaomiCommand(
                    type: 20,
                    subtype: 4,
                    rpk: .init(launchInfo: (packageName: packageName, fingerprint: fingerprint, uri: ""))
                )
                if let fbResp = try? await sendRequest(fallbackCmd, what: "LaunchAppFallback", timeout: 3, match: { $0.type == 20 && $0.subtype == 4 }) {
                    log("← LaunchApp(\"\") status=\(fbResp.status ?? 0)")
                }
            }
        }
    }

    func deleteApp(_ app: XiaomiAppItem) async throws {
        guard isAuthenticated else { throw XiaomiBandError.notAuthenticated }
        log("→ Xóa app \(app.id)")
        let cmd = XiaomiCommand(
            type: 20,
            subtype: 3,
            rpk: .init(basicInfo: (packageName: app.id, fingerprint: app.sha))
        )
        try await sendV2(channel: 1, body: cmd.encode(), encrypt: true)
        try? await Task.sleep(nanoseconds: 800_000_000)
        try? await refreshApps()
    }

    func sendAppStatus(packageName: String, sha: Data, connected: Bool) async throws {
        guard isAuthenticated else { throw XiaomiBandError.notAuthenticated }
        let cmd = XiaomiCommand(
            type: 20,
            subtype: 7,
            rpk: .init(appStatus: (packageName: packageName, fingerprint: sha, status: connected ? 1 : 2))
        )
        try await sendV2(channel: 1, body: cmd.encode(), encrypt: true)
    }

    func sendAppMessage(packageName: String, sha: Data, content: Data) async throws {
        guard isAuthenticated else { throw XiaomiBandError.notAuthenticated }
        let cmd = XiaomiCommand(
            type: 20,
            subtype: 8,
            rpk: .init(messageContent: (packageName: packageName, fingerprint: sha, content: content))
        )
        try await sendV2(channel: 1, body: cmd.encode(), encrypt: true)
    }

    func sendNavigationUpdate(
        dir: String,
        dist: String,
        road: String,
        eta: String,
        speed: String = "",
        speedLimit: String = "",
        showTime: Bool = true,
        showEta: Bool = true,
        showSpeed: Bool = true,
        showCamera: Bool = false,
        vibrate: Bool = true,
        arrowColor: String = "#0a84ff",
        packageName: String = "com.miband9studio.nav",
        launchIfNeeded: Bool = true
    ) async throws {
        guard isAuthenticated else { throw XiaomiBandError.notAuthenticated }
        if installedApps.first(where: { $0.id == packageName }) == nil {
            try? await refreshApps()
        }
        guard let app = installedApps.first(where: { $0.id == packageName }), !app.sha.isEmpty else {
            throw XiaomiBandError.appNotInstalled(packageName)
        }
        let sha = app.sha

        if launchIfNeeded {
            try await launchApp(packageName: packageName, sha: sha, uri: "pages/index")
            try? await Task.sleep(nanoseconds: 600_000_000)
        }

        try? await sendAppStatus(packageName: packageName, sha: sha, connected: true)
        let payload: [String: Any] = [
            "dir": dir,
            "dist": dist,
            "road": road,
            "eta": eta,
            "spd": speed,
            "lim": speedLimit,
            "st": showTime,
            "se": showEta,
            "ss": showSpeed,
            "sc": showCamera,
            "ac": arrowColor,
            "vib": vibrate
        ]
        let json = try JSONSerialization.data(withJSONObject: payload, options: [])
        try await sendAppMessage(packageName: packageName, sha: sha, content: json)
    }

    func sendNavigationStop(packageName: String = "com.miband9studio.nav") async {
        guard isAuthenticated,
              let app = installedApps.first(where: { $0.id == packageName }),
              !app.sha.isEmpty else { return }
        if let json = try? JSONSerialization.data(withJSONObject: ["cmd": "exit"], options: []) {
            try? await sendAppMessage(packageName: packageName, sha: app.sha, content: json)
        }
        try? await sendAppStatus(packageName: packageName, sha: app.sha, connected: false)
    }

    func refreshWatchfaces() async throws {
        _ = try await sendRequest(XiaomiCommand(type: 4, subtype: 0), what: "WatchfaceList", timeout: 8) { $0.type == 4 && $0.subtype == 0 }
    }

    func activateWatchface(id: String) async throws {
        try await sendV2(channel: 1, body: XiaomiCommand(type: 4, subtype: 1, watchface: .init(watchfaceId: id)).encode(), encrypt: true)
        try? await Task.sleep(nanoseconds: 500_000_000)
        try? await refreshWatchfaces()
    }

    func deleteWatchface(id: String) async throws {
        try await sendV2(channel: 1, body: XiaomiCommand(type: 4, subtype: 2, watchface: .init(watchfaceId: id)).encode(), encrypt: true)
        try? await Task.sleep(nanoseconds: 800_000_000)
        try? await refreshWatchfaces()
    }

    // MARK: - RPK App Installation

    static func parseRpkManifest(from rpkData: Data) throws -> (packageName: String, versionCode: UInt32, name: String) {
        guard rpkData.count > 22, rpkData[0] == 0x50, rpkData[1] == 0x4B else {
            throw XiaomiBandError.invalidRpkFile("File không phải định dạng ZIP/.rpk hợp lệ.")
        }

        func readU16(_ pos: Int) -> UInt16 {
            UInt16(rpkData[pos]) | (UInt16(rpkData[pos + 1]) << 8)
        }
        func readU32(_ pos: Int) -> UInt32 {
            UInt32(rpkData[pos])
                | (UInt32(rpkData[pos + 1]) << 8)
                | (UInt32(rpkData[pos + 2]) << 16)
                | (UInt32(rpkData[pos + 3]) << 24)
        }

        // Locate End of Central Directory (0x06054b50)
        let minOffset = max(0, rpkData.count - 65_557)
        var eocdPos: Int?
        var scan = rpkData.count - 22
        while scan >= minOffset {
            if rpkData[scan] == 0x50 && rpkData[scan + 1] == 0x4B && rpkData[scan + 2] == 0x05 && rpkData[scan + 3] == 0x06 {
                eocdPos = scan
                break
            }
            scan -= 1
        }
        guard let eocd = eocdPos else {
            throw XiaomiBandError.invalidRpkFile("Không tìm thấy thư mục ZIP (EOCD).")
        }

        let cdOffset = Int(readU32(eocd + 16))
        let cdSize = Int(readU32(eocd + 12))
        guard cdOffset >= 0, cdOffset + cdSize <= rpkData.count else {
            throw XiaomiBandError.invalidRpkFile("Central Directory bị lỗi.")
        }

        var cursor = cdOffset
        while cursor + 46 <= cdOffset + cdSize {
            guard rpkData[cursor] == 0x50 && rpkData[cursor + 1] == 0x4B && rpkData[cursor + 2] == 0x01 && rpkData[cursor + 3] == 0x02 else {
                break
            }
            let method = readU16(cursor + 10)
            let compSize = Int(readU32(cursor + 20))
            let uncompSize = Int(readU32(cursor + 24))
            let nameLen = Int(readU16(cursor + 28))
            let extraLen = Int(readU16(cursor + 30))
            let commentLen = Int(readU16(cursor + 32))
            let localOffset = Int(readU32(cursor + 42))

            let nameStart = cursor + 46
            guard nameStart + nameLen <= rpkData.count else { break }
            let fileName = String(data: rpkData.subdata(in: nameStart..<(nameStart + nameLen)), encoding: .utf8) ?? ""
            cursor = nameStart + nameLen + extraLen + commentLen

            if fileName == "manifest.json" {
                guard localOffset + 30 <= rpkData.count,
                      rpkData[localOffset] == 0x50, rpkData[localOffset + 1] == 0x4B else { continue }
                let lNameLen = Int(readU16(localOffset + 26))
                let lExtraLen = Int(readU16(localOffset + 28))
                let dataStart = localOffset + 30 + lNameLen + lExtraLen
                guard dataStart + compSize <= rpkData.count else { continue }
                let compressed = rpkData.subdata(in: dataStart..<(dataStart + compSize))

                let manifestData: Data
                if method == 0 {
                    manifestData = compressed
                } else if method == 8 {
                    let cap = max(uncompSize, 16_384)
                    var outBuf = [UInt8](repeating: 0, count: cap)
                    let decodedCount = compressed.withUnsafeBytes { srcPtr -> Int in
                        guard let base = srcPtr.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                        return compression_decode_buffer(&outBuf, cap, base, compressed.count, nil, COMPRESSION_ZLIB)
                    }
                    guard decodedCount > 0 else {
                        throw XiaomiBandError.invalidRpkFile("Không thể giải nén manifest.json.")
                    }
                    manifestData = Data(outBuf.prefix(decodedCount))
                } else {
                    continue
                }

                if let obj = try? JSONSerialization.jsonObject(with: manifestData) as? [String: Any],
                   let pkg = obj["package"] as? String, !pkg.isEmpty {
                    let ver = (obj["versionCode"] as? NSNumber)?.uint32Value ?? 1
                    let name = (obj["name"] as? String) ?? pkg
                    return (pkg, ver, name)
                }
            }
        }

        throw XiaomiBandError.invalidRpkFile("Không tìm thấy manifest.json hợp lệ bên trong file .rpk.")
    }

    func installRpk(rpkData: Data, packageName: String? = nil, versionCode: UInt32? = nil) async throws {
        guard isAuthenticated else { throw XiaomiBandError.notAuthenticated }
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        let parsed = try? Self.parseRpkManifest(from: rpkData)
        let pkgId = packageName ?? parsed?.packageName ?? "com.miband9studio.nav"
        let ver = versionCode ?? parsed?.versionCode ?? 1
        let appTitle = parsed?.name ?? pkgId

        installProgress = 0
        installStage = "Đang xin phép cài app \(appTitle)…"
        log("→ Cài app .rpk \(pkgId) v\(ver) (\(rpkData.count) byte)")

        let startReply = try await sendRequest(
            XiaomiCommand(type: 20, subtype: 1, rpk: .init(installRequest: (packageName: pkgId, versionCode: ver, packageSize: UInt32(rpkData.count)))),
            what: "AppInstallStart"
        ) { $0.type == 20 && $0.subtype == 1 }

        let status = startReply.rpk?.installPrepareStatus ?? 0
        if status != 0 {
            throw XiaomiBandError.rpkRejected(status)
        }

        // DataUpload type 64 (RPK)
        installStage = "Đang khởi tạo DataUpload (.rpk)…"
        let md5sum = MiBandCrypto.md5(rpkData)
        let uploadReply = try await sendRequest(
            XiaomiCommand(type: 22, subtype: 0, dataUpload: .init(request: (type: 64, md5sum: md5sum, size: UInt32(rpkData.count)))),
            what: "DataUploadRpk"
        ) { $0.type == 22 && $0.subtype == 0 }

        guard let ack = uploadReply.dataUpload?.ack else {
            throw XiaomiBandError.uploadRefused(999)
        }
        if ack.errno != 0 {
            throw XiaomiBandError.uploadRefused(ack.errno)
        }

        let chunkSize = max(64, Int(ack.chunkSize))
        let resume = min(Int(ack.resumePosition), rpkData.count)

        var body = Data()
        body.append(0x00)
        body.append(64) // UPLOAD_TYPE_RPK
        body.append(md5sum)
        var sizeLE = UInt32(rpkData.count).littleEndian
        withUnsafeBytes(of: &sizeLE) { body.append(contentsOf: $0) }
        body.append(rpkData.subdata(in: resume..<rpkData.count))
        var crcLE = MiBandCrypto.crc32(body).littleEndian
        withUnsafeBytes(of: &crcLE) { body.append(contentsOf: $0) }

        let partSize = max(32, chunkSize - 6)
        let totalParts = (body.count + partSize - 1) / partSize

        installStage = "Đang truyền app \(appTitle) lên Mi Band 9…"
        for idx in 0..<totalParts {
            guard peripheral?.state == .connected else { throw XiaomiBandError.connectionLost }
            let start = idx * partSize
            let end = min(start + partSize, body.count)
            let part = body.subdata(in: start..<end)

            var framePayload = Data(capacity: 4 + part.count)
            var totalLE = UInt16(totalParts).littleEndian
            var indexLE = UInt16(idx + 1).littleEndian
            withUnsafeBytes(of: &totalLE) { framePayload.append(contentsOf: $0) }
            withUnsafeBytes(of: &indexLE) { framePayload.append(contentsOf: $0) }
            framePayload.append(part)

            try await sendV2(channel: 2, body: framePayload, encrypt: false)
            installProgress = Double(idx + 1) / Double(totalParts)
        }

        installStage = "Đang chờ đồng hồ xác nhận nhận đủ dữ liệu .rpk…"
        log("→ Đã gửi \(totalParts) gói .rpk, đang chờ ACK (\(unacked.count) gói)…")
        try await waitForUnackedDrain(timeout: 25.0)

        installStage = "Đang chờ Mi Band 9 xác nhận cài đặt app…"
        log("✓ Đồng hồ đã ACK đủ \(totalParts) gói .rpk. Chờ kết quả cài đặt (20/2)…")
        if let result = try? await waitForCommand(
            what: "AppInstallConfirm",
            timeout: 15
        ) { $0.type == 20 && $0.subtype == 2 } {
            let code = result.rpk?.installResultCode ?? 0
            if code != 0 {
                throw XiaomiBandError.rpkRejected(code)
            }
        }
        try? await Task.sleep(nanoseconds: 1_200_000_000)
        try? await refreshApps()
        if installedApps.contains(where: { $0.id == pkgId }) {
            installStage = "Đã cài app \(appTitle) thành công!"
            log("✓ Xác nhận app \(pkgId) đã có trên đồng hồ!")
        } else {
            installStage = "Đã gửi xong nhưng chưa thấy app \(pkgId) trên đồng hồ!"
            log("⚠ Chưa thấy app \(pkgId) trong danh sách (\(installedApps.count) app). Firmware có thể đã từ chối chữ ký .rpk.")
        }
    }

    // MARK: - Watchface Installation

    static func parseWatchfaceId(from faceData: Data) throws -> String {
        guard faceData.count >= 0x80 else {
            throw XiaomiBandError.invalidWatchfaceFile("File quá nhỏ (\(faceData.count) byte).")
        }
        if faceData[0] == 0x50 && faceData[1] == 0x4B {
            throw XiaomiBandError.invalidWatchfaceFile("Đây là file ứng dụng .rpk/.zip (Quick App), không phải mặt đồng hồ .face (5A A5). Hãy dùng nút cài app .rpk.")
        }
        guard faceData[0] == 0x5A, faceData[1] == 0xA5 else {
            throw XiaomiBandError.invalidWatchfaceFile("Thiếu header 5A A5.")
        }
        let slice = faceData.subdata(in: 0x28..<0x68)
        let nulIndex = slice.firstIndex(of: 0) ?? slice.count
        guard let id = String(data: slice.prefix(nulIndex), encoding: .ascii), !id.isEmpty, id.allSatisfy(\.isNumber) else {
            throw XiaomiBandError.invalidWatchfaceFile("Không tìm thấy ID số hợp lệ tại offset 0x28.")
        }
        return id
    }

    private func waitForUnackedDrain(timeout: TimeInterval = 20.0) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !unacked.isEmpty {
            guard peripheral?.state == .connected else {
                throw XiaomiBandError.connectionLost
            }
            if Date() >= deadline {
                throw XiaomiBandError.commandTimeout("ACK gói cuối (\(unacked.count) gói chưa xác nhận)")
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    func installWatchface(faceData: Data) async throws {
        guard isAuthenticated else { throw XiaomiBandError.notAuthenticated }
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        let faceId = try Self.parseWatchfaceId(from: faceData)
        installProgress = 0
        installStage = "Đang xin phép cài đặt mặt đồng hồ (ID \(faceId))…"
        log("→ Cài mặt đồng hồ ID \(faceId) (\(faceData.count) byte)")

        let startReply = try await sendRequest(
            XiaomiCommand(type: 4, subtype: 4, watchface: .init(installStart: (id: faceId, size: UInt32(faceData.count)))),
            what: "WatchfaceInstallStart"
        ) { $0.type == 4 && $0.subtype == 4 }

        let status = startReply.watchface?.installStatus ?? 0
        if status == 2 {
            throw XiaomiBandError.watchfaceAlreadyExists(faceId)
        }
        if status != 0 {
            throw XiaomiBandError.watchfaceRejected(status)
        }

        // DataUpload type 16 (Watchface)
        installStage = "Đang khởi tạo DataUpload…"
        let md5sum = MiBandCrypto.md5(faceData)
        let uploadReply = try await sendRequest(
            XiaomiCommand(type: 22, subtype: 0, dataUpload: .init(request: (type: 16, md5sum: md5sum, size: UInt32(faceData.count)))),
            what: "DataUploadStart"
        ) { $0.type == 22 && $0.subtype == 0 }

        guard let ack = uploadReply.dataUpload?.ack else {
            throw XiaomiBandError.uploadRefused(999)
        }
        if ack.errno != 0 {
            throw XiaomiBandError.uploadRefused(ack.errno)
        }

        let chunkSize = max(64, Int(ack.chunkSize))
        let resume = min(Int(ack.resumePosition), faceData.count)
        log("Upload: chunkSize=\(chunkSize), resume=\(resume), size=\(faceData.count)")

        var body = Data()
        body.append(0x00)
        body.append(16) // UPLOAD_TYPE_WATCHFACE
        body.append(md5sum)
        var sizeLE = UInt32(faceData.count).littleEndian
        withUnsafeBytes(of: &sizeLE) { body.append(contentsOf: $0) }
        body.append(faceData.subdata(in: resume..<faceData.count))
        var crcLE = MiBandCrypto.crc32(body).littleEndian
        withUnsafeBytes(of: &crcLE) { body.append(contentsOf: $0) }

        // chunkSize covers V2 DATA header (2 B) + total/index (4 B) + part
        let partSize = max(32, chunkSize - 6)
        let totalParts = (body.count + partSize - 1) / partSize

        installStage = "Đang truyền mặt đồng hồ lên Mi Band 9…"
        for idx in 0..<totalParts {
            guard peripheral?.state == .connected else { throw XiaomiBandError.connectionLost }
            let start = idx * partSize
            let end = min(start + partSize, body.count)
            let part = body.subdata(in: start..<end)

            var framePayload = Data(capacity: 4 + part.count)
            var totalLE = UInt16(totalParts).littleEndian
            var indexLE = UInt16(idx + 1).littleEndian
            withUnsafeBytes(of: &totalLE) { framePayload.append(contentsOf: $0) }
            withUnsafeBytes(of: &indexLE) { framePayload.append(contentsOf: $0) }
            framePayload.append(part)

            try await sendV2(channel: 2, body: framePayload, encrypt: false)
            installProgress = Double(idx + 1) / Double(totalParts)
        }

        installStage = "Đang chờ đồng hồ xác nhận nhận đủ dữ liệu…"
        log("→ Đã gửi \(totalParts) gói, đang chờ ACK (\(unacked.count) gói)…")
        try await waitForUnackedDrain(timeout: 25.0)

        installStage = "Đang kích hoạt mặt đồng hồ mới…"
        log("✓ Đồng hồ đã ACK đủ \(totalParts) gói. Chờ ghi bộ nhớ…")
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        try await activateWatchface(id: faceId)

        if let installed = watchfaces.first(where: { $0.id == faceId }) {
            installStage = installed.active ? "Đã cài đặt và kích hoạt thành công!" : "Đã cài vào vòng (chưa tự chuyển sang mặt mới)."
            log("✓ Xác nhận mặt ID \(faceId) đã có trên vòng (active=\(installed.active))")
        } else {
            installStage = "Đã gửi xong nhưng chưa thấy ID \(faceId) trong danh sách vòng!"
            log("⚠ Chưa thấy mặt ID \(faceId) trong danh sách (\(watchfaces.count) mặt). Kiểm tra dung lượng hoặc định dạng .face.")
        }
    }
}
