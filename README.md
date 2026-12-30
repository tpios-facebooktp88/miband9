# MiBand9 Studio

iOS app for designing, compiling, and installing Xiaomi Smart Band 9 watch faces over Bluetooth Low Energy (BLE V2).

Current app version: **0.5.0 (build 16)** · Automated `.ipa` builds via GitHub Actions (`ios-ipa.yml`).

## Features implemented

- **5-Tab iOS 26-style Liquid Glass Dock (`LiquidGlassDock` in [`MiBand9StudioApp.swift`](MiBand9Studio/MiBand9StudioApp.swift))**:
  - **Thiết kế** | **Cài đặt** | **Đồng hồ** | **Dẫn đường** | **Kết nối**.
- **Watch Tab & Navigation UI Customization ([`WatchNavigationTab.swift`](MiBand9Studio/WatchNavigationTab.swift))**:
  - **Overview (`WatchNavigationTab`)**: Live Band 9 navigation preview on the left (automatically switching between **Chữ** / **Bản đồ** and rotating horizontally for **Tay trái** / **Tay phải**) paired with a 2×2 Bento grid (**Pin**, **Tùy chỉnh giao diện**, **Ứng dụng**, **Bộ nhớ**).
  - **Tùy chỉnh giao diện (`NavCustomizeMainView`)**:
    - **Bản đồ**: Sharpness (`Tiết kiệm`, `Cân bằng`, `Sắc nét`), zoom (`Rộng`, `Chuẩn`, `Gần`), route color (5 colors), turn arrow color (5 colors), and position icon (`Mũi tên`, `Chấm tròn`, `Xe đạp`, `Mô tô`).
    - **Cỡ & vị trí**: Interactive tap-and-drag positioning on the Band 9 preview + per-element scale sliders (`50%–200%`) for all 10 navigation HUD elements.
    - **Thông tin**: Toggle current time and ETA/distance.
    - **Tốc độ**: Toggle speed/limit & camera alerts, plus GPS speed calibration (`-15` to `+15 km/h`).
    - **Độ sáng**, **Rung** (turn alert distance `100–500 m` & camera/speed alert), and **Tay đeo** (`Thường`, `Tay trái`, `Tay phải`).
  - Persists all navigation preferences via `NavWatchSettings` (`UserDefaults`).
- **Google Maps Navigation Tab ([`NavigationMapTab.swift`](MiBand9Studio/NavigationMapTab.swift))**:
  - **Google Maps Tile Overlay (`GoogleMapsTileOverlay` on `MKMapView`)**: Standard (`m`), Satellite/Hybrid (`y`), and Terrain (`p`) layers, 3D camera pitch (`55°`), real-time GPS location & speed (`NavigationLocationManager` with `NSLocationWhenInUseUsageDescription`), and Vietnamese voice guidance (`AVSpeechSynthesizer`).
  - **Search & Routing**: `MKLocalSearch` address search + quick category chips (`Trạm xăng`, `Trạm sạc`, `Đổi pin`, `Cà phê`, `Ăn uống`), multi-route `MKDirections` calculation (`Xe máy`, `Ô tô`, `Công cộng`, `Đi bộ`), active turn-by-turn banner, mini Mi Band 9 watch overlay, and `comgooglemaps://` handoff.
- **Split Watch Face Studio & Interactive Preview ([`WatchFaceDesigner.swift`](MiBand9Studio/WatchFaceDesigner.swift))**:
  - **Left controls / Right compact Band 9 preview**: True-to-scale `192 × 490` Band 9 capsule preview on the right with 1-second live updates, paired with a 4-tab designer (**Nền**, **Mục**, **Vị trí**, **Font**) on the left.
  - **Interactive positioning**: Tap and drag any widget directly on the watch face preview, or use the **D-pad arrow buttons (`↑ ↓ ← →`)** (`1px` / `2px` / `5px` steps) and X/Y sliders in the **Vị trí** tab.
  - **Full Band 9 widget suite + Vietnamese Lunar Calendar**: Hour (`0x0811`), Minute (`0x1011`), Seconds (`0x1811`), AM/PM (`0x2011`), Weekday (`0x2012`), Gregorian Date (`0x1812`/`0x1012`), Vietnamese Lunar Calendar (`ÂL`), Battery % (`0x0841`), Steps (`0x0821`), Heart Rate (`0x0822`), Calories (`0x0823`), Distance (`0x0824`), Standing (`0x0825`), Weather (`0x0831`), Bluetooth (`0x0842`), and Brand Badge.
  - **Per-widget scale, color, and font**: Independently resize (`50%–220%`), recolor, and assign a custom font to every individual widget.
  - **Custom iPhone photo background**: Pick photos via `PhotosPicker` with zoom (`50%–300%`), X/Y pan, and overlay dimming (`0%–85%`).
  - **Auto-persistence**: Automatically saves all design settings, widget positions/scales/colors/fonts, background image, face title/ID, Auth Key (`@AppStorage`), and Device ID across app restarts and reconnects.
