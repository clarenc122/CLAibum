# CRYSTAL

[![Latest release](https://img.shields.io/github/v/release/clarenc122/CRYSTAL?label=latest%20release&color=7C5CFF)](https://github.com/clarenc122/CRYSTAL/releases/latest)
[![GitHub stars](https://img.shields.io/github/stars/clarenc122/CRYSTAL?label=GitHub%20stars&color=7C5CFF)](https://github.com/clarenc122/CRYSTAL/stargazers)
[![Downloads](https://img.shields.io/github/downloads/clarenc122/CRYSTAL/total?label=downloads&color=7C5CFF)](https://github.com/clarenc122/CRYSTAL/releases)
![macOS](https://img.shields.io/badge/macOS-14.4%2B-black?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-6.0-orange?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-framework-red?logo=swift&logoColor=white)
![License](https://img.shields.io/badge/license-MIT-green)

**English** · [简体中文](#中文)

<div align="center">

[![Download for macOS](https://img.shields.io/badge/Download_for_macOS-CRYSTAL.DMG-7C5CFF?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/clarenc122/CRYSTAL/releases/latest/download/CRYSTAL-0.1.0-macos-arm64.dmg)

**[Features](#whats-in-it)** · **[Install](#download)** · **[Privacy](#your-data)** · **[Build from source](#build)** · **[Roadmap](https://github.com/users/clarenc122/projects/1)** · **[License](#license)**

</div>

A native macOS music player built with Swift 6 and SwiftUI, and an experiment in what "glass" and "light" can mean on the Mac: a spatial listening room rather than a list of songs.

CRYSTAL plays local audio files, browses them through a classic Cover Flow, and wraps the window in one continuous atmospheric light field derived from whatever album is on screen. It is a personal project, currently at **0.1.0 preview** — real code, real builds, no mockups.

> CRYSTAL 是一个用 Swift 6 + SwiftUI 写的原生 macOS 音乐播放器。它播放本地音频、用 Cover Flow 浏览专辑，并让整扇窗口被当前封面的光场包围。
>
> 它原来叫 MELT。改名只换了壳——应用名、图标、安装盘和这个仓库——Bundle ID 仍是 `com.melt.music`，数据目录仍是 `~/Library/Application Support/MELT/`，所以从旧版本升级不会丢歌单。

![CRYSTAL cover art](media/hero.png)

*Mac 的声音，都在 CRYSTAL — a liquid-glass C built from one tube of glass and two mixer knobs, on the same light field the app runs in.*

![The CRYSTAL install disk](media/install.png)

*Double-click the disk image and the install is one drag: CRYSTAL into Applications, over the same glass slider that runs inside the app.*

![CRYSTAL playing the built-in demo album](media/home.png)

*Three of the four demo covers, floating in the light field with the crystal transport dock underneath. Every cover here is generated at runtime — nothing is bundled.*

![First launch on a clean machine](media/first-run.png)

*A fresh download, first launch, empty library: no account, no artwork, no leftover library to clean up.*

## Download

Two builds of the same 0.1.0 preview. Pick the install that suits you.

**A · The disk image** — `CRYSTAL-0.1.0-macos-arm64.dmg` (15 MB), Apple silicon, macOS 14 or newer.

1. Double-click the image, drag **CRYSTAL** onto the **Applications** folder beside it.
2. First launch shows **“CRYSTAL” Not Opened — Apple could not verify “CRYSTAL” is free of malware…**. That is Gatekeeper meeting an ad-hoc signature, not a corrupt download; the app's own signature verifies with `codesign --verify --deep --strict`. Clear it once, either way:
   - **System Settings → Privacy & Security → Security → Open Anyway**, then open CRYSTAL again; or
   - in Terminal:

     ```sh
     xattr -cr /Applications/CRYSTAL.app
     ```

   Do not move the app to the Bin after that dialog. Right-click → **Open** only works on some macOS versions.

**B · The one-click zip** — `CRYSTAL-0.1.0-oneclick.zip` (12 MB).

1. Unzip.
2. Double-click **安装 CRYSTAL.command**. It copies CRYSTAL into `/Applications`, clears the quarantine flag and opens the app — no Terminal typing. If macOS blocks the script itself the first time, right-click it and choose **Open**.

Neither build is notarized: that needs a paid Developer ID certificate ($99/year), and this is a preview without one. With a certificate both paths collapse to a plain double-click; without one, one confirmation is the toll. Everything else — the player, the light field, the install disk — is identical in both.

- Disk image SHA-256: `2c45b7da7636e660ed65acad31ec3256983a93af762f5a10db2a0bb480f7c3c3`
- Zip SHA-256: `793d809f2e8f9cb288ce86ea913f92f0916610a8f238f669c2ab4284021f117a`

Check with `shasum -a 256 <file>`.

Or build it yourself from source with `./build.sh` (below). Same code, same result.

## 中文

CRYSTAL 是一个原生 macOS 音乐播放器：播放本地音频，用 Cover Flow 翻专辑，并让整扇窗口被当前封面的光场包围。名字原来叫 MELT，改名只换了壳——Bundle ID 仍是 `com.melt.music`，数据仍在 `~/Library/Application Support/MELT/`，从旧版本升级不会丢歌单。

- **下载**：点上面的 `Download for macOS`，拿到 `CRYSTAL-0.1.0-macos-arm64.dmg`，双击挂载、拖进 Applications。第一次打开会被 Gatekeeper 拦一次，去「系统设置 → 隐私与安全性」点「仍要打开」，或在终端跑 `xattr -cr /Applications/CRYSTAL.app`。
- **只想双击就装完**：下 Release 里的 `CRYSTAL-0.1.0-oneclick.zip`，解压后双击 `安装 CRYSTAL.command`，它会自己拷贝、清隔离、打开。
- **它不联网搬歌**：只读取本地文件路径，不上传、不扫描磁盘；只有你自己在「音乐服务」里接了账号，才会读到那个账号的库。

## Your data

A fresh install starts empty. There is no bundled library, no account and no preference in the download.

- **Your library is local.** CRYSTAL stores file paths in `~/Library/Application Support/MELT/`; it never copies or uploads audio. Delete that folder to reset.
- **Nothing is imported behind your back.** CRYSTAL does not scan your disk or read another app's database on launch. A local QQ Music library is read only after you open 音乐服务 and connect that account yourself — and it fills that account, not the app's defaults.
- **Your accounts are yours.** Platform sign-in happens on the platform's own page inside the built-in browser; the session belongs to your macOS user and stays on your Mac. Accounts are never shared between machines.
- **No telemetry.** No analytics, no crash reporting, no background network calls. The only requests are the pages you open yourself.


---

## What's in it

- **Cover Flow** — 3D perspective browsing with inertia, snapping, reflections and a contact shadow. Keyboard, trackpad and drag all drive the same selection.
- **One light field, one window** — the album cover is the light source. Near field sits on the artwork, mid field builds the room, far field restores the deep base colour. Sidebar, content and transport share the same coordinates, so there is no seam where the column ends.
- **CRYSTALLINE glass** — panels use the native `glassEffect` (macOS 26) plus our own rim optics: a Fresnel-weighted angular rim, an inner meniscus for thickness, and a sheen confined to the top edge. Transparency is separated from content opacity, so text and controls never fade when you tune the glass.
- **Physical particles** — a fixed-pool simulation with a curl-noise flow field and pointer displacement. Particles drift, gently part around the cursor and spring back; the album itself can be rendered as a dense particle mosaic in the immersive stage.
- **Immersive stage** — a full-window room with particle lyrics, artwork and atmosphere layouts.
- **CRYSTAL IGNITION** — an optional title sequence that hands off to the live player instead of gating startup.

  ![CRYSTAL launch sequence](media/launch.png)

  *Filmed from the running app: wordmark, a single light cone, then a dissolve into the live player.*
- **Settings built like System Settings** — master switches hide their dependent controls; advanced optical parameters live behind disclosure groups instead of a wall of sliders.
- **An honest service layer** — platform playback happens in a `WKWebView` against the page you are already logged into. No credentials, tokens or cookies are stored in this repository, and nothing is read from a private endpoint.

## Requirements

- macOS 14 or newer (macOS 26 recommended for the native glass path; older systems fall back to a material approximation).
- Swift 6 toolchain. Only Command Line Tools are needed — this project builds without full Xcode.

## Build

```sh
./build.sh
```

Produces `CRYSTAL.app` in the repository root, ad-hoc signed (`codesign -s -`). It is not notarized and not a distribution build.

The script builds against `/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk` with `-DMELT_PORTABLE`. That flag selects the atomic JSON store instead of SwiftData, because the Command Line Tools toolchain has no SwiftData macro plugin. If your SDK path differs, edit `SDK=` at the top of the script.

With full Xcode, `open Package.swift` also works; that path uses the SwiftData-backed store.

## Verify

```sh
./verify.sh
```

Compiles the pure-math and simulation modules together with `Tests/RegressionVerify.swift` and runs the assertions — currently **89 checks**: optics and light-field math, spring behaviour and spring-back of the particle pool, pointer displacement, theme and motion guards, queue and playlist edge cases. This is the project's regression gate, not XCTest.

The `Tests/MELTTests` target is real XCTest and only runs with full Xcode (`swift test`); the Command Line Tools toolchain has no XCTest module, which is why `verify.sh` exists.

## Run

```sh
open CRYSTAL.app
```

Data lives in `~/Library/Application Support/MELT/`. Deleting that folder resets the library; your audio files are never touched — CRYSTAL stores paths, it does not copy or move music.

### Development hooks

Useful for reaching a specific screen without clicking:

| Variable | Effect |
|---|---|
| `MELT_IGNITION_OFF=1` | Skip the title sequence |
| `MELT_PLAY_FIRST=1` | Start playing the first track immediately |
| `MELT_NO_AUTOHIDE=1` | Keep the transport bar visible |
| `MELT_SECTION=主页\|资料库\|黑胶\|音乐服务` | Open on a given page |
| `MELT_OPEN_SETTINGS=1`, `MELT_SETTINGS_TAB=…` | Open settings on a tab |
| `MELT_IMMERSIVE=1`, `MELT_IMMERSIVE_LAYOUT=particleLyrics\|artwork\|atmosphere` | Enter the immersive stage |
| `MELT_LANGUAGE_MENU=1` | Show the language menu |
| `MELT_DATA_DIR=/some/dir` | Point the library store somewhere else, for testing a first launch without touching your real one |

## Architecture

```
Sources/MELT/  (the module keeps its original name, so the bundle id and data paths stay compatible)
  MELTApp.swift                window, layout, page routing, env hooks
  DesignSystem.swift           tokens, material resolution, glass surfaces, light field, particles
  AuraField.swift              light-field math: falloff, luminance, exposure, spring, colour memory
  CrystalOptics.swift          thickness profile, bevel AA, Fresnel, curvature, rim alpha
  Effects/ParticleFlow.swift   value noise, curl field, pointer push, fixed-pool simulation
  ImmersiveSpace.swift         immersive stage, particle album rendering
  LightLab.swift               live optical preview bench used by settings
  Services.swift               settings tabs, control centre
  GlassNavigation.swift        sidebar
  ListeningHome.swift          Cover Flow
  Effects/QuietTransport.swift transport bar, queue
  LegalDocs.swift              in-app legal and privacy copy
Tests/RegressionVerify.swift   assertion harness
ThirdParty/                    vendored MIT sources with provenance
```

Two rules the code tries to keep: everything visual is drawn from shared tokens, and every continuous effect can start, pause, resume and stop. When the window is hidden, the work stops.

## Status and known gaps

This is a preview, not a finished product. The live list of what is next lives on the public board: **[CRYSTAL — Roadmap](https://github.com/users/clarenc122/projects/1)**.

- Cover Flow inertia and the elastic press response exist but are not yet tuned against a physical trackpad.
- The brand mark is a Swift path today; a full vector asset set (app icon, splash, dock core) is still in progress.
- Ad-hoc signature only: Gatekeeper will warn, and there is no auto-update.
- Platform pages change without notice, so the web layer is best-effort and will occasionally need a fix.
- Light and glass are tuned on Apple silicon; Intel Macs have not been profiled.

## Third-party

- [liquid-glass](https://github.com/bilalgursen/liquid-glass) — MIT, Copyright (c) 2026 Jakub Antalik. Its glass-wave model and renderer are vendored under `ThirdParty/DistortionWaves` with provenance; see `LICENSE` and `ThirdParty/LibrariesDev-MIT.txt`.

## Legal

CRYSTAL does not provide, host, search for or download music, and does not circumvent any paywall, DRM or regional restriction. Platform playback runs inside the vendor's own web page with your own session, the same as a browser. Local files stay local. Voice search is processed on-device; nothing is uploaded. Not affiliated with Apple, Tencent, NetEase or any streaming service.

## License

MIT — see [LICENSE](LICENSE). Third-party and asset notices are in [NOTICE.md](NOTICE.md).
