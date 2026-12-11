import { HugeiconsIcon } from '@hugeicons/react'
import {
  Album02Icon,
  CdIcon,
  CommandIcon,
  GridViewIcon,
  HeadphonesIcon,
  Home01Icon,
  InformationCircleIcon,
  LibraryIcon,
  ListViewIcon,
  MaximizeScreenIcon,
  Message01Icon,
  Mic01Icon,
  MoreHorizontalIcon,
  MusicNote01Icon,
  NextIcon,
  PauseIcon,
  PlayIcon,
  PreviousIcon,
  Queue01Icon,
  RepeatIcon,
  Settings01Icon,
  ShuffleIcon,
  SparklesIcon,
  UserIcon,
  VolumeHighIcon,
} from '@hugeicons/core-free-icons'
import {
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
  useSyncExternalStore,
  type MouseEvent,
  type RefObject,
  type CSSProperties,
} from 'react'

import { AlbumArtwork, CoverFlow } from '@/components/CoverFlow'
import { FeatureGuide } from '@/components/FeatureGuide'
import { RefractionGrid } from '@/components/RefractionGrid'
import {
  GlassActionButton,
  GlassButtonGroup,
  GlassButtonGroupItem,
  GlassButtonGroupSeparator,
} from '@/components/liquid-glass'
import { RangeSlider } from '@/components/liquid-glass/controls/RangeSlider'
import { Switch } from '@/components/liquid-glass/controls/Switch'
import {
  GlassPopover,
  GlassPopoverClose,
  GlassPopoverContent,
  GlassPopoverDescription,
  GlassPopoverTitle,
  GlassPopoverTrigger,
} from '@/components/liquid-glass/glass-popover'
import { GlassSearch, type GlassSearchLayer } from '@/components/liquid-glass/glass-search'
import { GlassSelect } from '@/components/liquid-glass/glass-select'
import { GlassToaster, toast } from '@/components/liquid-glass/glass-toast'
import {
  ALBUMS,
  INITIAL_SERVICES,
  PLAYLIST_OPTIONS,
  THEME_ACCENTS,
  type AlbumCategory,
  type AlbumTrack,
  type MusicServiceItem,
  type PlaylistOption,
  type ThemeAccentKey,
} from '@/data/albums'
import { t, type AppLanguage } from '@/lib/i18n'
import { resetAdaptivePreferences, useAdaptiveLayout } from '@/lib/adaptive-layout'
import {
  isNativeHost,
  postNative,
  subscribeNativeSync,
  type NativeAudioDevice,
  type NativeTrackPayload,
  type NativeUpdateState,
  type NativeVoiceState,
} from '@/lib/nativeBridge'
import { GuideView } from '@/views/GuideView'
import { LibraryView } from '@/views/LibraryView'
import { ServicesView } from '@/views/ServicesView'
import { SettingsView } from '@/views/SettingsView'
import { TheaterView } from '@/views/TheaterView'
import { VinylView } from '@/views/VinylView'

type ViewKey = 'home' | 'library' | 'vinyl' | 'services' | 'settings' | 'guide' | 'theater'
type NavKey = 'home' | 'library' | 'vinyl' | 'services' | 'settings' | 'guide'

const NAV_ITEMS: { key: Exclude<NavKey, 'settings' | 'guide'>; zh: string; en: string; icon: typeof Home01Icon }[] = [
  { key: 'home', zh: '主页', en: 'Home', icon: Home01Icon },
  { key: 'library', zh: '资料库', en: 'Library', icon: LibraryIcon },
  { key: 'vinyl', zh: '黑胶', en: 'Vinyl', icon: CdIcon },
  { key: 'services', zh: '音乐服务', en: 'Services', icon: GridViewIcon },
]

const NAV_ORDER: NavKey[] = ['home', 'library', 'vinyl', 'services', 'guide', 'settings']

const PAGE_TITLES: Record<NavKey, { zh: string; en: string }> = {
  home: { zh: '主页', en: 'Home' },
  library: { zh: '资料库', en: 'Library' },
  vinyl: { zh: '晶盘展台', en: 'Vinyl Studio' },
  services: { zh: '音乐服务', en: 'Services' },
  guide: { zh: '使用教程', en: 'User Guide' },
  settings: { zh: '设置', en: 'Settings' },
}

const ARTWORK_KINDS: AlbumTrack['artworkKind'][] = ['velvet', 'reborn', 'willow', 'nocturne', 'prism']
const AURA_PALETTE = [
  { hex: '#2dd4bf', glow: 'rgba(45, 212, 191, 0.38)', sec: 'rgba(124, 58, 237, 0.36)' },
  { hex: '#38bdf8', glow: 'rgba(56, 189, 248, 0.42)', sec: 'rgba(99, 102, 241, 0.34)' },
  { hex: '#8b5cf6', glow: 'rgba(139, 92, 246, 0.48)', sec: 'rgba(56, 189, 248, 0.32)' },
  { hex: '#a855f7', glow: 'rgba(168, 85, 247, 0.45)', sec: 'rgba(34, 211, 238, 0.30)' },
  { hex: '#6366f1', glow: 'rgba(99, 102, 241, 0.44)', sec: 'rgba(192, 132, 252, 0.34)' },
]

function mapNativeTrack(t: NativeTrackPayload, idx: number): AlbumTrack {
  const pal = AURA_PALETTE[idx % AURA_PALETTE.length]
  const dur = Math.max(1, Math.round(t.durationSec || 198))
  const categories: AlbumCategory[] = []
  if (t.source === 'local' || !t.source) {
    categories.push('master')
  } else {
    categories.push('hires')
    if (t.source === 'apple' || t.source === 'qq') categories.push('master')
  }
  if (idx < 30) {
    categories.push('recent')
  }
  return {
    id: t.id,
    rawId: t.rawId,
    source: t.source,
    accountId: t.accountId,
    index: t.index || idx + 1,
    title: t.title,
    artist: t.artist,
    album: t.album,
    year: t.year ?? '2026',
    format: t.format ?? (t.source === 'local' ? '24-bit / 96 kHz 无损' : '在线母带流'),
    bitrate: t.bitrate ?? '4,608 kbps',
    dynamicRange: t.dynamicRange ?? '14.0 dB DR',
    durationSec: dur,
    durationLabel: t.durationLabel ?? formatTime(dur),
    accentHex: pal.hex,
    glowRgba: pal.glow,
    secondaryRgba: pal.sec,
    categories,
    artworkKind: ARTWORK_KINDS[idx % ARTWORK_KINDS.length],
    artworkUrl: t.artworkUrl,
    lyrics:
      t.lyrics && t.lyrics.length > 0
        ? t.lyrics
        : [
            { time: '0:00', line: `${t.title} — ${t.artist}` },
            { time: '0:24', line: t.album || 'CRYSTAL 紫晶声场' },
          ],
  }
}

function getInitialView(): { nav: NavKey; immersive: boolean } {
  const param = new URLSearchParams(window.location.search).get('view') as ViewKey | null
  if (param === 'theater') return { nav: 'home', immersive: true }
  if (param && param in PAGE_TITLES) return { nav: param as NavKey, immersive: false }
  return { nav: 'home', immersive: false }
}

function formatTime(totalSec: number) {
  const safe = Math.max(0, Math.floor(totalSec))
  const m = Math.floor(safe / 60)
  const s = safe % 60
  return `${m}:${String(s).padStart(2, '0')}`
}

type ProgressState = { progressSec: number; durationOverrideSec: number | null }
let progressState: ProgressState = { progressSec: 42, durationOverrideSec: null }
const progressListeners = new Set<() => void>()
let seekDragging = false
let pendingSeekSec: number | null = null
let seekHoldUntil = 0

function commitPendingSeek() {
  if (!seekDragging && pendingSeekSec === null) return
  seekDragging = false
  if (pendingSeekSec !== null) {
    const finalSec = pendingSeekSec
    pendingSeekSec = null
    seekHoldUntil = Date.now() + 2500
    if (isNativeHost) postNative({ type: 'seek', seconds: finalSec })
  }
}

let voiceState: NativeVoiceState = { listening: false, level: 0, transcript: '' }
const voiceListeners = new Set<() => void>()

function setVoiceSnapshot(next: NativeVoiceState) {
  if (
    voiceState.listening === next.listening &&
    voiceState.level === next.level &&
    voiceState.transcript === next.transcript
  ) {
    return
  }
  voiceState = next
  voiceListeners.forEach((fn) => fn())
}

function useVoiceState(): NativeVoiceState {
  return useSyncExternalStore(
    (cb) => {
      voiceListeners.add(cb)
      return () => voiceListeners.delete(cb)
    },
    () => voiceState,
  )
}

function InlineVoiceSearchPill({
  lang,
  darkMode,
  accentHex,
  onStop,
  onCancel,
}: {
  lang: AppLanguage
  darkMode: boolean
  accentHex: string
  onStop: () => void
  onCancel: () => void
}) {
  const voice = useVoiceState()
  const amp = Math.min(1, Math.max(0.08, voice.level))
  const barScales = [0.58, 1.0, 0.78, 0.46]

  return (
    <div
      role="status"
      aria-live="polite"
      onKeyDown={(e) => {
        if (e.key === 'Escape') {
          e.stopPropagation()
          onCancel()
        }
      }}
      style={{
        boxShadow: darkMode
          ? `0 10px 30px rgba(0,0,0,0.45), 0 0 ${Math.round(14 + amp * 20)}px ${accentHex}38, inset 0 1px 0 rgba(255,255,255,0.22)`
          : `0 10px 26px rgba(15,23,42,0.12), 0 0 ${Math.round(12 + amp * 16)}px ${accentHex}28, inset 0 1px 0 rgba(255,255,255,0.85)`,
      }}
      className={`flex h-12 w-full max-w-[224px] items-center gap-3 rounded-full border px-3.5 backdrop-blur-2xl transition-shadow duration-150 ${
        darkMode
          ? 'border-white/20 bg-[#111324]/78 text-white'
          : 'border-black/10 bg-white/78 text-neutral-900'
      }`}
    >
      {/* Compact 4-bar studio acoustic level meter */}
      <div aria-hidden className="flex h-4 shrink-0 items-center gap-[3px]">
        {barScales.map((scale, i) => {
          const px = Math.round(4 + amp * scale * 13)
          return (
            <span
              key={i}
              style={{
                height: `${px}px`,
                background: `linear-gradient(180deg, #38bdf8 0%, ${accentHex} 100%)`,
              }}
              className="w-[2.5px] rounded-full transition-[height] duration-75 ease-out"
            />
          )
        })}
      </div>

      {/* Single-line live transcript or restrained listening prompt */}
      <div className="min-w-0 flex-1">
        {voice.transcript ? (
          <p className="truncate text-[13px] font-medium tracking-tight">
            {voice.transcript}
          </p>
        ) : (
          <p className="flex items-center gap-1.5 truncate text-[13px] font-medium opacity-70">
            <span
              className="inline-block size-1.5 animate-pulse rounded-full"
              style={{ backgroundColor: accentHex }}
            />
            <span>{t(lang, '正在聆听…', 'Listening…')}</span>
          </p>
        )}
      </div>

      {/* Minimal stop/commit pill button */}
      <button
        type="button"
        aria-label={t(lang, '完成语音输入', 'Finish voice input')}
        title={t(lang, '完成语音输入 (Esc 取消)', 'Finish voice input (Esc to cancel)')}
        onClick={onStop}
        className={`flex size-7 shrink-0 cursor-pointer items-center justify-center rounded-full border transition-colors outline-none focus-visible:ring-2 focus-visible:ring-violet-400 ${
          darkMode
            ? 'border-white/15 bg-white/10 hover:bg-white/20'
            : 'border-black/10 bg-black/6 hover:bg-black/12'
        }`}
      >
        <span className="size-2.5 rounded-[2.5px] bg-current opacity-85" />
      </button>
    </div>
  )
}

