<p align="center">
  <img src="DynamicNotch/Resources/Assets.xcassets/AppIcon.appiconset/logo512.png" alt="CapsuleNotch logo" width="96" />
</p>

<h1 align="center">CapsuleNotch</h1>

<p align="center">
  <strong>The native Dynamic Island and notch experience for macOS.</strong>
</p>

<p align="center">
  CapsuleNotch is a native macOS app for notched MacBooks that turns the notch into a live system surface for media,
  downloads, AirDrop, timers, screen recording, connectivity events, lock-screen transitions, and custom hardware HUDs.
</p>

<p align="center">
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-GPL--3.0-orange?style=for-the-badge&labelColor=black" alt="License: GPL-3.0" />
  </a>
  <img src="https://img.shields.io/badge/macOS-14.6%2B-gray?style=for-the-badge&labelColor=black" alt="macOS 14.6 or later" />
</p>

> [!IMPORTANT]
> CapsuleNotch is a **modified version** of [DynamicNotch](https://github.com/jackson-storm/DynamicNotch) by jackson-storm, changed since December 2026 and based on version 1.6.6. It is not made or supported by the original author. Please report problems with this version [here](https://github.com/ren-min-wan-sui/CapsuleNotch/issues), not to the original project.
>
> CapsuleNotch 由 jackson-storm 的 [DynamicNotch](https://github.com/jackson-storm/DynamicNotch) 1.6.6 修改而来，自 2026 年 12 月起改动，与原作者无关。这个版本的问题请在[这里](https://github.com/ren-min-wan-sui/CapsuleNotch/issues)反馈，不要找原项目。

## 🧩 What This Version Changes

- **Capsule around the physical notch**: on notched MacBooks the island is a full capsule that touches the top of the screen, also when nothing is active. Other activities appear in circles next to it.
- **Up to three activities at once**: one in the capsule and two in circles. The number can be set from 1 to 3.
- **Real waveform**: the bars next to playing media follow the sound that the Mac is playing. Nothing is recorded or saved. This needs the system audio permission.
- **System Live Activities**: Live Activities that macOS shows in the menu bar appear in the capsule with their own icon and text. This needs the Accessibility and Screen Recording permissions.
- **Exact download progress**: the percentage comes from the numbers that the browser reports. If the total size is unknown, the downloaded amount is shown instead of a guess.

These changes have been tested on one Mac only: a 14-inch MacBook Pro with M5 and macOS 27.3.1. Download progress has been tested with Chrome, and system Live Activities with one activity from an iPhone.

The pictures and the rest of this page come from the original project, so they show the original look.

<p align="center">
  <img src="assets/DynamicIsland/IslandDesktop.png" alt="DynamicNotch preview" width="49%" />
  <img src="assets/DynamicIsland/IslandLockScreen.png" alt="DynamicNotch preview" width="49%" />
</p>

## 🎯 Highlights

- **Live Activities**: Now Playing (media control, album artwork, audio visualizer, customizable progress bar tint style), Downloads progress, AirDrop, Timer, Screen Recording indicator, Focus mode, Personal Hotspot, and Lock Screen media/live activity surfaces.

- **Temporary Alerts**: Interactive HUD status for battery charging, low/full battery, Bluetooth connections, Wi-Fi, VPN, Focus-off toggling, and notch size modification settings feedback.

- **Gestures & Swipe Controls**: Native interactive gestures including mouse drag, trackpad swipes, vertical swipe-to-dismiss/restore with adaptive corner radii and swipe-aware blur, and horizontal trackpad/mouse scroll-to-dismiss.

- **Fluid Physics Animations**: True-to-life replication of the iOS Dynamic Island's motion design, featuring responsive physics-based spring animations, jelly-like morphing transitions, and synchronized content interpolation that matches the stretch, squash, and elastic behavior of Apple's implementation.

- **Dynamic Island (Floating Capsule)**: Automatic support for devices without a physical hardware notch (e.g. non-notched MacBooks, iMac, Mac mini, or external monitors). Transitions to a floating capsule shape (`DynamicIslandShape`) when `topInset == 0`, utilizing dynamic, smooth corner radius transitions.

## 💻 Preview

<table align="center" cellpadding="0" cellspacing="0" width="100%">
  <tr>
    <td align="center" width="10%"><b>Compact</b></td>
    <td width="45%"><img src="assets/DynamicNotch/NotchCompactNowPlaying.png" alt="Compact Now Playing" width="100%" /></td>
    <td width="45%"><img src="assets/DynamicIsland/IslandCompactNowPlaying.png" alt="Compact Now Playing" width="100%" /></td>
  </tr>
  <tr>
    <td align="center" width="10%"><b>Expanded</b></td>
    <td width="45%"><img src="assets/DynamicNotch/NotchNowPlaying.png" alt="Expanded Now Playing" width="100%" /></td>
    <td width="45%"><img src="assets/DynamicIsland/IslandNowPlaying.png" alt="Expanded Now Playing" width="100%" /></td>
  </tr>
  <tr>
  <td align="center" width="10%"><b>Minimal</b></td>
  <td width="45%">
    <video src="https://github.com/user-attachments/assets/1f5a68a3-f23d-4b8e-8f0b-14f608ee3800" width="100%" controls autoplay loop muted></video>
  </td>
  <td width="45%">
    <video src="https://github.com/user-attachments/assets/48737ebb-4c68-4453-8272-83a38e7a716b" width="100%" controls autoplay loop muted></video>
  </td>
</tr>
</table>

> **Note:** This gallery displays only a selection of the events, live activities, and temporary alerts supported by CapsuleNotch. Many other states, animations, and system transitions are supported.

## 📦 Installation

There is no ready-made download of this version yet. Build it from source as described below, then grant the permissions needed for the features you want to use.

The [releases of the original project](https://github.com/jackson-storm/DynamicNotch/releases) do not contain the changes listed above.

## 🛠️ Build From Source

```bash
git clone https://github.com/ren-min-wan-sui/CapsuleNotch.git
cd CapsuleNotch
open DynamicNotch.xcodeproj
```

The Xcode project keeps the name of the original. Choose your own team under `Signing & Capabilities`, then run the `DynamicNotch` scheme from Xcode. Swift Package Manager dependencies are resolved by the project.

## 💖 Support

These addresses belong to the author of the original DynamicNotch. If you would like to support the original project, you can do so via:

- **USDT (TRC-20)**: `TWYo42HQNuXSA5gmVoVV1973ScPqCtduvA`

- **USDT (ERC-20)**: `0xd3261630d7EC2484A3fcf5315f194B58834ab891`

- **Bitcoin (BTC)**: `bc1qw29074zwlp600rhvjat2v7ks53h835tthfj7dx`

## 🤝 Acknowledgements

Special thanks to the following open-source projects and services that make CapsuleNotch possible:

- [DynamicNotch](https://github.com/jackson-storm/DynamicNotch) by jackson-storm — the project this version is based on.
- [Lottie for iOS](https://github.com/airbnb/lottie-ios) — for rendering premium, smooth vector animations.
- [LRCLIB](https://lrclib.net) — for providing the main engine for synchronized lyrics search.
- [Lyrics.ovh](https://lyrics.ovh) — for serving as a fallback database for static song lyrics.
- [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) — for MediaRemote API integration.

## 📄 License

DynamicNotch and CapsuleNotch are released under the GNU General Public License v3.0. See [LICENSE](LICENSE) for details.
