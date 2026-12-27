# MiBand9 Studio

iOS prototype for designing and previewing Xiaomi Smart Band 9 watch faces.

## Current prototype

- Live preview at the 192 x 490 display ratio, with hour, minute, second and Gregorian date.
- Preview refreshes every second.
- Watch-face export is not implemented yet: the app does not contain a `.face` compiler/package builder, validated sample-output tests, Xiaomi authentication, or watch-face transfer. The export status action explains these blockers and does not generate a placeholder package.
- Basic controls: show or hide seconds/date, adjust time size and accent color.
- BLE scan of nearby peripherals without a guessed service filter; only devices with a non-empty advertised/peripheral name appear in the list. Unnamed advertisements are hidden, but scanning continues so a later name can still be detected.
- Device selection and disconnection using CoreBluetooth.
- Connection evidence is separated into BLE Connected, GATT Ready and Communication Verified. Each characteristic row includes its exact parent service UUID, so service/characteristic relationships can be checked from the device rather than inferred from a flat list.
- After GATT discovery, the app performs at most one read-only probe against the first characteristic advertising the Read property. It never writes data or enables notifications. Communication Verified is shown only after a successful read callback returns a payload.
- BLE discovery is not Xiaomi authentication. Watch-face transfer/export remains disabled until the real package format and authorization/transfer protocol are verified.

## Connect Xiaomi Smart Band 9

1. Install and open MiBand 9 Studio on a real iPhone. Allow the iOS Bluetooth permission when prompted.
2. Keep the band nearby and make sure Bluetooth is enabled on the iPhone.
3. In **KẾT NỐI ĐỒNG HỒ**, tap **Quét thiết bị**.
4. Select the device that corresponds to the band. A matching advertised name is only a hint; confirm the device identity before relying on it.
5. The app reports **BLE Connected** only after CoreBluetooth calls `didConnect`.
6. It then discovers GATT services and characteristics and reports **GATT Ready** when discovery callbacks finish.
7. It attempts one read-only probe on the first characteristic advertising the Read property. **Communication Verified** appears only when CoreBluetooth returns a successful read callback with a data payload. A failed read or absence of readable characteristics is shown separately; GATT Ready alone does not prove data exchange.
8. Tap **Ngắt kết nối** when finished.

The app's communication probe is deliberately read-only. It does not write commands, enable notifications, pair/unpair the band, or attempt Xiaomi-specific authentication. The first readable characteristic is not assumed to be a Xiaomi control channel; a successful read proves a GATT data exchange with the connected peripheral, not Xiaomi authentication or watch-face transfer capability. A successful GATT connection does not yet prove that watch-face installation can work independently of Mi Fitness. Keep the existing Mi Fitness pairing intact while testing.

If no device appears: check iOS Settings → Privacy & Security → Bluetooth for app permission, ensure Bluetooth is on, move the band closer, and scan again. The status now distinguishes receiving no BLE advertisements from receiving BLE advertisements that contain no usable device name. CoreBluetooth can only report peripherals that are advertising and visible to the iPhone; the app cannot force a band to advertise. Public Xiaomi documentation does not establish whether Smart Band 9 continues advertising while Mi Fitness is connected, so do not assume Mi Fitness is blocking discovery and do not unpair the band just to troubleshoot. iOS Simulator cannot validate a real BLE connection; use the installed app on the iPhone.

## Build and download IPA

The GitHub Actions workflow is **manual only**. It does not run on push or pull requests.

1. Open the [Actions page](https://github.com/tpios-facebooktp88/miband9/actions/workflows/ios-ipa.yml).
2. Select **Build MiBand9 Studio IPA**.
3. Tap **Run workflow** and confirm the `main` branch.
4. Wait for the build, IPA validation and Release publication steps to finish successfully.
5. Download the `.ipa` from the GitHub [Releases page](https://github.com/tpios-facebooktp88/miband9/releases). The Actions run also retains an artifact for 30 days.

Release tags use `v{VERSION}-build{BUILD}`, and the attached file uses `MiBand9-v{VERSION}-build{BUILD}.ipa`. The workflow refuses to publish if that tag already exists; increase both the app version and build number in the Xcode project before preparing a new build. The workflow itself does not change version numbers.

The IPA is currently **unsigned** (`CODE_SIGNING_ALLOWED=NO`). A successful build and ZIP/Info.plist validation do not guarantee that it can be installed directly on every iPhone. Installation requires a compatible signing or sideloading method.

## Research notes

Xiaomi lists the Smart Band 9 display as 192 x 490 pixels. Mi Create documentation describes a visual canvas and building a .FACE output. Community reverse-engineering references can guide further work, but do not prove that this app can install a face directly to the band.

Independent installation without Mi Fitness pairing/authentication remains unverified.

References:
- https://www.mi.com/global/product/xiaomi-smart-band-9/specs/
- https://ooflet.github.io/docs/quickstart/intro/
- https://ooflet.github.io/docs/quickstart/testing/
- https://gist.github.com/basenc/c0356f47c851f821f437375de45cfa70/a25d9cadd2e7fa1a00a70636d3d8d63a0faa6b85
- https://www.mibandnotify.com/tutorial/mi-band-9/watchfaces/install-watchface--2205.html

Current app version: 0.2.5, build 7.
