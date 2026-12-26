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
