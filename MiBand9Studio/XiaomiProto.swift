import Foundation

// Minimal Protobuf2 wire encoder/decoder for Xiaomi Wear (Vela) commands.
// Field numbers match Gadgetbridge's xiaomi.proto / AstroBox-NG-Module-Pb.

struct ProtoWriter {
    private(set) var data = Data()

    mutating func writeVarint(_ value: UInt64) {
        var v = value
        while v >= 0x80 {
            data.append(UInt8((v & 0x7F) | 0x80))
            v >>= 7
        }
        data.append(UInt8(v))
    }

    mutating func writeTag(_ fieldNumber: Int, wireType: UInt8) {
        writeVarint(UInt64((fieldNumber << 3) | Int(wireType)))
    }

    mutating func writeUInt32(_ fieldNumber: Int, _ value: UInt32) {
        writeTag(fieldNumber, wireType: 0)
        writeVarint(UInt64(value))
    }

    mutating func writeBool(_ fieldNumber: Int, _ value: Bool) {
        writeTag(fieldNumber, wireType: 0)
        writeVarint(value ? 1 : 0)
    }

    mutating func writeFloat(_ fieldNumber: Int, _ value: Float) {
        writeTag(fieldNumber, wireType: 5)
        var bits = value.bitPattern.littleEndian
        withUnsafeBytes(of: &bits) { data.append(contentsOf: $0) }
    }

    mutating func writeBytes(_ fieldNumber: Int, _ bytes: Data) {
        writeTag(fieldNumber, wireType: 2)
        writeVarint(UInt64(bytes.count))
        data.append(bytes)
    }

    mutating func writeString(_ fieldNumber: Int, _ string: String) {
        writeBytes(fieldNumber, Data(string.utf8))
    }
}

struct ProtoField {
    let fieldNumber: Int
    let wireType: UInt8
    let varint: UInt64
    let bytes: Data
}

enum ProtoReader {
    static func parse(_ data: Data) -> [ProtoField] {
        var fields: [ProtoField] = []
        var offset = 0

        func readVarint() -> UInt64? {
            var result: UInt64 = 0
            var shift: UInt64 = 0
            while offset < data.count {
                let b = data[offset]
                offset += 1
                result |= UInt64(b & 0x7F) << shift
                if (b & 0x80) == 0 { return result }
                shift += 7
                if shift >= 64 { return nil }
            }
            return nil
        }

        while offset < data.count {
            guard let tag = readVarint() else { break }
            let fieldNumber = Int(tag >> 3)
            let wireType = UInt8(tag & 0x07)
            switch wireType {
            case 0:
                guard let v = readVarint() else { return fields }
                fields.append(ProtoField(fieldNumber: fieldNumber, wireType: wireType, varint: v, bytes: Data()))
            case 1:
                guard offset + 8 <= data.count else { return fields }
                let slice = data.subdata(in: offset..<(offset + 8))
                offset += 8
                fields.append(ProtoField(fieldNumber: fieldNumber, wireType: wireType, varint: 0, bytes: slice))
            case 2:
                guard let len = readVarint() else { return fields }
                let intLen = Int(len)
                guard intLen >= 0, offset + intLen <= data.count else { return fields }
                let slice = data.subdata(in: offset..<(offset + intLen))
                offset += intLen
                fields.append(ProtoField(fieldNumber: fieldNumber, wireType: wireType, varint: 0, bytes: slice))
            case 5:
                guard offset + 4 <= data.count else { return fields }
                let slice = data.subdata(in: offset..<(offset + 4))
                offset += 4
                fields.append(ProtoField(fieldNumber: fieldNumber, wireType: wireType, varint: 0, bytes: slice))
            default:
                return fields
            }
        }
        return fields
    }
}

struct XiaomiWatchfaceItem: Identifiable, Equatable {
    let id: String
    let name: String
    let active: Bool
    let canDelete: Bool
}

struct XiaomiAppItem: Identifiable {
    let id: String
    let sha: Data
    let versionCode: UInt32
    let canRemove: Bool
    let name: String
}

struct XiaomiCommand {
    var type: UInt32
    var subtype: UInt32?
    var auth: Account?
    var system: System?
    var watchface: Watchface?
    var rpk: Rpk?
    var dataUpload: DataUpload?
    var status: UInt32?

