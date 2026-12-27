<p align="center">
  <img src="assets/CapsuleNotchIcon.svg" alt="CapsuleNotch icon" width="160" />
</p>

<h1 align="center">CapsuleNotch</h1>

<p align="center">
  <strong>把 MacBook 的刘海变成一颗会动的胶囊。</strong>
</p>

<p align="center">
  CapsuleNotch 在刘海外面画一颗黑色胶囊，显示 Mac 正在做的事：
  跟着真实声音跳动的波形、精确的下载进度、计时器，还有系统自带的实时活动。
</p>

<p align="center">
  <a href="README.md">English</a> · 简体中文
</p>

<p align="center">
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-GPL--3.0-orange?style=for-the-badge&labelColor=black" alt="License: GPL-3.0" />
  </a>
  <img src="https://img.shields.io/badge/macOS-14.6%2B-gray?style=for-the-badge&labelColor=black" alt="macOS 14.6 or later" />
</p>

<p align="center">
  <img src="assets/CapsuleNotch/three.png" alt="胶囊里正在播放音乐，旁边两个圆分别是下载和计时器" width="100%" />
</p>

> [!IMPORTANT]
> CapsuleNotch 是 jackson-storm 的 [DynamicNotch](https://github.com/jackson-storm/DynamicNotch) 的**修改版**，基于 1.6.6 版，自 2026 年 12 月起改动，与原作者无关。这个版本的问题请在[这里](https://github.com/ren-min-wan-sui/CapsuleNotch/issues)反馈，不要找原项目。

## 💊 有什么不同

- **是胶囊，不是加宽的刘海**：在有刘海的 MacBook 上，灵动岛是一颗贴着屏幕顶端的完整胶囊。没有活动时，它会缩到最小。
- **最多同时显示三个活动**：一个在胶囊里，两个在旁边的圆里。数量可以设为 1 到 3。
- **真实的波形**：波形跟着 Mac 正在播放的声音跳动，不会录下或保存任何声音。
- **系统实时活动**：macOS 显示在菜单栏里的实时活动会搬进胶囊，图标和文字都是原来的，菜单栏里的那一份会被盖住。
- **精确的下载进度**：百分比来自浏览器报告的数字。不知道总大小时显示已下载的量，不会瞎猜。

## 💻 预览

<table align="center" width="100%">
  <tr>
    <td align="center" width="50%"><img src="assets/CapsuleNotch/idle.png" alt="空的胶囊" width="100%" /><br /><b>没有活动</b></td>
    <td align="center" width="50%"><img src="assets/CapsuleNotch/media.png" alt="胶囊里显示专辑封面和波形" width="100%" /><br /><b>正在播放</b></td>
  </tr>
  <tr>
    <td align="center" colspan="2"><img src="assets/CapsuleNotch/expanded.png" alt="在刘海下方展开的播放器" width="70%" /><br /><b>展开的播放器</b></td>
  </tr>
</table>

图片由应用自己的界面生成，内容是示例。

## 🎯 其他功能

这些功能来自 DynamicNotch：

- **更多活动**：隔空投送、文件暂存、屏幕录制、专注模式、个人热点和锁定屏幕。
- **临时提示**：充电和电量、蓝牙、Wi-Fi、VPN、音量和亮度。
- **手势**：点按展开，轻扫收起或恢复，鼠标和触控板都可以用。
- **没有刘海的显示器**：灵动岛会悬浮在屏幕顶端下方。

## 🔐 权限

只需要打开你用到的功能所需的权限。

| 权限 | 用途 |
| --- | --- |
| 系统音频录制 | 波形 |
| 辅助功能和屏幕录制 | 系统实时活动 |

## 🛠️ 自己编译

目前还没有可以直接下载的安装包，需要用 Xcode 编译：

```bash
git clone https://github.com/ren-min-wan-sui/CapsuleNotch.git
cd CapsuleNotch
open DynamicNotch.xcodeproj
```

Xcode 工程沿用了原项目的名字。在 `Signing & Capabilities` 里选择你自己的团队，然后运行 `DynamicNotch` 这个 scheme。

上面列出的改动只在一台 Mac 上测试过：14 英寸 M5 MacBook Pro，macOS 27.3.1。下载进度只用 Chrome 测试过，系统实时活动只用一个来自 iPhone 的活动测试过。

## 💖 支持原项目

没有 DynamicNotch 就没有 CapsuleNotch。下面是原作者的地址：

- **USDT (TRC-20)**：`TWYo42HQNuXSA5gmVoVV1973ScPqCtduvA`
- **USDT (ERC-20)**：`0xd3261630d7EC2484A3fcf5315f194B58834ab891`
- **Bitcoin (BTC)**：`bc1qw29074zwlp600rhvjat2v7ks53h835tthfj7dx`

## 🤝 致谢

- jackson-storm 的 [DynamicNotch](https://github.com/jackson-storm/DynamicNotch)：这个版本的基础。
- [Lottie for iOS](https://github.com/airbnb/lottie-ios)：动画。
- [LRCLIB](https://lrclib.net) 和 [Lyrics.ovh](https://lyrics.ovh)：歌词。
- [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter)：媒体信息与控制。

## 📄 许可证

CapsuleNotch 和 DynamicNotch 都以 GNU 通用公共许可证 v3.0 发布，详见 [LICENSE](LICENSE)。
