# MiBand9 Studio

iOS prototype for designing and previewing Xiaomi Smart Band 9 watch faces.

## Current prototype

- Live preview at the 192 x 490 display ratio, with hour, minute, second and Gregorian date.
- Preview refreshes every second.
- Basic controls: show or hide seconds/date, adjust time size and accent color.
- BLE scan of nearby peripherals without a guessed service filter; only devices with a non-empty advertised/peripheral name appear in the list. Unnamed advertisements are hidden, but scanning continues so a later name can still be detected.
- Device selection, connection/disconnection and GATT service/characteristic discovery using CoreBluetooth.
- BLE discovery is not Xiaomi authentication. Watch-face transfer/export remains disabled until the real package format and authorization/transfer protocol are verified.

## Connect Xiaomi Smart Band 9

1. Install and open MiBand 9 Studio on a real iPhone. Allow the iOS Bluetooth permission when prompted.
2. Keep the band nearby and make sure Bluetooth is enabled on the iPhone.
3. In **KẾT NỐI ĐỒNG HỒ**, tap **Quét thiết bị**.
4. Select the device that corresponds to the band. A matching advertised name is only a hint; confirm the device identity before relying on it.
5. When CoreBluetooth reports a successful connection, the app displays the connected state and discovers the peripheral's GATT services and characteristics.
6. Tap **Ngắt kết nối** when finished.

The first implementation only scans, connects and inspects GATT metadata. It deliberately does not write commands, pair/unpair the band, or attempt Xiaomi-specific authentication. A successful GATT connection does not yet prove that watch-face installation can work independently of Mi Fitness. Keep the existing Mi Fitness pairing intact while testing.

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

Current app version: 0.2.2, build 4.
