<p align="center">
  <img src="assets/CapsuleNotchIcon.svg" alt="CapsuleNotch icon" width="160" />
</p>

<h1 align="center">CapsuleNotch</h1>

<p align="center">
  <strong>Turns the notch of your MacBook into a living capsule.</strong>
</p>

<p align="center">
  CapsuleNotch draws a black capsule around the notch and uses it to show what your Mac is doing right now:
  music with a waveform that follows the real sound, downloads with exact progress, timers, and the system's own Live Activities.
</p>

<p align="center">
  English · <a href="README.zh-Hans.md">简体中文</a>
</p>

<p align="center">
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-GPL--3.0-orange?style=for-the-badge&labelColor=black" alt="License: GPL-3.0" />
  </a>
  <img src="https://img.shields.io/badge/macOS-14.6%2B-gray?style=for-the-badge&labelColor=black" alt="macOS 14.6 or later" />
</p>

<p align="center">
  <img src="assets/CapsuleNotch/three.png" alt="The capsule with music playing, next to two circles for a download and a timer" width="100%" />
</p>

> [!IMPORTANT]
> CapsuleNotch is a **modified version** of [DynamicNotch](https://github.com/jackson-storm/DynamicNotch) by jackson-storm, changed since December 2026 and based on version 1.6.6. It is not made or supported by the original author. Please report problems with this version [here](https://github.com/ren-min-wan-sui/CapsuleNotch/issues), not to the original project.

## 💊 What Makes It Different

- **A capsule, not a wider notch**: on notched MacBooks the island is a full capsule that touches the top of the screen. When nothing is going on it stays as small as it can.
- **Up to three activities at once**: one in the capsule, two in circles next to it. You choose how many, from 1 to 3.
- **A real waveform**: the bars follow the sound that your Mac is playing. Nothing is recorded or saved.
- **System Live Activities**: a Live Activity that macOS shows in the menu bar moves into the capsule, with its own icon and text, and the original is covered.
- **Exact download progress**: the percentage comes from the numbers that the browser reports. If the total size is unknown, you see the downloaded amount instead of a guess.

## 💻 Preview

<table align="center" width="100%">
  <tr>
    <td align="center" width="50%"><img src="assets/CapsuleNotch/idle.png" alt="The empty capsule" width="100%" /><br /><b>Nothing active</b></td>
    <td align="center" width="50%"><img src="assets/CapsuleNotch/media.png" alt="The capsule with album artwork and a waveform" width="100%" /><br /><b>Music playing</b></td>
  </tr>
  <tr>
    <td align="center" colspan="2"><img src="assets/CapsuleNotch/expanded.png" alt="The opened player below the notch" width="70%" /><br /><b>Opened player</b></td>
  </tr>
</table>

The pictures are drawn by the app itself with sample content.

## 🎯 Also Included

These features come from DynamicNotch:

- **More activities**: AirDrop, file tray, screen recording, Focus, Personal Hotspot and the lock screen.
- **Short alerts**: charging and battery level, Bluetooth, Wi-Fi, VPN, volume and brightness.
- **Gestures**: click to open, swipe to dismiss or bring back, with the mouse or the trackpad.
- **Displays without a notch**: the island floats below the top edge instead.

## 🔐 Permissions

You only need the permissions for the features you use.

| Permission | Used for |
| --- | --- |
| System audio recording | The waveform |
| Accessibility and Screen Recording | System Live Activities |

## 🛠️ Build From Source

There is no ready-made download yet. To build the app you need Xcode:

```bash
git clone https://github.com/ren-min-wan-sui/CapsuleNotch.git
cd CapsuleNotch
open DynamicNotch.xcodeproj
```

The Xcode project keeps the name of the original. Choose your own team under `Signing & Capabilities`, then run the `DynamicNotch` scheme.

The changes listed above have been tested on one Mac only: a 14-inch MacBook Pro with M5 and macOS 27.3.1. Download progress has been tested with Chrome, and system Live Activities with one activity from an iPhone.

## 💖 Support the Original Project

CapsuleNotch would not exist without DynamicNotch. These addresses belong to its author:

- **USDT (TRC-20)**: `TWYo42HQNuXSA5gmVoVV1973ScPqCtduvA`
- **USDT (ERC-20)**: `0xd3261630d7EC2484A3fcf5315f194B58834ab891`
- **Bitcoin (BTC)**: `bc1qw29074zwlp600rhvjat2v7ks53h835tthfj7dx`

## 🤝 Acknowledgements

- [DynamicNotch](https://github.com/jackson-storm/DynamicNotch) by jackson-storm — the project this version is based on.
- [Lottie for iOS](https://github.com/airbnb/lottie-ios) — animations.
- [LRCLIB](https://lrclib.net) and [Lyrics.ovh](https://lyrics.ovh) — song lyrics.
- [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) — media information and control.

## 📄 License

CapsuleNotch and DynamicNotch are released under the GNU General Public License v3.0. See [LICENSE](LICENSE) for details.