    struct Account {
        var bindStatus: Bool?
        var errorCode: UInt32?
        var userId: String?
        var status: UInt32?
        var appVerify: AppVerify?
        var deviceVerify: DeviceVerify?
        var appConfirm: AppConfirm?
        var authStep4: DeviceConfirm?

        struct AppVerify {
            var nonce: Data
            var deviceId: String?
            var checkDynamicCode: Bool?
        }

        struct DeviceVerify {
            var nonce: Data
            var hmac: Data
        }

        struct AppConfirm {
            var encryptedNonces: Data
            var encryptedDeviceInfo: Data
        }

        struct DeviceConfirm {
            var unknown1: Bool?
        }
    }

    struct CompanionDevice {
        var deviceType: UInt32 // 0 Android, 1 iOS
        var phoneApiLevel: Float
        var phoneName: String
        var unknown3: UInt32
        var region: String

        func encode() -> Data {
            var w = ProtoWriter()
            w.writeUInt32(1, deviceType)
            w.writeFloat(2, phoneApiLevel)
            w.writeString(3, phoneName)
            w.writeUInt32(4, unknown3)
            w.writeString(5, region)
            return w.data
        }
    }

    struct System {
        var batteryLevel: UInt32?
        var serialNumber: String?
        var firmware: String?
        var model: String?
        var storageUsed: UInt64?
        var storageTotal: UInt64?
    }

    struct Watchface {
        var list: [XiaomiWatchfaceItem] = []
        var watchfaceId: String?
        var installStatus: UInt32?
        var installStart: (id: String, size: UInt32)?
    }

    struct Rpk {
        var appList: [XiaomiAppItem] = []
        var installRequest: (packageName: String, versionCode: UInt32, packageSize: UInt32)?
        var installPrepareStatus: UInt32?
        var installResultCode: UInt32?
        var basicInfo: (packageName: String, fingerprint: Data)?
        var launchInfo: (packageName: String, fingerprint: Data, uri: String)?
        var appStatus: (packageName: String, fingerprint: Data, status: UInt32)?
        var messageContent: (packageName: String, fingerprint: Data, content: Data)?
    }

    struct DataUpload {
        var request: (type: UInt32, md5sum: Data, size: UInt32)?
        var ack: (md5sum: Data?, errno: UInt32, resumePosition: UInt32, chunkSize: UInt32)?
    }

    private func encodeBasicInfo(packageName: String, fingerprint: Data) -> Data {
        var bw = ProtoWriter()
        bw.writeString(1, packageName)
        bw.writeBytes(2, fingerprint)
        return bw.data
    }

    func encode() -> Data {
        var w = ProtoWriter()
        w.writeUInt32(1, type)
        if let subtype { w.writeUInt32(2, subtype) }
        if let auth {
            var aw = ProtoWriter()
            if let v = auth.appVerify {
                var vw = ProtoWriter()
                vw.writeBytes(1, v.nonce)
                if let deviceId = v.deviceId { vw.writeString(2, deviceId) }
                if let check = v.checkDynamicCode { vw.writeBool(3, check) }
                aw.writeBytes(30, vw.data)
            }
            if let c = auth.appConfirm {
                var cw = ProtoWriter()
                cw.writeBytes(1, c.encryptedNonces)
                cw.writeBytes(2, c.encryptedDeviceInfo)
                aw.writeBytes(32, cw.data)
            }
            w.writeBytes(3, aw.data)
        }
        if let wf = watchface {
            var ww = ProtoWriter()
            if let id = wf.watchfaceId { ww.writeString(2, id) }
            if let start = wf.installStart {
                var sw = ProtoWriter()
                sw.writeString(1, start.id)
                sw.writeUInt32(2, start.size)
                ww.writeBytes(6, sw.data)
            }
            w.writeBytes(6, ww.data)
        }
        if let rpk {
            var rw = ProtoWriter()
            if let req = rpk.installRequest {
                var iw = ProtoWriter()
                iw.writeString(1, req.packageName)
                iw.writeUInt32(2, req.versionCode)
                iw.writeUInt32(3, req.packageSize)
                rw.writeBytes(2, iw.data)
            }
            if let basic = rpk.basicInfo {
                rw.writeBytes(5, encodeBasicInfo(packageName: basic.packageName, fingerprint: basic.fingerprint))
            }
            if let launch = rpk.launchInfo {
                var lw = ProtoWriter()
                lw.writeBytes(1, encodeBasicInfo(packageName: launch.packageName, fingerprint: launch.fingerprint))
                lw.writeString(2, launch.uri)
                rw.writeBytes(6, lw.data)
            }
            if let st = rpk.appStatus {
                var sw = ProtoWriter()
                sw.writeBytes(1, encodeBasicInfo(packageName: st.packageName, fingerprint: st.fingerprint))
                sw.writeUInt32(2, st.status)
                rw.writeBytes(8, sw.data)
            }
            if let msg = rpk.messageContent {
                var mw = ProtoWriter()
                mw.writeBytes(1, encodeBasicInfo(packageName: msg.packageName, fingerprint: msg.fingerprint))
                mw.writeBytes(2, msg.content)
                rw.writeBytes(9, mw.data)
            }
            w.writeBytes(22, rw.data)
        }
        if let du = dataUpload, let req = du.request {
            var dw = ProtoWriter()
            var rw = ProtoWriter()
            rw.writeUInt32(1, req.type)
            rw.writeBytes(2, req.md5sum)
            rw.writeUInt32(3, req.size)
            dw.writeBytes(1, rw.data)
            w.writeBytes(24, dw.data)
        }
        if let status { w.writeUInt32(100, status) }
        return w.data
    }

