# Privacy Policy & Data Handling / 隐私政策与数据说明

**CLAibum** is built as a local-first, open-source macOS application. We do not collect, upload, sell, or share your personal data.

## 1. Zero Telemetry & Zero Cloud Backend
- CLAibum contains **no analytics SDKs**, **no crash-upload trackers**, **no advertising IDs**, and **no developer-operated backend servers**.
- Your listening history, playlist index, equalizer/turntable presets, UI appearance settings, and cached album artwork stay strictly on your own Mac under `~/Library/Application Support/MELT/` and standard macOS `UserDefaults`.

## 2. Music Services & Sessions
- **Local Music**: CLAibum stores references (file paths/bookmarks) to audio files you explicitly import and never uploads your audio files.
- **QQ Music / NetEase Cloud Music**: When you connect an account, authentication happens inside an isolated per-account `WKWebsiteDataStore` container on your Mac. Session cookies never leave WebKit or your local device.
- **Apple Music**: Uses Apple's official `MusicKit`, `iTunesLibrary`, and `Music.app` frameworks only after you connect or authorize access.
- **No Unsolicited Scanning**: On first launch, CLAibum does **not** scan external music apps' databases in the background; integrations activate only when you explicitly connect them in **Music Services (音乐服务)**.

## 3. macOS Permissions Explained
- **Microphone & Speech Recognition**: Requested only when you click the microphone button for voice search. Speech recognition runs via Apple's system Speech framework on-device and is not sent to any CLAibum server.
- **Media Library / Music App Automation**: Requested only when connecting Apple Music or syncing your Apple Music playlists.

## 4. Automatic Update Checks
- When **Check for Updates** runs (either automatically if enabled in Settings, or manually), CLAibum makes a single read-only anonymous `GET` request to GitHub's public Releases API (`https://api.github.com/repos/clarenc122/CLAibum/releases/latest`) with no user identifiers attached. You can disable automatic update checks anytime in **Settings → Updates**.

---

## 中文隐私声明

**CLAibum** 采用**本机优先（Local-First）**开源架构设计，不收集、不上传、也不向任何第三方出售您的个人数据：

1. **零遥测、零自有后端**：软件不包含任何统计埋点、广告标识或开发者远程服务器。您的歌单索引、黑胶调音预设、外观设置与封面缓存全部仅保存在您的 Mac 本机。
2. **第三方音乐账号隔离安全**：QQ 音乐与网易云音乐登录均运行在独立的本机沙盒 `WKWebsiteDataStore` 中，账号会话仅保留在您的设备上；未在「音乐服务」手动连接前，不会擅自读取其他播放器资料库。
3. **本机语音与权限透明**：麦克风与语音识别权限仅在点击语音搜歌时启用；Apple Music 权限仅在授权同步个人歌单时请求。
4. **匿名只读版本检查**：开启「自动检查更新」或点击「检查更新」时，应用仅向 GitHub Releases 公开接口发起一次匿名只读请求，不附带任何设备标识或隐私信息，可在设置中随时关闭。
