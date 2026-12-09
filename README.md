# CRYSTAL

[![latest release](media/badges/release.png)](https://github.com/clarenc122/CRYSTAL/releases/latest)
![macOS](media/badges/macos.png)
![Swift](media/badges/swift.png)
![SwiftUI](media/badges/swiftui.png)
![MIT](media/badges/mit.png)

**English** · [简体中文](#中文)

<div align="center">

[![Download for macOS](media/badges/download.png)](https://github.com/clarenc122/CRYSTAL/releases/latest/download/CRYSTAL-0.1.0-macos-arm64.dmg)

**[Features](#whats-in-it)** · **[Music Services](#music-services)** · **[Privacy](#your-data)** · **[Build from source](#build)** · **[License](#license)**

</div>

A native macOS spatial music player combining **Swift 6 + AppKit/WKWebView** with a **WebGL2 Liquid Glass UI** ([bilalgursen/liquid-glass](https://github.com/bilalgursen/liquid-glass)) — physical edge refraction, chromatic dispersion, concentric geometry, Cover Flow, optical disc playback, and unified sync across local lossless audio, QQ Music, NetEase Cloud Music, and Apple Music.

> CRYSTAL 是一个原生 macOS 液态玻璃音乐播放器：底层以 Swift 6 驱动 CoreAudio / AVFoundation / MusicKit / iTunesLibrary / WebKit 音频与系统级桌面集成，界面层以 WebGL2 实时渲染真实液态玻璃折射、光场扩散与 Cover Flow，并统一接入本地无损、QQ 音乐、网易云音乐与 Apple Music。
>
> Bundle ID 保持 `com.melt.music`、本地数据目录保持 `~/Library/Application Support/MELT/`，从旧版 MELT 升级不会丢失历史资料库与账号设置。

## What's in it

- **WebGL2 Liquid Glass UI** (`WebUI/`) — Real optical refraction, bezel chromatic dispersion, specular rims, concentric corner radii ($R_{\text{outer}} = R_{\text{inner}} + \text{padding}$), light/dark workspace toggle, and dynamic aura lighting matching album covers.
- **Cover Flow & Lossless Library** — 3D Cover Flow & grid views, category filtering (`全部专辑`, `母带无损`, `最近收藏`, `高解析`), instant command search (`⌘K`), on-device voice search, and one-click built-in WAV demo playback (`Resources/Demo/*.wav`).
- **Optical Crystal Disc & Immersive Theater (`⌘⇧F`)** — Configurable RPM optical disc view with real-time visual acoustic response, plus a full-screen theater mode with synchronized lyric highlighting.
- **Native macOS Desktop Integration** — Live menu bar now-playing activity (`CrystalDesktopCenter`), macOS media keys / Control Center (`MPRemoteCommandCenter`), two-finger trackpad paging & `⌘[` / `⌘]` navigation, `Space` play/pause, and real CoreAudio output device selection + crossfade.

## Music Services

All online integrations stay strictly local inside your own macOS user session and isolated `WKWebsiteDataStore` containers — no external backend, no credential telemetry:

- **Local Audio** (`AVPlayer`) — FLAC, WAV, ALAC, MP3, AAC, M4A; records file paths only without copying audio.
- **QQ Music** — Reads local QQ Music desktop SQLite (`qqmusic.sqlite`, strictly read-only) after you connect it, plus authenticated WebKit session playlist sync (`musicu.fcg` + DOM fallback) and playlist URL / cookie binding.
- **NetEase Cloud Music** — Isolated WebKit session sign-in, automatic user playlist discovery (`/api/user/playlist` + `/api/v6/playlist/detail`), and embedded playback.
- **Apple Music** — 3-tier sync & playback: `MusicKit` system authorization, `iTunesLibrary` (`ITLibrary`), and `Music.app` Apple Events automation fallback.

## Your data

A fresh install starts completely clean with no bundled user account or private playlists:

- **No background disk scanning on launch.** Other music apps' databases are only accessed after you connect that service in **音乐服务** (and can be toggled off via Auto-Sync).
- **Isolated sessions.** Web platform sessions live in per-account `WKWebsiteDataStore(forIdentifier:)` stores on your Mac.
- **On-device voice search.** Uses Apple Speech/Audio frameworks locally.
- **Zero telemetry.** No analytics, crash reporting, or remote servers.

## 中文

CRYSTAL 支持开箱即用的内置演示音轨，也支持一键导入本地 FLAC/WAV/ALAC 音频或连接 QQ 音乐、网易云音乐、Apple Music：

- **首次体验演示**：未导入曲库时，直接点击「播放此曲」或进入资料库点击「体验演示专辑」，即可加载并播放内置 4 首无损 WAV 演示音轨。
- **连接平台**：在「音乐服务」中点击对应平台即可登录或授权同步全部个人歌单；顶部音源下拉框支持按单个歌单切换浏览与播放。
- **快捷键**：`←` / `→` 切换专辑 · `Space` 播放/暂停 · `⌘K` 搜索 · `⌘[` / `⌘]` 切换页面 · `⌘⇧F` 沉浸展厅 · `⌘,` 设置。

## Requirements

- macOS 14.0 or newer (macOS 26 SDK recommended for native build).
- Swift 6 toolchain (macOS Command Line Tools is sufficient — full Xcode is not required).
- Optional (only if modifying the React/TypeScript frontend): Node.js + npm (`./build.sh --rebuild-webui`).

## Build

```sh
./build.sh
```

Builds `CRYSTAL.app` in the repository root using Command Line Tools (`-DMELT_PORTABLE`, ad-hoc signed with `codesign --force --sign -`) and bundles the prebuilt `Resources/WebUI/`.

If you edit files under `WebUI/`, rebuild both WebUI and the native app with:

```sh
./build.sh --rebuild-webui
```

## Verify

```sh
./verify.sh
```

Compiles core audio queue, optics, particle, persistence, and health modules with `Tests/RegressionVerify.swift` and runs all **89 regression checks**.

## Run

```sh
open CRYSTAL.app
```

If Gatekeeper warns on first launch of an ad-hoc build:

```sh
xattr -cr CRYSTAL.app
```

## Architecture

```
Sources/MELT/
  MELTApp.swift                App lifecycle, menus, shortcuts, RootView
  CrystalWebHost.swift         WKWebView host, custom crystal-ui:// scheme & disk artwork cache, CoreAudio enumeration, JS bridge
  CrystalDesktop.swift         Menu bar live activity, MPRemoteCommandCenter media keys, trackpad & shortcut monitors
  Player.swift                 Local AVPlayer queue, CoreAudio output device routing, crossfade
  QQMusicLocal.swift           Async read-only QQ Music desktop SQLite importer
  OnlineLibrary.swift          PlaylistImportService (QQ/NetEase API & DOM fetchers) & playlist URL importer
  OnlinePlayback.swift         WebKit audio playback engine + batched artwork cache
  AppleMusicService.swift      MusicKit + iTunesLibrary + Music.app 3-tier sync & playback
  ServiceBrowser.swift         Isolated WKWebView login browser + NetEase/QQ sync actions
  MusicAccounts.swift          Per-account library & playlist persistence
WebUI/                         React 19 + TypeScript + Tailwind CSS v4 + WebGL2 bilalgursen/liquid-glass UI source
Resources/WebUI/               Prebuilt production WebUI bundle embedded in CRYSTAL.app
Tests/RegressionVerify.swift   89-check standalone regression gate
ThirdParty/                    Vendored MIT shader sources & notices
```

## Legal

CRYSTAL does not host, redistribute, or download copyrighted music, and does not bypass any DRM or paywall. Platform playback operates inside your own authenticated session or system Music framework. Not affiliated with Apple, Tencent, or NetEase.

## License

MIT — see [LICENSE](LICENSE). Third-party attributions and asset notices are in [NOTICE.md](NOTICE.md).
