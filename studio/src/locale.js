const storageKey = 'claibum.site.language'
export const modes = ['auto', 'zh', 'en']

export function initialMode() {
  const query = new URL(location.href).searchParams.get('lang')
  if (modes.includes(query)) return query
  try {
    const saved = localStorage.getItem(storageKey)
    if (modes.includes(saved)) return saved
  } catch {
    /* The browser may block local storage. */
  }
  return 'auto'
}

export function saveMode(mode) {
  try {
    localStorage.setItem(storageKey, mode)
  } catch {
    /* Keep the choice for this visit. */
  }
  const url = new URL(location.href)
  if (url.searchParams.has('lang')) {
    url.searchParams.delete('lang')
    history.replaceState(history.state, '', url)
  }
}

export function browserLanguage() {
  for (const tag of navigator.languages?.length ? navigator.languages : [navigator.language]) {
    const lang = tag.toLowerCase().split(/[-_]/)[0]
    if (lang === 'zh' || lang === 'en') return lang
  }
  return 'en'
}

export const copy = {
  zh: {
    title: 'CLAibum 适用于 Mac',
    description:
      '在 Mac 上翻着封面挑专辑。CLAibum 能播放本地无损音乐，也能连接 Apple Music、QQ 音乐和网易云音乐。',
    nav: '主导航',
    tour: '功能预览',
    listen: '试听',
    services: '音乐服务',
    faq: '常见问题',
    portfolio: '项目作品集',
    download: '下载',
    language: '网站语言',
    auto: '跟随浏览器',
    current: '中文',
    headline: 'Mac 上的唱片架。',
    intro: '用 CLAibum 播放本地无损音乐和在线歌单。',
    downloadMac: '下载 Mac 版',
    playNow: '听听看',
    scenes: [
      [
        '专辑',
        '只记得封面？翻翻看。',
        '左右滑动触控板，一张张翻看专辑。知道歌名的话，按 ⌘ K 就能搜。',
      ],
      [
        '黑胶',
        '试试 45 转。',
        '在 33、45 和 78 转之间切换，听听三种预设的区别。声场宽度、混响和低音也能单独调。',
      ],
      ['剧场', '全屏听一张专辑。', '按 ⌘ ⇧ F 收起侧栏和歌单，放大专辑封面。按 Esc 回到之前的界面。'],
      [
        '曲库',
        '音乐文件留在原处。',
        'CLAibum 会记住每首歌的存放位置，再大的无损曲库也不用复制一遍。',
      ],
      [
        '外观',
        '换上自己的背景。',
        '选一张照片，调低亮度，再把背景调模糊一点。也可以直接选用内置配色。',
      ],
    ],
    enlarge: '放大查看',
    close: '关闭',
    view: '界面',
    space: '黑胶空间',
    desktop: '桌面播放器',
    sampleTitle: '转一转，听听看。',
    gesture: '左右拖动封套换碟，转动黑胶快进或倒带。点一下就能播放或暂停。',
    forms: ['星环', '星云', '波浪'],
    spatialTitle: '把唱片放进星空。',
    spatialCopy: '左右滑动专辑，点一下播放。切换粒子形态，看星光随着音乐起伏。',
    flip: '左右拖动切换专辑，点击播放或暂停',
    spin: '转动唱片调节进度，点击播放或暂停',
    formLabel: '粒子形态',
    islandTitle: '抬眼就能切歌。',
    islandCopy: '放在 MacBook 刘海处，或是外接显示器顶部。点开下方的播放器，试试不切换窗口就换歌。',
    compact: '收起播放器',
    expand: '展开播放器',
    lyrics: '逐字歌词',
    sampleLyrics: ['光落在唱片上', '我们沿着海岸走', '风翻过这一页', '听见夏天的回声'],
    lyricHint: '歌词效果演示 · 原创器乐试听',
    features: [
      ['逐字歌词', '有逐字时间标记的歌词，会跟着人声逐字点亮。只有逐行时间的歌词，就按行滚动。'],
      [
        '跨平台歌单',
        '把本地歌曲和不同平台的收藏放进同一张歌单，自由调整顺序。播放时仍使用各自的音源。',
      ],
      ['睡眠定时', '想听着音乐入睡？设好时间，到点后音量会渐渐降低，直到暂停。'],
    ],
    sampleBody: '这里有四段 CLAibum 原创音乐，每段 24 秒。',
    sample: '原创试听',
    play: '播放',
    pause: '暂停',
    next: '下一首',
    prev: '上一首',
    seek: '试听进度',
    retry: '未能载入，请重试',
    sourcesTitle: '本地音乐和在线歌单。',
    sources: [
      ['本地音乐', '无需登录，直接播放 Mac 上的 FLAC、ALAC 或 WAV 文件。'],
      ['Apple Music', '通过 MusicKit 连接 Apple Music，浏览资料库里的专辑和播放列表。'],
      ['QQ 音乐', '连接 Mac 上的 QQ 音乐曲库，也可以登录 QQ 音乐同步歌单。'],
      ['网易云音乐', '登录网易云音乐，就能在 CLAibum 里听之前收藏的云端歌单。'],
    ],
    shortcuts: '键盘快捷键',
    keys: ['搜索', '进入剧场', '退出剧场'],
    controls: '用 Mac 键盘上的媒体键或控制中心暂停播放或切歌。',
    questions: [
      [
        '哪些 Mac 可以安装？',
        '需要搭载 Apple 芯片的 Mac，系统版本为 macOS 14 或更高。打开苹果菜单里的“关于本机”，就能查看芯片和系统版本。',
      ],
      [
        '怎么下载和安装？',
        '下载 DMG 文件，双击打开，然后将 CLAibum 拖进“应用程序”文件夹。GitHub 发布页提供版本说明和文件校验值。',
        '查看最新版本',
      ],
      [
        '需要订阅音乐服务吗？',
        '听本地音乐不需要订阅。在线服务需要登录对应的账号，能播放哪些歌曲取决于平台和你的订阅。',
      ],
      [
        '本地音乐会上传吗？',
        '不会。CLAibum 直接从 Mac 读取文件。只有你选择连接某项音乐服务后，应用才会访问相应的曲库。',
        '阅读隐私说明',
      ],
    ],
    compatible: '适用于搭载 Apple 芯片、运行 macOS 14 或更高版本的 Mac。',
    privacy: '隐私说明',
    top: '回到顶部',
    version: '版本记录',
  },
  en: {
    title: 'CLAibum for Mac',
    description:
      'Browse albums by their covers on your Mac. Play lossless files and connect Apple Music, QQ Music, and NetEase Cloud Music.',
    nav: 'Main navigation',
    tour: 'Overview',
    listen: 'Listen',
    services: 'Music services',
    faq: 'FAQ',
    portfolio: 'Case study',
    download: 'Download',
    language: 'Website language',
    auto: 'Use browser language',
    current: 'English',
    headline: 'A record shelf for your Mac.',
    intro: 'Play your lossless files and stream your favorite playlists in CLAibum.',
    downloadMac: 'Download for Mac',
    playNow: 'Listen',
    scenes: [
      [
        'Albums',
        'Remember the cover?',
        'Swipe across the trackpad to flip through your albums. Know the song title? Press ⌘ K to search.',
      ],
      [
        'Vinyl',
        'Pick a speed.',
        'Try the 33, 45, and 78 RPM presets, then adjust the soundstage, reverb, and bass in Vinyl Studio.',
      ],
      [
        'Theater',
        'Give the album the whole screen.',
        'Press ⌘ ⇧ F to put the sidebar and playlists away. Keep the artwork and player in view. Press Esc to return.',
      ],
      [
        'Library',
        'Keep your files where they are.',
        'CLAibum plays the files in your existing folders, so you don’t need space for a second copy of your collection.',
      ],
      [
        'Design',
        'Make it yours.',
        'Choose a photo, turn down the brightness, and soften the background with a little blur. Or start with a built-in theme.',
      ],
    ],
    enlarge: 'Enlarge',
    close: 'Close',
    view: 'view',
    space: 'Vinyl space',
    desktop: 'Mini player',
    sampleTitle: 'Take a record for a spin.',
    gesture: 'Swipe the sleeve to change tracks. Turn the vinyl to scrub, or tap to play and pause.',
    forms: ['Orbit', 'Nebula', 'Wave'],
    spatialTitle: 'Vinyl under the stars.',
    spatialCopy:
      'Swipe through the covers and press play. Pick a pattern and watch the stars move with the music.',
    flip: 'Swipe to switch albums, tap to play or pause',
    spin: 'Turn the record to seek, tap to play or pause',
    formLabel: 'Particle pattern',
    islandTitle: 'Next track. Same window.',
    islandCopy:
      'Keep the player around the notch of your MacBook or at the top of an external display. Tap the black bar below to change tracks without leaving your work.',
    compact: 'Collapse player',
    expand: 'Expand player',
    lyrics: 'Word-by-word lyrics',
    sampleLyrics: [
      'Light falls on vinyl',
      'We walk along the coast',
      'The wind turns a page',
      'Summer echoes back',
    ],
    lyricHint: 'Lyric timing demo · Instrumental preview',
    features: [
      [
        'Word-by-word lyrics',
        'With word timing, each word lights up as it’s sung. Line-timed lyrics scroll one line at a time.',
      ],
      [
        'One playlist',
        'Sequence local files and favorites from different services in one playlist. Each track plays from its original source.',
      ],
      ['Sleep timer', 'Set a timer before bed. The music fades gently before playback pauses.'],
    ],
    sampleBody: 'Try four original tracks from CLAibum. Each preview runs for 24 seconds.',
    sample: 'Original preview',
    play: 'Play',
    pause: 'Pause',
    next: 'Next track',
    prev: 'Previous track',
    seek: 'Playback position',
    retry: 'Couldn’t load. Try again.',
    sourcesTitle: 'Your files and playlists in one place.',
    sources: [
      ['Local files', 'Play FLAC, ALAC, and WAV files directly from your Mac. No account required.'],
      [
        'Apple Music',
        'Connect through MusicKit to browse albums and playlists in your Apple Music library.',
      ],
      ['QQ Music', 'Connect your QQ Music library on Mac or sign in to sync your playlists.'],
      ['NetEase', 'Sign in to NetEase Cloud Music to listen to the playlists you’ve saved.'],
    ],
    shortcuts: 'Keyboard shortcuts',
    keys: ['Search', 'Enter Theater', 'Exit Theater'],
    controls: 'Pause or skip a track using the media keys on your Mac or Control Center.',
    questions: [
      [
        'Will it run on my Mac?',
        'You’ll need a Mac with Apple silicon running macOS 14 or later. Choose About This Mac from the Apple menu to check your chip and macOS version.',
      ],
      [
        'How do I install CLAibum?',
        'Download the DMG, open it, then drag CLAibum to your Applications folder. You can find release notes and checksums on GitHub.',
        'View the latest release',
      ],
      [
        'Do I need a subscription?',
        'You can play your own files without a subscription. Sign in to each streaming service separately. Availability depends on the service and your plan.',
      ],
      [
        'Does CLAibum upload my music?',
        'No. CLAibum reads your files directly from your Mac. It only accesses a music service’s library when you choose to connect it.',
        'Read the privacy notice',
      ],
    ],
    compatible: 'Requires a Mac with Apple silicon and macOS 14 or later.',
    privacy: 'Privacy',
    top: 'Back to top',
    version: 'Release notes',
  },
}
