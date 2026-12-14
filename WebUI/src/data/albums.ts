export type PlaylistOption = {
  value: string
  label: string
  count: number
}

export type ThemeAccentKey = 'violet' | 'sapphire' | 'aurora' | 'rose' | 'amber' | 'emerald'

export type ThemeAccent = {
  key: ThemeAccentKey
  label: string
  labelEn: string
  hex: string
  buttonBgClass: string
  badgeBgClass: string
  primaryAura: string
  secondaryAura: string
  horizonAura: string
}

export const THEME_ACCENTS: Record<ThemeAccentKey, ThemeAccent> = {
  violet: {
    key: 'violet',
    label: '紫晶靛蓝',
    labelEn: 'Violet',
    hex: '#8b5cf6',
    buttonBgClass: 'bg-violet-600 text-white',
    badgeBgClass: 'bg-violet-600 text-white',
    primaryAura: 'rgba(139, 92, 246, 0.48)',
    secondaryAura: 'rgba(56, 189, 248, 0.30)',
    horizonAura: 'rgba(124, 58, 237, 0.36)',
  },
  sapphire: {
    key: 'sapphire',
    label: '曜石钴蓝',
    labelEn: 'Sapphire',
    hex: '#0ea5e9',
    buttonBgClass: 'bg-sky-600 text-white',
    badgeBgClass: 'bg-sky-600 text-white',
    primaryAura: 'rgba(14, 165, 233, 0.46)',
    secondaryAura: 'rgba(99, 102, 241, 0.34)',
    horizonAura: 'rgba(2, 132, 199, 0.36)',
  },
  aurora: {
    key: 'aurora',
    label: '极光青紫',
    labelEn: 'Aurora',
    hex: '#a855f7',
    buttonBgClass: 'bg-purple-600 text-white',
    badgeBgClass: 'bg-teal-600 text-white',
    primaryAura: 'rgba(168, 85, 247, 0.46)',
    secondaryAura: 'rgba(45, 212, 191, 0.34)',
    horizonAura: 'rgba(139, 92, 246, 0.34)',
  },
  rose: {
    key: 'rose',
    label: '星云玫红',
    labelEn: 'Rose',
    hex: '#f43f5e',
    buttonBgClass: 'bg-rose-600 text-white',
    badgeBgClass: 'bg-rose-600 text-white',
    primaryAura: 'rgba(244, 63, 94, 0.42)',
    secondaryAura: 'rgba(168, 85, 247, 0.30)',
    horizonAura: 'rgba(225, 29, 72, 0.32)',
  },
  amber: {
    key: 'amber',
    label: '日落琥珀',
    labelEn: 'Amber',
    hex: '#f59e0b',
    buttonBgClass: 'bg-amber-600 text-white',
    badgeBgClass: 'bg-amber-600 text-white',
    primaryAura: 'rgba(245, 158, 11, 0.40)',
    secondaryAura: 'rgba(244, 63, 94, 0.26)',
    horizonAura: 'rgba(217, 119, 6, 0.30)',
  },
  emerald: {
    key: 'emerald',
    label: '森林翡翠',
    labelEn: 'Emerald',
    hex: '#10b981',
    buttonBgClass: 'bg-emerald-600 text-white',
    badgeBgClass: 'bg-emerald-600 text-white',
    primaryAura: 'rgba(16, 185, 129, 0.42)',
    secondaryAura: 'rgba(14, 165, 233, 0.28)',
    horizonAura: 'rgba(5, 150, 105, 0.32)',
  },
}

export type AlbumCategory = 'master' | 'recent' | 'hires'

export type AlbumTrack = {
  id: string
  rawId?: string
  source?: string
  accountId?: string
  index: number
  title: string
  artist: string
  album: string
  year: string
  format: string
  bitrate: string
  dynamicRange: string
  durationSec: number
  durationLabel: string
  accentHex: string
  glowRgba: string
  secondaryRgba: string
  categories: AlbumCategory[]
  artworkKind: 'willow' | 'reborn' | 'nocturne' | 'prism' | 'velvet'
  artworkUrl?: string
  lyrics: { time: string; line: string }[]
}

export const PLAYLIST_OPTIONS: PlaylistOption[] = [
  { value: 'local', label: '本地音乐 · 0', count: 0 },
]

