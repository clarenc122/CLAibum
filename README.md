# CLAibum

[![CLAibum for Mac · Visit website / 访问官网](media/website.jpg)](https://clarenc122.github.io/CLAibum/)

**[Website · 官网 ↗](https://clarenc122.github.io/CLAibum/)**　[English](https://clarenc122.github.io/CLAibum/?lang=en) · [简体中文](https://clarenc122.github.io/CLAibum/?lang=zh)

[![latest release](media/badges/release.png)](https://github.com/clarenc122/CLAibum/releases/latest)
![macOS](media/badges/macos.png)
![Swift](media/badges/swift.png)
![SwiftUI](media/badges/swiftui.png)
![MIT](media/badges/mit.png)

**English** · [简体中文](#中文)

<div align="center">

[![Download for macOS](media/badges/download.png)](https://github.com/clarenc122/CLAibum/releases/latest/download/CLAibum-macos-arm64.dmg)

**[Install (DMG)](#install)** · **[Features](#whats-in-it)** · **[Music Services](#music-services)** · **[Privacy](PRIVACY.md)** · **[Build from source](#build)** · **[License](#license)**

</div>

A native macOS spatial music player combining **Swift 6 + AppKit / SceneKit / WKWebView** with a **WebGL2 Liquid Glass UI** ([bilalgursen/liquid-glass](https://github.com/bilalgursen/liquid-glass)) — physical edge refraction, chromatic dispersion, Cover Flow, interactive 3D Vinyl Room, optical disc playback, and unified sync across local lossless audio, QQ Music, NetEase Cloud Music, and Apple Music.

> **CLAibum** 是一个原生 macOS 液态玻璃专辑工作室与音乐播放器：底层以 Swift 6 驱动 CoreAudio / AVFoundation / MusicKit / iTunesLibrary / SceneKit 3D 空间与系统级桌面集成，界面层以 WebGL2 实时渲染真实液态玻璃折射与 Cover Flow，并统一接入本地无损、QQ 音乐、网易云音乐与 Apple Music。
>
> Bundle ID 保持 `com.melt.music`、本地数据目录保持 `~/Library/Application Support/MELT/`，平滑升级不丢失历史歌单与账号设置。

---

## Install

1. Download **`CLAibum-macos-arm64.dmg`** from [GitHub Releases](https://github.com/clarenc122/CLAibum/releases/latest).
2. Double-click the `.dmg` file and drag **`CLAibum.app`** into the **`Applications`** folder shortcut inside the disk image.
3. Eject the disk image and open **CLAibum** from **Applications** or Spotlight (`⌘ Space`).

> **First launch note (Open-Source Community Build):**
> Unless built with a paid Apple Developer ID & notarization certificate (see below), macOS Gatekeeper may show *"Apple cannot check it for malicious software"* on first download from the internet.
> To open a standard open-source macOS app:
> - **Option A (GUI):** Right-click (or Control-click) **CLAibum.app** in Applications → choose **Open** → click **Open** (or go to **System Settings → Privacy & Security → Open Anyway**).
> - **Option B (Terminal):** `xattr -dr com.apple.quarantine /Applications/CLAibum.app && open -a CLAibum`
>
> **For Maintainers (Zero-Warning Apple Notarization):**
> Add GitHub repository secrets `APPLE_CERTIFICATE_P12`, `APPLE_CERTIFICATE_PASSWORD`, `APPLE_ID`, `APPLE_TEAM_ID`, and `APPLE_APP_SPECIFIC_PASSWORD`. Tagged releases (`v*`) in `.github/workflows/release.yml` will automatically codesign, notarize, and staple the DMG so every user can open it with zero Gatekeeper prompt.

---

## What's in it

- **Cosmic Orbital Splash (`ESC` to skip)** — Space-horizon Earth sunrise splash with synchronized spatial audio and instant `ESC` skip.
- **WebGL2 Liquid Glass UI** (`WebUI/`) — Real optical refraction, bezel chromatic dispersion, specular rims, concentric corner radii, live **中文 / English** switching, and dynamic aura lighting matching album covers.
- **Cover Flow, Library & In-App Tutorials** — 3D Cover Flow & library views with built-in **User Guide (`使用教程`)** and contextual **Mini Guides (`小教程`)** under every feature, instant command search (`⌘K`), and on-device voice search.
- **Vinyl Studio, 3D Room & Theater Mode (`⌘⇧F`)** — Configurable 33 / 45 / 78 RPM optical disc stage, SceneKit interactive 3D Vinyl Room, and full-screen Theater Mode with synchronized lyrics.
- **Native macOS Desktop Integration** — Menu bar activity (`CrystalDesktopCenter`), macOS media keys / Control Center (`MPRemoteCommandCenter`), CoreAudio output device routing, and responsive audio seek bar.

## Screenshots

[**Listen to Harman 9D and Pulse Infinity**](https://clarenc122.github.io/CLAibum/?lang=en#soundroom) · [**戴上耳机，切换试听两种声场**](https://clarenc122.github.io/CLAibum/?lang=zh#soundroom)

The same 24-second excerpt of *Glass Tides* plays through both mixes. Switch as it plays to hear how the bass and stereo image change.

[![Pulse Infinity controls for spatial depth, bass pulse and orbit time](media/screenshots/infinity.png)](https://clarenc122.github.io/CLAibum/#soundroom)

| Sound Lab · 声学实验室 | 3D Studio · 空间工作台 |
| --- | --- |
| ![Sound presets](media/screenshots/lab.png) | ![3D source positioning](media/screenshots/studio.png) |
| **Home · 专辑封面** | **Library · 资料库** |
| ![Cover Flow](media/screenshots/home.png) | ![Track library](media/screenshots/library.png) |
| **Vinyl Studio · 黑胶** | **Music Services · 音乐服务** |
| ![Vinyl Studio](media/screenshots/vinyl.png) | ![Music services](media/screenshots/services.png) |
| **Settings · 设置** | **Theater · 沉浸展厅** |
| ![Visual settings](media/screenshots/settings.png) | ![Theater](media/screenshots/theater.png) |

*Captured from the v0.1.19 WebUI with demo tracks and example service states. [查看中文界面](https://clarenc122.github.io/CLAibum/?lang=zh#show)*

## Music Services

All online integrations stay strictly local inside your own macOS user session and isolated `WKWebsiteDataStore` containers — see [PRIVACY.md](PRIVACY.md):

- **Local Audio** (`AVPlayer`) — FLAC, WAV, ALAC, MP3, AAC, M4A; references file paths only without copying or uploading audio.
- **QQ Music** — Reads local QQ Music desktop SQLite (strictly read-only) only after you connect it, plus authenticated WebKit session playlist sync.
- **NetEase Cloud Music** — Isolated WebKit session sign-in and playlist sync.
- **Apple Music** — 3-tier sync & playback via `MusicKit`, `iTunesLibrary`, and `Music.app`.

## Your data & Privacy

See the full [Privacy Policy (PRIVACY.md)](PRIVACY.md). Fresh installs contain **zero** bundled user accounts or private playlists:
- **Zero telemetry** — No analytics, tracking, or remote developer servers.
- **No background disk scanning on launch** — External music databases are touched only after you connect that service.
- **Isolated sessions & on-device voice dictation** — Speech recognition runs via Apple's system framework; sessions never leave your Mac.

---

## 中文

### 从 GitHub 直接下载安装

1. 前往本仓库右侧 [**Releases**](https://github.com/clarenc122/CLAibum/releases/latest) 页面，直接下载标准安装包 **`CLAibum-macos-arm64.dmg`**（不是 `Source code.zip`）。
2. 双击打开下载好的 `.dmg` 镜像，将 **`CLAibum`** 图标拖入右侧的 **`Applications（应用程序）`** 文件夹中。
3. 从「应用程序」或聚焦搜索启动即可。软件内已自带 **「使用教程」** 与每个功能页底部的 **「小教程」**。

> **为什么从 GitHub 下载开源软件有时会弹出“无法验证开发者”？**
> 这是 macOS Gatekeeper 对所有未向苹果购买付费公证（Notarization）的开源软件的统一提示，**不代表隐私或安全风险**：
> - **图形界面打开（推荐）**：在「应用程序」中**右键点击 CLAibum → 打开**（或在弹窗后前往 **系统设置 → 隐私与安全性 → 仍要打开**），之后即可像普通软件一样直接双击打开。
> - **若仓库管理员启用公证**：只需在 GitHub 仓库 Secrets 中配置 Apple Developer ID 证书与 App 专用密码，`.github/workflows/release.yml` 会在发布 Release 时自动完成签名与苹果官方公证，用户下载后双击直接打开且无任何系统提示。

---

## Build from source

Requirements: macOS 14.0+ and Swift 6 toolchain (Xcode Command Line Tools is sufficient). Node.js is optional unless editing `WebUI/`.

```sh
./build.sh              # Build CLAibum.app in repo root
./verify.sh             # Run 89 regression checks
./package-release.sh    # Build, verify, and package compressed DMG + SHA256SUMS.txt
```

To also rebuild the React + WebGL2 frontend:

```sh
./build.sh --rebuild-webui
```

## License

Released under the [MIT License](LICENSE). See [NOTICE.md](NOTICE.md) for third-party shader and icon attributions. CLAibum does not host, redistribute, or download copyrighted music, and does not bypass any DRM or paywall.
