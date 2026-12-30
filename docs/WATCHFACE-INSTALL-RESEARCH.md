# Xiaomi Smart Band 9 Watch Face Installation Research

Status: research only; no watch-face transfer commands are enabled in the app.

## Verified in this repository

- The iOS app currently scans and connects with CoreBluetooth, discovers GATT services/characteristics, and may read a characteristic with the Read property.
- It does not implement Xiaomi authentication, BLE V2 framing, protobuf commands, DataUpload, a Band 9 face compiler, or watch-face installation.
- A CoreBluetooth connection callback is not proof that the proprietary Xiaomi session is authenticated or ready for file transfer.

## Watch-face file format

The Band 9 uses a v2 `.face` watch-face package. Public research for device type 366 / 192×490 documents the `5A A5 34 12` header and the package layout. The independent `brigealong/miband9-face-packer` project reports a byte-identical rebuild of a public Band 9 sample and a real Band 9 install/render test through Gadgetbridge. Its compiler supports a limited set of components (static image, image list, digital number, analog hands, AOD) and explicitly rejects unsupported shapes rather than silently dropping them.

References:
- https://github.com/brigealong/miband9-face-packer
- https://github.com/brigealong/miband9-face-packer/blob/main/docs/FORMAT.zh-CN.md
- https://github.com/Vadim170/miband9-minimal-analog

This is sufficient evidence to select a documented format and compiler strategy, but not proof that an arbitrary generated package will be accepted by every Band 9 firmware.

## Transfer protocol research

The public `ptrinh/miband-hack` research documents the Xiaomi watch-face install sequence:

1. Send Watchface install preparation (command type 4, subtype 4) with the numeric face ID and package size.
2. Require a successful install-preparation response before sending file data.
3. Upload the package using DataUpload type 16.
4. Set the installed face using the watch-face ID command (type 4, subtype 1).
5. Treat the install as successful only after a device response confirms the operation; a successful BLE write alone is not sufficient.

The DataUpload envelope includes the file type, MD5, byte length, package bytes, and CRC32, split into indexed chunks. Exact packet framing, sequence/ACK handling, and error paths must be ported and tested as a complete protocol, not approximated.

References:
- https://github.com/ptrinh/miband-hack
- https://github.com/ptrinh/miband-hack/blob/main/docs/protocol.md
- https://github.com/Freeyourgadget/Gadgetbridge

## Transport and authentication blockers

- Xiaomi devices can support BLE and/or Bluetooth Classic depending on model/firmware. Gadgetbridge documents that some devices support multiple connection types and that the working type may need to be selected explicitly.
- The public MiBand Hack project documents a BLE V2 route for a Band 9 on macOS (service FE95, notify characteristic 005E, write characteristic 005F), while its protocol notes also describe the normal Band 9 family as Bluetooth Classic/SPP. These reports are not sufficient to assume that every Band 9 firmware exposes the same install-capable BLE route.
- The app must inspect the connected watch's actual GATT table. The presence of FE95/005E/005F is a necessary protocol clue for the documented BLE V2 path, not proof that authentication or installation is available.
- Xiaomi authentication uses an auth key and a nonce/HMAC-based handshake. Gadgetbridge's documentation says Xiaomi protobuf devices require a Xiaomi token/auth key. A normal BLE connection does not replace this key.
- Therefore “independent from Mi Fitness while installing” is technically distinct from “never needing an auth key.” A standalone iOS app can potentially use a user-supplied/imported key and then communicate directly, but this repository has not implemented or verified that path.
- Do not unpair, reset, or change the existing Mi Fitness binding as part of research.

References:
- https://freeyourgadget.codeberg.page/gadgetbridge_org/basics/topics/xiaomi-protobuf/
- https://freeyourgadget.codeberg.page/gadgetbridge_org/gadgets/wearables/xiaomi/
- https://github.com/ptrinh/miband-hack/blob/main/README.md
- https://github.com/ptrinh/miband-hack/blob/main/docs/protocol.md

