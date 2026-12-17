export type LyricCue = {
  text: string
  time?: number
  words?: { time: number; text: string }[]
}

export type NativePlaylistPayload = {
  value: string
  label: string
  count: number
}

export type NativeTrackPayload = {
  id: string
  rawId?: string
  source?: string
  accountId?: string
  index: number
  title: string
  artist: string
  album: string
  year?: string
  format?: string
  bitrate?: string
  dynamicRange?: string
  durationSec: number
  durationLabel?: string
  artworkUrl?: string
  lyrics?: { time: string; line: string }[]
}

export type NativeServicePayload = {
  id: string
  name: string
  subtitle: string
  badge: string
  badgeClass: string
  auraGradient: string
  tracksCount: string
  connected: boolean
  autoSync: boolean
}

export type NativeAudioDevice = {
  value: string
  label: string
}

export type IslandMode = 'auto' | 'primary' | 'all' | 'custom'
export type IslandStyle = 'notch' | 'pill'
export type IslandDisplays = {
  mode: IslandMode
  glassEnabled: boolean
  glassHeight: number
  offline: number
  screens: {
    id: string
    name: string
    width: number
    height: number
    primary: boolean
    builtin: boolean
    native: boolean
    notched: boolean
    selected: boolean
    style: IslandStyle
  }[]
}

export type ProFinishId = 'iridescent' | 'cyberHolo' | 'auroraMint' | 'chameleon' | 'custom'
export type ProDiscMaterialId = 'holoPrism' | 'crystalGlass' | 'neonObsidian' | 'standard'
export type UltraVisualizerId = 'off' | 'holoRing' | 'cyberRibbon' | 'prismMatrix' | 'liquidPlasma'
export type ProConfig = {
  enabled: boolean
  finish: ProFinishId
  discMaterial: ProDiscMaterialId
  islandGlow: boolean
  timeKey: boolean
  customColors: [string, string, string]
  edgeAura: number
  stageVisualizer: UltraVisualizerId
}

export type SpatialRoomPresetId =
  | 'hall'
  | 'bathroom'
  | 'vinyl'
  | 'cosmos'
  | 'studio'
  | 'smallRoom'
  | 'opera'
  | 'stadium'
  | 'cinema'
  | 'underground'
  | 'plaza'

export type SoundLabFXConfig = {
  atmospherePreset: 'off' | 'sovereign360' | 'harman' | 'harman9d' | 'slowedReverb' | 'bathroom' | 'gramophone' | 'surround8d' | 'surround9d' | 'custom'
  surroundMode: 'off' | '8d' | '9d' | '360' | 'manual' | 'infinity'
  infinityReturnMode: 'off' | '8d' | '9d' | '360' | 'manual'
  infinityStrength: number
  infinityPulse: number
  infinityPeriod: number
  orbitSpeed: number
  orbitRadius: number
  elevationDepth: number
  manualAngleDeg: number
  manualElevation: number
  playbackRate: number
  preservePitch: boolean
  reverbMix: number
  reverbRoom: SpatialRoomPresetId
  vinylCrackle: number
  bassPunch: number
  stereoWidth: number
  harmanTone: boolean
  autoLoudness: boolean
  spatialDistance?: number
  roomSize?: number
  wallReflection?: number
  earlyReflection?: number
}

export type NativeSyncPayload = {
  islandDisplays?: IslandDisplays
  language?: 'zh' | 'en'
  playlists?: NativePlaylistPayload[]
  selectedPlaylistId?: string
  hasRealTracks?: boolean
  tracks?: NativeTrackPayload[]
  activeTrackId?: string
  activeQueueIndex?: number
  playing?: boolean
  progressSec?: number
  durationSec?: number
  volume?: number
  shuffle?: boolean
  repeat?: boolean
  services?: NativeServicePayload[]
  darkMode?: boolean
  appearanceMode?: 'system' | 'light' | 'dark'
  statusMessage?: string | null
  lyricCues?: LyricCue[]
  lyricIndex?: number
  cacheCount?: number
  cacheLabel?: string
  audioDevices?: NativeAudioDevice[]
  selectedAudioDevice?: string
  crossfade?: number
  dynamicAura?: boolean
  exclusiveMode?: boolean
  preloadLossless?: boolean
  appVersion?: string
  appBuild?: string
  autoCheckUpdates?: boolean
  updateChannel?: 'stable' | 'beta'
  lastUpdateCheck?: string
  ignitionEnabled?: boolean
  ignitionSound?: boolean
  ignitionMode?: 'odyssey' | 'full' | 'lite' | 'logoOnly' | 'direct'
  ignitionSpeed?: 'fast' | 'standard' | 'cinematic'
  ignitionTheme?: 'orbital' | 'amethyst' | 'sakura' | 'solar' | 'emerald'
  ignitionStyle?: 'grandOdyssey' | 'orbital' | 'liquidGlass' | 'acousticWave' | 'eclipseHalo'
  ignitionSpotlight?: number
  ignitionParticles?: number
  ignitionVolume?: number
  vinyl3DStyle?: 'arcane' | 'cyber' | 'sakura' | 'solar' | 'emerald' | 'classic' | 'custom'
  vinyl3DForm?: 'vinyl' | 'armillary' | 'lotus' | 'prism' | 'vortex' | 'chrono'
  vinyl3DParticleForm?: 'stardust' | 'galaxy' | 'flow' | 'cosmos' | 'supernova' | 'vortex' | 'aurora'
  vinyl3DSpectrumStyle?: 'bars' | 'wave' | 'orbs' | 'off'
  vinyl3DRingCount?: number
  vinyl3DShardCount?: number
  vinyl3DCustomPrimary?: string
  vinyl3DCustomSecondary?: string
  vinyl3DCustomAccent?: string
  vinyl3DScale?: number
  vinyl3DSpinSpeed?: number
  vinyl3DParticles?: boolean
  vinyl3DShowRings?: boolean
  vinyl3DGlow?: number
  hasCustomBg?: boolean
  customBgVersion?: number
  bgPreset?: 'none' | 'custom' | 'nebula' | 'aurora' | 'sakura' | 'obsidian' | 'sunset'
  bgBlur?: number
  bgDim?: number
  particleStyle?: 'off' | 'starlight' | 'sakura' | 'prism' | 'aurora' | 'sparks'
  particleDensity?: number
  particleSpeed?: number
  particleAudioReactive?: boolean
  autoPauseOnDisconnect?: boolean
  autoPauseOnSleep?: boolean
  showIsland?: boolean
  unifiedTrackIds?: string[]
  showMenuBarStatus?: boolean
  trackpadSwipeEnabled?: boolean
  pinchToTheater?: boolean
  skipInterval?: number
  legacyPerfMode?: 'auto' | 'simplified' | 'full'
  legacyPerfActive?: boolean
  macOSMajorVersion?: number
  macOSVersionLabel?: string
  isLegacyMacOS?: boolean
  desktopLyricsVisible?: boolean
  eqPreset?: string
  eqBands?: number[]
  soundLabFX?: Partial<SoundLabFXConfig>
  proConfig?: Partial<ProConfig>
  sleepTimerRemainingSec?: number
}