export const ALBUMS: AlbumTrack[] = [
  {
    id: 'glass-tides',
    index: 1,
    title: 'Glass Tides',
    artist: 'CLAibum Studio · Demo',
    album: 'Glass Tides',
    year: '2026',
    format: '24-bit / 48 kHz WAV',
    bitrate: '2,304 kbps',
    dynamicRange: '14.0 dB DR',
    durationSec: 24,
    durationLabel: '0:24',
    accentHex: '#2dd4bf',
    glowRgba: 'rgba(45, 212, 191, 0.38)',
    secondaryRgba: 'rgba(124, 58, 237, 0.36)',
    categories: ['master', 'recent', 'hires'],
    artworkKind: 'velvet',
    lyrics: [
      { time: '0:00', line: 'Glass Tides — CLAibum Studio' },
      { time: '0:08', line: '折射潮汐在液态玻璃表面缓慢荡漾' },
      { time: '0:16', line: 'Built-in lossless acoustic demonstration' },
    ],
  },
  {
    id: 'rose-current',
    index: 2,
    title: 'Rose Current',
    artist: 'CLAibum Studio · Demo',
    album: 'Rose Current',
    year: '2026',
    format: '24-bit / 48 kHz WAV',
    bitrate: '2,304 kbps',
    dynamicRange: '13.8 dB DR',
    durationSec: 24,
    durationLabel: '0:24',
    accentHex: '#a855f7',
    glowRgba: 'rgba(168, 85, 247, 0.45)',
    secondaryRgba: 'rgba(34, 211, 238, 0.30)',
    categories: ['master', 'recent'],
    artworkKind: 'nocturne',
    lyrics: [
      { time: '0:00', line: 'Rose Current — CLAibum Studio' },
      { time: '0:08', line: '暖色霓虹光场穿透晶透棱镜' },
      { time: '0:16', line: 'Clicking Play loads the bundled WAV demos' },
    ],
  },
  {
    id: 'violet-hours',
    index: 3,
    title: 'Violet Hours',
    artist: 'CLAibum Studio · Demo',
    album: 'Violet Hours',
    year: '2026',
    format: '24-bit / 48 kHz WAV',
    bitrate: '2,304 kbps',
    dynamicRange: '14.2 dB DR',
    durationSec: 24,
    durationLabel: '0:24',
    accentHex: '#8b5cf6',
    glowRgba: 'rgba(139, 92, 246, 0.48)',
    secondaryRgba: 'rgba(56, 189, 248, 0.32)',
    categories: ['master', 'recent', 'hires'],
    artworkKind: 'willow',
    lyrics: [
      { time: '0:00', line: 'Violet Hours — CLAibum Studio' },
      { time: '0:08', line: '紫晶光学声场 · 零延迟本地直读' },
      { time: '0:16', line: 'Drop your own FLAC / WAV / ALAC files anytime' },
    ],
  },
  {
    id: 'blue-drift',
    index: 4,
    title: 'Blue Drift',
    artist: 'CLAibum Studio · Demo',
    album: 'Blue Drift',
    year: '2026',
    format: '24-bit / 48 kHz WAV',
    bitrate: '2,304 kbps',
    dynamicRange: '13.9 dB DR',
    durationSec: 24,
    durationLabel: '0:24',
    accentHex: '#38bdf8',
    glowRgba: 'rgba(56, 189, 248, 0.42)',
    secondaryRgba: 'rgba(99, 102, 241, 0.34)',
    categories: ['recent', 'hires'],
    artworkKind: 'reborn',
    lyrics: [
      { time: '0:00', line: 'Blue Drift — CLAibum Studio' },
      { time: '0:08', line: '蓝宝石广域声场在夜色中流动' },
      { time: '0:16', line: 'Blue Drift, refracted in midnight glass' },
    ],
  },
]

export type MusicServiceItem = {
  id: string
  name: string
  subtitle: string
  badge: string
  badgeClass: string
  auraGradient: string
  tracksCount: string
  connected: boolean
  autoSync: boolean
  syncing?: boolean
}

export const INITIAL_SERVICES: MusicServiceItem[] = [
  {
    id: 'qq-music',
    name: 'QQ 音乐',
    subtitle: '臻品母带 · 个人歌单与本地曲库同步',
    badge: 'Hi-Res',
    badgeClass: 'bg-emerald-600 text-white',
    auraGradient: 'radial-gradient(circle at 24% 20%, rgba(16, 185, 129, 0.46), rgba(56, 189, 248, 0.18) 58%, transparent 80%)',
    tracksCount: '等待登录连接',
    connected: false,
    autoSync: false,
  },
  {
    id: 'apple-music',
    name: 'Apple Music',
    subtitle: '空间音频 · 系统音乐与资料库同步',
    badge: 'Synced',
    badgeClass: 'bg-rose-600 text-white',
    auraGradient: 'radial-gradient(circle at 75% 22%, rgba(244, 63, 94, 0.44), rgba(168, 85, 247, 0.22) 58%, transparent 80%)',
    tracksCount: '点击接入或同步',
    connected: false,
    autoSync: false,
  },
  {
    id: 'netease',
    name: '网易云音乐',
    subtitle: '云盘收藏 · 黑胶歌单与个人主页同步',
    badge: 'Cloud',
    badgeClass: 'bg-violet-600 text-white',
    auraGradient: 'radial-gradient(circle at 28% 76%, rgba(139, 92, 246, 0.46), rgba(99, 102, 241, 0.22) 58%, transparent 80%)',
    tracksCount: '待授权登录',
    connected: false,
    autoSync: false,
  },
  {
    id: 'nas-local',
    name: '本地无损音乐库',
    subtitle: 'FLAC / WAV / ALAC 本地母带直读',
    badge: 'Local',
    badgeClass: 'bg-sky-600 text-white',
    auraGradient: 'radial-gradient(circle at 76% 74%, rgba(14, 165, 233, 0.46), rgba(45, 212, 191, 0.20) 58%, transparent 80%)',
    tracksCount: '0 首本地曲目',
    connected: true,
    autoSync: true,
  },
]
