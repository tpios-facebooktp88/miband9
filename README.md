# MiBand9 Studio

iOS prototype for designing and previewing Xiaomi Smart Band 9 watch faces.

## Current prototype

- Live preview at the official 192 x 490 display resolution, with hour, minute, second and Gregorian date.
- Preview refreshes every second.
- Basic controls: show or hide seconds/date, adjust time size and accent color.
- Watch-face package export and BLE installation are intentionally not enabled until a real compatible sample package and transfer/authentication path are validated.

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

Xiaomi lists the Smart Band 9 display as 192 x 490 pixels. Mi Create documentation describes a visual canvas and building a .FACE output. A community reverse-engineered binary reference documents data-source widgets for hour, minute and second. These sources support further implementation, but do not prove that this app can install a face directly to the band.

Newer Band 9 firmware may block unofficial apps. Independent installation without Mi Fitness pairing/authentication remains unverified.

References:
- https://www.mi.com/global/product/xiaomi-smart-band-9/specs/
- https://ooflet.github.io/docs/quickstart/intro/
- https://ooflet.github.io/docs/quickstart/testing/
- https://gist.github.com/basenc/c0356f47c851f821f437375de45cfa70/a25d9cadd2e7fa1a00a70636d3d8d63a0faa6b85
- https://www.mibandnotify.com/tutorial/mi-band-9/watchfaces/install-watchface--2205.html

Initial app version: 0.1.0, build 1.
