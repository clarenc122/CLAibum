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

export type NativeSyncPayload = {
  playlists?: NativePlaylistPayload[]
  selectedPlaylistId?: string
  hasRealTracks?: boolean
  tracks?: NativeTrackPayload[]
  activeTrackId?: string
  playing?: boolean
  progressSec?: number
  durationSec?: number
  volume?: number
  shuffle?: boolean
  repeat?: boolean
  services?: NativeServicePayload[]
  darkMode?: boolean
  statusMessage?: string | null
  lyrics?: string[]
  lyricIndex?: number
  cacheCount?: number
  cacheLabel?: string
  audioDevices?: NativeAudioDevice[]
  selectedAudioDevice?: string
  crossfade?: number
  dynamicAura?: boolean
  exclusiveMode?: boolean
  preloadLossless?: boolean
}

export type NativeTickPayload = {
  activeTrackId?: string
  playing?: boolean
  progressSec?: number
  durationSec?: number
  volume?: number
  statusMessage?: string | null
  lyrics?: string[]
  lyricIndex?: number
}

export type NativeCommand =
  | 'immersive'
  | 'search'
  | 'next'
  | 'prev'
  | 'togglePlay'
  | 'navNext'
  | 'navPrev'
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
    __crystalVoiceResult?: (query: string) => void
    __crystalNotice?: (message: string) => void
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
): () => void {
  window.__crystalSync = onSync
  if (onTick) window.__crystalTick = onTick
  if (onCommand) window.__crystalCommand = onCommand
  if (onVoiceResult) window.__crystalVoiceResult = onVoiceResult
  if (onNotice) window.__crystalNotice = onNotice
  return () => {
    if (window.__crystalSync === onSync) delete window.__crystalSync
    if (onTick && window.__crystalTick === onTick) delete window.__crystalTick
    if (onCommand && window.__crystalCommand === onCommand) delete window.__crystalCommand
    if (onVoiceResult && window.__crystalVoiceResult === onVoiceResult) delete window.__crystalVoiceResult
    if (onNotice && window.__crystalNotice === onNotice) delete window.__crystalNotice
  }
}