- **Custom Font Manager ([`CustomFontManager.swift`](MiBand9Studio/CustomFontManager.swift))**:
  - Import multiple `.ttf` / `.otf` fonts from iPhone Files, persist them in `Application Support/CustomFonts/`, register via `CTFontManagerRegisterFontsForURL`, and assign per-widget in both live preview and compiled `.face` assets.
- **`.bin` / `.face` Preview Decoder ([`Band9FaceParser.swift`](MiBand9Studio/Band9FaceParser.swift))**:
  - Open `.bin` or `.face` watchface files from iPhone Files, decode Band 9 RLE RGB565+Alpha (`E0 21 A5 5A`) previews into `UIImage` directly inside the Band 9 preview bezel, and optionally install them onto the band.
- **Band 9 `.face` v2 compiler ([`Band9FaceCompiler.swift`](MiBand9Studio/Band9FaceCompiler.swift))**:
  - Renders watch-face assets via CoreGraphics (applying custom fonts, per-widget colors/scales, background zoom/pan/dim) and encodes them to Band 9 **RGB565+Alpha RLE v10** (`E0 21 A5 5A`).
  - Packs the v2 `.face` binary (`5A A5 34 12`, 168-byte header, 88-byte face descriptor, resource index tables, element/widget payloads, and `192 × 490` preview).
  - Supports exporting `.face` files via iOS Share Sheet and importing existing `.face` files from Files.
- **Mi Fitness `manifest.sqlite` extractor ([`MiFitnessManifestParser.swift`](MiBand9Studio/MiFitnessManifestParser.swift))**:
  - Imports `manifest.sqlite` + `manifest.sqlite-wal` (from `On My iPhone → Mi Fitness → MHWCahe → <id> → VirtualDevice_registerList`) using a UIKit `UIDocumentPickerViewController` (`asCopy: true`) and opens the temp copy with `SQLITE_OPEN_READWRITE` for WAL replay.
  - Parses the `NSKeyedArchiver` `bplist00` payload in `registerList*` rows to auto-fill the 32-hex-char **Auth Key** and **`phone_id` (Device ID)**.
- **BLE V2 transport, Xiaomi Auth & Watchface Installer**:
  - Scans and connects to nearby peripherals via CoreBluetooth ([`MiBand9StudioApp.swift`](MiBand9Studio/MiBand9StudioApp.swift)).
  - Detects Xiaomi BLE V2 service `FE95` with notify `005E` and write `005F`, enables notifications, and exchanges V2 session config frames (`A5 A5`, CRC-16/ARC, TX window, ACK/NACK).
  - Implements Xiaomi Auth (`1/26` `appVerify` → `miwear-auth` HKDF-style key derivation → `1/27` `appConfirm` with AES-128-CCM `CompanionDevice`), with automatic fallback attempts (nonce-only, `deviceId`, UUID variants, and iOS session profile) in [`XiaomiBandSession.swift`](MiBand9Studio/XiaomiBandSession.swift).
  - Uses zero-dependency CryptoKit + CommonCrypto ([`MiBandCrypto.swift`](MiBand9Studio/MiBandCrypto.swift)) and a lightweight Protobuf2 wire codec ([`XiaomiProto.swift`](MiBand9Studio/XiaomiProto.swift)).
  - Implements watchface installation (`4/4` install start → `22/0` DataUpload type 16 with MD5/CRC-32 chunked streaming → `4/1` activate watchface), plus listing/switching/deleting installed watchfaces.

