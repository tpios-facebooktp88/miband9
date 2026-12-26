# MiBand9 Studio

iOS prototype for designing and previewing Xiaomi Smart Band 9 watch faces.

## Current prototype

- Live preview at the official 192 x 490 display resolution, with hour, minute, second and Gregorian date.
- Preview refreshes every second.
- Basic controls: show or hide seconds/date, adjust time size and accent color.
- Watch-face package export and BLE installation are intentionally not enabled until a real compatible sample package and transfer/authentication path are validated.

## Research notes

Xiaomi lists the Smart Band 9 display as 192 x 490 pixels. Mi Create documentation describes a visual canvas and building a .FACE output. A community reverse-engineered binary reference documents data-source widgets for hour, minute and second. These sources support further implementation, but do not prove that this app can install a face directly to the band.

Newer Band 9 firmware may block unofficial apps. Independent installation without Mi Fitness pairing/authentication remains unverified.

References:
- https://www.mi.com/global/product/xiaomi-smart-band-9/specs/
- https://ooflet.github.io/docs/quickstart/intro/
- https://ooflet.github.io/docs/quickstart/testing/
- https://gist.github.com/basenc/c0356f47c851f821f437375de45cfa70/a25d9cadd2e7fa1a00a70636d3d8d63a0faa6b85
- https://www.mibandnotify.com/tutorial/mi-band-9/watchfaces/install-watchface--2205.html

## Build

GitHub Actions builds an unsigned iOS IPA on macOS and uploads it as an artifact. Unsigned does not mean App Store/ad-hoc signed; installation depends on a compatible signing or installation method. The workflow does not claim the IPA is universally installable.

Initial app version: 0.1.0, build 1.