## Safe implementation order

1. Read and record the exact GATT service/characteristic UUIDs from the real Band 9 while connected. Do not infer them from the advertised device name.
2. Establish whether this exact firmware exposes the documented BLE V2 service and both 005E/005F characteristics.
3. Add a secure, user-controlled auth-key import mechanism; never log or commit the key. Do not fetch account credentials or silently access Mi Fitness data.
4. Implement and unit-test the protocol framing, protobuf messages, nonce/HMAC/HKDF authentication, CRC, chunk transfer, ACK/NACK/retry, and timeouts against public vectors or a simulator.
5. Implement a narrowly scoped Band 9 face compiler/exporter and validate its output structurally against public samples.
6. Only then enable a guarded install UI. Start with a harmless known-good public Band 9 face, check battery/storage and model compatibility, and require explicit user confirmation before transfer.
7. Keep firmware flashing and all unverified commands out of scope.

## Current decision

No install code has been added. The current app's GATT discovery is useful groundwork, but authentication, the correct transport for this exact firmware, and end-to-end transfer have not been proven. Do not display “Installed” or “Communication verified for watch-face installation” until the watch returns the relevant protocol response.


## Real-device GATT evidence and current limitation (2026-12-27)

A user-provided screenshot from MiBand 9 Studio on a real iPhone records the peripheral name Xiaomi Smart Band 9 7E65, CoreBluetooth BLE connection callback, 6 discovered services, 10 characteristics, and a successful read of characteristic 0050 returning 02 00 61. The screenshot lists services FE95, FDAB, 3802, CC353442-BE58-4EA2-876E-11D8D6976366, 180A, and 180F. It also lists 005E and 005F with Write Without Response and Notify properties.

**Important evidence boundary:** the screenshot's old UI printed all service UUIDs first and then all characteristics without a parent-service label. It therefore does not prove which service owns 0050, 005E, or 005F. The app source already receives the owning CBService in didDiscoverCharacteristicsFor service, so version 0.2.4/build 6 adds the parent service UUID to each characteristic row and to the successful-read record. This is a read-only observability improvement; it does not write, subscribe, pair, authenticate, or transfer data.

The next real-device capture must show the parent service for 005E and 005F. Until then, the BLE V2 transport path is **not confirmed for this exact band/firmware**.

## Updated protocol findings (2026-12-27)

- Gadgetbridge's current Xiaomi device documentation lists Mi Band 9 as requiring a vendor-app pairing token/auth key. Its Xiaomi protobuf documentation describes authentication/encryption as supported protocol features and warns that some Xiaomi devices may use BLE or Bluetooth Classic depending on firmware. Direct communication without Mi Fitness active may still require a previously provisioned Xiaomi auth key; the key cannot be assumed to be generated locally.
- Public Band 9 BLE V2 research associates service FE95 with notify 005E and write 005F, but this repository's screenshot does not yet establish the parent-service mapping. Treat this as a candidate route only.
- The Band 9 .face research documents the 168-byte header, 88-byte face descriptors, resource indexes, image/widget payloads, and RLE RGB565+alpha encoding. The public packer reports a byte-identical rebuild of a sample package. This supports a narrowly scoped compiler, but does not prove installation through this iPhone app or acceptance by every firmware.
- A separate public protocol reference documents watch-face preparation, DataUpload, checksums/chunking, and face-selection commands. Those command details must be ported as a complete framed protocol with responses and ACK handling; no raw BLE writes should be attempted until authentication and exact transport are confirmed.

References:
- https://gadgetbridge.org/gadgets/wearables/xiaomi/
- https://gadgetbridge.org/basics/topics/xiaomi-protobuf/
- https://github.com/ptrinh/miband-hack/blob/main/docs/protocol.md
- https://github.com/brigealong/miband9-face-packer/blob/main/docs/FORMAT.zh-CN.md
- https://github.com/Vadim170/miband9-minimal-analog

---

## Implementation Handoff (2026-12-27, v0.3.0 → v0.3.4)