function TopSearchOrVoice({
  lang,
  darkMode,
  accentHex,
  searchLayers,
  onSelectTrackIndex,
  searchContainerRef,
  className = 'w-72',
  compact = false,
}: {
  lang: AppLanguage
  darkMode: boolean
  accentHex: string
  searchLayers: GlassSearchLayer[]
  onSelectTrackIndex: (idx: number) => void
  searchContainerRef: RefObject<HTMLDivElement | null>
  className?: string
  compact?: boolean
}) {
  const listening = useSyncExternalStore(
    (cb) => {
      voiceListeners.add(cb)
      return () => voiceListeners.delete(cb)
    },
    () => voiceState.listening,
  )

  return (
    <div ref={searchContainerRef} className={className}>
      {listening ? (
        <InlineVoiceSearchPill
          lang={lang}
          darkMode={darkMode}
          accentHex={accentHex}
          onStop={() => {
            if (isNativeHost) postNative({ type: 'toggleVoice' })
            else setVoiceSnapshot({ listening: false, level: 0, transcript: '' })
          }}
          onCancel={() => {
            if (isNativeHost) postNative({ type: 'cancelVoice' })
            else setVoiceSnapshot({ listening: false, level: 0, transcript: '' })
          }}
        />
      ) : (
        <GlassSearch
          label={t(lang, '搜索专辑与曲目', 'Search albums and tracks')}
          placeholder={t(lang, compact ? '搜索' : '搜索，或按麦克风说话', compact ? 'Search' : 'Search, or tap mic to speak')}
          layers={searchLayers}
          layersAfter={1600}
          className="w-full"
          onAction={(item) => {
            const idx = Number(item.value)
            if (!Number.isNaN(idx)) onSelectTrackIndex(idx)
          }}
        />
      )}
    </div>
  )
}

function setProgressSnapshot(next: Partial<ProgressState>) {
  const updated: ProgressState = {
    progressSec: next.progressSec !== undefined ? next.progressSec : progressState.progressSec,
    durationOverrideSec:
      next.durationOverrideSec !== undefined
        ? next.durationOverrideSec
        : progressState.durationOverrideSec,
  }
  if (
    updated.progressSec === progressState.progressSec &&
    updated.durationOverrideSec === progressState.durationOverrideSec
  ) {
    return
  }
  progressState = updated
  progressListeners.forEach((fn) => fn())
}

function usePlaybackProgress(): ProgressState {
  return useSyncExternalStore(
    (cb) => {
      progressListeners.add(cb)
      return () => progressListeners.delete(cb)
    },
    () => progressState,
  )
}

function PlaybackClockLine({
  artist,
  statusMessage,
  baseDurationSec,
}: {
  artist: string
  statusMessage: string | null
  baseDurationSec: number
}) {
  const { progressSec, durationOverrideSec } = usePlaybackProgress()
  const effDur =
    durationOverrideSec && durationOverrideSec > 0 ? durationOverrideSec : baseDurationSec
  return (
    <p className="truncate text-[11px] opacity-60 tabular-nums">
      {statusMessage ? `${statusMessage} · ` : ''}
      {artist} · {formatTime(progressSec)} / {formatTime(effDur)}
    </p>
  )
}

function PlaybackSeekBar({
  baseDurationSec,
  accentHex,
}: {
  baseDurationSec: number
  accentHex: string
}) {
  const { progressSec, durationOverrideSec } = usePlaybackProgress()
  const effDur =
    durationOverrideSec && durationOverrideSec > 0 ? durationOverrideSec : baseDurationSec
  const handlePointerDownCapture = () => {
    seekDragging = true
    pendingSeekSec = null
    window.addEventListener('pointerup', commitPendingSeek, { once: true })
    window.addEventListener('pointercancel', commitPendingSeek, { once: true })
  }
  return (
    <div
      className="w-full px-2"
      onPointerDownCapture={handlePointerDownCapture}
      onPointerUpCapture={commitPendingSeek}
      onPointerCancelCapture={commitPendingSeek}
    >
      <RangeSlider
        label=""
        showValue={false}
        size="sm"
        min={0}
        max={effDur}
        value={Math.min(progressSec, effDur)}
        onChange={(sec) => {
          setProgressSnapshot({ progressSec: sec })
          if (seekDragging) {
            pendingSeekSec = sec
          } else if (isNativeHost) {
            seekHoldUntil = Date.now() + 2500
            postNative({ type: 'seek', seconds: sec })
          }
        }}
        color={accentHex}
      />
    </div>
  )
}

function TransportTrackSummary({
  album,
  statusMessage,
  compact,
}: {
  album: AlbumTrack
  statusMessage: string | null
  compact: boolean
}) {
  return (
    <div className={`flex min-w-0 items-center ${compact ? 'flex-1 gap-2' : 'flex-1 gap-3'}`}>
      <div
        className={`relative shrink-0 overflow-hidden border border-white/20 bg-violet-950/60 ${
          compact ? 'size-8 rounded-[13px]' : 'size-11 rounded-[18px]'
        }`}
      >
        {album.artworkUrl ? (
          <AlbumArtwork kind={album.artworkKind} title={album.title} artworkUrl={album.artworkUrl} />
        ) : (
          <img src="./crystal-logo.png" alt="" className="size-full object-cover" />
        )}
      </div>
      <div className="min-w-0 flex-1">
        <p className={`truncate font-semibold ${compact ? 'text-[11px]' : 'text-[13px]'}`}>{album.title}</p>
        <PlaybackClockLine
          artist={album.artist}
          statusMessage={statusMessage}
          baseDurationSec={album.durationSec}
        />
      </div>
    </div>
  )
}

function TransportControls({
  playing,
  shuffle,
  repeat,
  onTogglePlay,
  onPrev,
  onNext,
  onToggleShuffle,
  onToggleRepeat,
}: {
  playing: boolean
  shuffle: boolean
  repeat: boolean
  onTogglePlay: () => void
  onPrev: () => void
  onNext: () => void
  onToggleShuffle: () => void
  onToggleRepeat: () => void
}) {
  return (
    <GlassButtonGroup size="md" material="clear" aria-label="播放控制">
      <GlassButtonGroupItem
        aria-label="随机播放"
        aria-pressed={shuffle}
        className={`!size-8 px-0 ${shuffle ? 'text-violet-400' : ''}`}
        onClick={onToggleShuffle}
      >
        <HugeiconsIcon icon={ShuffleIcon} />
      </GlassButtonGroupItem>
      <GlassButtonGroupItem aria-label="上一首" className="!size-8 px-0" onClick={onPrev}>
        <HugeiconsIcon icon={PreviousIcon} />
      </GlassButtonGroupItem>
      <GlassButtonGroupItem
        aria-label={playing ? '暂停' : '播放'}
        className="!size-9 px-0"
        onClick={onTogglePlay}
      >
        <HugeiconsIcon icon={playing ? PauseIcon : PlayIcon} />
      </GlassButtonGroupItem>
      <GlassButtonGroupItem aria-label="下一首" className="!size-8 px-0" onClick={onNext}>
        <HugeiconsIcon icon={NextIcon} />
      </GlassButtonGroupItem>
      <GlassButtonGroupItem
        aria-label="循环播放"
        aria-pressed={repeat}
        className={`!size-8 px-0 ${repeat ? 'text-violet-400' : ''}`}
        onClick={onToggleRepeat}
      >
        <HugeiconsIcon icon={RepeatIcon} />
      </GlassButtonGroupItem>
    </GlassButtonGroup>
  )
}

function TransportVolumePopover({
  volume,
  onChange,
  accentHex,
}: {
  volume: number
  onChange: (value: number) => void
  accentHex: string
}) {
  return (
    <GlassPopover from="top">
      <GlassPopoverTrigger className="!size-9 !px-0" aria-label="音量" title="音量">
        <HugeiconsIcon icon={VolumeHighIcon} />
      </GlassPopoverTrigger>
      <GlassPopoverContent align="end" className="w-[210px]">
        <GlassPopoverTitle className="text-xs">音量</GlassPopoverTitle>
        <div className="flex items-center gap-3 px-1 py-1">
          <HugeiconsIcon icon={VolumeHighIcon} className="size-4 shrink-0 opacity-60" />
          <div className="min-w-0 flex-1">
            <RangeSlider
              label=""
              showValue={false}
              size="sm"
              min={0}
              max={100}
              value={volume}
              onChange={onChange}
              color={accentHex}
            />
          </div>
          <span className="w-7 shrink-0 text-right text-[11px] tabular-nums opacity-55">{volume}</span>
        </div>
      </GlassPopoverContent>
    </GlassPopover>
  )
}

function TransportMoreMenu({
  onLyrics,
  onQueue,
  onSpatial,
  onImmersive,
}: {
  onLyrics: () => void
  onQueue: () => void
  onSpatial: () => void
  onImmersive: () => void
}) {
  const items = [
    { label: '歌词与展厅', icon: Message01Icon, onClick: onLyrics },
    { label: '播放队列', icon: Queue01Icon, onClick: onQueue },
    { label: '空间音效', icon: HeadphonesIcon, onClick: onSpatial },
    { label: '沉浸全屏', icon: SparklesIcon, onClick: onImmersive },
  ]
  return (
    <GlassPopover from="top">
      <GlassPopoverTrigger className="!size-9 !px-0" aria-label="更多播放工具" title="更多播放工具">
        <HugeiconsIcon icon={MoreHorizontalIcon} />
      </GlassPopoverTrigger>
      <GlassPopoverContent over="edge" side="top" sideOffset={8} align="end" className="w-[190px]">
        <GlassPopoverTitle className="text-xs">播放工具</GlassPopoverTitle>
        <div className="flex flex-col gap-1">
          {items.map(({ label, icon, onClick }) => (
            <button
              key={label}
              type="button"
              className="flex items-center gap-2 rounded-xl px-3 py-2 text-left text-xs hover:bg-current/8"
              onClick={onClick}
            >
              <HugeiconsIcon icon={icon} className="size-4" />
              {label}
            </button>
          ))}
        </div>
      </GlassPopoverContent>
    </GlassPopover>
  )
}

function compactPlaylistLabel(label: string) {
  const cleaned = label
    .replace(/^(QQ\s*音乐|QQ\s*Music|酷狗音乐|网易云音乐)\s*[·:：]\s*/, '')
    .replace(/\s*·\s*/g, ' · ')
    .trim()
  const [head, ...rest] = cleaned.split(' · ')
  const shortHead = head.length > 9 ? `${head.slice(0, 9)}…` : head
  return [shortHead, ...rest].filter(Boolean).join(' · ')
}

const EMPTY_TRACK: AlbumTrack = {
  ...ALBUMS[0],
  id: '__empty__',
  index: 0,
  title: '歌单同步中或暂无曲目',
  artist: 'CLAibum',
  album: '请稍候或检查平台登录状态',
  durationSec: 1,
  durationLabel: '0:00',
  artworkUrl: undefined,
}

