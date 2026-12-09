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
} from 'react'

import { AlbumArtwork, CoverFlow } from '@/components/CoverFlow'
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
import {
  isNativeHost,
  postNative,
  subscribeNativeSync,
  type NativeAudioDevice,
  type NativeTrackPayload,
} from '@/lib/nativeBridge'
import { LibraryView } from '@/views/LibraryView'
import { ServicesView } from '@/views/ServicesView'
import { SettingsView } from '@/views/SettingsView'
import { TheaterView } from '@/views/TheaterView'
import { VinylView } from '@/views/VinylView'

type ViewKey = 'home' | 'library' | 'vinyl' | 'services' | 'settings' | 'theater'
type NavKey = 'home' | 'library' | 'vinyl' | 'services' | 'settings'

const NAV_ITEMS: { key: Exclude<NavKey, 'settings'>; label: string; icon: typeof Home01Icon }[] = [
  { key: 'home', label: '主页', icon: Home01Icon },
  { key: 'library', label: '资料库', icon: LibraryIcon },
  { key: 'vinyl', label: '黑胶', icon: CdIcon },
  { key: 'services', label: '音乐服务', icon: GridViewIcon },
]

const NAV_ORDER: NavKey[] = ['home', 'library', 'vinyl', 'services', 'settings']

const PAGE_TITLES: Record<NavKey, string> = {
  home: '主页',
  library: '资料库',
  vinyl: '晶盘展台',
  services: '音乐服务',
  settings: '设置',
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
  return (
    <div className="w-full px-2">
      <RangeSlider
        label=""
        showValue={false}
        size="sm"
        min={0}
        max={effDur}
        value={Math.min(progressSec, effDur)}
        onChange={(sec) => {
          setProgressSnapshot({ progressSec: sec })
          if (isNativeHost) postNative({ type: 'seek', seconds: sec })
        }}
        color={accentHex}
      />
    </div>
  )
}