    static func decode(_ data: Data) -> XiaomiCommand? {
        let fields = ProtoReader.parse(data)
        var type: UInt32?
        var subtype: UInt32?
        var auth: Account?
        var system: System?
        var watchface: Watchface?
        var rpk: Rpk?
        var dataUpload: DataUpload?
        var status: UInt32?

        for f in fields {
            switch f.fieldNumber {
            case 1: type = UInt32(truncatingIfNeeded: f.varint)
            case 2: subtype = UInt32(truncatingIfNeeded: f.varint)
            case 3: auth = decodeAccount(f.bytes)
            case 4: system = decodeSystem(f.bytes)
            case 6: watchface = decodeWatchface(f.bytes)
            case 22: rpk = decodeRpk(f.bytes)
            case 24: dataUpload = decodeDataUpload(f.bytes)
            case 100: status = UInt32(truncatingIfNeeded: f.varint)
            default: break
            }
        }
        guard let type else { return nil }
        return XiaomiCommand(type: type, subtype: subtype, auth: auth, system: system, watchface: watchface, rpk: rpk, dataUpload: dataUpload, status: status)
    }

    private static func decodeAccount(_ data: Data) -> Account {
        var acc = Account()
        for f in ProtoReader.parse(data) {
            switch f.fieldNumber {
            case 1: acc.bindStatus = f.varint != 0
            case 3: acc.errorCode = UInt32(truncatingIfNeeded: f.varint)
            case 7: acc.userId = String(data: f.bytes, encoding: .utf8)
            case 8: acc.status = UInt32(truncatingIfNeeded: f.varint)
            case 31:
                var nonce = Data()
                var hmac = Data()
                for sf in ProtoReader.parse(f.bytes) {
                    if sf.fieldNumber == 1 { nonce = sf.bytes }
                    if sf.fieldNumber == 2 { hmac = sf.bytes }
                }
                acc.deviceVerify = Account.DeviceVerify(nonce: nonce, hmac: hmac)
            case 33:
                var u1: Bool?
                for sf in ProtoReader.parse(f.bytes) where sf.fieldNumber == 1 {
                    u1 = sf.varint != 0
                }
                acc.authStep4 = Account.DeviceConfirm(unknown1: u1)
            default: break
            }
        }
        return acc
    }

