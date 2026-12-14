import { HugeiconsIcon } from '@hugeicons/react'
import {
  Album02Icon,
  HeartAddIcon, Tick02Icon, ArrowLeft01Icon, ArrowRight01Icon,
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

import { AmbientParticles, type ParticleStyle } from '@/components/AmbientParticles'
import { SeasonalDockCap, SeasonalOverlay } from '@/components/SeasonalOverlay'
import { AlbumArtwork, CoverFlow } from '@/components/CoverFlow'
import {
  DEFAULT_WINTER_ELEMENTS,
  SEASONAL_EDITIONS,
  claimEligibleSeasonalEditions,
  getActiveEventSeason,
  loadSavedSeasonalConfig,
  loadSeasonalOwnership,
  persistSeasonalAccumulation,
  persistSeasonalAutoSwitch,
  persistSeasonalDensity,
  persistSeasonalEdition,
  persistSeasonalSceneDensity,
  persistSeasonalSceneEnabled,
  persistSeasonalSpeed,
  persistWinterElements,
  type SeasonalAutoSwitchMode,
  type SeasonalEditionId,
  type SeasonalOwnershipMap,
  type SeasonalSceneDensity,
  type UnlockableSeasonId,
  type WinterSceneElements,
} from '@/lib/seasonal'
import { RefractionGrid } from '@/components/RefractionGrid'
import {
  SpotlightTour,
  isTourCompleted,
  resetAllTours,
  type TourScope,
} from '@/components/SpotlightTour'
import {
  GlassButton,
  GlassButtonGroup,
  GlassButtonGroupItem,
  GlassButtonGroupSeparator,
} from '@/components/liquid-glass'
import { RangeSlider } from '@/components/liquid-glass/controls/RangeSlider'
import { LuminousThemeToggle } from '@/components/LuminousThemeToggle'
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
import {
  DEFAULT_GLASS_CONFIG,
  applyUnifiedGlassCssVars,
  type GlassMaterialConfig,
} from '@/lib/glass-theme'
import { resetAdaptivePreferences, useAdaptiveLayout } from '@/lib/adaptive-layout'
import {
  isNativeHost,
  postNative,
  subscribeNativeSync,
  type NativeAudioDevice,
  type IslandDisplays,
  type LyricCue,
  type NativeTrackPayload,
  type NativeUpdateState,
  type NativeVoiceState,
} from '@/lib/nativeBridge'
import { SoundLabSheet, EQ_PRESETS } from '@/components/SoundLabSheet'
import { MoodRadioSheet, type MoodRadioId, type MoodRadioPreset } from '@/components/MoodRadioSheet'
import { ListeningInsightsModal, EMPTY_STATS, type ListeningStatsStore } from '@/components/ListeningInsightsModal'
import { GuideView } from '@/views/GuideView'
import { LibraryView } from '@/views/LibraryView'
import { ServicesView } from '@/views/ServicesView'
import {
  SettingsView,
  type BgPresetId,
  type CoverSpacingMode,
  type CoverTiltMode,
  type DefaultHomeViewMode,
  type IgnitionModeId,
  type IgnitionSpeedId,
  type IgnitionThemeId,
  type LegacyPerfMode,
  type SettingsCategoryId,
  type StartupPageKey,
  type UiScaleMode,
  type Vinyl3DStyleId,
} from '@/views/SettingsView'

const BG_PRESET_GRADIENTS_DARK: Record<Exclude<BgPresetId, 'none' | 'custom'>, string> = {
  nebula: 'radial-gradient(circle at 20% 20%, #3b1363 0%, #1a1842 46%, #080914 100%)',
  aurora: 'radial-gradient(circle at 18% 15%, #0b4f4a 0%, #0d3a54 38%, #161534 74%, #080912 100%)',
  sakura: 'radial-gradient(circle at 75% 20%, #5e173a 0%, #2c1230 46%, #131129 82%, #080812 100%)',
  obsidian: 'radial-gradient(circle at 50% 10%, #3b1a07 0%, #15151b 48%, #08080b 100%)',
  sunset: 'radial-gradient(circle at 80% 18%, #6b2914 0%, #451531 46%, #171430 84%, #090812 100%)',
}

const BG_PRESET_GRADIENTS_LIGHT: Record<Exclude<BgPresetId, 'none' | 'custom'>, string> = {
  nebula: 'radial-gradient(circle at 18% 16%, #eadcf9 0%, #e4e8fc 46%, #f4f3fc 82%, #f8f9fd 100%)',
  aurora: 'radial-gradient(circle at 16% 18%, #d7f3ee 0%, #e1eef9 42%, #ecebfd 76%, #f6f7fc 100%)',
  sakura: 'radial-gradient(circle at 78% 16%, #fbe1ee 0%, #f3e4f9 44%, #ecebfa 80%, #f8f8fc 100%)',
  obsidian: 'radial-gradient(circle at 50% 12%, #f4ebe1 0%, #eff1f5 48%, #f7f8fb 100%)',
  sunset: 'radial-gradient(circle at 80% 18%, #fce7d6 0%, #f9e2ec 46%, #ecebfa 82%, #f9f8fb 100%)',
}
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
  try {
    const saved = localStorage.getItem('crystal.startupPage') as StartupPageKey | null
    if (saved === 'home' || saved === 'library' || saved === 'vinyl' || saved === 'services') {
      return { nav: saved, immersive: false }
    }
  } catch { /* ignore */ }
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
let clockTrackId: string | undefined
let clockQueueIndex: number | undefined
let cancelledDrag = false

// Progress and drag state belong to one queue occurrence, not to the slider.
function syncClockTrack(trackId?: string, position?: number) {
  if (trackId === undefined || (trackId === clockTrackId && position === clockQueueIndex)) return false
  clockTrackId = trackId
  clockQueueIndex = position
  pendingSeekSec = null
  seekHoldUntil = 0
  if (seekDragging) cancelledDrag = true
  return true
}

function queueIndex(tracks: AlbumTrack[], trackId: string, position?: number) {
  return position != null && tracks[position]?.id === trackId
    ? position
    : tracks.findIndex((entry) => entry.id === trackId)
}

function commitPendingSeek() {
  if (!seekDragging && pendingSeekSec === null) return
  seekDragging = false
  cancelledDrag = false
  window.removeEventListener('pointerup', commitPendingSeek)
  window.removeEventListener('pointercancel', commitPendingSeek)
  if (pendingSeekSec !== null) {
    const finalSec = pendingSeekSec
    pendingSeekSec = null
    seekHoldUntil = Date.now() + 2500
    if (isNativeHost) postNative({ type: 'seek', trackId: clockTrackId, queueIndex: clockQueueIndex, seconds: finalSec })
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

function PlaybackTheater(props: Omit<React.ComponentProps<typeof TheaterView>, 'position' | 'duration' | 'onSeek'>) {
  const { progressSec, durationOverrideSec } = usePlaybackProgress()
  const id = clockTrackId
  const index = clockQueueIndex
  return <TheaterView {...props} position={progressSec} duration={durationOverrideSec ?? props.album.durationSec}
    onSeek={seconds => {
      if (isNativeHost && (id !== props.album.id || clockTrackId !== id || index !== clockQueueIndex)) return
      setProgressSnapshot({ progressSec: seconds })
      if (isNativeHost) {
        seekHoldUntil = Date.now() + 1200
        postNative({ type: 'seek', trackId: id, queueIndex: index, seconds })
      }
    }} />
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
    cancelledDrag = false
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
        key={JSON.stringify([clockTrackId, clockQueueIndex])}
        label=""
        showValue={false}
        size="sm"
        min={0}
        max={effDur}
        value={Math.min(progressSec, effDur)}
        onChange={(sec) => {
          if (cancelledDrag) return
          setProgressSnapshot({ progressSec: sec })
          if (seekDragging) {
            pendingSeekSec = sec
          } else if (isNativeHost) {
            seekHoldUntil = Date.now() + 2500
            postNative({ type: 'seek', trackId: clockTrackId, queueIndex: clockQueueIndex, seconds: sec })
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
  if (head === 'Unified Playlist') return head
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
  const [activeTour, setActiveTour] = useState<TourScope | null>(null)

  // Auto-trigger interactive spotlight tour on first visit to each page; once completed or skipped it disappears permanently
  useEffect(() => {
    const scope: TourScope | null = immersive
      ? 'theater'
      : nav === 'home' || nav === 'library' || nav === 'vinyl' || nav === 'services'
        ? nav
        : null
    if (!scope || isTourCompleted(scope)) {
      setActiveTour(null)
      return
    }
    const timer = window.setTimeout(() => {
      setActiveTour(scope)
    }, 380)
    return () => window.clearTimeout(timer)
  }, [nav, immersive])

  const handleStartTour = useCallback((scope: TourScope) => {
    setActiveTour(null)
    if (scope === 'theater') {
      setImmersive(true)
    } else {
      setImmersive(false)
      setNav(scope)
    }
    window.setTimeout(() => {
      setActiveTour(scope)
    }, 320)
  }, [])

  const handleReplayTours = useCallback(() => {
    resetAllTours()
    setImmersive(false)
    setNav('home')
    window.setTimeout(() => {
      setActiveTour('home')
    }, 360)
  }, [])
  const [playlists, setPlaylists] = useState<PlaylistOption[]>(PLAYLIST_OPTIONS)
  const [playlist, setPlaylist] = useState<string | null>('local')
  const [albums, setAlbums] = useState<AlbumTrack[]>(ALBUMS)
  const [activeIndex, setActiveIndex] = useState(0)
  const [services, setServices] = useState<MusicServiceItem[]>(INITIAL_SERVICES)
  const [defaultHomeView, setDefaultHomeView] = useState<DefaultHomeViewMode>(() => {
    try { return localStorage.getItem('crystal.defaultHomeView') === 'grid' ? 'grid' : 'coverflow' } catch { return 'coverflow' }
  })
  const [viewMode, setViewMode] = useState<'coverflow' | 'grid'>(() => {
    try { return localStorage.getItem('crystal.defaultHomeView') === 'grid' ? 'grid' : 'coverflow' } catch { return 'coverflow' }
  })
  const [gridIndices, setGridIndices] = useState<number[]>([])
  const [language, setLanguage] = useState<AppLanguage>(() => {
    try { return localStorage.getItem('crystal.language') === 'en' ? 'en' : 'zh' } catch { return 'zh' }
  })
  const [darkMode, setDarkMode] = useState(() => {
    try { return window.matchMedia('(prefers-color-scheme: dark)').matches } catch { return true }
  })
  const [themeTransitionSeq, setThemeTransitionSeq] = useState(0)
  const [appearanceMode, setAppearanceMode] = useState<'system' | 'light' | 'dark'>('system')
  const [showGrid, setShowGrid] = useState(() => {
    try { return localStorage.getItem('crystal.showGrid') !== 'false' } catch { return true }
  })
  const [themeAccentKey, setThemeAccentKey] = useState<ThemeAccentKey>(() => {
    try {
      const k = localStorage.getItem('crystal.themeAccentKey')
      if (k === 'violet' || k === 'sapphire' || k === 'aurora' || k === 'rose' || k === 'amber' || k === 'emerald') return k
    } catch { /* ignore */ }
    return 'violet'
  })
  const [glassConfig, setGlassConfig] = useState<GlassMaterialConfig>(() => {
    try {
      const raw = localStorage.getItem('crystal.glassConfig.v1')
      if (raw) {
        const parsed = JSON.parse(raw) as Partial<GlassMaterialConfig>
        return {
          preset: parsed.preset === 'liquid' || parsed.preset === 'frosted' || parsed.preset === 'crystal' || parsed.preset === 'mist'
            ? parsed.preset
            : DEFAULT_GLASS_CONFIG.preset,
          blur: typeof parsed.blur === 'number' && Number.isFinite(parsed.blur) ? parsed.blur : DEFAULT_GLASS_CONFIG.blur,
          tint: typeof parsed.tint === 'number' && Number.isFinite(parsed.tint) ? parsed.tint : DEFAULT_GLASS_CONFIG.tint,
          rimGlow: typeof parsed.rimGlow === 'number' && Number.isFinite(parsed.rimGlow) ? parsed.rimGlow : DEFAULT_GLASS_CONFIG.rimGlow,
        }
      }
    } catch { /* ignore */ }
    return DEFAULT_GLASS_CONFIG
  })
  const updateGlassConfig = useCallback((patch: Partial<GlassMaterialConfig>) => {
    setGlassConfig((prev) => {
      const next = { ...prev, ...patch }
      try { localStorage.setItem('crystal.glassConfig.v1', JSON.stringify(next)) } catch { /* ignore */ }
      return next
    })
  }, [])
  useEffect(() => {
    applyUnifiedGlassCssVars(glassConfig)
  }, [glassConfig])
  const [auraIntensity, setAuraIntensity] = useState(() => {
    try {
      const n = Number(localStorage.getItem('crystal.auraIntensity'))
      return Number.isFinite(n) && localStorage.getItem('crystal.auraIntensity') !== null ? n : 85
    } catch { return 85 }
  })
  const [uiScale, setUiScale] = useState<UiScaleMode>(() => {
    try {
      const v = localStorage.getItem('crystal.uiScale')
      if (v === 'compact' || v === 'standard' || v === 'large') return v
    } catch { /* ignore */ }
    return 'standard'
  })
  const [coverSpacing, setCoverSpacing] = useState<CoverSpacingMode>(() => {
    try {
      const v = localStorage.getItem('crystal.coverSpacing')
      if (v === 'compact' || v === 'medium' || v === 'wide') return v
    } catch { /* ignore */ }
    return 'medium'
  })
  const [coverTilt, setCoverTilt] = useState<CoverTiltMode>(() => {
    try {
      const v = localStorage.getItem('crystal.coverTilt')
      if (v === 'subtle' || v === 'classic' || v === 'dramatic') return v
    } catch { /* ignore */ }
    return 'classic'
  })
  const [startupPage, setStartupPage] = useState<StartupPageKey>(() => {
    try {
      const v = localStorage.getItem('crystal.startupPage')
      if (v === 'home' || v === 'library' || v === 'vinyl' || v === 'services') return v
    } catch { /* ignore */ }
    return 'home'
  })
  const [skipInterval, setSkipInterval] = useState(() => {
    try {
      const n = Number(localStorage.getItem('crystal.skipInterval'))
      return Number.isFinite(n) && n >= 5 ? n : 15
    } catch { return 15 }
  })
  const [autoPauseOnDisconnect, setAutoPauseOnDisconnect] = useState(() => {
    try { return localStorage.getItem('crystal.autoPauseOnDisconnect') !== 'false' } catch { return true }
  })
  const [autoPauseOnSleep, setAutoPauseOnSleep] = useState(() => {
    try { return localStorage.getItem('crystal.autoPauseOnSleep') !== 'false' } catch { return true }
  })
  const [islandDisplays, setIslandDisplays] = useState<IslandDisplays>({
    mode: 'auto', offline: 0, screens: [], glassEnabled: true, glassHeight: 30,
  })
  const [showIsland, setShowIsland] = useState(true)
  const [unifiedIds, setUnifiedIds] = useState<string[]>([])
  const [showMenuBarStatus, setShowMenuBarStatus] = useState(() => {
    try { return localStorage.getItem('crystal.showMenuBarStatus') !== 'false' } catch { return true }
  })
  const [trackpadSwipeEnabled, setTrackpadSwipeEnabled] = useState(() => {
    try { return localStorage.getItem('crystal.trackpadSwipeEnabled') !== 'false' } catch { return true }
  })
  const [swipeSensitivity, setSwipeSensitivity] = useState(() => {
    try {
      const n = Number(localStorage.getItem('crystal.swipeSensitivity'))
      return Number.isFinite(n) && n >= 0.5 && n <= 2.5 ? n : 1.5
    } catch { return 1.5 }
  })
  const [invertSwipeDirection, setInvertSwipeDirection] = useState(() => {
    try { return localStorage.getItem('crystal.invertSwipeDirection') === 'true' } catch { return false }
  })
  const [pinchToTheater, setPinchToTheater] = useState(() => {
    try { return localStorage.getItem('crystal.pinchToTheater') !== 'false' } catch { return true }
  })
  const [playing, setPlaying] = useState(false)
  const [shuffle, setShuffle] = useState(false)
  const [repeat, setRepeat] = useState(false)
  const [hasRealSource, setHasRealSource] = useState(false)
  const [volume, setVolume] = useState(74)
  const [statusMessage, setStatusMessage] = useState<string | null>(null)
  const [timing, setTiming] = useState<{ id: string; cues: LyricCue[] }>({ id: '', cues: [] })
  const [lyricIndex, setLyricIndex] = useState(-1)
  const latestLyricIndexRef = useRef(-1)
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
  const [dismissedUpdateVersion, setDismissedUpdateVersion] = useState<string | null>(null)
  const [desktopLyricsVisible, setDesktopLyricsVisible] = useState(false)
  const [eqPreset, setEqPreset] = useState<string>('flat')
  const [eqBands, setEqBands] = useState<number[]>(EQ_PRESETS.flat.bands)
  const [sleepRemainingSec, setSleepRemainingSec] = useState(0)
  const [showSoundLab, setShowSoundLab] = useState(false)
  const [showMoodRadio, setShowMoodRadio] = useState(false)
  const [showInsights, setShowInsights] = useState(false)
  const [activeMood, setActiveMood] = useState<MoodRadioId | null>(null)
  const listeningStatsRef = useRef<ListeningStatsStore>((() => {
    try {
      const raw = localStorage.getItem('crystal.listeningStats')
      if (raw) {
        const parsed = JSON.parse(raw) as ListeningStatsStore
        if (parsed && typeof parsed.totalSeconds === 'number') return parsed
      }
    } catch { /* ignore */ }
    return EMPTY_STATS
  })())
  const [settingsInitialCategory, setSettingsInitialCategory] = useState<SettingsCategoryId | undefined>(undefined)
  const [hasCustomBg, setHasCustomBg] = useState(false)
  const [customBgVersion, setCustomBgVersion] = useState(0)
  const [bgPreset, setBgPreset] = useState<BgPresetId>(() => {
    try {
      const v = localStorage.getItem('crystal.bgPreset') as BgPresetId | null
      if (v && ['none', 'custom', 'nebula', 'aurora', 'sakura', 'obsidian', 'sunset'].includes(v)) return v
    } catch { /* ignore */ }
    return 'none'
  })
  const [bgBlur, setBgBlur] = useState(() => {
    try {
      const n = Number(localStorage.getItem('crystal.bgBlur'))
      return Number.isFinite(n) && localStorage.getItem('crystal.bgBlur') !== null ? n : 12
    } catch { return 12 }
  })
  const [bgDim, setBgDim] = useState(() => {
    try {
      const n = Number(localStorage.getItem('crystal.bgDim'))
      return Number.isFinite(n) && localStorage.getItem('crystal.bgDim') !== null ? n : 46
    } catch { return 46 }
  })
  const [particleStyle, setParticleStyle] = useState<ParticleStyle>(() => {
    try {
      const v = localStorage.getItem('crystal.particleStyle') as ParticleStyle | null
      if (v && ['off', 'starlight', 'sakura', 'prism', 'aurora', 'sparks'].includes(v)) return v
    } catch { /* ignore */ }
    return 'starlight'
  })
  const [particleDensity, setParticleDensity] = useState(() => {
    try {
      const n = Number(localStorage.getItem('crystal.particleDensity'))
      return Number.isFinite(n) && n >= 10 ? n : 55
    } catch { return 55 }
  })
  const [particleSpeed, setParticleSpeed] = useState(() => {
    try {
      const n = Number(localStorage.getItem('crystal.particleSpeed'))
      return Number.isFinite(n) && n >= 0.3 ? n : 1.0
    } catch { return 1.0 }
  })
  const [particleAudioReactive, setParticleAudioReactive] = useState(() => {
    try { return localStorage.getItem('crystal.particleAudioReactive') !== 'false' } catch { return true }
  })

  // Seasonal Limited Editions (time-gated login unlock: Christmas Dec 10–Jan 5, Spring Mar 1–May 15)
  const initialSeasonalRef = useRef<{
    ownership: SeasonalOwnershipMap
    newlyUnlocked: UnlockableSeasonId[]
    config: ReturnType<typeof loadSavedSeasonalConfig>
  } | null>(null)
  if (!initialSeasonalRef.current) {
    const now = new Date()
    const { ownership, newlyUnlocked } = claimEligibleSeasonalEditions(loadSeasonalOwnership(), now)
    const config = loadSavedSeasonalConfig(ownership, now)
    initialSeasonalRef.current = { ownership, newlyUnlocked, config }
  }
  const [seasonalOwnership, setSeasonalOwnership] = useState<SeasonalOwnershipMap>(
    () => initialSeasonalRef.current!.ownership,
  )
  const [seasonalEdition, setSeasonalEdition] = useState<SeasonalEditionId>(
    () => initialSeasonalRef.current!.config.edition,
  )
  const [seasonalAutoSwitch, setSeasonalAutoSwitch] = useState<SeasonalAutoSwitchMode>(
    () => initialSeasonalRef.current!.config.autoSwitch,
  )
  const [seasonalDensity, setSeasonalDensity] = useState<number>(
    () => initialSeasonalRef.current!.config.density,
  )
  const [seasonalSpeed, setSeasonalSpeed] = useState<number>(
    () => initialSeasonalRef.current!.config.speed,
  )
  const [seasonalAccumulation, setSeasonalAccumulation] = useState<number>(
    () => initialSeasonalRef.current!.config.accumulation,
  )
  const [seasonalSceneEnabled, setSeasonalSceneEnabled] = useState<boolean>(
    () => initialSeasonalRef.current!.config.sceneEnabled,
  )
  const [seasonalSceneDensity, setSeasonalSceneDensity] = useState<SeasonalSceneDensity>(
    () => initialSeasonalRef.current!.config.sceneDensity,
  )
  const [winterSceneElements, setWinterSceneElements] = useState<WinterSceneElements>(
    () => initialSeasonalRef.current!.config.winterElements,
  )
  const [seasonalPreview, setSeasonalPreview] = useState<{
    edition: UnlockableSeasonId
    secondsLeft: number
  } | null>(null)

  // Announce newly unlocked holiday edition when opening/logging in during an event window
  useEffect(() => {
    const newlyUnlocked = initialSeasonalRef.current?.newlyUnlocked ?? []
    if (newlyUnlocked.length === 0) return
    const timer = window.setTimeout(() => {
      for (const seasonId of newlyUnlocked) {
        const meta = SEASONAL_EDITIONS[seasonId]
        toast.success(
          language === 'en'
            ? `Unlocked ${meta.nameEn} (${meta.editionEn})`
            : `已解锁节日限定「${meta.nameZh} · ${meta.editionZh}」`,
          {
            description:
              language === 'en'
                ? `Signed in during ${meta.windowLabelEn} — permanently added to Personalization.`
                : `已在 ${meta.windowLabelZh} 期间登录永久领取，可在「个性工坊」自由调节积雪与密度。`,
          },
        )
      }
    }, 1100)
    return () => window.clearTimeout(timer)
  }, []) // eslint-disable-line react-hooks/exhaustive-deps

  // Re-check date window on midnight / service login in case user stays logged in into an event date
  useEffect(() => {
    const checkUnlock = () => {
      const now = new Date()
      const { ownership, newlyUnlocked } = claimEligibleSeasonalEditions(seasonalOwnership, now)
      if (newlyUnlocked.length > 0) {
        setSeasonalOwnership(ownership)
        if (seasonalAutoSwitch === 'auto') {
          const ev = getActiveEventSeason(now)
          if (ev && ownership[ev]) setSeasonalEdition(ev)
        }
      }
    }
    const interval = window.setInterval(checkUnlock, 60 * 60 * 1000)
    return () => window.clearInterval(interval)
  }, [seasonalOwnership, seasonalAutoSwitch])

  // Countdown timer for non-permanent preview of locked seasonal editions
  useEffect(() => {
    if (!seasonalPreview) return
    if (seasonalPreview.secondsLeft <= 0) {
      setSeasonalPreview(null)
      return
    }
    const timer = window.setTimeout(() => {
      setSeasonalPreview((prev) =>
        prev && prev.secondsLeft > 1 ? { ...prev, secondsLeft: prev.secondsLeft - 1 } : null,
      )
    }, 1000)
    return () => window.clearTimeout(timer)
  }, [seasonalPreview])

  const handleSelectSeasonalEdition = useCallback(
    (next: SeasonalEditionId) => {
      setSeasonalPreview(null)
      if (next !== 'off' && !seasonalOwnership[next]) {
        const meta = SEASONAL_EDITIONS[next]
        toast.info(
          t(language, `尚未拥有「${meta.nameZh}」`, `${meta.nameEn} (${meta.editionEn}) Not Owned`),
          {
            description: t(
              language,
              `仅限每年 ${meta.windowLabelZh} 登录软件自动永久解锁`,
              `Log in during ${meta.windowLabelEn} to unlock permanently.`,
            ),
          },
        )
        return
      }
      setSeasonalEdition(next)
      persistSeasonalEdition(next)
    },
    [seasonalOwnership, language],
  )

  const handlePreviewSeasonalEdition = useCallback((seasonId: UnlockableSeasonId) => {
    setSeasonalPreview({ edition: seasonId, secondsLeft: 8 })
  }, [])

  const handleSeasonalAutoSwitchChange = useCallback(
    (mode: SeasonalAutoSwitchMode) => {
      setSeasonalAutoSwitch(mode)
      persistSeasonalAutoSwitch(mode)
      if (mode === 'auto') {
        const ev = getActiveEventSeason(new Date())
        const next: SeasonalEditionId = ev && seasonalOwnership[ev] ? ev : 'off'
        setSeasonalEdition(next)
        persistSeasonalEdition(next)
      }
    },
    [seasonalOwnership],
  )

  const handleResetSeasonalSettings = useCallback(() => {
    setSeasonalDensity(72)
    setSeasonalSpeed(1.0)
    setSeasonalAccumulation(74)
    setSeasonalSceneEnabled(true)
    setSeasonalSceneDensity('balanced')
    setWinterSceneElements({ ...DEFAULT_WINTER_ELEMENTS })
    persistSeasonalDensity(72)
    persistSeasonalSpeed(1.0)
    persistSeasonalAccumulation(74)
    persistSeasonalSceneEnabled(true)
    persistSeasonalSceneDensity('balanced')
    persistWinterElements({ ...DEFAULT_WINTER_ELEMENTS })
    toast.info(t(language, '已恢复节日粒子与场景默认参数', 'Seasonal overlay & scene reset'))
  }, [language])
  const [vinyl3DStyle, setVinyl3DStyle] = useState<Vinyl3DStyleId>(() => {
    try {
      const v = localStorage.getItem('crystal.vinyl3DStyle') as Vinyl3DStyleId | null
      if (v && ['arcane', 'cyber', 'sakura', 'solar', 'classic'].includes(v)) return v
    } catch { /* ignore */ }
    return 'arcane'
  })
  const [vinyl3DScale, setVinyl3DScale] = useState(() => {
    try {
      const n = Number(localStorage.getItem('crystal.vinyl3DScale'))
      return Number.isFinite(n) && n >= 0.85 ? n : 1.0
    } catch { return 1.0 }
  })
  const [vinyl3DSpinSpeed, setVinyl3DSpinSpeed] = useState(() => {
    try {
      const n = Number(localStorage.getItem('crystal.vinyl3DSpinSpeed'))
      return Number.isFinite(n) && n >= 0.4 ? n : 1.0
    } catch { return 1.0 }
  })
  const [vinyl3DParticles, setVinyl3DParticles] = useState(() => {
    try { return localStorage.getItem('crystal.vinyl3DParticles') !== 'false' } catch { return true }
  })
  const [vinyl3DShowRings, setVinyl3DShowRings] = useState(() => {
    try { return localStorage.getItem('crystal.vinyl3DShowRings') !== 'false' } catch { return true }
  })
  const [vinyl3DGlow, setVinyl3DGlow] = useState(() => {
    try {
      const n = Number(localStorage.getItem('crystal.vinyl3DGlow'))
      return Number.isFinite(n) && n >= 0.4 ? n : 1.0
    } catch { return 1.0 }
  })
  const [ignitionMode, setIgnitionMode] = useState<IgnitionModeId>(() => {
    try {
      const v = localStorage.getItem('crystal.ignitionMode') as IgnitionModeId | null
      if (v && ['full', 'lite', 'logoOnly', 'direct'].includes(v)) return v
    } catch { /* ignore */ }
    return 'full'
  })
  const [ignitionSpeed, setIgnitionSpeed] = useState<IgnitionSpeedId>(() => {
    try {
      const v = localStorage.getItem('crystal.ignitionSpeed') as IgnitionSpeedId | null
      if (v && ['fast', 'standard', 'cinematic'].includes(v)) return v
    } catch { /* ignore */ }
    return 'standard'
  })
  const [ignitionTheme, setIgnitionTheme] = useState<IgnitionThemeId>(() => {
    try {
      const v = localStorage.getItem('crystal.ignitionTheme') as IgnitionThemeId | null
      if (v && ['orbital', 'amethyst', 'sakura', 'solar', 'emerald'].includes(v)) return v
    } catch { /* ignore */ }
    return 'orbital'
  })
  const [ignitionSpotlight, setIgnitionSpotlight] = useState(() => {
    try {
      const n = Number(localStorage.getItem('crystal.ignitionSpotlight'))
      return Number.isFinite(n) && localStorage.getItem('crystal.ignitionSpotlight') !== null ? n : 85
    } catch { return 85 }
  })
  const [ignitionParticles, setIgnitionParticles] = useState(() => {
    try {
      const n = Number(localStorage.getItem('crystal.ignitionParticles'))
      return Number.isFinite(n) && localStorage.getItem('crystal.ignitionParticles') !== null ? n : 80
    } catch { return 80 }
  })
  const [ignitionVolume, setIgnitionVolume] = useState(() => {
    try {
      const n = Number(localStorage.getItem('crystal.ignitionVolume'))
      return Number.isFinite(n) && localStorage.getItem('crystal.ignitionVolume') !== null ? n : 75
    } catch { return 75 }
  })
  const [legacyPerfMode, setLegacyPerfMode] = useState<LegacyPerfMode>(() => {
    try {
      const v = localStorage.getItem('crystal.legacyPerfMode')
      if (v === 'simplified' || v === 'full') return v
    } catch { /* ignore */ }
    return 'auto'
  })
  const [macOSVersionLabel, setMacOSVersionLabel] = useState('macOS')
  const [isLegacyMacOS, setIsLegacyMacOS] = useState(false)
  const effectiveSimplified =
    legacyPerfMode === 'simplified' || (legacyPerfMode === 'auto' && isLegacyMacOS)
  const effectiveSeasonalEdition: SeasonalEditionId = effectiveSimplified
    ? 'off'
    : seasonalPreview
      ? seasonalPreview.edition
      : seasonalEdition

  const lastPlaylistRef = useRef<string | undefined>(undefined)
  const lastSyncedTrackIdRef = useRef<string | undefined>(undefined)
  const lastStatusToastRef = useRef<string | null>(null)
  const searchContainerRef = useRef<HTMLDivElement | null>(null)
  const albumScrollRef = useRef({ total: 0, lastAt: 0 })
  const flowFractionRef = useRef(0)
  const [flowFraction, setFlowFraction] = useState(0)
  const [flowActive, setFlowActive] = useState(false)
  const albumsRef = useRef<AlbumTrack[]>(albums)
  albumsRef.current = albums
  const navRef = useRef(nav)
  navRef.current = nav
  const immersiveRef = useRef(immersive)
  immersiveRef.current = immersive
  useEffect(() => {
    if (immersive) setLyricIndex(latestLyricIndexRef.current)
  }, [immersive])
  const gridIndicesRef = useRef(gridIndices)
  gridIndicesRef.current = gridIndices
  const viewModeRef = useRef(viewMode)
  viewModeRef.current = viewMode
  const layoutModeRef = useRef(layoutMode)
  layoutModeRef.current = layoutMode
  const handleNextRef = useRef<() => void>(() => {})
  const handlePrevRef = useRef<() => void>(() => {})
  const swipeSensitivityRef = useRef(swipeSensitivity)
  swipeSensitivityRef.current = swipeSensitivity
  const invertSwipeRef = useRef(invertSwipeDirection)
  invertSwipeRef.current = invertSwipeDirection
  const lastVolumeRef = useRef(74)
  if (volume > 0) lastVolumeRef.current = volume

  const safeIndex = Math.min(Math.max(0, activeIndex), Math.max(0, albums.length - 1))
  const currentAlbum =
    albums[safeIndex] ?? albums[0] ?? (hasRealSource ? EMPTY_TRACK : ALBUMS[0])
  const selectedIsPlaying = playing && (!isNativeHost || currentAlbum.id === clockTrackId)
  const savedToUnified = unifiedIds.includes(currentAlbum.id)
  const unifiedSource = currentAlbum.source === 'qq' ? t(language, 'QQ 音乐', 'QQ Music')
    : currentAlbum.source === 'netease' ? t(language, '网易云音乐', 'NetEase')
    : currentAlbum.source === 'apple' ? 'Apple Music' : t(language, '本地', 'Local')
  const currentPlaylist =
    playlists.find((p) => p.value === playlist) ?? playlists[0] ?? PLAYLIST_OPTIONS[0]
  const accent = THEME_ACCENTS[themeAccentKey]

  useEffect(() => {
    document.documentElement.classList.toggle('dark', darkMode)
  }, [darkMode])

  useEffect(() => {
    document.documentElement.classList.toggle('perf-simplified', effectiveSimplified)
  }, [effectiveSimplified])

  useEffect(() => {
    const px = uiScale === 'compact' ? '15px' : uiScale === 'large' ? '17px' : '16px'
    document.documentElement.style.fontSize = px
  }, [uiScale])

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
      const gesture = albumScrollRef.current
      const now = performance.now()
      const inImmersive = immersiveRef.current
      const currentNav = navRef.current

      // Theater & Vinyl Studio: two-finger horizontal swipe switches tracks
      if (inImmersive || currentNav === 'vinyl') {
        if (!payload.ended) {
          const delta = Number(payload.delta) || 0
          if (!delta) return
          if (now - gesture.lastAt > 260) gesture.total = 0
          gesture.lastAt = now
          gesture.total += delta
          return
        }
        const total = gesture.total
        gesture.total = 0
        gesture.lastAt = now
        if (Math.abs(total) >= 48) {
          if (total < 0) handleNextRef.current()
          else handlePrevRef.current()
        }
        return
      }

      // Non-home views (Library, Services, Guide, Settings): two-finger swipe flips tabs
      if (currentNav !== 'home') {
        if (!payload.ended) {
          const delta = Number(payload.delta) || 0
          if (!delta) return
          if (now - gesture.lastAt > 260) gesture.total = 0
          gesture.lastAt = now
          gesture.total += delta
          return
        }
        const total = gesture.total
        gesture.total = 0
        gesture.lastAt = now
        if (Math.abs(total) >= 56) {
          const dir = total < 0 ? 1 : -1
          setNav((cur) => NAV_ORDER[(NAV_ORDER.indexOf(cur) + dir + NAV_ORDER.length) % NAV_ORDER.length])
        }
        return
      }

      if (albumsRef.current.length === 0) return

      // User-customizable trackpad sensitivity & swipe direction
      const FLOW_SPEED_MULTIPLIER = Math.max(0.5, Math.min(2.5, swipeSensitivityRef.current))
      const COVER_STEP_PX = 220 / FLOW_SPEED_MULTIPLIER
      const sign = invertSwipeRef.current ? -1 : 1

      if (!payload.ended) {
        const delta = (Number(payload.delta) || 0) * sign
        if (!delta) return
        if (now - gesture.lastAt > 220) gesture.total = 0
        gesture.lastAt = now
        gesture.total += delta

        if (viewModeRef.current === 'grid') return

        setFlowActive(true)
        flowFractionRef.current = -gesture.total / COVER_STEP_PX
        setFlowFraction(flowFractionRef.current)
        return
      }

      const total = gesture.total
      const currentFraction = flowFractionRef.current
      gesture.total = 0
      gesture.lastAt = now
      setFlowActive(false)
      setFlowFraction(0)
      flowFractionRef.current = 0

      if (viewModeRef.current !== 'grid') {
        const totalAlbums = albumsRef.current.length
        setActiveIndex((idx) => {
          const center = idx + currentFraction
          const next = Math.min(Math.max(0, Math.round(center)), Math.max(0, totalAlbums - 1))
          return next
        })
        setProgressSnapshot({ progressSec: 0 })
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
      flowFractionRef.current = 0
      setFlowFraction(0)
      setFlowActive(false)
    }
    // If focus leaves the app mid-gesture, the native end event never arrives.
    window.addEventListener('blur', resetAlbumGesture)

    const unsub = subscribeNativeSync(
      (payload) => {
        const changed = syncClockTrack(payload.activeTrackId, payload.activeQueueIndex)
        if (payload.language === 'zh' || payload.language === 'en') {
          setLanguage(payload.language)
          try { localStorage.setItem('crystal.language', payload.language) } catch { /* ignore */ }
        }
        if (payload.playlists && payload.playlists.length > 0) {
          setPlaylists(payload.playlists)
        }
        const playlistChanged = payload.selectedPlaylistId !== undefined && payload.selectedPlaylistId !== lastPlaylistRef.current
        if (payload.selectedPlaylistId !== undefined) {
          lastPlaylistRef.current = payload.selectedPlaylistId
          setPlaylist(payload.selectedPlaylistId)
          if (playlistChanged) setActiveIndex(0)
        }
        if (payload.hasRealTracks !== undefined) {
          setHasRealSource(payload.hasRealTracks)
        }
        if (payload.tracks) {
          if (payload.tracks.length > 0) {
            const prior = albumsRef.current
            const mapped = payload.tracks.map(mapNativeTrack)
            albumsRef.current = mapped
            setAlbums(mapped)
            if (payload.activeTrackId) {
              const foundIdx = queueIndex(mapped, payload.activeTrackId, payload.activeQueueIndex)
              if (foundIdx >= 0) {
                if (playlistChanged || changed || lastSyncedTrackIdRef.current !== payload.activeTrackId) {
                  setActiveIndex(foundIdx)
                } else {
                  // Keep the same selection if a background import inserts rows before it.
                  setActiveIndex((idx) => {
                    const id = prior[idx]?.id
                    if (!id || mapped[idx]?.id === id) return idx
                    const moved = mapped.findIndex((track) => track.id === id)
                    return moved >= 0 ? moved : foundIdx
                  })
                }
                lastSyncedTrackIdRef.current = payload.activeTrackId
              }
            } else {
              setActiveIndex((prev) => Math.min(prev, mapped.length - 1))
            }
          } else {
            albumsRef.current = payload.hasRealTracks ? [] : ALBUMS
            setAlbums(payload.hasRealTracks ? [] : ALBUMS)
          }
        } else if (payload.activeTrackId && (changed || lastSyncedTrackIdRef.current !== payload.activeTrackId)) {
          // Paint the new song's zeroed clock before any later field can arrive,
          // so the progress bar never shows the previous track's position.
          const foundIdx = queueIndex(albumsRef.current, payload.activeTrackId, payload.activeQueueIndex)
          if (foundIdx >= 0) {
            setProgressSnapshot({ progressSec: 0, durationOverrideSec: null })
            setActiveIndex(foundIdx)
            lastSyncedTrackIdRef.current = payload.activeTrackId
          }
        }
        if (payload.playing !== undefined) setPlaying(payload.playing)
        if (payload.progressSec !== undefined || payload.durationSec !== undefined) {
          const holdActive =
            (seekDragging && !cancelledDrag) ||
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
        if (payload.hasCustomBg !== undefined) setHasCustomBg(payload.hasCustomBg)
        if (payload.customBgVersion !== undefined) setCustomBgVersion(payload.customBgVersion)
        if (payload.bgPreset !== undefined) setBgPreset(payload.bgPreset as BgPresetId)
        if (payload.bgBlur !== undefined) setBgBlur(payload.bgBlur)
        if (payload.bgDim !== undefined) setBgDim(payload.bgDim)
        if (payload.particleStyle !== undefined) setParticleStyle(payload.particleStyle as ParticleStyle)
        if (payload.particleDensity !== undefined) setParticleDensity(payload.particleDensity)
        if (payload.particleSpeed !== undefined) setParticleSpeed(payload.particleSpeed)
        if (payload.particleAudioReactive !== undefined) setParticleAudioReactive(payload.particleAudioReactive)
        if (payload.vinyl3DStyle !== undefined) setVinyl3DStyle(payload.vinyl3DStyle as Vinyl3DStyleId)
        if (payload.vinyl3DScale !== undefined) setVinyl3DScale(payload.vinyl3DScale)
        if (payload.vinyl3DSpinSpeed !== undefined) setVinyl3DSpinSpeed(payload.vinyl3DSpinSpeed)
        if (payload.vinyl3DParticles !== undefined) setVinyl3DParticles(payload.vinyl3DParticles)
        if (payload.vinyl3DShowRings !== undefined) setVinyl3DShowRings(payload.vinyl3DShowRings)
        if (payload.vinyl3DGlow !== undefined) setVinyl3DGlow(payload.vinyl3DGlow)
        if (payload.ignitionMode !== undefined) setIgnitionMode(payload.ignitionMode as IgnitionModeId)
        if (payload.ignitionSpeed !== undefined) setIgnitionSpeed(payload.ignitionSpeed as IgnitionSpeedId)
        if (payload.ignitionTheme !== undefined) setIgnitionTheme(payload.ignitionTheme as IgnitionThemeId)
        if (payload.ignitionSpotlight !== undefined) setIgnitionSpotlight(payload.ignitionSpotlight)
        if (payload.ignitionParticles !== undefined) setIgnitionParticles(payload.ignitionParticles)
        if (payload.ignitionVolume !== undefined) setIgnitionVolume(payload.ignitionVolume)
        if (payload.legacyPerfMode === 'auto' || payload.legacyPerfMode === 'simplified' || payload.legacyPerfMode === 'full') {
          setLegacyPerfMode(payload.legacyPerfMode)
          try { localStorage.setItem('crystal.legacyPerfMode', payload.legacyPerfMode) } catch { /* ignore */ }
        }
        if (payload.macOSVersionLabel) setMacOSVersionLabel(payload.macOSVersionLabel)
        if (payload.isLegacyMacOS !== undefined) setIsLegacyMacOS(payload.isLegacyMacOS)
        if (payload.autoPauseOnDisconnect !== undefined) setAutoPauseOnDisconnect(payload.autoPauseOnDisconnect)
        if (payload.autoPauseOnSleep !== undefined) setAutoPauseOnSleep(payload.autoPauseOnSleep)
        if (payload.islandDisplays) setIslandDisplays(payload.islandDisplays)
        if (payload.showIsland !== undefined) setShowIsland(payload.showIsland)
        if (payload.unifiedTrackIds) setUnifiedIds(payload.unifiedTrackIds)
        if (payload.showMenuBarStatus !== undefined) setShowMenuBarStatus(payload.showMenuBarStatus)
        if (payload.trackpadSwipeEnabled !== undefined) setTrackpadSwipeEnabled(payload.trackpadSwipeEnabled)
        if (payload.pinchToTheater !== undefined) setPinchToTheater(payload.pinchToTheater)
        if (payload.skipInterval !== undefined && payload.skipInterval >= 5) setSkipInterval(payload.skipInterval)
        if (payload.lyricIndex !== undefined) {
          latestLyricIndexRef.current = payload.lyricIndex
          if (immersiveRef.current) setLyricIndex((prev) => (prev === payload.lyricIndex ? prev : payload.lyricIndex!))
        }
        if (payload.lyricCues !== undefined) {
          setTiming({ id: payload.activeTrackId ?? '', cues: payload.lyricCues })
        }
        if (payload.statusMessage !== undefined) {
          setStatusMessage(payload.statusMessage)
          if (!payload.statusMessage) {
            lastStatusToastRef.current = null
          }
        }
        if (payload.desktopLyricsVisible !== undefined) setDesktopLyricsVisible(payload.desktopLyricsVisible)
        if (payload.eqPreset) setEqPreset(payload.eqPreset)
        if (payload.eqBands && payload.eqBands.length === 10) setEqBands(payload.eqBands)
        if (payload.sleepTimerRemainingSec !== undefined) setSleepRemainingSec(payload.sleepTimerRemainingSec)
      },
      (tick) => {
        const changed = syncClockTrack(tick.activeTrackId, tick.activeQueueIndex)
        if (tick.progressSec !== undefined || tick.durationSec !== undefined) {
          const holdActive =
            (seekDragging && !cancelledDrag) ||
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
        if (tick.activeTrackId && (changed || lastSyncedTrackIdRef.current !== tick.activeTrackId)) {
          const foundIdx = queueIndex(albumsRef.current, tick.activeTrackId, tick.activeQueueIndex)
          if (foundIdx >= 0) {
            lastSyncedTrackIdRef.current = tick.activeTrackId
            setActiveIndex(foundIdx)
            if (tick.progressSec === undefined) {
              setProgressSnapshot({ progressSec: 0, durationOverrideSec: null })
            }
          }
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
          if (!tick.statusMessage) {
            lastStatusToastRef.current = null
          }
        }
        if (tick.desktopLyricsVisible !== undefined) setDesktopLyricsVisible(tick.desktopLyricsVisible)
        if (tick.sleepTimerRemainingSec !== undefined) setSleepRemainingSec(tick.sleepTimerRemainingSec)
        if (tick.lyricIndex !== undefined) {
          latestLyricIndexRef.current = tick.lyricIndex
          if (immersiveRef.current) setLyricIndex((prev) => (prev === tick.lyricIndex ? prev : tick.lyricIndex!))
        }
        if (tick.lyricCues !== undefined) {
          setTiming({ id: tick.activeTrackId ?? '', cues: tick.lyricCues })
        }
      },
      (cmd) => {
        if (cmd === 'immersive') setImmersive((v) => !v)
        if (cmd === 'enterImmersive') setImmersive(true)
        if (cmd === 'exitImmersive') setImmersive(false)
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
        if (!uState || !uState.status) return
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
      if (e.defaultPrevented || (e.target instanceof Element && e.target.closest('[role="slider"]'))) return
      if ((e.metaKey || e.ctrlKey || e.altKey) && (e.key === 'ArrowLeft' || e.key === 'ArrowRight')) return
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
      if (e.code === 'Space' && e.repeat) { e.preventDefault(); return }
      if (e.code === 'Space' && !e.metaKey && !e.ctrlKey && !e.altKey) {
        e.preventDefault()
        if (isNativeHost) {
          if (!hasRealSource && !playing && !clockTrackId) {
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
      const target = albums[clamped]
      if (!target || target.id !== clockTrackId) {
        setProgressSnapshot({ progressSec: 0, durationOverrideSec: null })
      }
      if (autoPlay && target) {
        if (isNativeHost) {
          if (!hasRealSource) {
            postNative({ type: 'loadDemo', autoPlay: true })
          } else {
            postNative({ type: 'playTrack', trackId: target.id, queueIndex: clamped })
          }
        } else {
          setPlaying(true)
        }
      }
    },
    [albums, hasRealSource, clockTrackId],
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

  // Speculatively pre-buffer whichever cover settles in CoverFlow focus so clicking Play starts instantaneously.
  useEffect(() => {
    if (!isNativeHost || !hasRealSource || !currentAlbum?.id) return
    const trackId = currentAlbum.id
    const idx = safeIndex
    const timer = window.setTimeout(() => {
      postNative({ type: 'speculateTrack', trackId, queueIndex: idx })
    }, 180)
    return () => window.clearTimeout(timer)
  }, [hasRealSource, currentAlbum?.id, safeIndex])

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
      if (!hasRealSource && !playing && !clockTrackId) {
        postNative({ type: 'loadDemo', autoPlay: true })
      } else {
        postNative({ type: 'togglePlay', trackId: currentAlbum.id })
      }
    } else {
      setPlaying((v) => !v)
    }
  }, [hasRealSource, playing, currentAlbum.id])

  const handlePrev = useCallback(() => {
    const index = safeIndex - 1
    const target = albums[index]
    if (isNativeHost && (hasRealSource || clockTrackId)) {
      // Swift owns the live queue. The visible list can change during a sync.
      postNative({ type: 'prev', trackId: target?.id, queueIndex: index })
    } else if (target) {
      selectAlbum(index, isNativeHost)
    }
  }, [albums, safeIndex, hasRealSource, selectAlbum])

  const handleNext = useCallback(() => {
    const index = safeIndex + 1
    const target = albums[index]
    if (isNativeHost && (hasRealSource || clockTrackId)) {
      // Swift owns the live queue. The visible list can change during a sync.
      postNative({ type: 'next', trackId: target?.id, queueIndex: index })
    } else if (target) {
      selectAlbum(index, isNativeHost)
    }
  }, [albums, safeIndex, hasRealSource, selectAlbum])

  handleNextRef.current = handleNext
  handlePrevRef.current = handlePrev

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

  const handleScanAllServices = useCallback(() => {
    if (isNativeHost) postNative({ type: 'scanAllServices' })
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

  const handleToggleDesktopLyrics = useCallback(() => {
    const next = !desktopLyricsVisible
    setDesktopLyricsVisible(next)
    if (isNativeHost) {
      postNative({ type: 'toggleDesktopLyrics', visible: next })
    } else {
      toast.info(next ? t(language, '已开启桌面悬浮液态歌词', 'Desktop lyrics enabled') : t(language, '已关闭桌面悬浮歌词', 'Desktop lyrics hidden'))
    }
  }, [desktopLyricsVisible, language])

  const handleSelectMood = useCallback((preset: MoodRadioPreset) => {
    setActiveMood(preset.id)
    setThemeAccentKey(preset.accent)
    setAuraIntensity(preset.auraIntensity)
    setParticleStyle(preset.particleStyle)
    setEqPreset(preset.eqPreset)
    setEqBands(EQ_PRESETS[preset.eqPreset]?.bands ?? EQ_PRESETS.flat.bands)
    try {
      localStorage.setItem('crystal.accent', preset.accent)
      localStorage.setItem('crystal.auraIntensity', String(preset.auraIntensity))
      localStorage.setItem('crystal.particleStyle', preset.particleStyle)
    } catch { /* ignore */ }
    if (isNativeHost) {
      postNative({ type: 'setEqPreset', preset: preset.eqPreset })
      postNative({ type: 'setSetting', key: 'particleStyle', value: preset.particleStyle })
    }
    const pool = albumsRef.current
    if (pool.length > 0) {
      const matched = pool
        .map((a, idx) => {
          const hay = `${a.title} ${a.artist} ${a.album}`.toLowerCase()
          const hits = preset.keywords.reduce((acc, kw) => acc + (hay.includes(kw) ? 1 : 0), 0)
          return { idx, hits }
        })
        .filter((x) => x.hits > 0)
      const pickIdx = matched.length > 0
        ? matched[Math.floor(Math.random() * matched.length)].idx
        : Math.floor(Math.random() * pool.length)
      const picked = pool[pickIdx]
      if (picked) {
        setActiveIndex(pickIdx)
        setPlaying(true)
        if (isNativeHost) {
          postNative({ type: 'playTrack', trackId: picked.id })
        }
      }
    }
    toast.success(
      t(language, `已切换至「${preset.zh}」情绪电台`, `Switched to ${preset.en} Radio`),
      { description: t(language, preset.subtitleZh, preset.subtitleEn) },
    )
  }, [language])

  useEffect(() => {
    if (!playing || !currentAlbum) return
    const timer = window.setInterval(() => {
      const prev = listeningStatsRef.current
      const hour = new Date().getHours()
      const nextHist = prev.hourHistogram.length === 24 ? [...prev.hourHistogram] : new Array(24).fill(0)
      nextHist[hour] = (nextHist[hour] ?? 0) + 5
      const existing = prev.tracks[currentAlbum.id]
      const nextTrack = existing
        ? { ...existing, seconds: existing.seconds + 5 }
        : {
            id: currentAlbum.id,
            title: currentAlbum.title,
            artist: currentAlbum.artist,
            album: currentAlbum.album,
            artwork: currentAlbum.artworkUrl,
            plays: 1,
            seconds: 5,
          }
      const updated: ListeningStatsStore = {
        totalSeconds: prev.totalSeconds + 5,
        totalPlays: existing ? prev.totalPlays : prev.totalPlays + 1,
        hourHistogram: nextHist,
        tracks: { ...prev.tracks, [currentAlbum.id]: nextTrack },
      }
      listeningStatsRef.current = updated
      try { localStorage.setItem('crystal.listeningStats', JSON.stringify(updated)) } catch { /* ignore */ }
    }, 5000)
    return () => window.clearInterval(timer)
  }, [playing, currentAlbum?.id])

  const handleInstallUpdate = useCallback(
    (downloadUrl: string, version?: string) => {
      if (isNativeHost && downloadUrl) {
        postNative({ type: 'installUpdate', downloadUrl, version })
      } else {
        const fallback = downloadUrl || updateState.releaseUrl
        if (fallback) {
          if (isNativeHost) postNative({ type: 'openExternalURL', url: fallback })
          else window.open(fallback, '_blank', 'noopener,noreferrer')
        }
      }
    },
    [updateState.releaseUrl],
  )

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

  // The native deck owns the clock. A second press must reach it even
  // while the first track is loading or a glass animation is in progress.
  const handlePlayAction = () => {
    if (isNativeHost && hasRealSource && currentAlbum.id !== clockTrackId && albums.length) {
      selectAlbum(safeIndex, true)
      return
    }
    handleTogglePlay()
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
      {/* Custom Wallpaper / Curated Spatial Backdrop Layer */}
      {((bgPreset === 'custom' && hasCustomBg) || (bgPreset !== 'none' && bgPreset !== 'custom')) && (
        <div aria-hidden className="pointer-events-none absolute inset-0 z-0 overflow-hidden">
          {bgPreset === 'custom' && hasCustomBg ? (
            <img
              src={`crystal-ui://app/custom-bg?v=${customBgVersion}`}
              alt=""
              className="h-full w-full scale-105 object-cover transition-all duration-500"
              style={{ filter: `blur(${effectiveSimplified ? Math.min(bgBlur, 6) : bgBlur}px)` }}
            />
          ) : (
            <div
              className="h-full w-full scale-105 transition-all duration-700"
              style={{
                background: (darkMode ? BG_PRESET_GRADIENTS_DARK : BG_PRESET_GRADIENTS_LIGHT)[
                  bgPreset as Exclude<BgPresetId, 'none' | 'custom'>
                ],
                filter: bgBlur > 0 ? `blur(${effectiveSimplified ? Math.min(4, Math.round(bgBlur * 0.35)) : Math.round(bgBlur * 0.5)}px)` : undefined,
              }}
            />
          )}
          <div
            className="absolute inset-0 transition-colors duration-500"
            style={{
              backgroundColor:
                bgPreset === 'custom'
                  ? darkMode
                    ? `rgba(5, 7, 15, ${Math.min(0.88, Math.max(0.15, bgDim / 100))})`
                    : `rgba(247, 248, 251, ${Math.min(0.86, Math.max(0.32, bgDim / 100))})`
                  : darkMode
                    ? `rgba(5, 7, 15, ${Math.min(0.62, Math.max(0.06, (bgDim / 100) * 0.55))})`
                    : `rgba(255, 255, 255, ${Math.min(0.45, Math.max(0.08, (bgDim / 100) * 0.35))})`,
            }}
          />
        </div>
      )}

      {/* Synchronized midpoint obsidian breath when toggling Day <-> Night */}
      {themeTransitionSeq > 0 && !effectiveSimplified && (
        <div
          key={themeTransitionSeq}
          aria-hidden
          className="animate-theme-midpoint-veil pointer-events-none absolute inset-0 z-[1] bg-[#06070c]"
        />
      )}

      {/* 60fps Spatial Ambient Particles Engine */}
      <AmbientParticles
        style={effectiveSimplified ? 'off' : particleStyle}
        density={particleDensity}
        speed={particleSpeed}
        audioReactive={effectiveSimplified ? false : particleAudioReactive}
        playing={playing}
        accentHex={accent.hex}
        darkMode={darkMode}
      />

      {/* Real DOM multi-layer lighting backdrop matching CLAibum's spatial aura in both Light & Dark */}
      <div
        aria-hidden
        style={{ opacity: Math.max(0, Math.min(1, auraIntensity / 100)) }}
        className={`pointer-events-none absolute inset-0 overflow-hidden transition-opacity duration-500 ${!effectiveSimplified ? '' : 'hidden'}`}
      >
        <div
          className="absolute -top-44 right-12 h-[540px] w-[760px] rounded-full transition-all duration-700"
          style={{
            background: darkMode
              ? `radial-gradient(ellipse at center, ${
                  dynamicAura && themeAccentKey === 'violet' ? currentAlbum.glowRgba : accent.primaryAura
                } 0%, rgba(93, 69, 219, 0.22) 44%, transparent 72%)`
              : `radial-gradient(ellipse at center, rgba(139, 92, 246, 0.16) 0%, rgba(56, 189, 248, 0.10) 46%, transparent 76%)`,
          }}
        />
        <div
          className="absolute -top-36 left-44 h-[440px] w-[560px] rounded-full transition-all duration-700"
          style={{
            background: darkMode
              ? `radial-gradient(ellipse at center, ${accent.secondaryAura} 0%, rgba(52, 29, 132, 0.18) 46%, transparent 72%)`
              : `radial-gradient(ellipse at center, rgba(45, 212, 191, 0.14) 0%, rgba(99, 102, 241, 0.08) 48%, transparent 74%)`,
          }}
        />
        <div
          className="absolute bottom-[-120px] left-1/2 h-[420px] -translate-x-1/2 rounded-full transition-all duration-700"
          style={{
            width: 'min(960px, calc(100vw - 24px))',
            background: darkMode
              ? `radial-gradient(ellipse at center, ${accent.horizonAura} 0%, rgba(56, 189, 248, 0.16) 48%, transparent 74%)`
              : `radial-gradient(ellipse at center, rgba(124, 58, 237, 0.10) 0%, rgba(56, 189, 248, 0.08) 52%, transparent 78%)`,
          }}
        />
      </div>

      {/* Left Sidebar: Unified WebGL2 Liquid Glass Navigation Rail */}
      {!immersive && (
        <aside
          onMouseDown={handleDragRegionMouseDown}
          className={`relative z-10 flex min-h-0 flex-col justify-between overflow-hidden border-r pt-4 pb-5 transition-colors duration-500 ${
            isCompact ? 'px-2' : 'px-3.5'
          } ${
            darkMode
              ? 'border-white/[0.08] bg-[#0b0d1a]/52 text-white'
              : 'border-black/[0.06] bg-white/52 text-neutral-900'
          }`}
          style={{
            backdropFilter: 'blur(var(--claibum-glass-blur)) saturate(var(--claibum-glass-sat))',
            WebkitBackdropFilter: 'blur(var(--claibum-glass-blur)) saturate(var(--claibum-glass-sat))',
            ...(adaptive.animateLayout
              ? { transition: 'padding 280ms cubic-bezier(0.22,1,0.36,1), background-color 500ms ease, border-color 500ms ease' }
              : {}),
          }}
        >
          <div>
            {/* Keep exact h-3 mb-5 slot for real macOS traffic lights when hosted in WKWebView */}
            <div className={`mb-5 flex h-3 items-center gap-2 ${isCompact ? 'justify-center px-0' : 'px-2'}`}>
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
              <div
                className="relative shrink-0 rounded-[12px] p-[1.5px]"
                style={{
                  background: `linear-gradient(135deg, ${accent.hex}aa, rgba(56,189,248,0.55))`,
                  boxShadow: `0 6px 20px ${accent.hex}35`,
                }}
              >
                <img
                  src="./crystal-logo.png"
                  alt="CLAibum Logo"
                  className={`block shrink-0 rounded-[10.5px] object-contain transition-[width,height] duration-300 ${
                    isMinimum ? 'size-8' : 'size-9'
                  }`}
                />
              </div>
              {adaptive.showsBrandName && (
                <div className="flex min-w-0 flex-col overflow-hidden">
                  <span className="truncate text-[14.5px] font-bold tracking-[0.16em]">CLAibum</span>
                  <span className="truncate text-[9.5px] font-semibold tracking-[0.18em] opacity-45">SPATIAL AUDIO</span>
                </div>
              )}
            </div>

            {/* Flagship Luminous Nav Pills */}
            <nav aria-label={t(language, '主导航', 'Main Navigation')} className="flex flex-col gap-1">
              {NAV_ITEMS.map((item) => {
                const active = nav === item.key
                return (
                  <button
                    key={item.key}
                    type="button"
                    onClick={() => setNav(item.key)}
                    style={
                      active
                        ? {
                            background: darkMode
                              ? `linear-gradient(90deg, ${accent.hex}2e 0%, ${accent.hex}12 100%)`
                              : `linear-gradient(90deg, ${accent.hex}22 0%, ${accent.hex}0a 100%)`,
                            boxShadow: darkMode
                              ? `inset 0 1px 0 rgba(255,255,255,0.12), 0 4px 14px ${accent.hex}22`
                              : `inset 0 1px 0 rgba(255,255,255,0.85)`,
                          }
                        : undefined
                    }
                    className={`relative flex w-full ${adaptive.compactControls ? 'h-9' : 'h-10'} cursor-pointer items-center rounded-[14px] text-[13.5px] font-medium transition-all duration-200 outline-none focus-visible:ring-2 focus-visible:ring-violet-400 ${
                      isCompact ? 'justify-center px-0' : 'gap-3 px-4'
                    } ${
                      active
                        ? darkMode
                          ? 'text-white'
                          : 'text-neutral-950'
                        : 'opacity-65 hover:bg-current/[0.06] hover:opacity-100'
                    }`}
                    title={isCompact ? (language === 'en' ? item.en : item.zh) : undefined}
                    aria-label={language === 'en' ? item.en : item.zh}
                  >
                    {active && (
                      <span
                        aria-hidden
                        className="absolute top-2 bottom-2 left-0 w-[3.5px] rounded-r-full"
                        style={{ backgroundColor: accent.hex, boxShadow: `0 0 10px ${accent.hex}` }}
                      />
                    )}
                    <HugeiconsIcon icon={item.icon} className="size-4 shrink-0" />
                    {!isCompact && <span>{language === 'en' ? item.en : item.zh}</span>}
                  </button>
                )
              })}
            </nav>

            {/* Discovery & Insights (relocated cleanly from the Home sandwich bar) */}
            <div className={`mt-4 flex flex-col gap-1 border-t pt-3.5 ${darkMode ? 'border-white/[0.08]' : 'border-black/[0.06]'}`}>
              {!isCompact && (
                <span className="px-4 pb-1 text-[10px] font-semibold tracking-[0.14em] opacity-40">
                  {t(language, '探索与洞察', 'DISCOVER')}
                </span>
              )}
              <button
                type="button"
                onClick={() => setShowMoodRadio(true)}
                className={`relative flex h-9 w-full cursor-pointer items-center rounded-[13px] text-[13px] font-medium transition-all outline-none focus-visible:ring-2 focus-visible:ring-violet-400 ${
                  isCompact ? 'justify-center px-0' : 'gap-3 px-4'
                } ${
                  activeMood
                    ? 'opacity-100'
                    : 'opacity-65 hover:bg-current/[0.06] hover:opacity-100'
                }`}
                style={
                  activeMood
                    ? { background: `${accent.hex}22`, color: darkMode ? '#fff' : accent.hex }
                    : undefined
                }
                title={isCompact ? t(language, '情绪电台', 'Mood Radio') : undefined}
                aria-label={t(language, '情绪电台', 'Mood Radio')}
              >
                <svg className="size-4 shrink-0" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round">
                  <path d="M4.9 19.1C1 15.2 1 8.8 4.9 4.9" />
                  <path d="M7.8 16.2c-2.3-2.3-2.3-6.1 0-8.5" />
                  <circle cx="12" cy="12" r="2" />
                  <path d="M16.2 7.8c2.3 2.3 2.3 6.1 0 8.5" />
                  <path d="M19.1 4.9C23 8.8 23 15.1 19.1 19" />
                </svg>
                {!isCompact && <span>{t(language, '情绪电台', 'Mood Radio')}</span>}
              </button>
              <button
                type="button"
                onClick={() => setShowInsights(true)}
                className={`relative flex h-9 w-full cursor-pointer items-center rounded-[13px] text-[13px] font-medium opacity-65 transition-all hover:bg-current/[0.06] hover:opacity-100 outline-none focus-visible:ring-2 focus-visible:ring-violet-400 ${
                  isCompact ? 'justify-center px-0' : 'gap-3 px-4'
                }`}
                title={isCompact ? t(language, '听歌报告', 'Insights') : undefined}
                aria-label={t(language, '听歌报告', 'Insights')}
              >
                <svg className="size-4 shrink-0" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
                  <path d="M3 3v18h18" />
                  <path d="M7 14l4-4 4 3 5-6" />
                </svg>
                {!isCompact && <span>{t(language, '听歌报告', 'Insights')}</span>}
              </button>
            </div>
          </div>

          <div className="flex flex-col gap-1">
            {/* Quick Shortcut to Visual Studio Customization */}
            <button
              type="button"
              onClick={() => {
                setSettingsInitialCategory('studio')
                setNav('settings')
              }}
              className={`relative flex h-10 w-full cursor-pointer items-center rounded-[14px] text-[13px] font-medium transition-all ${
                isCompact
                  ? 'justify-center px-0 opacity-80 hover:bg-current/[0.06] hover:opacity-100'
                  : darkMode
                    ? 'justify-between px-3 bg-gradient-to-r from-fuchsia-500/16 via-violet-500/14 to-cyan-500/12 text-white border border-white/[0.10] hover:border-white/20'
                    : 'justify-between px-3 bg-gradient-to-r from-fuchsia-500/10 via-violet-500/10 to-cyan-500/8 text-neutral-900 border border-violet-500/15 hover:border-violet-500/25'
              }`}
              title={isCompact ? t(language, '个性工坊', 'Visual Studio') : undefined}
              aria-label={t(language, '个性工坊', 'Visual Studio')}
            >
              <span className={`flex items-center ${isCompact ? 'gap-0' : 'gap-2.5'}`}>
                <HugeiconsIcon icon={SparklesIcon} className="size-4 shrink-0 text-fuchsia-400" />
                {!isCompact && <span>{t(language, '个性工坊', 'Visual Studio')}</span>}
              </span>
              {!isCompact && <span className="rounded-full bg-white/10 px-1.5 py-0.5 text-[9.5px] font-semibold tracking-wider opacity-75">NEW</span>}
            </button>

            <div data-tour="tour-3d-room" className="flex flex-col gap-1">
              <button
                type="button"
                onClick={handleOpenVinyl3D}
                className={`flex h-9 w-full cursor-pointer items-center rounded-[14px] text-[13px] opacity-70 transition-colors hover:bg-current/6 hover:opacity-100 ${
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
                className={`flex h-9 w-full cursor-pointer items-center rounded-[14px] text-[13px] opacity-70 transition-colors hover:bg-current/6 hover:opacity-100 ${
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
            </div>
            <button
              type="button"
              onClick={() => setNav('guide')}
              className={`relative flex h-9 w-full cursor-pointer items-center rounded-[14px] text-[13px] transition-colors ${
                isCompact ? 'justify-center px-0' : 'justify-between px-3'
              } ${
                nav === 'guide'
                  ? darkMode
                    ? 'bg-violet-500/18 text-white opacity-100'
                    : 'bg-violet-600/12 text-violet-950 opacity-100'
                  : 'opacity-70 hover:bg-current/6 hover:opacity-100'
              }`}
              title={isCompact ? t(language, '使用教程', 'User Guide') : undefined}
              aria-label={t(language, '使用教程', 'User Guide')}
            >
              {nav === 'guide' && (
                <span
                  aria-hidden
                  className="absolute top-2 bottom-2 left-0 w-1 rounded-r-full"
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
              onClick={() => {
                setSettingsInitialCategory('appearance')
                setNav('settings')
              }}
              className={`relative flex h-9 w-full cursor-pointer items-center rounded-[14px] text-[13px] transition-colors ${
                isCompact ? 'justify-center px-0' : 'justify-between px-3'
              } ${
                nav === 'settings'
                  ? darkMode
                    ? 'bg-violet-500/18 text-white opacity-100'
                    : 'bg-violet-600/12 text-violet-950 opacity-100'
                  : 'opacity-70 hover:bg-current/6 hover:opacity-100'
              }`}
              title={isCompact ? t(language, '设置', 'Settings') : undefined}
              aria-label={t(language, '设置', 'Settings')}
            >
              {nav === 'settings' && (
                <span
                  aria-hidden
                  className="absolute top-2 bottom-2 left-0 w-1 rounded-r-full"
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
      <main className="relative z-10 grid min-h-0 min-w-0 grid-rows-[auto_minmax(0,1fr)_auto]">
        {!immersive && showGrid && !effectiveSimplified && (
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
              <div data-tour="tour-playlist" className="shrink-0">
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
                  className={`${isMinimum ? 'w-[192px]' : isCompact ? 'w-[204px]' : 'w-60'} shrink-0 !gap-0`}
                />
              </div>
            </div>

            <div data-tour="tour-search" className="flex shrink-0 items-center gap-2">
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
                <LuminousThemeToggle
                  checked={darkMode}
                  compact={isMinimum}
                  ariaLabel={darkMode ? t(language, '切换到白天模式', 'Switch to Light Mode') : t(language, '切换到暗夜模式', 'Switch to Dark Mode')}
                  title={darkMode ? t(language, '切换到白天模式', 'Switch to Light Mode') : t(language, '切换到暗夜模式', 'Switch to Dark Mode')}
                  onTransitionStart={() => setThemeTransitionSeq((n) => n + 1)}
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
          <PlaybackTheater
            cues={isNativeHost ? (timing.id === currentAlbum.id ? timing.cues : []) : currentAlbum.lyrics.map(row => {
              const [minutes, seconds] = row.time.split(':').map(Number)
              return { text: row.line, time: minutes * 60 + seconds }
            })}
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
            {showGrid && !effectiveSimplified && (
              <RefractionGrid className="absolute bottom-4 left-1/2 -z-10 -translate-x-1/2" />
            )}

            {playlist === 'unified' && !albums.length ? (
              <div className="flex flex-1 flex-col items-center justify-center gap-3 text-center">
                <HugeiconsIcon icon={HeartAddIcon} size={50} className="opacity-60" />
                <h2 className="text-2xl font-semibold">{t(language, '统一歌单', 'Unified Playlist')}</h2>
                <p className="max-w-sm text-sm leading-6 opacity-65">
                  {t(language, '从上方切换到本地音乐或已连接的音源，点歌曲旁的爱心。收藏的歌曲会按顺序在这里播放。', 'Choose a source above, then use the heart beside a track. Songs from all your sources play here in order.')}
                </p>
              </div>
            ) : <>
            <div data-tour="tour-coverflow" className="flex min-h-0 w-full flex-1 items-center justify-center">
              <CoverFlow
                albums={albums.length > 0 ? albums : [currentAlbum]}
                activeIndex={albums.length > 0 ? safeIndex : 0}
                flowFraction={flowFraction}
                flowActive={flowActive}
                onSelect={handleCoverFlowSelect}
                viewMode={viewMode}
                layoutMode={layoutMode}
                coverSpacing={coverSpacing}
                coverTilt={coverTilt}
                seasonalEdition={effectiveSeasonalEdition}
                seasonalAccumulation={seasonalAccumulation}
                gridAlbums={gridIndices.map((i) => albums[i]).filter((item): item is AlbumTrack => Boolean(item))}
                activeAlbumId={currentAlbum.id}
                onSelectGrid={(album) => {
                  const idx = albums.findIndex((item) => item.id === album.id)
                  if (idx >= 0) selectAlbum(idx, true)
                }}
              />
            </div>

            <div className={`flex shrink-0 flex-col items-center text-center ${isMinimum ? 'mt-1 pb-1' : 'mt-2'}`}>
              <h2 className={`${isMinimum ? 'text-[17px]' : isCompact ? 'text-[20px]' : 'text-[22px]'} max-w-full truncate px-2 font-bold tracking-tight`}>
                {currentAlbum.title}
              </h2>
              <p className={`${isMinimum ? 'mt-0.5 text-[11px]' : 'mt-1 text-[13px]'} max-w-full truncate px-2 opacity-60`}>
                {playlist === 'unified' && <span className="font-semibold">{unifiedSource} · </span>}
                {currentAlbum.artist} · {currentAlbum.album}
              </p>

              <div data-tour="tour-play-actions" className={`flex items-center justify-center ${isMinimum ? 'mt-2.5 gap-2' : 'mt-4 gap-3'}`}>
                <GlassButton
                  size={isMinimum ? 'md' : 'lg'}
                  material="tinted"
                  className={accent.buttonBgClass}
                  icon={<HugeiconsIcon icon={selectedIsPlaying ? PauseIcon : PlayIcon} />}
                  aria-pressed={selectedIsPlaying}
                  onClick={handlePlayAction}
                >
                  {selectedIsPlaying
                    ? (isMinimum ? t(language, '暂停', 'Pause') : t(language, '暂停播放', 'Pause'))
                    : (isMinimum ? t(language, '播放', 'Play') : t(language, '播放此曲', 'Play Track'))}
                </GlassButton>

                {isNativeHost && hasRealSource && albums.length > 0 && (
                  <GlassButton
                    size={isMinimum ? 'md' : 'lg'}
                    icon={<HugeiconsIcon icon={savedToUnified ? Tick02Icon : HeartAddIcon} />}
                    material={savedToUnified ? 'tinted' : 'clear'}
                    className={savedToUnified ? 'bg-rose-500 text-white' : ''}
                    aria-pressed={savedToUnified}
                    aria-label={savedToUnified ? t(language, '从统一歌单移除', 'Remove from Unified Playlist') : t(language, '加入统一歌单', 'Add to Unified Playlist')}
                    title={savedToUnified ? t(language, '从统一歌单移除', 'Remove from Unified Playlist') : t(language, '加入统一歌单', 'Add to Unified Playlist')}
                    onClick={() => postNative({ type: 'toggleUnified', trackId: currentAlbum.id })}
                  >
                    {savedToUnified ? t(language, '已收藏', 'Saved') : t(language, '加入统一歌单', 'Save to Unified')}
                  </GlassButton>
                )}
                {playlist === 'unified' && albums.length > 1 && (
                  <GlassButtonGroup aria-label={t(language, '调整歌单顺序', 'Reorder tracks')} size={isMinimum ? 'md' : 'lg'} material="clear">
                    {[-1, 1].map(delta => {
                      const label = delta < 0 ? t(language, '向前移动', 'Move earlier') : t(language, '向后移动', 'Move later')
                      return <GlassButtonGroupItem key={delta} aria-label={label} title={label}
                        disabled={!albums[safeIndex + delta]} onClick={() => {
                          setActiveIndex(safeIndex + delta)
                          postNative({ type: 'moveUnified', trackId: currentAlbum.id, delta })
                        }}>
                        <HugeiconsIcon icon={delta < 0 ? ArrowLeft01Icon : ArrowRight01Icon} />
                      </GlassButtonGroupItem>
                    })}
                  </GlassButtonGroup>
                )}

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


                <span className={`${isMinimum ? 'pl-0 text-[10px]' : 'pl-1 text-[12px]'} shrink-0 font-medium tabular-nums opacity-45`}>
                  {currentAlbum.index} / {currentPlaylist.count}
                </span>
              </div>
            </div>
            </>}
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
            onScanAllServices={handleScanAllServices}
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
            onStartTour={handleStartTour}
            onReplayIgnition={() => {
              if (isNativeHost) postNative({ type: 'replayIgnition' })
              else toast.info(t(language, '请在原生 CLAibum 应用内预览开屏动画', 'Preview splash inside native CLAibum app'))
            }}
          />
        ) : (
          <SettingsView
            lang={language}
            initialCategory={settingsInitialCategory}
            hasCustomBg={hasCustomBg}
            bgPreset={bgPreset}
            bgBlur={bgBlur}
            bgDim={bgDim}
            onPickBgImage={() => {
              if (isNativeHost) postNative({ type: 'pickBackgroundImage' })
              else toast.info(t(language, '请在原生 macOS CLAibum 客户端中选择本地图片', 'Pick custom wallpaper in the native macOS app'))
            }}
            onClearBgImage={() => {
              setBgPreset('none')
              setHasCustomBg(false)
              try { localStorage.setItem('crystal.bgPreset', 'none') } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'clearBackgroundImage' })
              toast.info(t(language, '已恢复默认背景', 'Background reset to default'))
            }}
            onBgPresetChange={(preset) => {
              setBgPreset(preset)
              try { localStorage.setItem('crystal.bgPreset', preset) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'bgPreset', value: preset })
            }}
            onBgBlurChange={(px) => {
              setBgBlur(px)
              try { localStorage.setItem('crystal.bgBlur', String(px)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'bgBlur', value: px })
            }}
            onBgDimChange={(pct) => {
              setBgDim(pct)
              try { localStorage.setItem('crystal.bgDim', String(pct)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'bgDim', value: pct })
            }}
            particleStyle={particleStyle}
            particleDensity={particleDensity}
            particleSpeed={particleSpeed}
            particleAudioReactive={particleAudioReactive}
            onParticleStyleChange={(style) => {
              setParticleStyle(style)
              try { localStorage.setItem('crystal.particleStyle', style) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'particleStyle', value: style })
            }}
            onParticleDensityChange={(pct) => {
              setParticleDensity(pct)
              try { localStorage.setItem('crystal.particleDensity', String(pct)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'particleDensity', value: pct })
            }}
            onParticleSpeedChange={(spd) => {
              setParticleSpeed(spd)
              try { localStorage.setItem('crystal.particleSpeed', String(spd)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'particleSpeed', value: spd })
            }}
            onParticleAudioReactiveChange={(v) => {
              setParticleAudioReactive(v)
              try { localStorage.setItem('crystal.particleAudioReactive', String(v)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'particleAudioReactive', value: v })
            }}
            seasonalEdition={seasonalEdition}
            seasonalOwnership={seasonalOwnership}
            seasonalAutoSwitch={seasonalAutoSwitch}
            seasonalDensity={seasonalDensity}
            seasonalSpeed={seasonalSpeed}
            seasonalAccumulation={seasonalAccumulation}
            seasonalSceneEnabled={seasonalSceneEnabled}
            seasonalSceneDensity={seasonalSceneDensity}
            winterSceneElements={winterSceneElements}
            seasonalPreviewEdition={seasonalPreview?.edition ?? null}
            seasonalPreviewSeconds={seasonalPreview?.secondsLeft ?? null}
            onSeasonalEditionChange={handleSelectSeasonalEdition}
            onPreviewSeasonalEdition={handlePreviewSeasonalEdition}
            onStopSeasonalPreview={() => setSeasonalPreview(null)}
            onSeasonalAutoSwitchChange={handleSeasonalAutoSwitchChange}
            onSeasonalDensityChange={(v) => {
              setSeasonalDensity(v)
              persistSeasonalDensity(v)
            }}
            onSeasonalSpeedChange={(v) => {
              setSeasonalSpeed(v)
              persistSeasonalSpeed(v)
            }}
            onSeasonalAccumulationChange={(v) => {
              setSeasonalAccumulation(v)
              persistSeasonalAccumulation(v)
            }}
            onSeasonalSceneEnabledChange={(v) => {
              setSeasonalSceneEnabled(v)
              persistSeasonalSceneEnabled(v)
            }}
            onSeasonalSceneDensityChange={(d) => {
              setSeasonalSceneDensity(d)
              persistSeasonalSceneDensity(d)
            }}
            onToggleWinterElement={(key) => {
              setWinterSceneElements((prev) => {
                const next = { ...prev, [key]: !prev[key] }
                persistWinterElements(next)
                return next
              })
            }}
            onResetSeasonalSettings={handleResetSeasonalSettings}
            vinyl3DStyle={vinyl3DStyle}
            vinyl3DScale={vinyl3DScale}
            vinyl3DSpinSpeed={vinyl3DSpinSpeed}
            vinyl3DParticles={vinyl3DParticles}
            vinyl3DShowRings={vinyl3DShowRings}
            vinyl3DGlow={vinyl3DGlow}
            onVinyl3DStyleChange={(style) => {
              setVinyl3DStyle(style)
              try { localStorage.setItem('crystal.vinyl3DStyle', style) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'vinyl3DStyle', value: style })
            }}
            onVinyl3DScaleChange={(scale) => {
              setVinyl3DScale(scale)
              try { localStorage.setItem('crystal.vinyl3DScale', String(scale)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'spaceVinylScale', value: scale })
            }}
            onVinyl3DSpinSpeedChange={(spd) => {
              setVinyl3DSpinSpeed(spd)
              try { localStorage.setItem('crystal.vinyl3DSpinSpeed', String(spd)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'vinyl3DSpinSpeed', value: spd })
            }}
            onVinyl3DParticlesChange={(v) => {
              setVinyl3DParticles(v)
              try { localStorage.setItem('crystal.vinyl3DParticles', String(v)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'vinyl3DParticles', value: v })
            }}
            onVinyl3DShowRingsChange={(v) => {
              setVinyl3DShowRings(v)
              try { localStorage.setItem('crystal.vinyl3DShowRings', String(v)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'vinyl3DShowRings', value: v })
            }}
            onVinyl3DGlowChange={(glow) => {
              setVinyl3DGlow(glow)
              try { localStorage.setItem('crystal.vinyl3DGlow', String(glow)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'vinyl3DGlow', value: glow })
            }}
            onOpenVinyl3D={handleOpenVinyl3D}
            ignitionMode={ignitionMode}
            ignitionSpeed={ignitionSpeed}
            ignitionTheme={ignitionTheme}
            ignitionSpotlight={ignitionSpotlight}
            ignitionParticles={ignitionParticles}
            ignitionVolume={ignitionVolume}
            onIgnitionModeChange={(mode) => {
              setIgnitionMode(mode)
              try { localStorage.setItem('crystal.ignitionMode', mode) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'ignitionMode', value: mode })
            }}
            onIgnitionSpeedChange={(spd) => {
              setIgnitionSpeed(spd)
              try { localStorage.setItem('crystal.ignitionSpeed', spd) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'ignitionSpeed', value: spd })
            }}
            onIgnitionThemeChange={(theme) => {
              setIgnitionTheme(theme)
              try { localStorage.setItem('crystal.ignitionTheme', theme) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'ignitionTheme', value: theme })
            }}
            onIgnitionSpotlightChange={(pct) => {
              setIgnitionSpotlight(pct)
              try { localStorage.setItem('crystal.ignitionSpotlight', String(pct)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'ignitionSpotlight', value: pct })
            }}
            onIgnitionParticlesChange={(pct) => {
              setIgnitionParticles(pct)
              try { localStorage.setItem('crystal.ignitionParticles', String(pct)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'ignitionParticles', value: pct })
            }}
            onIgnitionVolumeChange={(pct) => {
              setIgnitionVolume(pct)
              try { localStorage.setItem('crystal.ignitionVolume', String(pct)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'ignitionVolume', value: pct })
            }}
            legacyPerfMode={legacyPerfMode}
            legacyPerfActive={effectiveSimplified}
            macOSVersionLabel={macOSVersionLabel}
            isLegacyMacOS={isLegacyMacOS}
            onLegacyPerfModeChange={(mode) => {
              setLegacyPerfMode(mode)
              try { localStorage.setItem('crystal.legacyPerfMode', mode) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'legacyPerfMode', value: mode })
              toast.info(
                mode === 'auto'
                  ? t(language, '已切换为自动检测模式（macOS 13–16 自动简化）', 'Switched to Auto mode (simplifies on macOS 13–16)')
                  : mode === 'simplified'
                    ? t(language, '已强制开启老机简化特效模式', 'Simplified effects enabled')
                    : t(language, '已切换为完整特效模式', 'Full visual effects enabled'),
              )
            }}
            onRunLegacyPerfScript={() => {
              setLegacyPerfMode('auto')
              try { localStorage.setItem('crystal.legacyPerfMode', 'auto') } catch { /* ignore */ }
              if (isNativeHost) {
                postNative({ type: 'runLegacyPerfScript' })
              } else {
                toast.info(t(language, '请在 macOS 原生客户端或终端运行 scripts/optimize-legacy-macos.sh', 'Run in the macOS app or via scripts/optimize-legacy-macos.sh'))
              }
            }}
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
            glassConfig={glassConfig}
            onGlassConfigChange={updateGlassConfig}
            auraIntensity={auraIntensity}
            onAuraIntensityChange={(pct) => {
              setAuraIntensity(pct)
              try { localStorage.setItem('crystal.auraIntensity', String(pct)) } catch { /* ignore */ }
            }}
            uiScale={uiScale}
            onUiScaleChange={(scale) => {
              setUiScale(scale)
              try { localStorage.setItem('crystal.uiScale', scale) } catch { /* ignore */ }
            }}
            coverSpacing={coverSpacing}
            onCoverSpacingChange={(spacing) => {
              setCoverSpacing(spacing)
              try { localStorage.setItem('crystal.coverSpacing', spacing) } catch { /* ignore */ }
            }}
            coverTilt={coverTilt}
            onCoverTiltChange={(tilt) => {
              setCoverTilt(tilt)
              try { localStorage.setItem('crystal.coverTilt', tilt) } catch { /* ignore */ }
            }}
            defaultHomeView={defaultHomeView}
            onDefaultHomeViewChange={(mode) => {
              setDefaultHomeView(mode)
              setViewMode(mode)
              if (mode === 'grid') rollGridSelection()
              try { localStorage.setItem('crystal.defaultHomeView', mode) } catch { /* ignore */ }
            }}
            startupPage={startupPage}
            onStartupPageChange={(page) => {
              setStartupPage(page)
              try { localStorage.setItem('crystal.startupPage', page) } catch { /* ignore */ }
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
            skipInterval={skipInterval}
            onSkipIntervalChange={(sec) => {
              setSkipInterval(sec)
              try { localStorage.setItem('crystal.skipInterval', String(sec)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'skipInterval', value: sec })
            }}
            autoPauseOnDisconnect={autoPauseOnDisconnect}
            onAutoPauseOnDisconnectChange={(v) => {
              setAutoPauseOnDisconnect(v)
              try { localStorage.setItem('crystal.autoPauseOnDisconnect', String(v)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'autoPauseOnDisconnect', value: v })
            }}
            autoPauseOnSleep={autoPauseOnSleep}
            onAutoPauseOnSleepChange={(v) => {
              setAutoPauseOnSleep(v)
              try { localStorage.setItem('crystal.autoPauseOnSleep', String(v)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'autoPauseOnSleep', value: v })
            }}
            islandDisplays={islandDisplays}
            showIsland={showIsland}
            onShowIslandChange={(value) => {
              setShowIsland(value)
              postNative({ type: 'setSetting', key: 'showIsland', value })
            }}
            showMenuBarStatus={showMenuBarStatus}
            onShowMenuBarStatusChange={(v) => {
              setShowMenuBarStatus(v)
              try { localStorage.setItem('crystal.showMenuBarStatus', String(v)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'showMenuBarStatus', value: v })
            }}
            trackpadSwipeEnabled={trackpadSwipeEnabled}
            onTrackpadSwipeEnabledChange={(v) => {
              setTrackpadSwipeEnabled(v)
              try { localStorage.setItem('crystal.trackpadSwipeEnabled', String(v)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'trackpadSwipeEnabled', value: v })
            }}
            swipeSensitivity={swipeSensitivity}
            onSwipeSensitivityChange={(v) => {
              setSwipeSensitivity(v)
              try { localStorage.setItem('crystal.swipeSensitivity', String(v)) } catch { /* ignore */ }
            }}
            invertSwipeDirection={invertSwipeDirection}
            onInvertSwipeDirectionChange={(v) => {
              setInvertSwipeDirection(v)
              try { localStorage.setItem('crystal.invertSwipeDirection', String(v)) } catch { /* ignore */ }
            }}
            pinchToTheater={pinchToTheater}
            onPinchToTheaterChange={(v) => {
              setPinchToTheater(v)
              try { localStorage.setItem('crystal.pinchToTheater', String(v)) } catch { /* ignore */ }
              if (isNativeHost) postNative({ type: 'setSetting', key: 'pinchToTheater', value: v })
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
            onInstallUpdate={handleInstallUpdate}
            onResetSettings={() => {
              resetAdaptivePreferences()
              setDarkMode(true)
              setAppearanceMode('system')
              setShowGrid(true)
              setThemeAccentKey('violet')
              setAuraIntensity(85)
              setUiScale('standard')
              setCoverSpacing('medium')
              setCoverTilt('classic')
              setDefaultHomeView('coverflow')
              setViewMode('coverflow')
              setStartupPage('home')
              setSelectedAudioDevice('')
              setCrossfade(0)
              setSkipInterval(15)
              setAutoPauseOnDisconnect(true)
              setAutoPauseOnSleep(true)
              setShowMenuBarStatus(true)
              setTrackpadSwipeEnabled(true)
              setSwipeSensitivity(1.5)
              setInvertSwipeDirection(false)
              setPinchToTheater(true)
              setExclusiveMode(false)
              setDynamicAura(true)
              setPreloadLossless(true)
              setIgnitionEnabled(true)
              setIgnitionSound(true)
              setAutoCheckUpdates(true)
              setUpdateChannel('stable')
              setBgPreset('none')
              setBgBlur(12)
              setBgDim(46)
              setParticleStyle('starlight')
              setParticleDensity(55)
              setParticleSpeed(1.0)
              setParticleAudioReactive(true)
              setVinyl3DStyle('arcane')
              setVinyl3DScale(1.0)
              setVinyl3DSpinSpeed(1.0)
              setVinyl3DParticles(true)
              setVinyl3DShowRings(true)
              setVinyl3DGlow(1.0)
              setIgnitionMode('full')
              setIgnitionSpeed('standard')
              setIgnitionTheme('orbital')
              setIgnitionSpotlight(85)
              setIgnitionParticles(80)
              setIgnitionVolume(75)
              setLegacyPerfMode('auto')
              try {
                for (const key of [
                  'crystal.legacyPerfMode',
                  'crystal.showGrid', 'crystal.themeAccentKey', 'crystal.crossfade',
                  'crystal.exclusiveMode', 'crystal.dynamicAura', 'crystal.preloadLossless',
                  'crystal.ignitionEnabled', 'crystal.ignitionSound',
                  'crystal.autoCheckUpdates', 'crystal.updateChannel',
                  'crystal.auraIntensity', 'crystal.uiScale', 'crystal.coverSpacing',
                  'crystal.coverTilt', 'crystal.defaultHomeView', 'crystal.startupPage',
                  'crystal.skipInterval', 'crystal.autoPauseOnDisconnect',
                  'crystal.autoPauseOnSleep', 'crystal.showMenuBarStatus',
                  'crystal.trackpadSwipeEnabled', 'crystal.swipeSensitivity',
                  'crystal.invertSwipeDirection', 'crystal.pinchToTheater',
                  'crystal.bgPreset', 'crystal.bgBlur', 'crystal.bgDim', 'crystal.glassConfig.v1',
                  'crystal.particleStyle', 'crystal.particleDensity', 'crystal.particleSpeed', 'crystal.particleAudioReactive',
                  'crystal.vinyl3DStyle', 'crystal.vinyl3DScale', 'crystal.vinyl3DSpinSpeed', 'crystal.vinyl3DParticles', 'crystal.vinyl3DShowRings', 'crystal.vinyl3DGlow',
                  'crystal.ignitionMode', 'crystal.ignitionSpeed', 'crystal.ignitionTheme', 'crystal.ignitionSpotlight', 'crystal.ignitionParticles', 'crystal.ignitionVolume',
                ]) {
                  localStorage.removeItem(key)
                }
                setGlassConfig(DEFAULT_GLASS_CONFIG)
              } catch { /* ignore */ }
              if (isNativeHost) {
                postNative({ type: 'setAppearanceMode', mode: 'system' })
                postNative({ type: 'resetSettings' })
              }
            }}
            onReplayTours={handleReplayTours}
            onOpenGuide={() => setNav('guide')}
            accent={accent}
          />
        )}

        {/* Bottom Floating Player Dock (Concentric: 30px outer = 18px inner thumb + 12px horizontal padding) */}
        <footer className={`relative z-10 ${isMinimum ? 'px-4 pt-1 pb-4' : 'px-8 pt-2 pb-[42px]'}`}>
          {!immersive && nav === 'home' && (
            <div className="relative z-20 mx-auto mb-2 flex max-w-[1080px] items-center justify-end px-4">
              <GlassButtonGroup
                size="md"
                material="clear"
                aria-label={t(language, '视图切换', 'View Mode')}
                title={t(language, '每次切换到网格会随机抽取 15 张专辑', 'Grid mode randomly samples 15 of 484 albums')}
              >
                <GlassButtonGroupItem
                  aria-pressed={viewMode === 'coverflow'}
                  onClick={() => { setNav('home'); setViewMode('coverflow') }}
                  className={`gap-1.5 px-3 text-[12px] transition-opacity ${
                    viewMode === 'coverflow' ? 'opacity-100' : 'opacity-50 hover:opacity-85'
                  }`}
                >
                  <HugeiconsIcon icon={ListViewIcon} className="size-3.5" />
                  <span>{t(language, '封面', 'Flow')}</span>
                </GlassButtonGroupItem>
                <GlassButtonGroupSeparator />
                <GlassButtonGroupItem
                  aria-pressed={viewMode === 'grid'}
                  onClick={() => {
                    setNav('home')
                    rollGridSelection()
                    setViewMode('grid')
                    toast(t(language, '已随机换一批专辑', 'New random albums'), { description: t(language, '来自 484 首曲库 · 每次切换都会换一组', 'Sampled from 484 tracks · reshuffled on every switch') })
                  }}
                  className={`gap-1.5 px-3 text-[12px] transition-opacity ${
                    viewMode === 'grid' ? 'opacity-100' : 'opacity-50 hover:opacity-85'
                  }`}
                >
                  <HugeiconsIcon icon={GridViewIcon} className="size-3.5" />
                  <span>{t(language, '随机', 'Random')}</span>
                </GlassButtonGroupItem>
              </GlassButtonGroup>
            </div>
          )}

          {showGrid && !effectiveSimplified && (
            <RefractionGrid className="absolute inset-x-0 bottom-2 -z-10 mx-auto justify-center" />
          )}

          <div
            data-tour="tour-player-dock"
            className={`relative mx-auto max-w-[1080px] ${
              isMinimum
                ? 'flex flex-col gap-1.5 rounded-[22px] px-2.5 py-2'
                : isCompact
                  ? 'flex items-center justify-between gap-4 rounded-[26px] px-3 py-2'
                  : 'flex items-center justify-between gap-5 rounded-[30px] px-3.5 py-2.5'
            } ${darkMode ? 'glass-panel-dark' : 'glass-panel-light'}`}
          >
            <SeasonalDockCap edition={effectiveSeasonalEdition} accumulation={seasonalAccumulation} />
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
                <div className="flex min-w-0 items-center gap-1.5">
                  <div className="min-w-0 flex-1">
                    <PlaybackSeekBar baseDurationSec={currentAlbum.durationSec} accentHex={accent.hex} />
                  </div>
                  <div className="flex shrink-0 items-center gap-1.5">
                    <GlassButtonGroup size="sm" material="clear" aria-label={t(language, '歌词与声学', 'Lyrics & EQ')}>
                      <GlassButtonGroupItem
                        aria-label={t(language, '桌面歌词', 'Lyrics Bar')}
                        aria-pressed={desktopLyricsVisible}
                        title={t(language, '桌面歌词', 'Lyrics Bar')}
                        className={`px-2 text-[11px] font-semibold ${desktopLyricsVisible ? 'text-violet-500 dark:text-violet-300' : ''}`}
                        onClick={handleToggleDesktopLyrics}
                      >
                        {t(language, '词', 'Lyr')}
                      </GlassButtonGroupItem>
                      <GlassButtonGroupSeparator />
                      <GlassButtonGroupItem
                        aria-label={t(language, '声学 EQ', 'Sound Lab')}
                        aria-pressed={sleepRemainingSec > 0 || eqPreset !== 'flat'}
                        title={
                          sleepRemainingSec > 0
                            ? `${t(language, '声学 · ', 'EQ · ')}${Math.floor(sleepRemainingSec / 60)}:${String(sleepRemainingSec % 60).padStart(2, '0')}`
                            : t(language, '声学 EQ', 'Sound Lab')
                        }
                        className={`px-2 text-[10.5px] font-semibold ${sleepRemainingSec > 0 || eqPreset !== 'flat' ? 'text-violet-500 dark:text-violet-300' : ''}`}
                        onClick={() => setShowSoundLab(true)}
                      >
                        EQ
                      </GlassButtonGroupItem>
                    </GlassButtonGroup>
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
                  <div
                    className={`flex items-center ${isCompact ? 'w-24 gap-1.5' : 'w-28 gap-2'}`}
                    onWheel={(e) => {
                      if (Math.abs(e.deltaY) < 1) return
                      e.preventDefault()
                      const step = e.deltaY < 0 ? 4 : -4
                      const next = Math.min(100, Math.max(0, volume + step))
                      setVolume(next)
                      if (isNativeHost) postNative({ type: 'setVolume', value: next / 100 })
                    }}
                  >
                    <button
                      type="button"
                      aria-label={volume === 0 ? t(language, '取消静音', 'Unmute') : t(language, '静音', 'Mute')}
                      title={volume === 0 ? t(language, '点击恢复音量', 'Click to unmute') : t(language, '点击静音 / 滚轮调音量', 'Click to mute / scroll to adjust')}
                      onClick={() => {
                        const next = volume > 0 ? 0 : Math.max(20, lastVolumeRef.current || 74)
                        setVolume(next)
                        if (isNativeHost) postNative({ type: 'setVolume', value: next / 100 })
                      }}
                      className={`relative flex size-6 shrink-0 cursor-pointer items-center justify-center rounded-full transition-opacity hover:opacity-100 ${volume === 0 ? 'opacity-35' : 'opacity-70'}`}
                    >
                      <HugeiconsIcon icon={VolumeHighIcon} className="size-4" />
                      {volume === 0 && (
                        <span
                          aria-hidden
                          className="pointer-events-none absolute h-[1.5px] w-4 -rotate-45 rounded-full bg-current"
                        />
                      )}
                    </button>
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

                  <GlassButtonGroup size="md" material="clear" aria-label={t(language, '播放器扩展工具', 'Player Tools')}>
                    <GlassButtonGroupItem
                      aria-label={t(language, '桌面歌词', 'Lyrics Bar')}
                      aria-pressed={desktopLyricsVisible}
                      title={t(language, '桌面歌词', 'Lyrics Bar')}
                      className={`gap-1 px-2 text-[11.5px] font-semibold ${desktopLyricsVisible ? 'text-violet-500 dark:text-violet-300' : ''}`}
                      onClick={handleToggleDesktopLyrics}
                    >
                      <HugeiconsIcon icon={Message01Icon} className="size-3.5 shrink-0" />
                      <span>{t(language, '词', 'Lyr')}</span>
                    </GlassButtonGroupItem>
                    <GlassButtonGroupItem
                      aria-label={t(language, '声学 EQ', 'Sound Lab')}
                      aria-pressed={sleepRemainingSec > 0 || eqPreset !== 'flat'}
                      title={t(language, '声学 EQ', 'Sound Lab')}
                      className={`gap-1 px-2 text-[11px] font-semibold ${sleepRemainingSec > 0 || eqPreset !== 'flat' ? 'text-violet-500 dark:text-violet-300' : ''}`}
                      onClick={() => setShowSoundLab(true)}
                    >
                      <span>
                        {sleepRemainingSec > 0
                          ? `${Math.floor(sleepRemainingSec / 60)}:${String(sleepRemainingSec % 60).padStart(2, '0')}`
                          : 'EQ'}
                      </span>
                    </GlassButtonGroupItem>
                    <GlassButtonGroupSeparator />
                    <GlassButtonGroupItem
                      aria-label={t(language, '播放队列', 'Queue')}
                      title={t(language, '播放队列', 'Queue')}
                      className="!size-8 px-0"
                      onClick={() => setNav('library')}
                    >
                      <HugeiconsIcon icon={Queue01Icon} />
                    </GlassButtonGroupItem>
                    <GlassButtonGroupItem
                      aria-label={t(language, '空间音效', 'Vinyl Studio')}
                      title={t(language, '空间音效', 'Vinyl Studio')}
                      className="!size-8 px-0"
                      onClick={() => setNav('vinyl')}
                    >
                      <HugeiconsIcon icon={HeadphonesIcon} />
                    </GlassButtonGroupItem>
                    <GlassButtonGroupItem
                      aria-label={t(language, '沉浸全屏', 'Immersive Theater')}
                      title={t(language, '沉浸全屏 (⌘⇧F)', 'Immersive Theater (⌘⇧F)')}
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

      {activeTour && (
        <SpotlightTour
          scope={activeTour}
          lang={language}
          darkMode={darkMode}
          accentHex={accent.hex}
          onFinish={() => setActiveTour(null)}
        />
      )}

      {((updateState.status === 'available' &&
        dismissedUpdateVersion !== (updateState.latestVersion ?? 'latest')) ||
        updateState.status === 'downloading' ||
        updateState.status === 'installing') && (
        <div className="fixed inset-0 z-[120] flex items-center justify-center bg-black/45 p-4 backdrop-blur-md">
          <div
            className={`w-full max-w-[460px] rounded-[28px] border p-6 shadow-2xl ${
              darkMode
                ? 'glass-panel-dark border-white/15 text-white'
                : 'glass-panel-light border-black/10 text-zinc-900'
            }`}
          >
            <div className="flex items-center gap-3.5">
              <img
                src="./crystal-logo.png"
                alt="CLAibum"
                className="size-12 shrink-0 rounded-[14px] border border-white/20 object-cover shadow-sm"
              />
              <div className="min-w-0 flex-1">
                <div className="flex flex-wrap items-center gap-2">
                  <h3 className="text-[16px] font-bold tracking-tight">
                    {updateState.status === 'downloading'
                      ? t(language, '正在下载新版本', 'Downloading Update')
                      : updateState.status === 'installing'
                        ? t(language, '正在安装并重启', 'Installing & Relaunching')
                        : t(language, '发现 CLAibum 新版本', 'New CLAibum Update Available')}
                  </h3>
                  {updateState.latestVersion && (
                    <span className="rounded-full border border-emerald-400/35 bg-emerald-500/20 px-2 py-0.5 text-[11px] font-semibold text-emerald-300 tabular-nums">
                      v{appVersion} → v{updateState.latestVersion}
                    </span>
                  )}
                </div>
                <p className="mt-1 text-[12px] opacity-65">
                  {updateState.message || t(language, '已推送新版本更新，可一键自动升级', 'A new release is ready to install')}
                </p>
              </div>
            </div>

            {updateState.releaseNotes && (
              <div
                className={`mt-4 max-h-[180px] overflow-y-auto rounded-[16px] border px-3.5 py-2.5 text-[12.5px] leading-relaxed whitespace-pre-wrap ${
                  darkMode
                    ? 'border-white/10 bg-white/[0.04] text-white/85'
                    : 'border-black/10 bg-black/[0.03] text-zinc-800'
                }`}
              >
                {updateState.releaseNotes}
              </div>
            )}

            {(updateState.status === 'downloading' || updateState.status === 'installing') && (
              <div className="mt-4 space-y-1.5">
                <div className="h-2 w-full overflow-hidden rounded-full bg-white/15">
                  <div
                    className="h-full rounded-full transition-all duration-200"
                    style={{
                      width: `${Math.min(100, Math.max(4, updateState.progress ?? (updateState.status === 'installing' ? 100 : 8)))}%`,
                      background: accent.hex,
                    }}
                  />
                </div>
                <div className="flex items-center justify-between text-[11px] opacity-65 tabular-nums">
                  <span>{updateState.message}</span>
                  <span>{updateState.progress ?? (updateState.status === 'installing' ? 100 : 0)}%</span>
                </div>
              </div>
            )}

            <div className="mt-5 flex flex-wrap items-center justify-end gap-2">
              {updateState.status === 'available' && (
                <button
                  type="button"
                  onClick={() => setDismissedUpdateVersion(updateState.latestVersion ?? 'latest')}
                  className={`rounded-full border px-3.5 py-1.5 text-[12.5px] font-medium transition ${
                    darkMode
                      ? 'border-white/15 bg-white/5 text-white/75 hover:bg-white/10'
                      : 'border-black/10 bg-black/5 text-zinc-700 hover:bg-black/10'
                  }`}
                >
                  {t(language, '稍后提醒', 'Later')}
                </button>
              )}
              {updateState.releaseUrl && updateState.status === 'available' && (
                <button
                  type="button"
                  onClick={() => {
                    if (isNativeHost) postNative({ type: 'openExternalURL', url: updateState.releaseUrl! })
                    else window.open(updateState.releaseUrl!, '_blank', 'noopener,noreferrer')
                  }}
                  className={`rounded-full border px-3.5 py-1.5 text-[12.5px] font-medium transition ${
                    darkMode
                      ? 'border-white/15 bg-white/10 text-white hover:bg-white/15'
                      : 'border-black/15 bg-black/5 text-zinc-800 hover:bg-black/10'
                  }`}
                >
                  {t(language, '前往 GitHub 下载', 'Download on GitHub')}
                </button>
              )}
              {updateState.status === 'available' && updateState.downloadUrl && (
                <button
                  type="button"
                  onClick={() => handleInstallUpdate(updateState.downloadUrl!, updateState.latestVersion)}
                  className="rounded-full px-4 py-1.5 text-[12.5px] font-semibold text-white shadow-md transition hover:brightness-110"
                  style={{ background: accent.hex }}
                >
                  {t(language, '立即更新并重启', 'Update & Relaunch')}
                </button>
              )}
            </div>
          </div>
        </div>
      )}

      <SoundLabSheet
        open={showSoundLab}
        onClose={() => setShowSoundLab(false)}
        darkMode={darkMode}
        lang={language}
        accentHex={accent.hex}
        eqPreset={eqPreset}
        eqBands={eqBands}
        crossfade={crossfade}
        sleepRemainingSec={sleepRemainingSec}
        onSelectPreset={(presetId) => {
          setEqPreset(presetId)
          setEqBands(EQ_PRESETS[presetId]?.bands ?? EQ_PRESETS.flat.bands)
          if (isNativeHost) postNative({ type: 'setEqPreset', preset: presetId })
        }}
        onChangeBands={(bands) => {
          setEqPreset('custom')
          setEqBands(bands)
          if (isNativeHost) postNative({ type: 'setEqBands', bands })
        }}
        onChangeCrossfade={(sec) => {
          setCrossfade(sec)
          if (isNativeHost) postNative({ type: 'setCrossfade', seconds: sec })
        }}
        onSetSleepTimer={(mins) => {
          setSleepRemainingSec(mins * 60)
          if (isNativeHost) postNative({ type: 'setSleepTimer', minutes: mins })
        }}
      />

      <MoodRadioSheet
        open={showMoodRadio}
        onClose={() => setShowMoodRadio(false)}
        darkMode={darkMode}
        lang={language}
        activeMood={activeMood}
        onSelectMood={handleSelectMood}
        onClearMood={() => {
          setActiveMood(null)
          toast.info(t(language, '已退出情绪电台', 'Exited Mood Radio'))
        }}
      />

      <ListeningInsightsModal
        open={showInsights}
        onClose={() => setShowInsights(false)}
        darkMode={darkMode}
        lang={language}
        accentHex={accent.hex}
        stats={listeningStatsRef.current}
        fallbackTracks={albums.slice(0, 6).map((a) => ({ id: a.id, title: a.title, artist: a.artist, album: a.album, artwork: a.artworkUrl }))}
        onSavePoster={(dataUrl, filename) => {
          if (isNativeHost) {
            postNative({ type: 'savePosterImage', base64: dataUrl, filename })
          } else {
            const link = document.createElement('a')
            link.href = dataUrl
            link.download = filename
            link.click()
            toast.success(t(language, '黑胶听歌海报已保存', 'Vinyl poster downloaded'))
          }
        }}
      />

      {/* Foreground Holiday Limited Overlay (falls over UI & accumulates along bottom edge) */}
      <SeasonalOverlay
        edition={effectiveSeasonalEdition}
        density={seasonalDensity}
        speed={seasonalSpeed}
        accumulation={seasonalAccumulation}
        sceneEnabled={seasonalSceneEnabled}
        sceneDensity={seasonalSceneDensity}
        winterElements={winterSceneElements}
        darkMode={darkMode}
        previewSecondsLeft={seasonalPreview?.secondsLeft ?? null}
        lang={language}
      />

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
