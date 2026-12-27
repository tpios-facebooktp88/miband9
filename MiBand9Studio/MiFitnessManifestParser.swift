import Foundation
import SQLite3

struct ExtractedBandKey: Identifiable {
    let id = UUID()
    let name: String
    let model: String?
    let mac: String?
    let authKey: String
    let phoneId: String?
}

enum MiFitnessParserError: LocalizedError {
    case noKeysFound
    case sqliteOpenFailed(String)
    case invalidBplist

    var errorDescription: String? {
        switch self {
        case .noKeysFound:
            return "Không tìm thấy Auth Key nào trong file đã chọn. Hãy chọn cùng lúc manifest.sqlite và manifest.sqlite-wal (hoặc cả thư mục VirtualDevice_registerList)."
        case .sqliteOpenFailed(let msg):
            return "Không mở được SQLite: \(msg)"
        case .invalidBplist:
            return "Dữ liệu bplist trong manifest không hợp lệ."
        }
    }
}

enum MiFitnessManifestParser {
    static func extractKeys(from urls: [URL]) throws -> [ExtractedBandKey] {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("miband_manifest_\(UUID().uuidString)")
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        var hasDb = false
        var dataFiles: [String: URL] = [:]

        func copyIfManifestRelated(_ url: URL) throws {
            let name = url.lastPathComponent
            if name == "manifest.sqlite" {
                let dst = tempDir.appendingPathComponent("manifest.sqlite")
                try? fm.removeItem(at: dst)
                try fm.copyItem(at: url, to: dst)
                hasDb = true
            } else if name == "manifest.sqlite-wal" {
                let dst = tempDir.appendingPathComponent("manifest.sqlite-wal")
                try? fm.removeItem(at: dst)
                try fm.copyItem(at: url, to: dst)
            } else if name == "manifest.sqlite-shm" {
                let dst = tempDir.appendingPathComponent("manifest.sqlite-shm")
                try? fm.removeItem(at: dst)
                try? fm.copyItem(at: url, to: dst)
            }
        }

        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }

            var isDir: ObjCBool = false
            if fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                if let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: nil) {
                    for case let fileURL as URL in enumerator {
                        try? copyIfManifestRelated(fileURL)
                        if fileURL.pathComponents.contains("data") {
                            dataFiles[fileURL.lastPathComponent] = fileURL
                        }
                    }
                }
            } else {
                try copyIfManifestRelated(url)
                let parent = url.deletingLastPathComponent()
                let siblingWal = parent.appendingPathComponent("manifest.sqlite-wal")
                if url.lastPathComponent == "manifest.sqlite", fm.fileExists(atPath: siblingWal.path) {
                    try? copyIfManifestRelated(siblingWal)
                }
            }
        }

        guard hasDb else {
            throw MiFitnessParserError.noKeysFound
        }

        let dbPath = tempDir.appendingPathComponent("manifest.sqlite").path
        var db: OpaquePointer?
        // Open temp copy as READWRITE so SQLite can create -shm and replay -wal frames.
        guard sqlite3_open_v2(dbPath, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK, let db else {
            let err = db.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
            if let db { sqlite3_close(db) }
            throw MiFitnessParserError.sqliteOpenFailed(err)
        }
        defer { sqlite3_close(db) }

        var stmt: OpaquePointer?
        let query = "SELECT key, filename, inline_data FROM manifest WHERE key LIKE 'registerList%';"
        guard sqlite3_prepare_v2(db, query, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            let err = String(cString: sqlite3_errmsg(db))
            throw MiFitnessParserError.sqliteOpenFailed(err)
        }
        defer { sqlite3_finalize(stmt) }

        var results: [ExtractedBandKey] = []
        var seenKeys = Set<String>()

        while sqlite3_step(stmt) == SQLITE_ROW {
            var blob: Data?
            if let ptr = sqlite3_column_blob(stmt, 2) {
                let len = Int(sqlite3_column_bytes(stmt, 2))
                if len > 0 {
                    blob = Data(bytes: ptr, count: len)
                }
            }
            if blob == nil, let cName = sqlite3_column_text(stmt, 1) {
                let fname = String(cString: cName)
                if let fileURL = dataFiles[fname] {
                    blob = try? Data(contentsOf: fileURL)
                }
            }
            guard let blob, blob.count > 8, String(data: blob.prefix(6), encoding: .ascii) == "bplist" else {
                continue
            }
            if let extracted = try? parseRegisterList(blob: blob) {
                for item in extracted {
                    let dedup = "\(item.authKey):\(item.mac ?? item.name)"
                    if !seenKeys.contains(dedup) {
                        seenKeys.insert(dedup)
                        results.append(item)
                    }
                }
            }
        }

        if results.isEmpty {
            throw MiFitnessParserError.noKeysFound
        }
        return results
    }

    // MARK: - Minimal bplist00 + NSKeyedArchiver Parser

    private indirect enum PlistValue {
        case null
        case bool(Bool)
        case int(Int64)
        case double(Double)
        case data(Data)
        case string(String)
        case uid(Int)
        case array([PlistValue])
        case dict([String: PlistValue])

        var stringValue: String? {
            if case .string(let s) = self {
                let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                return t.isEmpty ? nil : t
            }
            return nil
        }
    }

    private static func parseRegisterList(blob: Data) throws -> [ExtractedBandKey] {
        let root = try parseBplist(blob)
        let unarchived = try unarchive(root)

        let items: [PlistValue]
        if case .array(let arr) = unarchived {
            items = arr
        } else {
            items = [unarchived]
        }

        var out: [ExtractedBandKey] = []
        for item in items {
            guard case .dict(let d) = item else { continue }
            let rawKey = (d["encryptKey"]?.stringValue ?? d["encrypt_key"]?.stringValue ?? "")
                .lowercased()
                .replacingOccurrences(of: "0x", with: "")
            guard rawKey.count == 32, rawKey.allSatisfy({ $0.isHexDigit }) else { continue }

            var phoneId: String?
            if case .dict(let detail) = d["detail"] {
                phoneId = detail["phone_id"]?.stringValue
            }
            if phoneId == nil {
                phoneId = d["virtualAppID"]?.stringValue
            }

            let name = d["name"]?.stringValue ?? "Xiaomi Band"
            let model = d["model"]?.stringValue
            let mac = d["mac"]?.stringValue ?? d["randomMac"]?.stringValue
            out.append(ExtractedBandKey(name: name, model: model, mac: mac, authKey: rawKey, phoneId: phoneId))
        }
        return out
    }

    private static func parseBplist(_ b: Data) throws -> PlistValue {
        guard b.count >= 40, String(data: b.prefix(6), encoding: .ascii) == "bplist" else {
            throw MiFitnessParserError.invalidBplist
        }
        let t = b.count - 32
        let offSize = Int(b[t + 6])
        let refSize = Int(b[t + 7])
        let numObjects = Int(readUInt(b, at: t + 8, len: 8))
        let topIndex = Int(readUInt(b, at: t + 16, len: 8))
        let offsetTableOffset = Int(readUInt(b, at: t + 24, len: 8))

        guard offSize > 0, refSize > 0, numObjects > 0, offsetTableOffset + numObjects * offSize <= t else {
            throw MiFitnessParserError.invalidBplist
        }

        func objectOffset(_ idx: Int) -> Int {
            Int(readUInt(b, at: offsetTableOffset + idx * offSize, len: offSize))
        }

        func readCount(_ at: Int) -> (Int, Int) {
            let low = Int(b[at] & 0x0F)
            if low != 0x0F { return (low, at + 1) }
            let intMarker = b[at + 1]
            let len = 1 << Int(intMarker & 0x0F)
            return (Int(readUInt(b, at: at + 2, len: len)), at + 2 + len)
        }

        var visiting = Set<Int>()

        func parseObject(index: Int) throws -> PlistValue {
            guard index >= 0, index < numObjects, !visiting.contains(index) else {
                throw MiFitnessParserError.invalidBplist
            }
            visiting.insert(index)
            defer { visiting.remove(index) }
            return try parseAt(objectOffset(index))
        }

        func parseAt(_ at: Int) throws -> PlistValue {
            guard at < t else { throw MiFitnessParserError.invalidBplist }
            let marker = b[at]
            let kind = marker >> 4
            switch kind {
            case 0x0:
                if marker == 0x08 { return .bool(false) }
                if marker == 0x09 { return .bool(true) }
                return .null
            case 0x1:
                let len = 1 << Int(marker & 0x0F)
                return .int(Int64(bitPattern: readUInt(b, at: at + 1, len: len)))
            case 0x2:
                return .double(0)
            case 0x3:
                return .double(0)
            case 0x4:
                let (n, start) = readCount(at)
                guard start + n <= t else { throw MiFitnessParserError.invalidBplist }
                return .data(b.subdata(in: start..<(start + n)))
            case 0x5:
                let (n, start) = readCount(at)
                guard start + n <= t else { throw MiFitnessParserError.invalidBplist }
                return .string(String(data: b.subdata(in: start..<(start + n)), encoding: .ascii) ?? "")
            case 0x6:
                let (n, start) = readCount(at)
                guard start + n * 2 <= t else { throw MiFitnessParserError.invalidBplist }
                let sub = b.subdata(in: start..<(start + n * 2))
                return .string(String(data: sub, encoding: .utf16BigEndian) ?? "")
            case 0x8:
                let len = Int(marker & 0x0F) + 1
                return .uid(Int(readUInt(b, at: at + 1, len: len)))
            case 0xA, 0xC:
                let (n, start) = readCount(at)
                var arr: [PlistValue] = []
                arr.reserveCapacity(n)
                for k in 0..<n {
                    let ref = Int(readUInt(b, at: start + k * refSize, len: refSize))
                    arr.append(try parseObject(index: ref))
                }
                return .array(arr)
            case 0xD:
                let (n, start) = readCount(at)
                var dict: [String: PlistValue] = [:]
                for k in 0..<n {
                    let keyRef = Int(readUInt(b, at: start + k * refSize, len: refSize))
                    let valRef = Int(readUInt(b, at: start + (n + k) * refSize, len: refSize))
                    let keyVal = try parseObject(index: keyRef)
                    let val = try parseObject(index: valRef)
                    if let keyStr = keyVal.stringValue {
                        dict[keyStr] = val
                    }
                }
                return .dict(dict)
            default:
                throw MiFitnessParserError.invalidBplist
            }
        }

        return try parseObject(index: topIndex)
    }

    private static func readUInt(_ b: Data, at: Int, len: Int) -> UInt64 {
        var v: UInt64 = 0
        for i in 0..<len where at + i < b.count {
            v = (v << 8) | UInt64(b[at + i])
        }
        return v
    }

    private static func unarchive(_ root: PlistValue) throws -> PlistValue {
        guard case .dict(let rootDict) = root,
              case .array(let objects)? = rootDict["$objects"],
              let top = rootDict["$top"] else {
            throw MiFitnessParserError.invalidBplist
        }

        func resolve(_ v: PlistValue, depth: Int) throws -> PlistValue {
            guard depth <= 64 else { throw MiFitnessParserError.invalidBplist }
            switch v {
            case .uid(let idx):
                guard idx >= 0, idx < objects.count else { return .null }
                let obj = objects[idx]
                if case .string(let s) = obj, s == "$null" { return .null }
                return try resolve(obj, depth: depth + 1)
            case .array(let arr):
                return .array(try arr.map { try resolve($0, depth: depth + 1) })
            case .dict(let d):
                if let objs = d["NS.objects"], d["NS.keys"] == nil {
                    return try resolve(objs, depth: depth + 1)
                }
                if let keysVal = d["NS.keys"], let valsVal = d["NS.objects"],
                   case .array(let keys) = try resolve(keysVal, depth: depth + 1),
                   case .array(let vals) = try resolve(valsVal, depth: depth + 1) {
                    var out: [String: PlistValue] = [:]
                    for (k, val) in zip(keys, vals) {
                        if let ks = k.stringValue {
                            out[ks] = val
                        }
                    }
                    return .dict(out)
                }
                if let s = d["NS.string"] {
                    return try resolve(s, depth: depth + 1)
                }
                var out: [String: PlistValue] = [:]
                for (k, val) in d where k != "$class" {
                    out[k] = try resolve(val, depth: depth + 1)
                }
                return .dict(out)
            default:
                return v
            }
        }

        var resolvedTop = try resolve(top, depth: 0)
        for _ in 0..<4 {
            if case .dict(let d) = resolvedTop, d.count == 1 {
                if let next = d["root"] ?? d["list"] {
                    resolvedTop = next
                    continue
                }
            }
            break
        }
        return resolvedTop
    }
}