function handleDragRegionMouseDown(e: MouseEvent<HTMLElement>) {
  if (!isNativeHost || e.button !== 0) return
  const target = e.target as HTMLElement | null
  if (!target) return
  if (
    target.closest(
      'button, input, a, select, textarea, [role="button"], [role="slider"], [role="switch"], [role="combobox"], [data-glass-host], [data-glass-popup]',
    )
  ) {
    return
  }
  postNative({ type: 'startWindowDrag' })
}

export function App() {
  const initial = useMemo(() => getInitialView(), [])
  const adaptive = useAdaptiveLayout()
  const layoutMode = adaptive.mode
  const isCompact = layoutMode !== 'expanded'
  const isMinimum = layoutMode === 'minimum'
  const [nav, setNav] = useState<NavKey>(initial.nav)
  const [immersive, setImmersive] = useState(initial.immersive)
  const [playlists, setPlaylists] = useState<PlaylistOption[]>(PLAYLIST_OPTIONS)
  const [playlist, setPlaylist] = useState<string | null>('local')
  const [albums, setAlbums] = useState<AlbumTrack[]>(ALBUMS)
  const [activeIndex, setActiveIndex] = useState(0)
  const [services, setServices] = useState<MusicServiceItem[]>(INITIAL_SERVICES)
  const [viewMode, setViewMode] = useState<'coverflow' | 'grid'>('coverflow')
  const [gridIndices, setGridIndices] = useState<number[]>([])
  const [language, setLanguage] = useState<AppLanguage>(() => {
    try { return localStorage.getItem('crystal.language') === 'en' ? 'en' : 'zh' } catch { return 'zh' }
  })
  const [darkMode, setDarkMode] = useState(() => {
    try { return window.matchMedia('(prefers-color-scheme: dark)').matches } catch { return true }
  })
  const [appearanceMode, setAppearanceMode] = useState<'system' | 'light' | 'dark'>('system')
  const [showGrid, setShowGrid] = useState(() => {
    try { return localStorage.getItem('crystal.showGrid') !== 'false' } catch { return true }
  })
  const [themeAccentKey, setThemeAccentKey] = useState<ThemeAccentKey>(() => {
    try {
      const k = localStorage.getItem('crystal.themeAccentKey')
      if (k === 'violet' || k === 'sapphire' || k === 'aurora') return k
    } catch { /* ignore */ }
    return 'violet'
  })
  const [playing, setPlaying] = useState(false)
  const [shuffle, setShuffle] = useState(false)
  const [repeat, setRepeat] = useState(false)
  const [hasRealSource, setHasRealSource] = useState(false)
  const [volume, setVolume] = useState(74)
  const [playCount, setPlayCount] = useState(0)
  const [statusMessage, setStatusMessage] = useState<string | null>(null)
  const [lyricIndex, setLyricIndex] = useState(-1)
  const [voiceFilter, setVoiceFilter] = useState('')
  const [cacheCount, setCacheCount] = useState<number | undefined>(undefined)
  const [cacheLabel, setCacheLabel] = useState<string | undefined>(undefined)
  const [audioDevices, setAudioDevices] = useState<NativeAudioDevice[]>([])
  const [selectedAudioDevice, setSelectedAudioDevice] = useState('')
  const [crossfade, setCrossfade] = useState(() => {
    try {
      const n = Number(localStorage.getItem('crystal.crossfade'))
      return Number.isFinite(n) ? n : 0
    } catch { return 0 }
  })
  const [dynamicAura, setDynamicAura] = useState(() => {
    try { return localStorage.getItem('crystal.dynamicAura') !== 'false' } catch { return true }
  })
  const [exclusiveMode, setExclusiveMode] = useState(() => {
    try { return localStorage.getItem('crystal.exclusiveMode') === 'true' } catch { return false }
  })
  const [preloadLossless, setPreloadLossless] = useState(() => {
    try { return localStorage.getItem('crystal.preloadLossless') !== 'false' } catch { return true }
  })
  const [ignitionEnabled, setIgnitionEnabled] = useState(() => {
    try { return localStorage.getItem('crystal.ignitionEnabled') !== 'false' } catch { return true }
  })
  const [ignitionSound, setIgnitionSound] = useState(() => {
    try { return localStorage.getItem('crystal.ignitionSound') !== 'false' } catch { return true }
  })
  const [appVersion, setAppVersion] = useState('0.1.0')
  const [appBuild, setAppBuild] = useState('2')
  const [autoCheckUpdates, setAutoCheckUpdates] = useState(() => {
    try { return localStorage.getItem('crystal.autoCheckUpdates') !== 'false' } catch { return true }
  })
  const [updateChannel, setUpdateChannel] = useState<'stable' | 'beta'>(() => {
    try {
      return localStorage.getItem('crystal.updateChannel') === 'beta' ? 'beta' : 'stable'
    } catch { return 'stable' }
  })
  const [lastUpdateCheck, setLastUpdateCheck] = useState('')
  const [updateState, setUpdateState] = useState<NativeUpdateState>({
    status: 'idle',
    message: '准备就绪',
  })

  const lastSyncedTrackIdRef = useRef<string | undefined>(undefined)
  const lastStatusToastRef = useRef<string | null>(null)
  const searchContainerRef = useRef<HTMLDivElement | null>(null)
  const albumScrollRef = useRef({ total: 0, lastAt: 0 })
  const flowDragRef = useRef(0)
  const lastFlowCommitRef = useRef(0)
  const [flowDragX, setFlowDragX] = useState(0)
  const [flowActive, setFlowActive] = useState(false)
  const albumsRef = useRef<AlbumTrack[]>(albums)
  albumsRef.current = albums
  const navRef = useRef(nav)
  navRef.current = nav
  const gridIndicesRef = useRef(gridIndices)
  gridIndicesRef.current = gridIndices
  const viewModeRef = useRef(viewMode)
  viewModeRef.current = viewMode
  const layoutModeRef = useRef(layoutMode)
  layoutModeRef.current = layoutMode

  const safeIndex = Math.min(Math.max(0, activeIndex), Math.max(0, albums.length - 1))
  const currentAlbum =
    albums[safeIndex] ?? albums[0] ?? (hasRealSource ? EMPTY_TRACK : ALBUMS[0])
  const currentPlaylist =
    playlists.find((p) => p.value === playlist) ?? playlists[0] ?? PLAYLIST_OPTIONS[0]
  const accent = THEME_ACCENTS[themeAccentKey]

  useEffect(() => {
    document.documentElement.classList.toggle('dark', darkMode)
  }, [darkMode])

  useEffect(() => {
    if (appearanceMode !== 'system') return
    const query = window.matchMedia('(prefers-color-scheme: dark)')
    const sync = () => setDarkMode(query.matches)
    sync()
    query.addEventListener('change', sync)
    return () => query.removeEventListener('change', sync)
  }, [appearanceMode])

  useEffect(() => {
    document.documentElement.lang = language === 'en' ? 'en' : 'zh-CN'
  }, [language])

  // Subscribe to native macOS WKWebView state snapshots, lightweight ticks, & menu commands
  useEffect(() => {
    const handleAlbumScroll = (payload: { delta?: number; ended?: boolean }) => {
      if (navRef.current !== 'home' || albumsRef.current.length === 0) return
      const gesture = albumScrollRef.current
      const now = performance.now()

      const MAX_DRAG = 150

      if (!payload.ended) {
        const delta = Number(payload.delta) || 0
        if (!delta) return
        if (now - gesture.lastAt > 220) gesture.total = 0
        gesture.lastAt = now
        gesture.total += delta

        if (viewModeRef.current === 'grid') return

        // Mid-gesture nothing is switched: the whole row is pinned and only
        // translates with the hand, so it can never twitch between albums.
        setFlowActive(true)
        flowDragRef.current = Math.max(-MAX_DRAG, Math.min(MAX_DRAG, gesture.total))
        setFlowDragX(flowDragRef.current)
        return
      }

      let total = gesture.total
      gesture.total = 0
      gesture.lastAt = now
      setFlowActive(false)
      setFlowDragX(0)
      flowDragRef.current = 0

      if (viewModeRef.current !== 'grid') {
        // Exactly one slot per gesture. Keep the old fall-through path from
        // committing a second step: this return is the ceiling.
        if (Math.abs(total) >= 24 && now - lastFlowCommitRef.current > 90) {
          lastFlowCommitRef.current = now
          const dir = total > 0 ? -1 : 1
          const totalAlbums = albumsRef.current.length
          setActiveIndex((idx) => Math.min(Math.max(0, idx + dir), Math.max(0, totalAlbums - 1)))
          setProgressSnapshot({ progressSec: 0 })
        }
        return
      }
      if (Math.abs(total) < 20) return
      const dir = total > 0 ? -1 : 1

      if (viewModeRef.current === 'grid') {
        const shown = gridIndicesRef.current
        if (shown.length === 0) return
        setActiveIndex((idx) => {
          const pos = shown.indexOf(idx)
          const base = pos < 0 ? 0 : pos
          const next = base + dir
          return next >= 0 && next < shown.length ? shown[next] : idx
        })
        setProgressSnapshot({ progressSec: 0 })
        return
      }

      const totalAlbums = albumsRef.current.length
      setActiveIndex((idx) => Math.min(Math.max(0, idx + dir), Math.max(0, totalAlbums - 1)))
      setProgressSnapshot({ progressSec: 0 })
    }

    window.__crystalAlbumScroll = handleAlbumScroll
    const resetAlbumGesture = () => {
      albumScrollRef.current.total = 0
      albumScrollRef.current.lastAt = 0
      flowDragRef.current = 0
      setFlowDragX(0)
      setFlowActive(false)
    }
    // If focus leaves the app mid-gesture, the native end event never arrives.
    window.addEventListener('blur', resetAlbumGesture)

    const unsub = subscribeNativeSync(
      (payload) => {
        if (payload.language === 'zh' || payload.language === 'en') {
          setLanguage(payload.language)
          try { localStorage.setItem('crystal.language', payload.language) } catch { /* ignore */ }
        }
        if (payload.playlists && payload.playlists.length > 0) {
          setPlaylists(payload.playlists)
        }
        if (payload.selectedPlaylistId !== undefined) {
          setPlaylist(payload.selectedPlaylistId)
        }
        if (payload.hasRealTracks !== undefined) {
          setHasRealSource(payload.hasRealTracks)
        }
        if (payload.tracks) {
          if (payload.tracks.length > 0) {
            const mapped = payload.tracks.map(mapNativeTrack)
            albumsRef.current = mapped
            setAlbums(mapped)
            if (payload.activeTrackId) {
              const foundIdx = mapped.findIndex((t) => t.id === payload.activeTrackId)
              if (foundIdx >= 0 && lastSyncedTrackIdRef.current !== payload.activeTrackId) {
                setActiveIndex(foundIdx)
              }
            } else {
              setActiveIndex((prev) => Math.min(prev, mapped.length - 1))
            }
          } else {
            albumsRef.current = payload.hasRealTracks ? [] : ALBUMS
            setAlbums(payload.hasRealTracks ? [] : ALBUMS)
          }
        } else if (payload.activeTrackId && lastSyncedTrackIdRef.current !== payload.activeTrackId) {
          // Paint the new song's zeroed clock before any later field can arrive,
          // so the progress bar never shows the previous track's position.
          setProgressSnapshot({ progressSec: 0, durationOverrideSec: null })
          const foundIdx = albumsRef.current.findIndex((t) => t.id === payload.activeTrackId)
          if (foundIdx >= 0) setActiveIndex(foundIdx)
        }
        if (payload.activeTrackId) {
          lastSyncedTrackIdRef.current = payload.activeTrackId
        }
        if (payload.playing !== undefined) setPlaying(payload.playing)
        if (payload.progressSec !== undefined || payload.durationSec !== undefined) {
          const holdActive =
            seekDragging ||
            (Date.now() < seekHoldUntil &&
              payload.progressSec !== undefined &&
              Math.abs(payload.progressSec - progressState.progressSec) > 2.5)
          setProgressSnapshot({
            progressSec: holdActive ? undefined : payload.progressSec,
            durationOverrideSec:
              payload.durationSec !== undefined
                ? payload.durationSec > 0
                  ? payload.durationSec
                  : null
                : undefined,
          })
        }
        if (payload.volume !== undefined) setVolume(Math.round(payload.volume * 100))
        if (payload.shuffle !== undefined) setShuffle(payload.shuffle)
        if (payload.repeat !== undefined) setRepeat(payload.repeat)
        if (payload.services && payload.services.length > 0) setServices(payload.services)
        if (payload.darkMode !== undefined) setDarkMode(payload.darkMode)
        if (payload.appearanceMode === 'system' || payload.appearanceMode === 'light' || payload.appearanceMode === 'dark') {
          setAppearanceMode(payload.appearanceMode)
        }
        if (payload.cacheCount !== undefined) setCacheCount(payload.cacheCount)
        if (payload.cacheLabel !== undefined) setCacheLabel(payload.cacheLabel)
        if (payload.audioDevices) setAudioDevices(payload.audioDevices)
        if (payload.selectedAudioDevice !== undefined) setSelectedAudioDevice(payload.selectedAudioDevice)
        if (payload.crossfade !== undefined) setCrossfade(payload.crossfade)
        if (payload.dynamicAura !== undefined) setDynamicAura(payload.dynamicAura)
        if (payload.exclusiveMode !== undefined) setExclusiveMode(payload.exclusiveMode)
        if (payload.preloadLossless !== undefined) setPreloadLossless(payload.preloadLossless)
        if (payload.appVersion !== undefined) setAppVersion(payload.appVersion)
        if (payload.appBuild !== undefined) setAppBuild(payload.appBuild)
        if (payload.autoCheckUpdates !== undefined) setAutoCheckUpdates(payload.autoCheckUpdates)
        if (payload.updateChannel !== undefined) setUpdateChannel(payload.updateChannel)
        if (payload.lastUpdateCheck !== undefined) setLastUpdateCheck(payload.lastUpdateCheck)
        if (payload.ignitionEnabled !== undefined) setIgnitionEnabled(payload.ignitionEnabled)
        if (payload.ignitionSound !== undefined) setIgnitionSound(payload.ignitionSound)
        if (payload.lyricIndex !== undefined) setLyricIndex(payload.lyricIndex)
        if (payload.lyrics && payload.lyrics.length > 0 && payload.activeTrackId) {
          const lines = payload.lyrics.map((line, i) => ({
            time: formatTime(i * 14),
            line,
          }))
          setAlbums((cur) =>
            cur.map((a) => (a.id === payload.activeTrackId ? { ...a, lyrics: lines } : a)),
          )
        }
        if (payload.statusMessage !== undefined) {
          setStatusMessage(payload.statusMessage)
          if (payload.statusMessage && payload.statusMessage !== lastStatusToastRef.current) {
            lastStatusToastRef.current = payload.statusMessage
            toast.info(payload.statusMessage, {
              action: {
                label: '打开播放页',
                onAction: () => postNative({ type: 'openPlaybackPage' }),
              },
            })
          }
        }
      },
      (tick) => {
        if (tick.progressSec !== undefined || tick.durationSec !== undefined) {
          const holdActive =
            seekDragging ||
            (Date.now() < seekHoldUntil &&
              tick.progressSec !== undefined &&
              Math.abs(tick.progressSec - progressState.progressSec) > 2.5)
          setProgressSnapshot({
            progressSec: holdActive ? undefined : tick.progressSec,
            durationOverrideSec:
              tick.durationSec !== undefined
                ? tick.durationSec > 0
                  ? tick.durationSec
                  : null
                : undefined,
          })
        }
        if (tick.playing !== undefined) {
          setPlaying((prev) => (prev === tick.playing ? prev : Boolean(tick.playing)))
        }
        if (tick.activeTrackId && lastSyncedTrackIdRef.current !== tick.activeTrackId) {
          lastSyncedTrackIdRef.current = tick.activeTrackId
          const foundIdx = albumsRef.current.findIndex((t) => t.id === tick.activeTrackId)
          if (foundIdx >= 0) setActiveIndex(foundIdx)
        }
        if (tick.activeTrackId && tick.activeArtworkUrl) {
          const tid = tick.activeTrackId
          const artUrl = tick.activeArtworkUrl
          const existing = albumsRef.current.find((t) => t.id === tid)
          if (existing && existing.artworkUrl !== artUrl) {
            setAlbums((cur) => cur.map((a) => (a.id === tid ? { ...a, artworkUrl: artUrl } : a)))
          }
        }
        if (tick.statusMessage !== undefined) {
          setStatusMessage((prev) => (prev === tick.statusMessage ? prev : (tick.statusMessage ?? null)))
          if (tick.statusMessage && tick.statusMessage !== lastStatusToastRef.current) {
            lastStatusToastRef.current = tick.statusMessage
            toast.info(tick.statusMessage, {
              action: {
                label: '打开播放页',
                onAction: () => postNative({ type: 'openPlaybackPage' }),
              },
            })
          }
        }
        if (tick.lyricIndex !== undefined) setLyricIndex(tick.lyricIndex)
        if (tick.lyrics && tick.lyrics.length > 0 && tick.activeTrackId) {
          const targetId = tick.activeTrackId
          const lines = tick.lyrics.map((line, i) => ({
            time: formatTime(i * 14),
            line,
          }))
          setAlbums((cur) => cur.map((a) => (a.id === targetId ? { ...a, lyrics: lines } : a)))
        }
      },
      (cmd) => {
        if (cmd === 'immersive') setImmersive((v) => !v)
        if (cmd === 'togglePlay') setPlaying((v) => !v)
        if (cmd === 'openSettings') {
          setImmersive(false)
          setNav('settings')
        }
        if (cmd === 'search') {
          setImmersive(false)
          searchContainerRef.current?.querySelector('input')?.focus()
        }
        if (cmd === 'albumNext' || cmd === 'albumPrev') {
          if (navRef.current !== 'home' || albumsRef.current.length === 0) return
          const dir = cmd === 'albumNext' ? 1 : -1
          // In grid mode we stay inside the 15 randomized cards so the highlight never disappears.
          if (viewModeRef.current === 'grid' && gridIndicesRef.current.length > 0) {
            const shown = gridIndicesRef.current
            setActiveIndex((idx) => {
              const pos = shown.indexOf(idx)
              const base = pos < 0 ? 0 : pos
              const next = base + dir
              return next >= 0 && next < shown.length ? shown[next] : idx
            })
          } else {
            const total = albumsRef.current.length
            setActiveIndex((idx) => {
              const next = idx + dir
              return next >= 0 && next < total ? next : idx
            })
          }
          setProgressSnapshot({ progressSec: 0 })
        }
        if (cmd === 'navNext') {
          setImmersive(false)
          setNav((cur) => NAV_ORDER[(NAV_ORDER.indexOf(cur) + 1) % NAV_ORDER.length])
        }
        if (cmd === 'navPrev') {
          setImmersive(false)
          setNav((cur) => NAV_ORDER[(NAV_ORDER.indexOf(cur) - 1 + NAV_ORDER.length) % NAV_ORDER.length])
        }
      },
      (spokenQuery) => {
        if (!spokenQuery) return
        toast.success(`语音识别：${spokenQuery}`)
        setVoiceFilter(spokenQuery)
        setNav('library')
      },
      (notice) => {
        if (notice) toast.info(notice)
      },
      (vState) => {
        setVoiceSnapshot(vState)
      },
      (uState) => {
        setUpdateState(uState)
        if (uState.lastChecked) setLastUpdateCheck(uState.lastChecked)
      },
    )

    postNative({ type: 'ready' })
    return () => {
      unsub()
      window.removeEventListener('blur', resetAlbumGesture)
      if (window.__crystalAlbumScroll === handleAlbumScroll) delete window.__crystalAlbumScroll
    }
  }, [])

  // Local timer when running standalone in browser (native host pushes lightweight ticks)
  useEffect(() => {
    if (isNativeHost || !playing) return
    const timer = window.setInterval(() => {
      const next = progressState.progressSec + 1
      if (next >= currentAlbum.durationSec) {
        setActiveIndex((idx) => (idx + 1) % Math.max(1, albums.length))
        setProgressSnapshot({ progressSec: 0 })
      } else {
        setProgressSnapshot({ progressSec: next })
      }
    }, 1000)
    return () => window.clearInterval(timer)
  }, [playing, currentAlbum.durationSec, albums.length])

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.target instanceof HTMLInputElement || e.target instanceof HTMLTextAreaElement) return
      if (e.key === 'ArrowLeft' && albums.length > 0) {
        const nextIdx = (safeIndex - 1 + albums.length) % albums.length
        setActiveIndex(nextIdx)
        setProgressSnapshot({ progressSec: 0 })
      }
      if (e.key === 'ArrowRight' && albums.length > 0) {
        const nextIdx = (safeIndex + 1) % albums.length
        setActiveIndex(nextIdx)
        setProgressSnapshot({ progressSec: 0 })
      }
      if (e.code === 'Space' && !e.metaKey && !e.ctrlKey && !e.altKey) {
        e.preventDefault()
        if (isNativeHost) {
          if (!hasRealSource && !playing) {
            postNative({ type: 'loadDemo', autoPlay: true })
          } else {
            postNative({ type: 'togglePlay', trackId: currentAlbum.id })
          }
        } else {
          setPlaying((v) => !v)
        }
      }
      if ((e.metaKey || e.ctrlKey) && e.key === ',') {
        e.preventDefault()
        setImmersive(false)
        setNav('settings')
      }
      if ((e.metaKey || e.ctrlKey) && !e.shiftKey && e.key.toLowerCase() === 'k') {
        e.preventDefault()
        setImmersive(false)
        searchContainerRef.current?.querySelector('input')?.focus()
      }
      if ((e.metaKey || e.ctrlKey) && e.shiftKey && e.key.toLowerCase() === 'f') {
        e.preventDefault()
        setImmersive((v) => !v)
      }
      if (e.key === 'Escape') {
        if (voiceState.listening) {
          if (isNativeHost) postNative({ type: 'cancelVoice' })
          else setVoiceSnapshot({ listening: false, level: 0, transcript: '' })
          return
        }
        if (immersive) setImmersive(false)
      }
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [immersive, safeIndex, albums.length, hasRealSource, playing, currentAlbum.id])

  const selectAlbum = useCallback(
    (idx: number, autoPlay = false) => {
      if (albums.length === 0) return
      const clamped = Math.min(Math.max(0, idx), albums.length - 1)
      setActiveIndex(clamped)
      setProgressSnapshot({ progressSec: 0, durationOverrideSec: null })
      const target = albums[clamped]
      if (autoPlay && target) {
        if (isNativeHost) {
          if (!hasRealSource) {
            postNative({ type: 'loadDemo', autoPlay: true })
          } else {
            postNative({ type: 'playTrack', trackId: target.id })
          }
        } else {
          setPlaying(true)
        }
      }
    },
    [albums, hasRealSource],
  )

  const handleCoverFlowSelect = useCallback(
    (idx: number) => {
      // A click on an album is an explicit play gesture: select it and start
      // playback immediately, never just preview it silently.
      selectAlbum(idx, true)
    },
    [selectAlbum],
  )

  const rollGridSelection = useCallback(() => {
    const total = albumsRef.current.length
    if (total === 0) return
    const current = Math.min(Math.max(0, safeIndex), total - 1)
    const pool: number[] = []
    for (let i = 0; i < total; i += 1) {
      if (i !== current) pool.push(i)
    }
    for (let i = pool.length - 1; i > 0; i -= 1) {
      const j = Math.floor(Math.random() * (i + 1))
      const tmp = pool[i]
      pool[i] = pool[j]
      pool[j] = tmp
    }
    const picked = pool.slice(0, Math.min(14, pool.length))
    const at = Math.floor(Math.random() * (picked.length + 1))
    picked.splice(at, 0, current)
    setGridIndices(picked)
  }, [safeIndex])

  useEffect(() => {
    if (viewMode === 'grid' && albums.length > 0 && gridIndices.length === 0) {
      rollGridSelection()
    }
  }, [viewMode, albums.length, gridIndices.length, rollGridSelection])

  const handleViewModeToggle = useCallback(() => {
    setNav('home')
    if (viewModeRef.current === 'grid') {
      setViewMode('coverflow')
    } else {
      rollGridSelection()
      setViewMode('grid')
    }
  }, [rollGridSelection])

  const handleTogglePlay = useCallback(() => {
    if (isNativeHost) {
      if (!hasRealSource && !playing) {
        postNative({ type: 'loadDemo', autoPlay: true })
      } else {
        postNative({ type: 'togglePlay', trackId: currentAlbum.id })
      }
    } else {
      setPlaying((v) => !v)
    }
  }, [hasRealSource, playing, currentAlbum.id])

  const handlePrev = useCallback(() => {
    if (albums.length === 0 || safeIndex <= 0) return
    const prevIdx = safeIndex - 1
    const target = albums[prevIdx]
    if (isNativeHost) {
      if (!hasRealSource) {
        selectAlbum(prevIdx, true)
      } else if (!shuffle && target) {
        lastSyncedTrackIdRef.current = target.id
        setActiveIndex(prevIdx)
        setProgressSnapshot({ progressSec: 0, durationOverrideSec: null })
        postNative({ type: 'prev', trackId: target.id })
      } else {
        postNative({ type: 'prev' })
      }
    } else {
      selectAlbum(prevIdx)
    }
  }, [albums, safeIndex, hasRealSource, shuffle, selectAlbum])

  const handleNext = useCallback(() => {
    if (albums.length === 0 || safeIndex >= albums.length - 1) return
    const nextIdx = safeIndex + 1
    const target = albums[nextIdx]
    if (isNativeHost) {
      if (!hasRealSource) {
        selectAlbum(nextIdx, true)
      } else if (!shuffle && target) {
        lastSyncedTrackIdRef.current = target.id
        setActiveIndex(nextIdx)
        setProgressSnapshot({ progressSec: 0, durationOverrideSec: null })
        postNative({ type: 'next', trackId: target.id })
      } else {
        postNative({ type: 'next' })
      }
    } else {
      selectAlbum(nextIdx)
    }
  }, [albums, safeIndex, hasRealSource, shuffle, selectAlbum])

  const handleImportMusic = useMemo(
    () => (isNativeHost ? () => postNative({ type: 'importMusic' }) : undefined),
    [],
  )

  const handleToggleConnection = useCallback((id: string) => {
    if (isNativeHost) {
      postNative({ type: 'openService', providerId: id })
    } else {
      setServices((prev) =>
        prev.map((svc) =>
          svc.id === id
            ? { ...svc, connected: !svc.connected, autoSync: !svc.connected }
            : svc,
        ),
      )
    }
  }, [])

  const handleRefreshService = useCallback((id: string) => {
    if (isNativeHost) postNative({ type: 'syncService', providerId: id })
  }, [])

  const handleLoadDemo = useMemo(
    () => (isNativeHost ? () => postNative({ type: 'loadDemo', autoPlay: true }) : undefined),
    [],
  )

  const handleSearchAction = useCallback(
    (idx: number) => {
      if (albums[idx]) {
        selectAlbum(idx, true)
        setNav('home')
        toast.success(`已定位：${albums[idx].title}`)
      }
    },
    [albums, selectAlbum],
  )

  const handleClearVoiceFilter = useCallback(() => setVoiceFilter(''), [])

  const handleOpenVinyl3D = useCallback(() => {
    if (isNativeHost) {
      postNative({ type: 'openVinyl3D' })
    } else {
      toast.info(t(language, '3D 黑胶空间', '3D Vinyl Room'), {
        description: t(language, '在原生 macOS CLAibum 客户端中打开交互式 3D 专辑舞台', 'Open the interactive 3D album stage in macOS CLAibum'),
      })
    }
  }, [language])

  const handleToggleAutoSync = useCallback((id: string, checked: boolean) => {
    setServices((prev) =>
      prev.map((svc) => (svc.id === id ? { ...svc, autoSync: checked } : svc)),
    )
    if (isNativeHost) {
      postNative({ type: 'setServiceAutoSync', providerId: id, enabled: checked })
    }
  }, [])

  const searchLayers: GlassSearchLayer[] = useMemo(
    () => [
      {
        value: 'albums',
        label: t(language, '专辑', 'Albums'),
        icon: <HugeiconsIcon icon={Album02Icon} />,
        items: albums.slice(0, 60).map((a, i) => ({
          value: String(i),
          label: a.album,
          description: `${a.artist} · ${a.format}`,
          keywords: [a.title, a.artist, a.year],
        })),
      },
      {
        value: 'tracks',
        label: t(language, '曲目', 'Tracks'),
        icon: <HugeiconsIcon icon={MusicNote01Icon} />,
        items: albums.slice(0, 80).map((a, i) => ({
          value: String(i),
          label: a.title,
          description: `${a.artist} · ${a.durationLabel}`,
          keywords: [a.album, a.artist],
        })),
      },
      {
        value: 'artists',
        label: t(language, '歌手', 'Artists'),
        icon: <HugeiconsIcon icon={UserIcon} />,
        items: albums.slice(0, 60).map((a, i) => ({
          value: String(i),
          label: a.artist,
          description: a.title,
          keywords: [a.album, a.title],
        })),
      },
    ],
    [albums, language],
  )

  const handlePlayAction = async () => {
    if (isNativeHost) {
      if (!hasRealSource) {
        postNative({ type: 'loadDemo', autoPlay: true })
      } else {
        postNative({ type: 'playTrack', trackId: currentAlbum.id })
      }
      await new Promise((r) => setTimeout(r, 420))
    } else {
      await new Promise((r) => setTimeout(r, 450))
      setPlaying(true)
    }
    setPlayCount((n) => n + 1)
    toast.success(`${t(language, '正在播放', 'Playing')} ${currentAlbum.title}`, {
      description: `${currentAlbum.artist} · ${currentAlbum.format}`,
      action: {
        label: t(language, '暂停', 'Pause'),
        onAction: () => handleTogglePlay(),
      },
    })
  }

  return (
    <div
      className={`relative grid h-dvh w-screen overflow-hidden transition-colors duration-500 ${
        immersive ? 'grid-cols-[minmax(0,1fr)]' : isCompact ? 'grid-cols-[var(--claibum-sidebar)_minmax(0,1fr)]' : 'grid-cols-[224px_minmax(0,1fr)]'
      } ${darkMode ? 'bg-[#080912] text-white' : 'bg-[#f7f8fb] text-neutral-900'}`}
      style={
        immersive
          ? undefined
          : ({
              ['--claibum-sidebar' as string]: `${adaptive.sidebarWidth}px`,
              gridTemplateColumns: `${adaptive.sidebarWidth}px minmax(0, 1fr)`,
              transition: adaptive.animateLayout
                ? 'grid-template-columns 280ms cubic-bezier(0.22, 1, 0.36, 1)'
                : 'none',
            } as CSSProperties)
      }
    >
      {/* Real DOM multi-layer lighting backdrop matching CRYSTAL's violet-indigo logo & active album */}
      <div aria-hidden className={`pointer-events-none absolute inset-0 overflow-hidden ${darkMode ? '' : 'hidden'}`}>
        <div
          className="absolute -top-44 right-12 h-[540px] w-[760px] rounded-full transition-all duration-700"
          style={{
            background: darkMode
              ? `radial-gradient(ellipse at center, ${
                  dynamicAura && themeAccentKey === 'violet' ? currentAlbum.glowRgba : accent.primaryAura
                } 0%, rgba(93, 69, 219, 0.22) 44%, transparent 72%)`
              : `radial-gradient(ellipse at center, rgba(139, 92, 246, 0.17) 0%, rgba(56, 189, 248, 0.09) 46%, transparent 78%)`,
          }}
        />
        <div
          className="absolute -top-36 left-44 h-[440px] w-[560px] rounded-full transition-all duration-700"
          style={{
            background: darkMode
              ? `radial-gradient(ellipse at center, ${accent.secondaryAura} 0%, rgba(52, 29, 132, 0.18) 46%, transparent 72%)`
              : `radial-gradient(ellipse at center, rgba(99, 102, 241, 0.10) 0%, transparent 74%)`,
          }}
        />
        <div
          className="absolute bottom-[-120px] left-1/2 h-[420px] -translate-x-1/2 rounded-full transition-all duration-700"
          style={{
            width: 'min(960px, calc(100vw - 24px))',
            background: darkMode
              ? `radial-gradient(ellipse at center, ${accent.horizonAura} 0%, rgba(56, 189, 248, 0.16) 48%, transparent 74%)`
              : `radial-gradient(ellipse at center, rgba(124, 58, 237, 0.11) 0%, rgba(56, 189, 248, 0.07) 52%, transparent 78%)`,
          }}
        />
      </div>

      {/* Left Sidebar: Plain panel per liquid-glass skill rules (glass belongs on controls) */}
      {!immersive && (
        <aside
          onMouseDown={handleDragRegionMouseDown}
          className={`relative z-10 flex min-h-0 flex-col justify-between overflow-hidden border-r pt-4 pb-5 ${
            isCompact ? 'px-2' : 'px-3'
          } ${
            darkMode
              ? 'border-white/8 bg-[#0b0d17]/88 text-white'
              : 'border-black/8 bg-white/75 text-neutral-900'
          }`}
          style={
            adaptive.animateLayout
              ? { transition: 'padding 280ms cubic-bezier(0.22,1,0.36,1)' }
              : undefined
          }
        >
          <div>
            {/* Keep exact h-3 mb-5 slot for real macOS traffic lights when hosted in WKWebView */}
            <div className="mb-5 flex h-3 items-center gap-2 px-2">
              {!isNativeHost && (
                <>
                  <span className="size-3 rounded-full bg-[#ff5f57]" />
                  <span className="size-3 rounded-full bg-[#febc2e]" />
                  <span className="size-3 rounded-full bg-[#28c840]" />
                </>
              )}
            </div>

            <div
              className={`mb-6 flex items-center px-1.5 ${
                isCompact ? 'w-full justify-center gap-0 px-0' : 'gap-3'
              }`}
              title={isCompact ? 'CLAibum' : undefined}
            >
              <img
                src="./crystal-logo.png"
                alt="CLAibum Logo"
                className={`shrink-0 rounded-[10px] object-contain transition-[width,height] duration-300 ${
                  isMinimum ? 'size-8' : 'size-9'
                }`}
              />
              {adaptive.showsBrandName && (
                <div className="flex min-w-0 flex-col overflow-hidden">
                  <span className="truncate text-[14px] font-bold tracking-[0.16em]">CLAibum</span>
                  <span className="truncate text-[10px] tracking-[0.12em] opacity-45">LIQUID AUDIO</span>
                </div>
              )}
            </div>

            {/* Concentric nav pill radii (14px + 12px sidebar padding = 26px outer macOS window curvature) */}
            <nav aria-label={t(language, '主导航', 'Main Navigation')} className="flex flex-col gap-1">
              {NAV_ITEMS.map((item) => {
                const active = nav === item.key
                return (
                  <button
                    key={item.key}
                    type="button"
                    onClick={() => setNav(item.key)}
                    className={`relative flex w-full ${adaptive.compactControls ? 'h-9' : 'h-10'} cursor-pointer items-center rounded-[14px] text-[14px] font-medium transition-colors outline-none focus-visible:ring-2 focus-visible:ring-violet-400 ${
                      isCompact ? 'justify-center px-0' : 'gap-3 px-5'
                    } ${
                      active
                        ? darkMode
                          ? 'bg-violet-500/18 text-white'
                          : 'bg-violet-600/12 text-violet-950'
                        : 'opacity-65 hover:bg-current/6 hover:opacity-100'
                    }`}
                    title={isCompact ? (language === 'en' ? item.en : item.zh) : undefined}
                    aria-label={language === 'en' ? item.en : item.zh}
                  >
                    {active && (
                      <span
                        aria-hidden
                        className="absolute top-2.5 bottom-2.5 left-0 w-1 rounded-r-full"
                        style={{ backgroundColor: accent.hex }}
                      />
                    )}
                    <HugeiconsIcon icon={item.icon} className="size-4 shrink-0" />
                    {!isCompact && <span>{language === 'en' ? item.en : item.zh}</span>}
                  </button>
                )
              })}
            </nav>
          </div>

          <div className="flex flex-col gap-1">
            <button
              type="button"
              onClick={handleOpenVinyl3D}
              className={`flex w-full h-10 cursor-pointer items-center rounded-[14px] text-[13px] opacity-65 transition-colors hover:bg-current/6 hover:opacity-100 ${
                isCompact ? 'justify-center px-0' : 'justify-between px-3'
              }`}
              title={isCompact ? t(language, '3D 专辑空间', '3D Room') : undefined}
              aria-label={t(language, '3D 专辑空间', '3D Room')}
            >
              <span className={`flex items-center ${isCompact ? 'gap-0' : 'gap-3'}`}>
                <HugeiconsIcon icon={Album02Icon} className="size-4 shrink-0" />
                {!isCompact && <span>{t(language, '3D 专辑空间', '3D Room')}</span>}
              </span>
            </button>
            <button
              type="button"
              onClick={() => setImmersive(true)}
              className={`flex w-full h-10 cursor-pointer items-center rounded-[14px] text-[13px] opacity-65 transition-colors hover:bg-current/6 hover:opacity-100 ${
                isCompact ? 'justify-center px-0' : 'justify-between px-3'
              }`}
              title={isCompact ? t(language, '沉浸展厅', 'Theater') : undefined}
              aria-label={t(language, '沉浸展厅', 'Theater')}
            >
              <span className={`flex items-center ${isCompact ? 'gap-0' : 'gap-3'}`}>
                <HugeiconsIcon icon={MaximizeScreenIcon} className="size-4 shrink-0" />
                {!isCompact && <span>{t(language, '沉浸展厅', 'Theater')}</span>}
              </span>
              {!isCompact && <span className="text-[11px] opacity-45">⌘⇧F</span>}
            </button>
            <button
              type="button"
              onClick={() => setNav('guide')}
              className={`relative flex w-full h-10 cursor-pointer items-center rounded-[14px] text-[13px] transition-colors ${
                isCompact ? 'justify-center px-0' : 'justify-between px-3'
              } ${
                nav === 'guide'
                  ? darkMode
                    ? 'bg-violet-500/18 text-white opacity-100'
                    : 'bg-violet-600/12 text-violet-950 opacity-100'
                  : 'opacity-65 hover:bg-current/6 hover:opacity-100'
              }`}
              title={isCompact ? t(language, '使用教程', 'User Guide') : undefined}
              aria-label={t(language, '使用教程', 'User Guide')}
            >
              {nav === 'guide' && (
                <span
                  aria-hidden
                  className="absolute top-2.5 bottom-2.5 left-0 w-1 rounded-r-full"
                  style={{ backgroundColor: accent.hex }}
                />
              )}
              <span className={`flex items-center ${isCompact ? 'gap-0' : 'gap-3'}`}>
                <HugeiconsIcon icon={InformationCircleIcon} className="size-4 shrink-0" />
                {!isCompact && <span>{t(language, '使用教程', 'User Guide')}</span>}
              </span>
              {!isCompact && nav === 'guide' && <span className="text-[11px] opacity-45">?</span>}
            </button>
            <button
              type="button"
              onClick={() => setNav('settings')}
              className={`relative flex w-full h-10 cursor-pointer items-center rounded-[14px] text-[13px] transition-colors ${
                isCompact ? 'justify-center px-0' : 'justify-between px-3'
              } ${
                nav === 'settings'
                  ? darkMode
                    ? 'bg-violet-500/18 text-white opacity-100'
                    : 'bg-violet-600/12 text-violet-950 opacity-100'
                  : 'opacity-65 hover:bg-current/6 hover:opacity-100'
              }`}
              title={isCompact ? t(language, '设置', 'Settings') : undefined}
              aria-label={t(language, '设置', 'Settings')}
            >
              {nav === 'settings' && (
                <span
                  aria-hidden
                  className="absolute top-2.5 bottom-2.5 left-0 w-1 rounded-r-full"
                  style={{ backgroundColor: accent.hex }}
                />
              )}
              <span className={`flex items-center ${isCompact ? 'gap-0' : 'gap-3'}`}>
                <HugeiconsIcon icon={Settings01Icon} className="size-4 shrink-0" />
                {!isCompact && <span>{t(language, '设置', 'Settings')}</span>}
              </span>
              {!isCompact && <span className="text-[11px] opacity-45">⌘,</span>}
            </button>
          </div>
        </aside>
      )}

      {/* Main Content Area */}
      <main className={`relative z-10 grid min-h-0 min-w-0 grid-rows-[auto_minmax(0,1fr)_auto] ${darkMode ? '' : 'bg-[#f7f8fb]'}`}>
        {!immersive && showGrid && (
          <RefractionGrid className="absolute top-2 left-1/2 -z-10 -translate-x-1/2" />
        )}

        {/* Top Bar (draggable on empty background in native macOS app) */}
        {!immersive ? (
          <header
            onMouseDown={handleDragRegionMouseDown}
            className={`relative z-20 flex items-center justify-between gap-3 transition-[padding] duration-300 ${
              isMinimum ? 'px-3 pt-4 pb-2' : adaptive.compactControls ? 'px-5 pt-3.5 pb-1.5' : isCompact ? 'px-5 pt-5 pb-2.5' : 'px-8 pt-6 pb-3'
            }`}
          >
            <div className="flex min-w-0 items-center gap-2.5">
              <h1 className={`shrink-0 font-bold tracking-tight ${isMinimum ? 'text-[18px]' : isCompact ? 'text-[21px]' : 'text-[24px]'}`}>
                {language === 'en' ? PAGE_TITLES[nav].en : PAGE_TITLES[nav].zh}
              </h1>
              <GlassSelect
                label={<span className="sr-only">{t(language, '音源歌单', 'Source Playlist')}</span>}
                placeholder={t(language, '选择音源歌单', 'Select playlist')}
                value={playlist}
                onValueChange={(next) => {
                  setPlaylist(next)
                  if (isNativeHost && next) {
                    postNative({ type: 'selectPlaylist', playlistId: next })
                  }
                  const found = playlists.find((p) => p.value === next)
                  if (found) toast(`${t(language, '已切换歌单：', 'Playlist: ')}${found.label}`)
                }}
                options={playlists.map((p) => ({ value: p.value, label: compactPlaylistLabel(p.label) }))}
                className={`${isMinimum ? 'w-[168px]' : isCompact ? 'w-[176px]' : 'w-60'} shrink-0 !gap-0`}
              />
            </div>

            <div className="flex shrink-0 items-center gap-2">
              <TopSearchOrVoice
                lang={language}
                darkMode={darkMode}
                accentHex={accent.hex}
                searchLayers={searchLayers}
                onSelectTrackIndex={handleSearchAction}
                searchContainerRef={searchContainerRef}
                className={isMinimum ? 'w-[240px]' : isCompact ? 'w-[210px]' : 'w-72'}
                compact={isCompact}
              />

              <GlassButtonGroup size={isCompact ? 'md' : 'lg'} material="clear" aria-label="视图与语音工具">
                  <GlassButtonGroupItem
                    aria-label="语音检索"
                    onClick={() => {
                      if (isNativeHost) {
                        postNative({ type: 'toggleVoice' })
                      } else {
                        setVoiceSnapshot(
                          voiceState.listening
                            ? { listening: false, level: 0, transcript: '' }
                            : { listening: true, level: 0.45, transcript: '' },
                        )
                      }
                    }}
                  >
                    <HugeiconsIcon icon={Mic01Icon} />
                  </GlassButtonGroupItem>
                  <GlassButtonGroupSeparator />
                  <GlassButtonGroupItem
                    aria-label={viewMode === 'coverflow' ? '切换到网格视图' : '切换到 Cover Flow'}
                    onClick={handleViewModeToggle}
                  >
                    <HugeiconsIcon icon={viewMode === 'coverflow' ? GridViewIcon : ListViewIcon} />
                  </GlassButtonGroupItem>
                  {(!isCompact || !adaptive.autoSimplifyToolbar) && (
                    <GlassButtonGroupItem
                      aria-label="快捷键提示"
                      onClick={() => toast('快捷键', { description: '← / → 切换专辑 · ⌘[ / ⌘] 翻页 · Space 播放 · ⌘⇧F 沉浸展厅' })}
                    >
                      <HugeiconsIcon icon={CommandIcon} />
                    </GlassButtonGroupItem>
                  )}
                </GlassButtonGroup>

              <div className="flex items-center">
                <Switch
                  label=""
                  size={isMinimum ? 'sm' : 'md'}
                  color={accent.hex}
                  checked={darkMode}
                  onChange={(v) => {
                    setDarkMode(v)
                    setAppearanceMode(v ? 'dark' : 'light')
                    if (isNativeHost) {
                      postNative({ type: 'setAppearance', darkMode: v })
                    }
                  }}
                />
              </div>
            </div>

          </header>
        ) : (
          <div className="h-0" />
        )}

        {/* Active View Stage */}
        {immersive ? (
          <TheaterView
            lang={language}
            album={currentAlbum}
            playing={playing}
            lyricIndex={lyricIndex}
            onTogglePlay={handleTogglePlay}
            onPrev={handlePrev}
            onNext={handleNext}
            onExit={() => setImmersive(false)}
            onOpenGuide={() => {
              setImmersive(false)
              setNav('guide')
            }}
            accent={accent}
            showGrid={showGrid}
            layoutMode={layoutMode}
          />
        ) : nav === 'home' ? (
          <section className={`relative flex min-h-0 w-full max-w-full flex-1 flex-col items-center justify-center ${isMinimum ? 'gap-1 px-2' : isCompact ? 'gap-1 px-4' : 'px-6'}`}>
            {showGrid && (
              <RefractionGrid className="absolute bottom-4 left-1/2 -z-10 -translate-x-1/2" />
            )}

            <CoverFlow
              albums={albums.length > 0 ? albums : [currentAlbum]}
              activeIndex={albums.length > 0 ? safeIndex : 0}
              flowDragX={flowDragX}
              flowActive={flowActive}
              onSelect={handleCoverFlowSelect}
              viewMode={viewMode}
              layoutMode={layoutMode}
              gridAlbums={gridIndices.map((i) => albums[i]).filter((item): item is AlbumTrack => Boolean(item))}
              activeAlbumId={currentAlbum.id}
              onSelectGrid={(album) => {
                const idx = albums.findIndex((item) => item.id === album.id)
                if (idx >= 0) selectAlbum(idx, true)
              }}
            />

            <div className={`flex shrink-0 flex-col items-center text-center ${isMinimum ? 'mt-1' : 'mt-3'}`}>
              <h2 className={`${isMinimum ? 'text-[17px]' : isCompact ? 'text-[20px]' : 'text-[22px]'} max-w-full truncate px-2 font-bold tracking-tight`}>
                {currentAlbum.title}
              </h2>
              <p className={`${isMinimum ? 'mt-0.5 text-[11px]' : 'mt-1 text-[13px]'} max-w-full truncate px-2 opacity-60`}>
                {currentAlbum.artist} · {currentAlbum.album}
              </p>

              <div className={`flex items-center justify-center ${isMinimum ? 'mt-2 gap-1.5' : 'mt-4 gap-3'}`}>
                <GlassActionButton
                  size={isMinimum ? 'md' : 'lg'}
                  material="tinted"
                  className={accent.buttonBgClass}
                  pendingLabel={t(language, '缓冲中', 'Loading')}
                  successLabel={t(language, '正在播放', 'Playing')}
                  resetAfter={2200}
                  resetKey={`${currentAlbum.id}-${playCount}`}
                  onAction={handlePlayAction}
                >
                  {isMinimum ? t(language, '播放', 'Play') : t(language, '播放此曲', 'Play Track')}
                </GlassActionButton>

                <GlassPopover from="bottom">
                  <GlassPopoverTrigger
                    className={isMinimum ? '!size-8 !px-0' : 'px-5'}
                    aria-label={t(language, '详情', 'Details')}
                    title={t(language, '详情', 'Details')}
                  >
                    <HugeiconsIcon icon={InformationCircleIcon} />
                    {!isMinimum && t(language, '详情', 'Details')}
                  </GlassPopoverTrigger>
                  <GlassPopoverContent over="center">
                    <GlassPopoverTitle>{currentAlbum.title}</GlassPopoverTitle>
                    <GlassPopoverDescription>
                      {currentAlbum.artist} · {currentAlbum.album}（{currentAlbum.year}）
                    </GlassPopoverDescription>
                    <div className="flex flex-col gap-1.5 rounded-2xl bg-current/6 px-3.5 py-2.5 text-xs">
                      <div className="flex items-center justify-between">
                        <span className="opacity-60">{t(language, '母带规格', 'Format')}</span>
                        <span className="font-semibold">{currentAlbum.format}</span>
                      </div>
                      <div className="flex items-center justify-between">
                        <span className="opacity-60">{t(language, '声场渲染', 'Spatial Audio')}</span>
                        <span className="font-semibold">CLAibum {accent.label}</span>
                      </div>
                      <div className="flex items-center justify-between">
                        <span className="opacity-60">{t(language, '歌单序列', 'Track Index')}</span>
                        <span className="font-semibold">
                          {currentAlbum.index} / {currentPlaylist.count}
                        </span>
                      </div>
                    </div>
                    <div className="flex items-center justify-end gap-2">
                      <GlassPopoverClose>{t(language, '关闭', 'Close')}</GlassPopoverClose>
                      <GlassPopoverClose
                        variant="solid"
                        onClick={() => selectAlbum(safeIndex, true)}
                      >
                        {t(language, '立即播放', 'Play Now')}
                      </GlassPopoverClose>
                    </div>
                  </GlassPopoverContent>
                </GlassPopover>

                {!isMinimum && <FeatureGuide
                  lang={language}
                  variant="popover"
                  buttonLabel={t(language, '小教程', 'Guide')}
                  triggerClassName="px-4"
                  title={t(language, '什么是「主页轮盘」？', 'What is Home Cover Flow?')}
                  summary={t(language, '3D 立体专辑选曲与播放主舞台。', '3D album browsing and live playback hub.')}
                  whatItIs={t(
                    language,
                    '主页以 3D Cover Flow 立体方式呈现当前歌单的全部专辑封面，并同步驱动底部播放器进度控制与全界面光晕折射。',
                    'Home presents your active playlist as an interactive 3D Cover Flow stage connected to the bottom player and ambient glass refraction.',
                  )}
                  steps={
                    language === 'en'
                      ? [
                          'Switch playlists from the top-left source dropdown (QQ Music, NetEase, Apple Music, or Local).',
                          'Click adjacent covers or press ← / → to switch albums; press Play Track or Space to play.',
                          'Drag the bottom seek bar directly to jump to any timestamp, or use voice search at top-right.',
                        ]
                      : [
                          '点击左上角歌单菜单切换 QQ 音乐、网易云、Apple Music 或本地歌单。',
                          '点击左右封面或按键盘 ← / → 方向键顺序切歌，点「播放此曲」或按空格即可播控。',
                          '直接拖动底部进度条可精确跳转秒数；右上角支持语音搜索与列表视角切换。',
                        ]
                  }
                  tips={['Space', '← / →', '⌘K']}
                  onOpenFullGuide={() => setNav('guide')}
                />}

                <span className={`${isMinimum ? 'pl-0 text-[10px]' : 'pl-1 text-[12px]'} shrink-0 font-medium tabular-nums opacity-45`}>
                  {currentAlbum.index} / {currentPlaylist.count}
                </span>
              </div>
            </div>
          </section>
        ) : nav === 'library' ? (
          <LibraryView
            lang={language}
            albums={albums}
            totalCount={currentPlaylist.count}
            activeIndex={safeIndex}
            voiceFilter={voiceFilter}
            onClearVoiceFilter={handleClearVoiceFilter}
            onSelectAlbum={selectAlbum}
            onImportMusic={handleImportMusic}
            onLoadDemo={handleLoadDemo}
            onOpenGuide={() => setNav('guide')}
            accent={accent}
            showGrid={showGrid}
          />
        ) : nav === 'vinyl' ? (
          <VinylView
            lang={language}
            album={currentAlbum}
            playing={playing}
            onTogglePlay={handleTogglePlay}
            onOpen3D={handleOpenVinyl3D}
            onOpenGuide={() => setNav('guide')}
            accent={accent}
            showGrid={showGrid}
          />
        ) : nav === 'services' ? (
          <ServicesView
            lang={language}
            services={services}
            onToggleConnection={handleToggleConnection}
            onRefreshService={handleRefreshService}
            onToggleAutoSync={handleToggleAutoSync}
            onOpenGuide={() => setNav('guide')}
            accent={accent}
            showGrid={showGrid}
          />
        ) : nav === 'guide' ? (
          <GuideView
            lang={language}
            accent={accent}
            showGrid={showGrid}
            onNavigate={(target) => setNav(target)}
            onOpenVinyl3D={handleOpenVinyl3D}
            onOpenTheater={() => setImmersive(true)}
            onReplayIgnition={() => {
              if (isNativeHost) postNative({ type: 'replayIgnition' })
              else toast.info(t(language, '请在原生 CLAibum 应用内预览开屏动画', 'Preview splash inside native CLAibum app'))
            }}
          />
        ) : (
          <SettingsView
            lang={language}
            onLanguageChange={(nextLang) => {
              setLanguage(nextLang)
              try { localStorage.setItem('crystal.language', nextLang) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setLanguage', language: nextLang })
              toast.success(nextLang === 'en' ? 'Language switched to English' : '界面已切换为中文')
            }}
            darkMode={darkMode}
            appearanceMode={appearanceMode}
            onAppearanceModeChange={(mode) => {
              setAppearanceMode(mode)
              if (mode !== 'system') setDarkMode(mode === 'dark')
              if (isNativeHost) postNative({ type: 'setAppearanceMode', mode })
            }}
            onDarkModeChange={(v) => {
              setDarkMode(v)
              setAppearanceMode(v ? 'dark' : 'light')
              if (isNativeHost) postNative({ type: 'setAppearance', darkMode: v })
            }}
            showGrid={showGrid}
            onShowGridChange={(v) => {
              setShowGrid(v)
              try { localStorage.setItem('crystal.showGrid', String(v)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'showGrid', value: v })
            }}
            themeAccentKey={themeAccentKey}
            onThemeAccentChange={(k) => {
              setThemeAccentKey(k)
              try { localStorage.setItem('crystal.themeAccentKey', k) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'themeAccentKey', value: k })
            }}
            audioDevices={audioDevices}
            selectedAudioDevice={selectedAudioDevice}
            onOutputDeviceChange={(deviceId) => {
              setSelectedAudioDevice(deviceId)
              if (isNativeHost) postNative({ type: 'setAudioOutputDevice', deviceId })
            }}
            crossfade={crossfade}
            onCrossfadeChange={(sec) => {
              setCrossfade(sec)
              try { localStorage.setItem('crystal.crossfade', String(sec)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setCrossfade', seconds: sec })
            }}
            exclusiveMode={exclusiveMode}
            onExclusiveModeChange={(v) => {
              setExclusiveMode(v)
              try { localStorage.setItem('crystal.exclusiveMode', String(v)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'exclusiveMode', value: v })
            }}
            dynamicAura={dynamicAura}
            onDynamicAuraChange={(v) => {
              setDynamicAura(v)
              try { localStorage.setItem('crystal.dynamicAura', String(v)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'dynamicAura', value: v })
            }}
            preloadLossless={preloadLossless}
            onPreloadLosslessChange={(v) => {
              setPreloadLossless(v)
              try { localStorage.setItem('crystal.preloadLossless', String(v)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'preloadLossless', value: v })
            }}
            onRefreshAudioDevices={() => {
              if (isNativeHost) postNative({ type: 'refreshAudioDevices' })
              else toast.info('已刷新音频输出设备列表')
            }}
            onClearCache={() => {
              if (isNativeHost) postNative({ type: 'clearCache' })
            }}
            cacheLabel={cacheLabel}
            cacheCount={cacheCount}
            ignitionEnabled={ignitionEnabled}
            onIgnitionEnabledChange={(v) => {
              setIgnitionEnabled(v)
              try { localStorage.setItem('crystal.ignitionEnabled', String(v)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'ignitionEnabled', value: v })
            }}
            ignitionSound={ignitionSound}
            onIgnitionSoundChange={(v) => {
              setIgnitionSound(v)
              try { localStorage.setItem('crystal.ignitionSound', String(v)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'ignitionSound', value: v })
            }}
            onReplayIgnition={() => {
              if (isNativeHost) postNative({ type: 'replayIgnition' })
              else toast.info('预览宇宙日出开屏', { description: '请在原生 macOS CRYSTAL 应用内查看实时渲染' })
            }}
            appVersion={appVersion}
            appBuild={appBuild}
            autoCheckUpdates={autoCheckUpdates}
            onAutoCheckUpdatesChange={(v) => {
              setAutoCheckUpdates(v)
              try { localStorage.setItem('crystal.autoCheckUpdates', String(v)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'autoCheckUpdates', value: v })
            }}
            updateChannel={updateChannel}
            onUpdateChannelChange={(ch) => {
              setUpdateChannel(ch)
              try { localStorage.setItem('crystal.updateChannel', ch) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'updateChannel', value: ch })
            }}
            lastUpdateCheck={lastUpdateCheck}
            updateState={updateState}
            onCheckForUpdates={() => {
              if (isNativeHost) {
                postNative({ type: 'checkForUpdates' })
              } else {
                const now = new Date()
                const stamp = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')} ${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}`
                setUpdateState({ status: 'checking', message: t(language, '正在检查更新…', 'Checking for updates…') })
                window.setTimeout(() => {
                  setLastUpdateCheck(stamp)
                  setUpdateState({
                    status: 'upToDate',
                    currentVersion: appVersion,
                    latestVersion: appVersion,
                    lastChecked: stamp,
                    message: `${t(language, '当前已是最新版本', "You're up to date:")} v${appVersion}`,
                  })
                  toast.info(`${t(language, '当前已是最新版本', 'Up to date:')} v${appVersion}`)
                }, 420)
              }
            }}
            onOpenExternalURL={(url) => {
              if (isNativeHost) postNative({ type: 'openExternalURL', url })
              else window.open(url, '_blank', 'noopener,noreferrer')
            }}
            onResetSettings={() => {
              resetAdaptivePreferences()
              setDarkMode(true)
              setShowGrid(true)
              setThemeAccentKey('violet')
              setSelectedAudioDevice('')
              setCrossfade(0)
              setExclusiveMode(false)
              setDynamicAura(true)
              setPreloadLossless(true)
              setIgnitionEnabled(true)
              setIgnitionSound(true)
              setAutoCheckUpdates(true)
              setUpdateChannel('stable')
              try {
                for (const key of [
                  'crystal.showGrid', 'crystal.themeAccentKey', 'crystal.crossfade',
                  'crystal.exclusiveMode', 'crystal.dynamicAura', 'crystal.preloadLossless',
                  'crystal.ignitionEnabled', 'crystal.ignitionSound',
                  'crystal.autoCheckUpdates', 'crystal.updateChannel',
                ]) {
                  localStorage.removeItem(key)
                }
              } catch { /* ignore */ }
              if (isNativeHost) {
                postNative({ type: 'setAppearance', darkMode: true })
                postNative({ type: 'resetSettings' })
              }
            }}
            onOpenGuide={() => setNav('guide')}
            accent={accent}
          />
        )}

        {/* Bottom Floating Player Dock (Concentric: 30px outer = 18px inner thumb + 12px horizontal padding) */}
        <footer className="relative z-10 px-8 pt-2 pb-[46px]">
          {!immersive && nav === 'home' && (
            <div className="relative z-20 mx-auto mb-2 flex max-w-[1080px] justify-end pr-4">
              <div
                className="liquid-spring relative flex h-9 w-[148px] select-none items-center rounded-full border border-white/20 bg-white/[0.08] p-1 shadow-[inset_0_1px_0_rgba(255,255,255,0.35),0_10px_26px_rgba(0,0,0,0.38)] backdrop-blur-2xl"
                title={t(language, '每次切换到网格会随机抽取 15 张专辑', 'Grid mode randomly samples 15 of 484 albums')}
              >
                <span
                  className="pointer-events-none absolute top-1 bottom-1 left-1 w-[calc(50%-4px)] rounded-full bg-gradient-to-b from-white/35 to-white/[0.12] shadow-[inset_0_1px_0_rgba(255,255,255,0.55),0_4px_14px_rgba(139,92,246,0.35)] transition-transform duration-500 [transition-timing-function:cubic-bezier(.34,1.56,.64,1)]"
                  style={{ transform: viewMode === 'grid' ? 'translateX(calc(100% + 4px))' : 'translateX(0)' }}
                />
                <button
                  type="button"
                  onClick={() => { setNav('home'); setViewMode('coverflow') }}
                  className="relative z-10 flex h-full flex-1 items-center justify-center gap-1 rounded-full text-[11px] font-semibold tracking-wide opacity-90"
                >
                  <HugeiconsIcon icon={ListViewIcon} className="size-3.5" />
                  {t(language, '封面', 'Flow')}
                </button>
                <button
                  type="button"
                  onClick={() => {
                    setNav('home')
                    rollGridSelection()
                    setViewMode('grid')
                    toast(t(language, '已随机换一批专辑', 'New random albums'), { description: t(language, '来自 484 首曲库 · 每次切换都会换一组', 'Sampled from 484 tracks · reshuffled on every switch') })
                  }}
                  className="relative z-10 flex h-full flex-1 items-center justify-center gap-1 rounded-full text-[11px] font-semibold tracking-wide opacity-90"
                >
                  <HugeiconsIcon icon={GridViewIcon} className="size-3.5" />
                  {t(language, '随机', 'Random')}
                </button>
              </div>
            </div>
          )}

          {showGrid && (
            <RefractionGrid className="absolute inset-x-0 bottom-2 -z-10 mx-auto justify-center" />
          )}

          <div
            className={`mx-auto max-w-[1080px] border ${
              isMinimum
                ? 'flex flex-col gap-1.5 rounded-[22px] px-2.5 py-2'
                : isCompact
                  ? 'flex items-center justify-between gap-4 rounded-[26px] px-3 py-2'
                  : 'flex items-center justify-between gap-6 rounded-[30px] px-3 py-2.5'
            } ${
              darkMode
                ? 'border-white/12 bg-[#0e101c]/75 shadow-[0_18px_48px_rgba(0,0,0,0.65)]'
                : 'border-black/10 bg-white/70 shadow-[0_18px_40px_rgba(15,23,42,0.12)]'
            }`}
          >
            {isMinimum ? (
              <>
                <div className="flex min-w-0 items-center gap-2">
                  <TransportTrackSummary album={currentAlbum} statusMessage={statusMessage} compact />
                  <div className="shrink-0">
                    <TransportControls
                      playing={playing}
                      shuffle={shuffle}
                      repeat={repeat}
                      onTogglePlay={handleTogglePlay}
                      onPrev={handlePrev}
                      onNext={handleNext}
                      onToggleShuffle={() => {
                        const next = !shuffle
                        setShuffle(next)
                        if (isNativeHost) postNative({ type: 'setShuffle', value: next })
                      }}
                      onToggleRepeat={() => {
                        const next = !repeat
                        setRepeat(next)
                        if (isNativeHost) postNative({ type: 'setRepeat', value: next })
                      }}
                    />
                  </div>
                </div>
                <div className="flex min-w-0 items-center gap-1">
                  <div className="min-w-0 flex-1">
                    <PlaybackSeekBar baseDurationSec={currentAlbum.durationSec} accentHex={accent.hex} />
                  </div>
                  <TransportVolumePopover
                    volume={volume}
                    accentHex={accent.hex}
                    onChange={(v) => {
                      setVolume(v)
                      if (isNativeHost) postNative({ type: 'setVolume', value: v / 100 })
                    }}
                  />
                  <TransportMoreMenu
                    onLyrics={() => setImmersive(true)}
                    onQueue={() => setNav('library')}
                    onSpatial={() => setNav('vinyl')}
                    onImmersive={() => setImmersive((v) => !v)}
                  />
                </div>
              </>
            ) : (
              <>
                <TransportTrackSummary album={currentAlbum} statusMessage={statusMessage} compact={false} />

                <div className={`flex shrink-0 flex-col items-center gap-1.5 ${isCompact ? 'w-[340px]' : 'w-[420px]'}`}>
                  <TransportControls
                    playing={playing}
                    shuffle={shuffle}
                    repeat={repeat}
                    onTogglePlay={handleTogglePlay}
                    onPrev={handlePrev}
                    onNext={handleNext}
                    onToggleShuffle={() => {
                      const next = !shuffle
                      setShuffle(next)
                      if (isNativeHost) postNative({ type: 'setShuffle', value: next })
                    }}
                    onToggleRepeat={() => {
                      const next = !repeat
                      setRepeat(next)
                      if (isNativeHost) postNative({ type: 'setRepeat', value: next })
                    }}
                  />
                  <PlaybackSeekBar baseDurationSec={currentAlbum.durationSec} accentHex={accent.hex} />
                </div>

                <div className={`flex items-center justify-end ${isCompact ? 'shrink-0 gap-2' : 'flex-1 gap-3'}`}>
                  <div className={`flex items-center ${isCompact ? 'w-24 gap-1.5' : 'w-32 gap-2'}`}>
                    <HugeiconsIcon icon={VolumeHighIcon} className="size-4 shrink-0 opacity-70" />
                    <div className="min-w-0 flex-1">
                      <RangeSlider
                        label=""
                        showValue={false}
                        size="sm"
                        min={0}
                        max={100}
                        value={volume}
                        onChange={(v) => {
                          setVolume(v)
                          if (isNativeHost) postNative({ type: 'setVolume', value: v / 100 })
                        }}
                        color={accent.hex}
                      />
                    </div>
                  </div>

                  <GlassButtonGroup size="md" material="clear" aria-label="播放器扩展工具">
                    <GlassButtonGroupItem
                      aria-label="歌词与展厅"
                      className="!size-8 px-0"
                      onClick={() => setImmersive(true)}
                    >
                      <HugeiconsIcon icon={Message01Icon} />
                    </GlassButtonGroupItem>
                    <GlassButtonGroupItem
                      aria-label="播放队列"
                      className="!size-8 px-0"
                      onClick={() => setNav('library')}
                    >
                      <HugeiconsIcon icon={Queue01Icon} />
                    </GlassButtonGroupItem>
                    <GlassButtonGroupItem
                      aria-label="空间音效"
                      className="!size-8 px-0"
                      onClick={() => setNav('vinyl')}
                    >
                      <HugeiconsIcon icon={HeadphonesIcon} />
                    </GlassButtonGroupItem>
                    <GlassButtonGroupItem
                      aria-label="沉浸全屏"
                      className="!size-8 px-0"
                      onClick={() => setImmersive((v) => !v)}
                    >
                      <HugeiconsIcon icon={SparklesIcon} />
                    </GlassButtonGroupItem>
                  </GlassButtonGroup>
                </div>
              </>
            )}
          </div>
        </footer>
      </main>

      <GlassToaster
        title={t(language, 'CLAibum 通知', 'CLAibum')}
        labels={{ less: t(language, '收起', 'Less'), clear: t(language, '清空', 'Clear') }}
        side="top"
        align="end"
      />
    </div>
  )
}

export default App