export type NativeTickPayload = {
  activeTrackId?: string
  activeQueueIndex?: number
  activeArtworkUrl?: string
  playing?: boolean
  progressSec?: number
  durationSec?: number
  volume?: number
  shuffle?: boolean
  repeat?: boolean
  statusMessage?: string | null
  lyricCues?: LyricCue[]
  lyricIndex?: number
  desktopLyricsVisible?: boolean
  sleepTimerRemainingSec?: number
}

export type NativeAlbumScroll = {
  delta: number
  ended: boolean
}

export type NativeVoiceState = {
  listening: boolean
  level: number
  transcript: string
}

export type NativeUpdateState = {
  status: 'idle' | 'checking' | 'upToDate' | 'available' | 'downloading' | 'installing' | 'error'
  currentVersion?: string
  latestVersion?: string
  build?: string
  releaseUrl?: string
  downloadUrl?: string
  releaseNotes?: string
  progress?: number
  lastChecked?: string
  message?: string
}

export type NativeCommand =
  | 'immersive'
  | 'enterImmersive'
  | 'exitImmersive'
  | 'search'
  | 'next'
  | 'prev'
  | 'togglePlay'
  | 'navNext'
  | 'navPrev'
  | 'albumNext'
  | 'albumPrev'
  | 'openSettings'

declare global {
  interface Window {
    webkit?: {
      messageHandlers?: {
        crystal?: {
          postMessage: (body: unknown) => void
        }
      }
    }
    __crystalSync?: (payload: NativeSyncPayload) => void
    __crystalTick?: (payload: NativeTickPayload) => void
    __crystalCommand?: (cmd: NativeCommand) => void
    __crystalAlbumScroll?: (payload: NativeAlbumScroll) => void
    __crystalVoiceResult?: (query: string) => void
    __crystalVoiceState?: (state: NativeVoiceState) => void
    __crystalNotice?: (message: string) => void
    __crystalUpdateState?: (state: NativeUpdateState) => void
  }
}

export const isNativeHost =
  typeof window !== 'undefined' && Boolean(window.webkit?.messageHandlers?.crystal)

export function postNative(message: Record<string, unknown>): void {
  if (!isNativeHost) return
  try {
    window.webkit?.messageHandlers?.crystal?.postMessage(message)
  } catch {
    // Ignore transient bridge errors during teardown
  }
}

export function subscribeNativeSync(
  onSync: (payload: NativeSyncPayload) => void,
  onTick?: (payload: NativeTickPayload) => void,
  onCommand?: (cmd: NativeCommand) => void,
  onVoiceResult?: (query: string) => void,
  onNotice?: (message: string) => void,
  onVoiceState?: (state: NativeVoiceState) => void,
  onUpdateState?: (state: NativeUpdateState) => void,
): () => void {
  window.__crystalSync = onSync
  if (onTick) window.__crystalTick = onTick
  if (onCommand) window.__crystalCommand = onCommand
  if (onVoiceResult) window.__crystalVoiceResult = onVoiceResult
  if (onNotice) window.__crystalNotice = onNotice
  if (onVoiceState) window.__crystalVoiceState = onVoiceState
  if (onUpdateState) window.__crystalUpdateState = onUpdateState
  return () => {
    if (window.__crystalSync === onSync) delete window.__crystalSync
    if (onTick && window.__crystalTick === onTick) delete window.__crystalTick
    if (onCommand && window.__crystalCommand === onCommand) delete window.__crystalCommand
    if (onVoiceResult && window.__crystalVoiceResult === onVoiceResult) delete window.__crystalVoiceResult
    if (onNotice && window.__crystalNotice === onNotice) delete window.__crystalNotice
    if (onVoiceState && window.__crystalVoiceState === onVoiceState) delete window.__crystalVoiceState
    if (onUpdateState && window.__crystalUpdateState === onUpdateState) delete window.__crystalUpdateState
  }
}