### What has been implemented
1. **Crypto & Checksums (`MiBand9Studio/MiBandCrypto.swift`)**
   - `HMAC-SHA256`, `MD5` (via `CryptoKit`), `AES-128-CTR` (`IV = key`, via `CommonCrypto` `kCCModeCTR` + `kCCModeOptionCTR_BE`), `AES-128-CCM` (4-byte tag, RFC 3610 via `CommonCrypto` ECB block), `CRC-16/ARC` (`0xA001`), and `CRC-32`.
2. **Protobuf2 Wire Codec (`MiBand9Studio/XiaomiProto.swift`)**
   - Zero-dependency wire encoder/decoder for `Command`, `Account` (`1/26` `appVerify`, `1/27` `appConfirm`), `CompanionDevice`, `System` (`2/1` battery, `2/2` deviceInfo, `2/62` storageInfo), `Watchface` (`4/0` list, `4/1` set, `4/2` delete, `4/4` installStart), and `DataUpload` (`22/0`).
3. **BLE V2 Session & Installer (`MiBand9Studio/XiaomiBandSession.swift`)**
   - Attaches to `FE95` / `005E` (Notify) / `005F` (Write Without Response), sends V2 Session Config (`A5 A5`), manages 8-bit wrapping `seq`, TX window (`<= 32`), `ACK`/`NACK`, and 10s retransmission timer.
   - Auth handshake with multi-attempt fallback (`nonce`, `deviceId`, `uuid-upper`, `uuid-lower`, iOS session profile) for iOS-paired bands.
   - Watchface install pipeline: `4/4` `watchfaceInstallStart` → `22/0` `dataUploadRequest(type: 16)` → channel 2 chunked upload (`00 | 16 | md5 | size | data | crc32`) → `4/1` `watchfaceId`.
4. **Band 9 `.face` v2 Compiler (`MiBand9Studio/Band9FaceCompiler.swift`)**
   - Compiles the SwiftUI design (`FaceSettings`) into a v2 `.face` package (`5A A5 34 12`, 168-byte header, 88-byte descriptor, element/widget/image/image-list tables) with CoreGraphics-rendered digits/weekday/background/preview encoded as RGB565+A RLE v10 (`E0 21 A5 5A`).
5. **Mi Fitness `manifest.sqlite` Extractor (`MiBand9Studio/MiFitnessManifestParser.swift`)**
   - Uses `UIDocumentPickerViewController(..., asCopy: true)` presented via `.sheet` in `StudioView` (replacing nested SwiftUI `.fileImporter` modifiers that failed to present or dropped post-dismiss alerts).
   - Copies `manifest.sqlite` and `manifest.sqlite-wal` to a temp directory and opens with `SQLITE_OPEN_READWRITE` so SQLite creates `-shm` and replays WAL frames without `SQLITE_CANTOPEN`.
   - Parses `NSKeyedArchiver` `bplist00` blobs in `registerList*` rows to extract `encryptKey` (32 hex chars) and `phone_id`.

### Real-device verification status & remaining items for next contributor
- **Verified**:
  - GitHub Actions `macos-15` unsigned `.ipa` builds cleanly (`miband-8` / `v0.3.4 (12)`).
  - Real iPhone BLE discovery & GATT table (`FE95`, `005E`, `005F`) confirmed.
- **Needs real-device testing & potential follow-ups**:
  1. Test `manifest.sqlite` + `manifest.sqlite-wal` extraction on real iPhone (`miband8.ipa` includes the `SQLITE_OPEN_READWRITE` WAL fix).
  2. Test Xiaomi Auth (`1/26` → `1/27`) on real Mi Band 9 and inspect `Log giao thức` in the UI if the band returns `NO_BOUND (4)` or times out.
  3. Test installing a known-good public `.face` file (e.g. from `Vadim170/miband9-minimal-analog`) via **Cài file .face** first to validate `DataUpload` type 16 independent of the compiler.
  4. Test installing a watchface compiled by `Band9FaceCompiler` and verify on-band rendering (alignment, date `1812`/`1012`/`2012`, seconds `1811`).
  5. Optional future enhancements: AOD face support (`has_aod` second face descriptor), analog clock hands (`Shape27`), battery/steps widgets, and custom background image picker.

