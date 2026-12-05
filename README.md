# LightSlots

A native macOS app to program 5-channel Wi-Fi LED time controllers sold as **TC421**
(aquarium, plant and strip lighting), on the local network.

Community project. Not affiliated with, endorsed by or linked to any maker or seller of
these controllers or of their original apps.

![Program editor](screenshots/editor-several.png)

![Devices](screenshots/devices-several.png)

## Download

Get `LightSlots-0.1.0.dmg` from the [latest release](https://github.com/billbob-space/LightSlots/releases/latest),
open it and drag LightSlots to Applications.

The app is not notarized. On first launch, right-click it and choose **Open**, or allow it in
System Settings → Privacy & Security.

## What it does

- Finds controllers on the local network.
- Edits up to 20 programs: 48 half-hour slots × 5 channels, 0–100 %, as a table with curves.
- Sends the programs, sets the controller's clock, plays a fast preview on the lamps.
- Clears the controller's programs, joins it to a Wi-Fi network.
- Imports and exports programs as `.lightslots` files (JSON).
- English and French.

What the controller cannot do over the network, as far as anyone knows: send its programs
back, or select the running program. The running program is chosen on the controller's own
keypad (Menu → 1. Mode).

## Requirements

- macOS 15 or later.
- The Mac and the controller on the same 2.4 GHz network, or the Mac joined to the
  controller's own access point.

## Build

Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen generate
open LightSlots.xcodeproj
```

Run the `LightSlots` scheme. The build is signed ad hoc: macOS asks for local network
access on the first search.

Tests run without any controller, against a simulated one:

```bash
swift test
```

## Command-line probe

`tc421` exercises the protocol frame by frame and can log every datagram:

```bash
swift run tc421 discover --log discover.log
swift run tc421 time --mac AABBCCDDEEFF
```

Commands marked destructive in `swift run tc421` (upload, clear, wifi) change the controller.

## What we learned from real controllers

- Program names: 1 to 9 bytes, or the controller answers `87` (refused). Its screen shows
  only the first 7 characters, and only printable ASCII.
- After the start of a program, wait about one second before the first slot, or the slot
  is lost.
- Send a single "end of session" frame after the last program: one after every program can
  lock the controller until its power is cycled.
- A frame whose command byte is `55` also locks it until a power cycle.
- Unknown commands `07`–`FF` are ignored; unknown sub-commands of `02`, `03` and `04` are
  answered `89`, `8E` and `94`.

Several of these come from the notes of
[LS4TC421](https://github.com/sebastienraison/LS4TC421), checked against our own tests.

## Security

The controller has no authentication: any device on the local network can reprogram it.
The Wi-Fi password is sent to it in clear text. LightSlots stores that password only in the
macOS keychain, and only if you ask it to.

## License

MIT. See [LICENSE](LICENSE).
