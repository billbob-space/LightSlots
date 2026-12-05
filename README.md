<a id="readme-top"></a>

<div align="center">

<img src="assets/logo.svg" alt="LightSlots logo" width="128" height="128" />

<h1>LightSlots</h1>

<p>
  A native macOS app to program 5-channel Wi-Fi LED time controllers sold as <b>TC421</b>,<br />
  for aquarium, plant and strip lighting, over the local network.
</p>

[![Latest release](https://img.shields.io/github/v/release/billbob-space/LightSlots?label=release)](https://github.com/billbob-space/LightSlots/releases/latest)
[![macOS 15+](https://img.shields.io/badge/macOS-15%2B-black?logo=apple)](#requirements)
[![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)](https://www.swift.org)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

<p>
  <a href="https://github.com/billbob-space/LightSlots/releases/latest"><b>Download</b></a>
  &middot;
  <a href="https://github.com/billbob-space/LightSlots/issues/new?labels=bug">Report a bug</a>
  &middot;
  <a href="https://github.com/billbob-space/LightSlots/issues/new?labels=enhancement">Request a feature</a>
</p>

<img src="screenshots/editor-several.png" alt="The program editor: a 24-hour curve per channel above a table of half-hour slots" width="900" />

</div>

<details>
  <summary>Table of contents</summary>
  <ol>
    <li><a href="#features">Features</a></li>
    <li><a href="#installation">Installation</a></li>
    <li><a href="#usage">Usage</a></li>
    <li><a href="#building-from-source">Building from source</a></li>
    <li><a href="#command-line-probe">Command-line probe</a></li>
    <li><a href="#what-we-learned-from-real-controllers">What we learned from real controllers</a></li>
    <li><a href="#security">Security</a></li>
    <li><a href="#contributing">Contributing</a></li>
    <li><a href="#license">License</a></li>
    <li><a href="#acknowledgments">Acknowledgments</a></li>
  </ol>
</details>

> [!NOTE]
> Community project. Not affiliated with, endorsed by or linked to any maker or seller of
> these controllers or of their original apps.

## Features

- **Find** controllers on the local network.
- **Edit** up to 20 programs: 48 half-hour slots × 5 channels, 0–100 %, as a table with curves,
  ramps, copy and paste from a spreadsheet, undo.
- **Send** the programs, **set** the controller's clock, **preview** a program on the lamps in a few seconds.
- **Drive** the lamps live with one slider per channel, then hand back to the stored program.
- **Clear** the controller's programs, **join** it to a Wi-Fi network.
- **Import and export** programs as `.lightslots` files (JSON).
- Light and dark appearance, English and French.

<div align="center">
  <img src="screenshots/devices-several.png" alt="The devices screen: clock, programs and Wi-Fi actions for one controller" width="900" />
</div>

### Limits of the controller

As far as anyone knows, the controller cannot send its programs back, and the running program
cannot be chosen over the network: it is selected on the controller's own keypad
(**Menu → 1. Mode**).

<p align="right">(<a href="#readme-top">back to top</a>)</p>

## Installation

### Requirements

- macOS 15 or later, Apple silicon or Intel.
- The Mac and the controller on the same 2.4 GHz network, or the Mac joined to the
  controller's own access point.

### Download

1. Download `LightSlots-0.2.0.dmg` from the [latest release](https://github.com/billbob-space/LightSlots/releases/latest).
2. Open it and drag **LightSlots** to **Applications**.
3. On first launch, right-click the app and choose **Open**.

> [!IMPORTANT]
> The app is signed ad hoc and not notarized, so macOS blocks a plain double-click the first
> time. You can also allow it in **System Settings → Privacy & Security**.

<p align="right">(<a href="#readme-top">back to top</a>)</p>

## Usage

1. Open **Devices** and click **Search**. Allow local network access when macOS asks.
2. Select your controller and click **Set Time**.
3. Open **Programs**, edit or import a program, then click **Send…**.
4. On the controller's keypad, choose the program to run (**Menu → 1. Mode**).

Program names are limited to 9 characters, plain ASCII: the app tells you before sending
if a name would be refused.

<p align="right">(<a href="#readme-top">back to top</a>)</p>

## Building from source

Needs Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen generate
open LightSlots.xcodeproj
```

Run the `LightSlots` scheme. Tests run without any controller, against a simulated one:

```bash
swift test
```

| Folder    | Contents                                              |
| --------- | ----------------------------------------------------- |
| `Sources` | `TC421Kit` (protocol, transport), `LightSlotsCore`, `tc421` CLI |
| `App`     | The SwiftUI application                               |
| `Gallery` | Renders every screen to PNG and checks typing         |
| `Tests`   | Unit tests and the simulated controller               |

<p align="right">(<a href="#readme-top">back to top</a>)</p>

## Command-line probe

`tc421` exercises the protocol frame by frame and can log every datagram:

```bash
swift run tc421 discover --log discover.log
swift run tc421 time --mac AABBCCDDEEFF
```

> [!WARNING]
> Commands marked destructive in `swift run tc421` (`upload`, `clear`, `wifi`) change the controller.

<p align="right">(<a href="#readme-top">back to top</a>)</p>

## What we learned from real controllers

- Program names: 1 to 9 bytes, or the controller answers `87` (refused). Its screen shows
  only the first 7 characters, and only printable ASCII.
- After the start of a program, wait about one second before the first slot, or the slot
  is lost.
- Send a single "end of session" frame after the last program: one after every program can
  lock the controller until its power is cycled.
- After that frame, wait about 5 seconds before the next upload: a program start sent sooner
  is ignored, and insisting locks the controller. LightSlots waits 6 seconds.
- Live control reuses the preview frames: the levels are resent every second, and the
  "end of program" frame hands back to the stored program.
- A frame whose command byte is `55` also locks it until a power cycle.
- Unknown commands `07`–`FF` are ignored; unknown sub-commands of `02`, `03` and `04` are
  answered `89`, `8E` and `94`.

<p align="right">(<a href="#readme-top">back to top</a>)</p>

## Security

The controller has no authentication: any device on the local network can reprogram it.
The Wi-Fi password is sent to it in clear text. LightSlots stores that password only in the
macOS keychain, and only if you ask it to.

## Contributing

Bug reports and pull requests are welcome. Please run `swift test` before opening a pull
request, and describe the controller you tested with, if any.

## License

MIT. See [LICENSE](LICENSE).

## Acknowledgments

- [LS4TC421](https://github.com/sebastienraison/LS4TC421): several of the hardware notes above
  come from its notes, checked against our own tests.
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) and [Shields.io](https://shields.io).

<p align="right">(<a href="#readme-top">back to top</a>)</p>