---

## Navigation & Watch Tab Handoff (2026-12-29, v0.4.0 → v0.5.0)

### What has been implemented
1. **5-Tab Liquid Glass Dock (`MiBand9Studio/MiBand9StudioApp.swift`)**
   - `StudioTab` now has 5 tabs: **Thiết kế**, **Cài đặt**, **Đồng hồ**, **Dẫn đường**, **Kết nối** inside `LiquidGlassDock` (using `.ultraThinMaterial` + specular rim + `@Namespace` `matchedGeometryEffect`).
2. **Đồng hồ Tab (`MiBand9Studio/WatchNavigationTab.swift`)**
   - `WatchNavigationTab`: 2-column layout with live `NavWatchBezelPreview` on the left and a 2×2 Bento grid (**Pin**, **Tùy chỉnh giao diện**, **Ứng dụng**, **Bộ nhớ**) on the right, wired to `BandBLEManager` and `XiaomiBandSession`.
   - `NavCustomizeMainView` & `NavWatchSettings` (persisted in `UserDefaults`):
     - **Chữ | Bản đồ** mode switch + **Khôi phục mặc định**.
     - **Bản đồ** (`NavMapSettingsSheet`): Sharpness, zoom, route colors, turn arrow colors, position icon.
     - **Cỡ & vị trí** (`NavSizePositionSheet`): Interactive tap & drag repositioning on the preview + per-element scale sliders (`50%–200%`) for all 10 HUD elements.
     - **Thông tin**, **Tốc độ** (including GPS speed offset `-15...+15 km/h`), **Độ sáng**, **Rung**, **Tay đeo** (rotates preview to landscape when `Tay trái` / `Tay phải` is selected).
3. **Dẫn đường Tab (`MiBand9Studio/NavigationMapTab.swift`)**
   - `GoogleNavMapView`: `MKMapView` with `GoogleMapsTileOverlay` (`https://mt1.google.com/vt/lyrs={m|y|p}&x={x}&y={y}&z={z}&hl=vi`), `canReplaceMapContent = true`, 3D camera pitch (`55°`), route polylines, and search annotations.
   - `NavigationLocationManager`: `CLLocationManager` tracking real GPS coordinates, heading, and speed (`km/h`), backed by `NSLocationWhenInUseUsageDescription` in `project.pbxproj`.
   - Search & Routing: `MKLocalSearch` + quick category chips, `MKDirections` multi-route calculation (`Xe máy`, `Ô tô`, `Công cộng`, `Đi bộ`), active turn banner, `AVSpeechSynthesizer` Vietnamese voice guidance, `Điện thoại` | `Đồng hồ` target toggle, and `comgooglemaps://` handoff.

### Next steps for continuing development on Navigation → Band 9
1. **Sync live navigation data to Mi Band 9**:
   - Currently `NavigationMapTab` renders the route, turn-by-turn steps, and mini watch preview on iPhone, while `WatchNavigationTab` stores all HUD layout/map/vibration/wrist settings in `NavWatchSettings`.
   - Next step: bridge `NavigationMapTab`'s active `MKRoute.Step` / speed / ETA / distance updates (and `NavWatchSettings`) to a companion quick-app (`.rpk` via `RPK` service `20/1` + `DataUpload` type `64`) or Xiaomi notification/navigation channel on the Band 9 over `XiaomiBandSession`.
2. **Real-time step progression**:
   - Update `currentStepIndex` in `NavigationMapTab` automatically as `locationManager.userLocation` approaches each `MKRoute.Step.polyline` coordinate, and trigger `AVSpeechSynthesizer` / band vibration when within `navSettings.state.vibrateDistanceMeters`.