## Project structure

- `MiBand9Studio/MiBand9StudioApp.swift` — SwiftUI root (`StudioView`, `LiquidGlassDock`, `GlassCard`, `BluetoothConnectionPanel`, `WatchfaceInstallPanel`, `DocumentPickerView`) and `BandBLEManager`.
- `MiBand9Studio/WatchNavigationTab.swift` — **Đồng hồ** tab, `NavWatchSettings`, `NavCustomizeMainView`, all 7 customization sub-sheets, and `NavWatchBezelPreview`.
- `MiBand9Studio/NavigationMapTab.swift` — **Dẫn đường** tab, `GoogleNavMapView` (`GoogleMapsTileOverlay` on `MKMapView`), `NavigationLocationManager`, search, routing, and phone/watch navigation controls.
- `MiBand9Studio/WatchFaceDesigner.swift` — Split designer UI (`WatchFaceStudioPanel`, `InteractiveWatchFacePreview`), `FaceSettings` auto-persistence, `VietnameseLunarCalendar`, and `WatchWidgetKind`.
- `MiBand9Studio/CustomFontManager.swift` — Persistent `.ttf`/`.otf` font importer and CoreText font resolver.
- `MiBand9Studio/Band9FaceParser.swift` — Band 9 `.bin`/`.face` v2 parser and RLE RGB565+A decoder for live previewing external watchface files.
- `MiBand9Studio/MiBandCrypto.swift` — Auth key parser, `HMAC-SHA256`, `miwear-auth` key derivation, `AES-128-CTR`, `AES-128-CCM`, `MD5`, `CRC-16/ARC`, `CRC-32`.
- `MiBand9Studio/XiaomiProto.swift` — Minimal Protobuf2 wire encoder/decoder for Xiaomi Wear commands.
- `MiBand9Studio/XiaomiBandSession.swift` — BLE V2 framing, auth handshake, device/watchface queries, and `DataUpload` installer.
- `MiBand9Studio/Band9FaceCompiler.swift` — Band 9 v2 `.face` binary compiler and RLE RGB565+A asset renderer.
- `MiBand9Studio/MiFitnessManifestParser.swift` — SQLite3 + `bplist00`/`NSKeyedArchiver` parser for extracting Auth Key and `phone_id` from Mi Fitness `manifest.sqlite`.
- `MiBand9Studio/Assets.xcassets/` — AppIcon asset catalog.
- `MiBand9Studio.xcodeproj/project.pbxproj` — Xcode project (iOS 16.3+, Swift 5.0, zero external SPM dependencies).
- `.github/workflows/ios-ipa.yml` — Manual `workflow_dispatch` workflow on `macos-15` that builds an unsigned `.ipa` and publishes it to GitHub Releases.

## How to use on iPhone

1. Download the latest `.ipa` from [Releases](https://github.com/tpios-facebooktp88/miband9/releases) and sideload it onto an iPhone (iOS 16.3+).
2. Open **MiBand 9 Studio** and allow Bluetooth permission.
3. Tap **Quét thiết bị** and connect to **Xiaomi Smart Band 9**.
4. Tap **Chọn manifest.sqlite**, navigate to **On My iPhone → Mi Fitness → MHWCahe → `<number>` → VirtualDevice_registerList**, select `manifest.sqlite` (and `manifest.sqlite-wal` if present), and tap **Open** to auto-fill Auth Key and `phone_id`.
5. Tap **Xác thực Mi Band 9** and wait for **AUTHENTICATED**.
6. Design a watch face (or tap **Cài file .face** to pick an existing `.face` file) and tap **Cài mặt đồng hồ này lên Mi Band 9**.

## Build IPA

The GitHub Actions workflow `.github/workflows/ios-ipa.yml` is triggered manually (`workflow_dispatch` on `main`):
1. Open **Actions → Build MiBand 9 Studio IPA → Run workflow**.
2. Wait for the `macos-15` build to complete and download the `.ipa` from **Releases** or **Artifacts**.

## Handoff notes & next steps

See [`docs/WATCHFACE-INSTALL-RESEARCH.md`](docs/WATCHFACE-INSTALL-RESEARCH.md) for protocol references, real-device testing status, and next items to verify/extend.