const EMPTY_TRACK: AlbumTrack = {
  ...ALBUMS[0],
  id: '__empty__',
  index: 0,
  title: '歌单同步中或暂无曲目',
  artist: 'CRYSTAL',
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
  const [nav, setNav] = useState<NavKey>(initial.nav)
  const [immersive, setImmersive] = useState(initial.immersive)
  const [playlists, setPlaylists] = useState<PlaylistOption[]>(PLAYLIST_OPTIONS)
  const [playlist, setPlaylist] = useState<string | null>('local')
  const [albums, setAlbums] = useState<AlbumTrack[]>(ALBUMS)
  const [activeIndex, setActiveIndex] = useState(0)
  const [services, setServices] = useState<MusicServiceItem[]>(INITIAL_SERVICES)
  const [viewMode, setViewMode] = useState<'coverflow' | 'grid'>('coverflow')
  const [darkMode, setDarkMode] = useState(true)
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

  const lastSyncedTrackIdRef = useRef<string | undefined>(undefined)
  const lastStatusToastRef = useRef<string | null>(null)
  const searchContainerRef = useRef<HTMLDivElement | null>(null)

  const safeIndex = Math.min(Math.max(0, activeIndex), Math.max(0, albums.length - 1))
  const currentAlbum =
    albums[safeIndex] ?? albums[0] ?? (hasRealSource ? EMPTY_TRACK : ALBUMS[0])
  const currentPlaylist =
    playlists.find((p) => p.value === playlist) ?? playlists[0] ?? PLAYLIST_OPTIONS[0]
  const accent = THEME_ACCENTS[themeAccentKey]

  useEffect(() => {
    document.documentElement.classList.toggle('dark', darkMode)
  }, [darkMode])

  // Subscribe to native macOS WKWebView state snapshots, lightweight ticks, & menu commands
  useEffect(() => {
    const unsub = subscribeNativeSync(
      (payload) => {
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
            setAlbums(payload.hasRealTracks ? [] : ALBUMS)
          }
        } else if (payload.activeTrackId && lastSyncedTrackIdRef.current !== payload.activeTrackId) {
          setAlbums((cur) => {
            const foundIdx = cur.findIndex((t) => t.id === payload.activeTrackId)
            if (foundIdx >= 0) setActiveIndex(foundIdx)
            return cur
          })
        }
        if (payload.activeTrackId) {
          lastSyncedTrackIdRef.current = payload.activeTrackId
        }
        if (payload.playing !== undefined) setPlaying(payload.playing)
        if (payload.progressSec !== undefined || payload.durationSec !== undefined) {
          setProgressSnapshot({
            progressSec: payload.progressSec,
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
        if (payload.cacheCount !== undefined) setCacheCount(payload.cacheCount)
        if (payload.cacheLabel !== undefined) setCacheLabel(payload.cacheLabel)
        if (payload.audioDevices) setAudioDevices(payload.audioDevices)
        if (payload.selectedAudioDevice !== undefined) setSelectedAudioDevice(payload.selectedAudioDevice)
        if (payload.crossfade !== undefined) setCrossfade(payload.crossfade)
        if (payload.dynamicAura !== undefined) setDynamicAura(payload.dynamicAura)
        if (payload.exclusiveMode !== undefined) setExclusiveMode(payload.exclusiveMode)
        if (payload.preloadLossless !== undefined) setPreloadLossless(payload.preloadLossless)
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
          setProgressSnapshot({
            progressSec: tick.progressSec,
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
          setAlbums((cur) => {
            const foundIdx = cur.findIndex((t) => t.id === tick.activeTrackId)
            if (foundIdx >= 0) setActiveIndex(foundIdx)
            return cur
          })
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
    )

    postNative({ type: 'ready' })
    return unsub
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
        if (isNativeHost) postNative({ type: 'togglePlay' })
        else setPlaying((v) => !v)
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
      if (e.key === 'Escape' && immersive) setImmersive(false)
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [immersive, safeIndex, albums.length])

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
      selectAlbum(idx, false)
    },
    [selectAlbum],
  )

  const handleTogglePlay = useCallback(() => {
    if (isNativeHost) {
      postNative({ type: 'togglePlay' })
    } else {
      setPlaying((v) => !v)
    }
  }, [])

  const handlePrev = useCallback(() => {
    if (isNativeHost) {
      postNative({ type: 'prev' })
    } else if (albums.length > 0) {
      selectAlbum((safeIndex - 1 + albums.length) % albums.length)
    }
  }, [albums.length, safeIndex, selectAlbum])

  const handleNext = useCallback(() => {
    if (isNativeHost) {
      postNative({ type: 'next' })
    } else if (albums.length > 0) {
      selectAlbum((safeIndex + 1) % albums.length)
    }
  }, [albums.length, safeIndex, selectAlbum])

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

  const handleClearVoiceFilter = useCallback(() => setVoiceFilter(''), [])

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
        label: '专辑',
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
        label: '曲目',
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
        label: '歌手',
        icon: <HugeiconsIcon icon={UserIcon} />,
        items: albums.slice(0, 60).map((a, i) => ({
          value: String(i),
          label: a.artist,
          description: a.title,
          keywords: [a.album, a.title],
        })),
      },
    ],
    [albums],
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
    toast.success(`正在播放 ${currentAlbum.title}`, {
      description: `${currentAlbum.artist} · ${currentAlbum.format}`,
      action: {
        label: '暂停',
        onAction: () => handleTogglePlay(),
      },
    })
  }

  return (
    <div
      className={`relative grid h-dvh w-screen overflow-hidden transition-colors duration-500 ${
        immersive ? 'grid-cols-[minmax(0,1fr)]' : 'grid-cols-[224px_minmax(0,1fr)]'
      } ${darkMode ? 'bg-[#080912] text-white' : 'bg-[#eef0f8] text-neutral-900'}`}
    >
      {/* Real DOM multi-layer lighting backdrop matching CRYSTAL's violet-indigo logo & active album */}
      <div aria-hidden className="pointer-events-none absolute inset-0 overflow-hidden">
        <div
          className="absolute -top-44 right-12 h-[540px] w-[760px] rounded-full transition-all duration-700"
          style={{
            background: darkMode
              ? `radial-gradient(ellipse at center, ${
                  dynamicAura && themeAccentKey === 'violet' ? currentAlbum.glowRgba : accent.primaryAura
                } 0%, rgba(93, 69, 219, 0.22) 44%, transparent 72%)`
              : `radial-gradient(ellipse at center, rgba(139, 92, 246, 0.34) 0%, rgba(56, 189, 248, 0.16) 46%, transparent 74%)`,
          }}
        />
        <div
          className="absolute -top-36 left-44 h-[440px] w-[560px] rounded-full transition-all duration-700"
          style={{
            background: darkMode
              ? `radial-gradient(ellipse at center, ${accent.secondaryAura} 0%, rgba(52, 29, 132, 0.18) 46%, transparent 72%)`
              : `radial-gradient(ellipse at center, rgba(99, 102, 241, 0.24) 0%, transparent 70%)`,
          }}
        />
        <div
          className="absolute bottom-[-120px] left-1/2 h-[420px] w-[960px] -translate-x-1/2 rounded-full transition-all duration-700"
          style={{
            background: darkMode
              ? `radial-gradient(ellipse at center, ${accent.horizonAura} 0%, rgba(56, 189, 248, 0.16) 48%, transparent 74%)`
              : `radial-gradient(ellipse at center, rgba(124, 58, 237, 0.24) 0%, rgba(56, 189, 248, 0.14) 50%, transparent 74%)`,
          }}
        />
      </div>

      {/* Left Sidebar: Plain panel per liquid-glass skill rules (glass belongs on controls) */}
      {!immersive && (
        <aside
          onMouseDown={handleDragRegionMouseDown}
          className={`relative z-10 flex min-h-0 flex-col justify-between border-r px-3 pt-4 pb-5 ${
            darkMode
              ? 'border-white/8 bg-[#0b0d17]/88 text-white'
              : 'border-black/8 bg-white/75 text-neutral-900'
          }`}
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

            <div className="mb-6 flex items-center gap-3 px-1.5">
              <img
                src="./crystal-logo.png"
                alt="CRYSTAL Logo"
                className="size-9 rounded-[10px] object-contain"
              />
              <div className="flex flex-col">
                <span className="text-[14px] font-bold tracking-[0.16em]">CRYSTAL</span>
                <span className="text-[10px] tracking-[0.12em] opacity-45">LIQUID AUDIO</span>
              </div>
            </div>

            {/* Concentric nav pill radii (14px + 12px sidebar padding = 26px outer macOS window curvature) */}
            <nav aria-label="主导航" className="flex flex-col gap-1">
              {NAV_ITEMS.map((item) => {
                const active = nav === item.key
                return (
                  <button
                    key={item.key}
                    type="button"
                    onClick={() => setNav(item.key)}
                    className={`relative flex h-10 cursor-pointer items-center gap-3 rounded-[14px] px-3 text-[14px] font-medium transition-colors outline-none focus-visible:ring-2 focus-visible:ring-violet-400 ${
                      active
                        ? darkMode
                          ? 'bg-violet-500/18 text-white'
                          : 'bg-violet-600/12 text-violet-950'
                        : 'opacity-65 hover:bg-current/6 hover:opacity-100'
                    }`}
                  >
                    {active && (
                      <span
                        aria-hidden
                        className="absolute top-2.5 bottom-2.5 left-0 w-1 rounded-r-full"
                        style={{ backgroundColor: accent.hex }}
                      />
                    )}
                    <HugeiconsIcon icon={item.icon} className="size-4 shrink-0" />
                    <span>{item.label}</span>
                  </button>
                )
              })}
            </nav>
          </div>

          <div className="flex flex-col gap-1">
            <button
              type="button"
              onClick={() => setImmersive(true)}
              className="flex h-10 cursor-pointer items-center justify-between rounded-[14px] px-3 text-[13px] opacity-65 transition-colors hover:bg-current/6 hover:opacity-100"
            >
              <span className="flex items-center gap-3">
                <HugeiconsIcon icon={MaximizeScreenIcon} className="size-4 shrink-0" />
                <span>沉浸展厅</span>
              </span>
              <span className="text-[11px] opacity-45">⌘⇧F</span>
            </button>
            <button
              type="button"
              onClick={() => setNav('settings')}
              className={`relative flex h-10 cursor-pointer items-center justify-between rounded-[14px] px-3 text-[13px] transition-colors ${
                nav === 'settings'
                  ? darkMode
                    ? 'bg-violet-500/18 text-white opacity-100'
                    : 'bg-violet-600/12 text-violet-950 opacity-100'
                  : 'opacity-65 hover:bg-current/6 hover:opacity-100'
              }`}
            >
              {nav === 'settings' && (
                <span
                  aria-hidden
                  className="absolute top-2.5 bottom-2.5 left-0 w-1 rounded-r-full"
                  style={{ backgroundColor: accent.hex }}
                />
              )}
              <span className="flex items-center gap-3">
                <HugeiconsIcon icon={Settings01Icon} className="size-4 shrink-0" />
                <span>设置</span>
              </span>
              <span className="text-[11px] opacity-45">⌘,</span>
            </button>
          </div>
        </aside>
      )}

      {/* Main Content Area */}
      <main className="relative z-10 grid min-h-0 grid-rows-[auto_minmax(0,1fr)_auto]">
        {!immersive && showGrid && (
          <RefractionGrid className="absolute top-2 left-1/2 -z-10 -translate-x-1/2" />
        )}

        {/* Top Bar (draggable on empty background in native macOS app) */}
        {!immersive ? (
          <header
            onMouseDown={handleDragRegionMouseDown}
            className="relative z-20 flex items-center justify-between gap-4 px-8 pt-6 pb-3"
          >
            <div className="flex items-center gap-4">
              <h1 className="text-[24px] font-bold tracking-tight">
                {PAGE_TITLES[nav]}
              </h1>
              <GlassSelect
                label={<span className="sr-only">音源歌单</span>}
                placeholder="选择音源歌单"
                value={playlist}
                onValueChange={(next) => {
                  setPlaylist(next)
                  if (isNativeHost && next) {
                    postNative({ type: 'selectPlaylist', playlistId: next })
                  }
                  const found = playlists.find((p) => p.value === next)
                  if (found) toast(`已切换歌单：${found.label}`)
                }}
                options={playlists.map((p) => ({ value: p.value, label: p.label }))}
                className="w-60 !gap-0"
              />
            </div>

            <div className="flex items-center gap-2.5">
              <div ref={searchContainerRef}>
                <GlassSearch
                  label="搜索专辑与曲目"
                  placeholder="搜索，或按麦克风说话"
                  layers={searchLayers}
                  layersAfter={1600}
                  className="w-72"
                  onAction={(item) => {
                    const idx = Number(item.value)
                    if (!Number.isNaN(idx) && albums[idx]) {
                      selectAlbum(idx, true)
                      setNav('home')
                      toast.success(`已定位：${albums[idx].title}`)
                    }
                  }}
                />
              </div>

              <GlassButtonGroup size="lg" material="clear" aria-label="视图与语音工具">
                <GlassButtonGroupItem
                  aria-label="语音检索"
                  onClick={() => {
                    if (isNativeHost) {
                      postNative({ type: 'toggleVoice' })
                    } else {
                      toast.info('语音指令就绪', { description: '请说出专辑或艺人名称' })
                    }
                  }}
                >
                  <HugeiconsIcon icon={Mic01Icon} />
                </GlassButtonGroupItem>
                <GlassButtonGroupSeparator />
                <GlassButtonGroupItem
                  aria-label={viewMode === 'coverflow' ? '切换到网格视图' : '切换到 Cover Flow'}
                  onClick={() => {
                    setNav('home')
                    setViewMode((m) => (m === 'coverflow' ? 'grid' : 'coverflow'))
                  }}
                >
                  <HugeiconsIcon icon={viewMode === 'coverflow' ? GridViewIcon : ListViewIcon} />
                </GlassButtonGroupItem>
                <GlassButtonGroupItem
                  aria-label="快捷键提示"
                  onClick={() => toast('快捷键', { description: '← / → 切换专辑 · ⌘[ / ⌘] 翻页 · Space 播放 · ⌘⇧F 沉浸展厅' })}
                >
                  <HugeiconsIcon icon={CommandIcon} />
                </GlassButtonGroupItem>
              </GlassButtonGroup>

              <div className="flex items-center pl-1">
                <Switch
                  label=""
                  size="md"
                  color={accent.hex}
                  checked={darkMode}
                  onChange={(v) => {
                    setDarkMode(v)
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
            album={currentAlbum}
            playing={playing}
            lyricIndex={lyricIndex}
            onTogglePlay={handleTogglePlay}
            onPrev={handlePrev}
            onNext={handleNext}
            onExit={() => setImmersive(false)}
            accent={accent}
            showGrid={showGrid}
          />
        ) : nav === 'home' ? (
          <section className="relative flex min-h-0 flex-col items-center justify-center px-6">
            {showGrid && (
              <RefractionGrid className="absolute bottom-4 left-1/2 -z-10 -translate-x-1/2" />
            )}

            <CoverFlow
              albums={albums.length > 0 ? albums : [currentAlbum]}
              activeIndex={albums.length > 0 ? safeIndex : 0}
              onSelect={handleCoverFlowSelect}
              viewMode={viewMode}
            />

            <div className="mt-3 flex flex-col items-center text-center">
              <h2 className="text-[22px] font-bold tracking-tight">
                {currentAlbum.title}
              </h2>
              <p className="mt-1 text-[13px] opacity-60">
                {currentAlbum.artist} · {currentAlbum.album}
              </p>

              <div className="mt-4 flex items-center justify-center gap-3">
                <GlassActionButton
                  size="lg"
                  material="tinted"
                  className={accent.buttonBgClass}
                  pendingLabel="缓冲中"
                  successLabel="正在播放"
                  resetAfter={2200}
                  resetKey={`${currentAlbum.id}-${playCount}`}
                  onAction={handlePlayAction}
                >
                  播放此曲
                </GlassActionButton>

                <GlassPopover from="bottom">
                  <GlassPopoverTrigger className="px-5">
                    <HugeiconsIcon icon={InformationCircleIcon} />
                    详情
                  </GlassPopoverTrigger>
                  <GlassPopoverContent over="center">
                    <GlassPopoverTitle>{currentAlbum.title}</GlassPopoverTitle>
                    <GlassPopoverDescription>
                      {currentAlbum.artist} · {currentAlbum.album}（{currentAlbum.year}）
                    </GlassPopoverDescription>
                    <div className="flex flex-col gap-1.5 rounded-2xl bg-current/6 px-3.5 py-2.5 text-xs">
                      <div className="flex items-center justify-between">
                        <span className="opacity-60">母带规格</span>
                        <span className="font-semibold">{currentAlbum.format}</span>
                      </div>
                      <div className="flex items-center justify-between">
                        <span className="opacity-60">声场渲染</span>
                        <span className="font-semibold">CRYSTAL {accent.label}</span>
                      </div>
                      <div className="flex items-center justify-between">
                        <span className="opacity-60">歌单序列</span>
                        <span className="font-semibold">
                          第 {currentAlbum.index} / {currentPlaylist.count} 首
                        </span>
                      </div>
                    </div>
                    <div className="flex items-center justify-end gap-2">
                      <GlassPopoverClose>关闭</GlassPopoverClose>
                      <GlassPopoverClose
                        variant="solid"
                        onClick={() => selectAlbum(safeIndex, true)}
                      >
                        立即播放
                      </GlassPopoverClose>
                    </div>
                  </GlassPopoverContent>
                </GlassPopover>

                <span className="pl-1 text-[12px] font-medium tabular-nums opacity-45">
                  {currentAlbum.index} / {currentPlaylist.count}
                </span>
              </div>
            </div>
          </section>
        ) : nav === 'library' ? (
          <LibraryView
            albums={albums}
            totalCount={currentPlaylist.count}
            activeIndex={safeIndex}
            voiceFilter={voiceFilter}
            onClearVoiceFilter={handleClearVoiceFilter}
            onSelectAlbum={selectAlbum}
            onImportMusic={handleImportMusic}
            onLoadDemo={handleLoadDemo}
            accent={accent}
            showGrid={showGrid}
          />
        ) : nav === 'vinyl' ? (
          <VinylView
            album={currentAlbum}
            playing={playing}
            onTogglePlay={handleTogglePlay}
            accent={accent}
            showGrid={showGrid}
          />
        ) : nav === 'services' ? (
          <ServicesView
            services={services}
            onToggleConnection={handleToggleConnection}
            onRefreshService={handleRefreshService}
            onToggleAutoSync={handleToggleAutoSync}
            accent={accent}
            showGrid={showGrid}
          />
        ) : (
          <SettingsView
            darkMode={darkMode}
            onDarkModeChange={(v) => {
              setDarkMode(v)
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
            onClearCache={() => {
              if (isNativeHost) postNative({ type: 'clearCache' })
            }}
            cacheLabel={cacheLabel}
            cacheCount={cacheCount}
            accent={accent}
          />
        )}

        {/* Bottom Floating Player Dock (Concentric: 30px outer = 18px inner thumb + 12px horizontal padding) */}
        <footer className="relative z-10 px-8 pt-2 pb-5">
          {showGrid && (
            <RefractionGrid className="absolute inset-x-0 bottom-2 -z-10 mx-auto justify-center" />
          )}

          <div
            className={`mx-auto flex max-w-[1080px] items-center justify-between gap-6 rounded-[30px] border px-3 py-2.5 ${
              darkMode
                ? 'border-white/12 bg-[#0e101c]/75 shadow-[0_18px_48px_rgba(0,0,0,0.65)]'
                : 'border-black/10 bg-white/70 shadow-[0_18px_40px_rgba(15,23,42,0.12)]'
            }`}
          >
            <div className="flex min-w-0 flex-1 items-center gap-3">
              <div className="relative size-11 shrink-0 overflow-hidden rounded-[18px] border border-white/20 bg-violet-950/60">
                {currentAlbum.artworkUrl ? (
                  <AlbumArtwork
                    kind={currentAlbum.artworkKind}
                    title={currentAlbum.title}
                    artworkUrl={currentAlbum.artworkUrl}
                  />
                ) : (
                  <img src="./crystal-logo.png" alt="" className="size-full object-cover" />
                )}
              </div>
              <div className="min-w-0">
                <p className="truncate text-[13px] font-semibold">{currentAlbum.title}</p>
                <PlaybackClockLine
                  artist={currentAlbum.artist}
                  statusMessage={statusMessage}
                  baseDurationSec={currentAlbum.durationSec}
                />
              </div>
            </div>

            <div className="flex w-[420px] shrink-0 flex-col items-center gap-1.5">
              <GlassButtonGroup size="md" material="clear" aria-label="播放控制">
                <GlassButtonGroupItem
                  aria-label="随机播放"
                  aria-pressed={shuffle}
                  className={`px-0 ${shuffle ? 'text-violet-400' : ''}`}
                  onClick={() => {
                    const next = !shuffle
                    setShuffle(next)
                    if (isNativeHost) postNative({ type: 'setShuffle', value: next })
                  }}
                >
                  <HugeiconsIcon icon={ShuffleIcon} />
                </GlassButtonGroupItem>
                <GlassButtonGroupItem
                  aria-label="上一首"
                  className="px-0"
                  onClick={handlePrev}
                >
                  <HugeiconsIcon icon={PreviousIcon} />
                </GlassButtonGroupItem>
                <GlassButtonGroupItem
                  aria-label={playing ? '暂停' : '播放'}
                  className="px-0"
                  onClick={handleTogglePlay}
                >
                  <HugeiconsIcon icon={playing ? PauseIcon : PlayIcon} />
                </GlassButtonGroupItem>
                <GlassButtonGroupItem
                  aria-label="下一首"
                  className="px-0"
                  onClick={handleNext}
                >
                  <HugeiconsIcon icon={NextIcon} />
                </GlassButtonGroupItem>
                <GlassButtonGroupItem
                  aria-label="循环播放"
                  aria-pressed={repeat}
                  className={`px-0 ${repeat ? 'text-violet-400' : ''}`}
                  onClick={() => {
                    const next = !repeat
                    setRepeat(next)
                    if (isNativeHost) postNative({ type: 'setRepeat', value: next })
                  }}
                >
                  <HugeiconsIcon icon={RepeatIcon} />
                </GlassButtonGroupItem>
              </GlassButtonGroup>

              <PlaybackSeekBar
                baseDurationSec={currentAlbum.durationSec}
                accentHex={accent.hex}
              />
            </div>

            <div className="flex flex-1 items-center justify-end gap-3">
              <div className="flex w-32 items-center gap-2">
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
                  className="px-0"
                  onClick={() => setImmersive(true)}
                >
                  <HugeiconsIcon icon={Message01Icon} />
                </GlassButtonGroupItem>
                <GlassButtonGroupItem
                  aria-label="播放队列"
                  className="px-0"
                  onClick={() => setNav('library')}
                >
                  <HugeiconsIcon icon={Queue01Icon} />
                </GlassButtonGroupItem>
                <GlassButtonGroupItem
                  aria-label="空间音效"
                  className="px-0"
                  onClick={() => setNav('vinyl')}
                >
                  <HugeiconsIcon icon={HeadphonesIcon} />
                </GlassButtonGroupItem>
                <GlassButtonGroupItem
                  aria-label="沉浸全屏"
                  className="px-0"
                  onClick={() => setImmersive((v) => !v)}
                >
                  <HugeiconsIcon icon={SparklesIcon} />
                </GlassButtonGroupItem>
              </GlassButtonGroup>
            </div>
          </div>
        </footer>
      </main>

      <GlassToaster
        title="CRYSTAL 通知"
        labels={{ less: '收起', clear: '清空' }}
        side="top"
        align="end"
      />
    </div>
  )
}

export default App