    private static func decodeSystem(_ data: Data) -> System {
        var sys = System()
        for f in ProtoReader.parse(data) {
            switch f.fieldNumber {
            case 2:
                for pf in ProtoReader.parse(f.bytes) where pf.fieldNumber == 1 {
                    for bf in ProtoReader.parse(pf.bytes) where bf.fieldNumber == 1 {
                        sys.batteryLevel = UInt32(truncatingIfNeeded: bf.varint)
                    }
                }
            case 3:
                for df in ProtoReader.parse(f.bytes) {
                    switch df.fieldNumber {
                    case 1: sys.serialNumber = String(data: df.bytes, encoding: .utf8)
                    case 2: sys.firmware = String(data: df.bytes, encoding: .utf8)
                    case 4: sys.model = String(data: df.bytes, encoding: .utf8)
                    default: break
                    }
                }
            case 44:
                for sf in ProtoReader.parse(f.bytes) {
                    if sf.fieldNumber == 1 { sys.storageUsed = sf.varint }
                    if sf.fieldNumber == 2 { sys.storageTotal = sf.varint }
                }
            default: break
            }
        }
        return sys
    }

    private static func decodeWatchface(_ data: Data) -> Watchface {
        var wf = Watchface()
        for f in ProtoReader.parse(data) {
            switch f.fieldNumber {
            case 1:
                for lf in ProtoReader.parse(f.bytes) where lf.fieldNumber == 1 {
                    var id = ""
                    var name = ""
                    var active = false
                    var canDelete = false
                    for wfField in ProtoReader.parse(lf.bytes) {
                        switch wfField.fieldNumber {
                        case 1: id = String(data: wfField.bytes, encoding: .utf8) ?? ""
                        case 2: name = String(data: wfField.bytes, encoding: .utf8) ?? ""
                        case 3: active = wfField.varint != 0
                        case 4: canDelete = wfField.varint != 0
                        default: break
                        }
                    }
                    wf.list.append(XiaomiWatchfaceItem(id: id, name: name.isEmpty ? id : name, active: active, canDelete: canDelete))
                }
            case 2: wf.watchfaceId = String(data: f.bytes, encoding: .utf8)
            case 5: wf.installStatus = UInt32(truncatingIfNeeded: f.varint)
            default: break
            }
        }
        return wf
    }

    private static func decodeRpk(_ data: Data) -> Rpk {
        var rpk = Rpk()
        for f in ProtoReader.parse(data) {
            switch f.fieldNumber {
            case 1:
                for lf in ProtoReader.parse(f.bytes) where lf.fieldNumber == 1 {
                    var id = ""
                    var sha = Data()
                    var versionCode: UInt32 = 1
                    var canRemove = true
                    var name = ""
                    for af in ProtoReader.parse(lf.bytes) {
                        switch af.fieldNumber {
                        case 1: id = String(data: af.bytes, encoding: .utf8) ?? ""
                        case 2: sha = af.bytes
                        case 3: versionCode = UInt32(truncatingIfNeeded: af.varint)
                        case 4: canRemove = af.varint != 0
                        case 5: name = String(data: af.bytes, encoding: .utf8) ?? ""
                        default: break
                        }
                    }
                    if !id.isEmpty {
                        rpk.appList.append(XiaomiAppItem(
                            id: id,
                            sha: sha,
                            versionCode: versionCode,
                            canRemove: canRemove,
                            name: name.isEmpty ? id : name
                        ))
                    }
                }
            case 3:
                for rf in ProtoReader.parse(f.bytes) where rf.fieldNumber == 1 {
                    rpk.installPrepareStatus = UInt32(truncatingIfNeeded: rf.varint)
                }
            case 4:
                for rf in ProtoReader.parse(f.bytes) where rf.fieldNumber == 1 {
                    rpk.installResultCode = UInt32(truncatingIfNeeded: rf.varint)
                }
            default: break
            }
        }
        return rpk
    }

    private static func decodeDataUpload(_ data: Data) -> DataUpload {
        var du = DataUpload()
        for f in ProtoReader.parse(data) where f.fieldNumber == 2 {
            var md5sum: Data?
            var errno: UInt32 = 0
            var resume: UInt32 = 0
            var chunkSize: UInt32 = 2048
            for af in ProtoReader.parse(f.bytes) {
                switch af.fieldNumber {
                case 1: md5sum = af.bytes
                case 2: errno = UInt32(truncatingIfNeeded: af.varint)
                case 4: resume = UInt32(truncatingIfNeeded: af.varint)
                case 5: chunkSize = UInt32(truncatingIfNeeded: af.varint)
                default: break
                }
            }
            du.ack = (md5sum, errno, resume, chunkSize == 0 ? 2048 : chunkSize)
        }
        return du
    }
}
