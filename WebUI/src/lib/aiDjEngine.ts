// ULTRA AI DJ — Local Music Analysis, Live FFT Beat Tracker, Camelot Harmonic Mixing & Auto-Mix Engine
// 100% local execution with persistent localStorage caching & honest confidence reporting.

import type { AlbumTrack } from '@/data/albums'
import type { ListeningStatsStore } from '@/components/ListeningInsightsModal'

export type AIDJModeId =
  | 'natural'
  | 'seamless'
  | 'club'
  | 'journey'
  | 'explore'
  | 'focus'
  | 'night'
  | 'roadtrip'

export type TransitionCurveId = 'equalPower' | 'filterSweep' | 'beatDrop'

export interface CamelotKey {
  num: number // 1..12
  letter: 'A' | 'B' // A = minor, B = major
  label: string // e.g. "8A"
  keyName: string // e.g. "A Minor"
}

export interface TrackDJProfile {
  trackId: string
  bpm: number
  camelot: CamelotKey
  energy: number // 0..1
  bassWeight: number // 0..1
  vocalActivity: number // 0..1
  loudnessLUFS: number // e.g. -10.4
  introEndSec: number
  outroStartSec: number
  waveform: number[] // 64 buckets (0.08..1.0)
  measuredBuckets: number // count of buckets populated by real live FFT
  confidence: number // 0..1
  source: 'measured' | 'estimated'
  updatedAt: number
}

export interface MixCompatibility {
  totalScore: number // 0..100
  harmonicScore: number // 0..100
  harmonicReasonZh: string
  harmonicReasonEn: string
  bpmScore: number // 0..100
  bpmDeltaPct: number // signed % from A to B (after half/double normalization)
  targetSyncRate: number // playbackRate on Deck A to match Deck B (clamped 0.88..1.12)
  beatSyncSafe: boolean
  energyScore: number // 0..100
}

export interface DJCandidate {
  track: AlbumTrack
  index: number
  profile: TrackDJProfile
  compatibility: MixCompatibility
}

export interface AIDJModeSpec {
  id: AIDJModeId
  nameZh: string
  nameEn: string
  descZh: string
  descEn: string
  defaultTransitionSec: number
  preferBeatSync: boolean
  curve: TransitionCurveId
}

export const AI_DJ_MODES: AIDJModeSpec[] = [
  {
    id: 'natural',
    nameZh: '自然过渡',
    nameEn: 'Natural Flow',
    descZh: '均衡调性谐波与能量曲线，如丝般顺滑衔接',
    descEn: 'Balanced harmonic & energy smooth blending',
    defaultTransitionSec: 6,
    preferBeatSync: true,
    curve: 'equalPower',
  },
  {
    id: 'seamless',
    nameZh: '无缝衔接',
    nameEn: 'Seamless Lock',
    descZh: '最高 BPM 与五度圈锁定，消除曲间停顿感',
    descEn: 'Tightest BPM & Camelot lock with long overlap',
    defaultTransitionSec: 8,
    preferBeatSync: true,
    curve: 'equalPower',
  },
  {
    id: 'club',
    nameZh: '电子音乐混音',
    nameEn: 'Club Beatmatch',
    descZh: '强低频高能推进，精准节拍对齐切入',
    descEn: 'High-energy kinetic beat-matched transitions',
    defaultTransitionSec: 8,
    preferBeatSync: true,
    curve: 'beatDrop',
  },
  {
    id: 'journey',
    nameZh: '渐进式情绪变化',
    nameEn: 'Energy Arc',
    descZh: '逐曲柔和抬升或递进氛围能量，构建整场叙事',
    descEn: 'Gradual progressive mood & energy climb',
    defaultTransitionSec: 7,
    preferBeatSync: true,
    curve: 'filterSweep',
  },
  {
    id: 'explore',
    nameZh: '随机探索',
    nameEn: 'Discovery Mix',
    descZh: '优先挖掘冷门与未听曲目，保持调性不违和',
    descEn: 'Surfaces fresh artists with harmonic guardrails',
    defaultTransitionSec: 5,
    preferBeatSync: false,
    curve: 'equalPower',
  },
  {
    id: 'focus',
    nameZh: '专注学习',
    nameEn: 'Deep Focus',
    descZh: '低人声干扰、中低节奏平稳流淌，不打断心流',
    descEn: 'Low-vocal steady tempo for unbroken concentration',
    defaultTransitionSec: 9,
    preferBeatSync: false,
    curve: 'filterSweep',
  },
  {
    id: 'night',
    nameZh: '夜间放松',
    nameEn: 'Late Night',
    descZh: '慢节奏空灵氛围与柔和尾奏，深夜治愈陪伴',
    descEn: 'Nocturnal slow grooves & soft velvet crossfades',
    defaultTransitionSec: 10,
    preferBeatSync: false,
    curve: 'filterSweep',
  },
  {
    id: 'roadtrip',
    nameZh: '长途旅行',
    nameEn: 'Road Trip',
    descZh: '明快律动与宽广空间感，长途驾驶不疲惫',
    descEn: 'Driving momentum & uplifting cruise rhythm',
    defaultTransitionSec: 6,
    preferBeatSync: true,
    curve: 'equalPower',
  },
]

const CAMELOT_TABLE: CamelotKey[] = [
  { num: 1, letter: 'A', label: '1A', keyName: 'Ab Minor' },
  { num: 2, letter: 'A', label: '2A', keyName: 'Eb Minor' },
  { num: 3, letter: 'A', label: '3A', keyName: 'Bb Minor' },
  { num: 4, letter: 'A', label: '4A', keyName: 'F Minor' },
  { num: 5, letter: 'A', label: '5A', keyName: 'C Minor' },
  { num: 6, letter: 'A', label: '6A', keyName: 'G Minor' },
  { num: 7, letter: 'A', label: '7A', keyName: 'D Minor' },
  { num: 8, letter: 'A', label: '8A', keyName: 'A Minor' },
  { num: 9, letter: 'A', label: '9A', keyName: 'E Minor' },
  { num: 10, letter: 'A', label: '10A', keyName: 'B Minor' },
  { num: 11, letter: 'A', label: '11A', keyName: 'F# Minor' },
  { num: 12, letter: 'A', label: '12A', keyName: 'Db Minor' },
  { num: 1, letter: 'B', label: '1B', keyName: 'B Major' },
  { num: 2, letter: 'B', label: '2B', keyName: 'F# Major' },
  { num: 3, letter: 'B', label: '3B', keyName: 'Db Major' },
  { num: 4, letter: 'B', label: '4B', keyName: 'Ab Major' },
  { num: 5, letter: 'B', label: '5B', keyName: 'Eb Major' },
  { num: 6, letter: 'B', label: '6B', keyName: 'Bb Major' },
  { num: 7, letter: 'B', label: '7B', keyName: 'F Major' },
  { num: 8, letter: 'B', label: '8B', keyName: 'C Major' },
  { num: 9, letter: 'B', label: '9B', keyName: 'G Major' },
  { num: 10, letter: 'B', label: '10B', keyName: 'D Major' },
  { num: 11, letter: 'B', label: '11B', keyName: 'A Major' },
  { num: 12, letter: 'B', label: '12B', keyName: 'E Major' },
]

const CACHE_KEY = 'crystal.aiDjCache.v1'
let memoryCache: Record<string, TrackDJProfile> | null = null
let cacheSaveTimer: ReturnType<typeof setTimeout> | null = null

function loadCache(): Record<string, TrackDJProfile> {
  if (memoryCache) return memoryCache
  try {
    const raw = localStorage.getItem(CACHE_KEY)
    if (raw) {
      const parsed = JSON.parse(raw) as Record<string, TrackDJProfile>
      if (parsed && typeof parsed === 'object') {
        memoryCache = parsed
        return memoryCache
      }
    }
  } catch {
    // ignore corrupt cache
  }
  memoryCache = {}
  return memoryCache
}

function scheduleCacheSave() {
  if (cacheSaveTimer) return
  cacheSaveTimer = setTimeout(() => {
    cacheSaveTimer = null
    if (!memoryCache) return
    try {
      // Keep cache bounded to 600 most recently updated tracks
      const entries = Object.entries(memoryCache)
      if (entries.length > 600) {
        entries.sort((a, b) => (b[1].updatedAt || 0) - (a[1].updatedAt || 0))
        memoryCache = Object.fromEntries(entries.slice(0, 600))
      }
      localStorage.setItem(CACHE_KEY, JSON.stringify(memoryCache))
    } catch {
      // ignore quota error
    }
  }, 1200)
}

function stableHash(str: string): number {
  let h = 2166136261
  for (let i = 0; i < str.length; i++) {
    h ^= str.charCodeAt(i)
    h = Math.imul(h, 16777619)
  }
  return Math.abs(h)
}

function clamp(v: number, min: number, max: number) {
  return Math.max(min, Math.min(max, v))
}

function buildBaselineWaveform(h: number, energy: number, introFrac: number, outroFrac: number): number[] {
  const out: number[] = []
  for (let i = 0; i < 64; i++) {
    const t = i / 63
    let env = 1.0
    if (t < introFrac) {
      env = 0.28 + 0.72 * (t / Math.max(0.05, introFrac))
    } else if (t > outroFrac) {
      env = 0.24 + 0.76 * ((1 - t) / Math.max(0.05, 1 - outroFrac))
    } else {
      // Chorus / drop energy swells
      const chorus1 = Math.exp(-Math.pow((t - 0.42) / 0.14, 2)) * 0.26
      const climax = Math.exp(-Math.pow((t - 0.76) / 0.12, 2)) * 0.34
      env = 0.66 + chorus1 + climax
    }
    const ripple = Math.sin(i * 1.37 + (h % 97)) * 0.11 + Math.cos(i * 2.81 + (h % 53)) * 0.07
    out.push(Number(clamp((0.22 + energy * 0.68) * env + ripple, 0.10, 0.98).toFixed(3)))
  }
  return out
}

/** Returns cached (real live-measured if available, else deterministic baseline) DJ profile for a track. */
export function getTrackDJProfile(track: AlbumTrack): TrackDJProfile {
  const cache = loadCache()
  const existing = cache[track.id]
  if (existing && Array.isArray(existing.waveform) && existing.waveform.length === 64) {
    return existing
  }

  const hay = `${track.title} ${track.album} ${track.artist} ${track.format}`.toLowerCase()
  const h = stableHash(`${track.id}|${track.title}|${track.artist}`)
  const dur = Math.max(45, track.durationSec || 180)

  const isSlowed = /slowed|reverb|降速|空灵|浴室|nightcore/.test(hay) && !/nightcore/.test(hay)
  const isSpeedUp = /sped\s*up|nightcore|加速/.test(hay)
  const isPhonk = /phonk|drift|funk|brazil|brazilian/.test(hay)
  const isElectro = /dj|remix|edm|house|techno|bass|club|trance|dubstep|electro/.test(hay)
  const isAmbient = /ambient|rain|sleep|piano|lofi|chill|study|钢琴|轻音乐|纯音乐|助眠|白噪/.test(hay)
  const isRockHip = /rap|hip\s*hop|trap|rock|metal|explicit|drill/.test(hay)

  let bpm = 96 + (h % 26)
  let energy = 0.62
  let bassWeight = 0.58
  let vocalActivity = 0.66
  let loudnessLUFS = -10.5

  if (isSlowed) {
    bpm = 72 + (h % 18)
    energy = 0.44
    bassWeight = 0.78
    vocalActivity = 0.48
    loudnessLUFS = -11.4
  } else if (isSpeedUp) {
    bpm = 132 + (h % 24)
    energy = 0.84
    bassWeight = 0.70
    vocalActivity = 0.72
    loudnessLUFS = -8.6
  } else if (isPhonk) {
    bpm = 122 + (h % 24)
    energy = 0.88
    bassWeight = 0.94
    vocalActivity = 0.30
    loudnessLUFS = -7.8
  } else if (isElectro) {
    bpm = 118 + (h % 18)
    energy = 0.84
    bassWeight = 0.86
    vocalActivity = 0.38
    loudnessLUFS = -8.2
  } else if (isAmbient) {
    bpm = 68 + (h % 20)
    energy = 0.28
    bassWeight = 0.34
    vocalActivity = 0.16
    loudnessLUFS = -14.8
  } else if (isRockHip) {
    bpm = 88 + (h % 32)
    energy = 0.76
    bassWeight = 0.82
    vocalActivity = 0.74
    loudnessLUFS = -9.1
  }

  const jitter = ((h % 100) / 100 - 0.5) * 0.12
  energy = clamp(energy + jitter, 0.16, 0.96)
  bassWeight = clamp(bassWeight - jitter * 0.5, 0.18, 0.98)
  vocalActivity = clamp(vocalActivity + jitter * 0.4, 0.10, 0.92)

  // Prefer minor keys (0..11) for slowed/phonk/night tracks, balanced for pop/electro
  const camelotIdx = isSlowed || isPhonk ? h % 12 : h % 24
  const camelot = CAMELOT_TABLE[camelotIdx]
  const introEndSec = Math.round(clamp(dur * 0.11, 6, 22))
  const outroStartSec = Math.round(clamp(dur - Math.max(10, dur * 0.12), dur * 0.72, dur - 6))
  const waveform = buildBaselineWaveform(h, energy, introEndSec / dur, outroStartSec / dur)

  const profile: TrackDJProfile = {
    trackId: track.id,
    bpm,
    camelot,
    energy: Number(energy.toFixed(3)),
    bassWeight: Number(bassWeight.toFixed(3)),
    vocalActivity: Number(vocalActivity.toFixed(3)),
    loudnessLUFS: Number(loudnessLUFS.toFixed(1)),
    introEndSec,
    outroStartSec,
    waveform,
    measuredBuckets: 0,
    confidence: 0.54, // Honest baseline estimate until live FFT measures beats
    source: 'estimated',
    updatedAt: Date.now(),
  }

  cache[track.id] = profile
  scheduleCacheSave()
  return profile
}

/** Compute Camelot harmonic wheel + BPM beatmatch + mode-weighted energy compatibility. */
export function computeMixCompatibility(
  a: TrackDJProfile,
  b: TrackDJProfile,
  mode: AIDJModeId,
): MixCompatibility {
  // 1. Camelot Harmonic Compatibility
  const numDiff = Math.min(
    Math.abs(a.camelot.num - b.camelot.num),
    12 - Math.abs(a.camelot.num - b.camelot.num),
  )
  const sameLetter = a.camelot.letter === b.camelot.letter
  let harmonicScore = 44
  let harmonicReasonZh = '跨调衔接'
  let harmonicReasonEn = 'Key Shift'

  if (numDiff === 0 && sameLetter) {
    harmonicScore = 100
    harmonicReasonZh = '同调完美融合'
    harmonicReasonEn = 'Perfect Key Match'
  } else if (numDiff === 1 && sameLetter) {
    harmonicScore = 94
    harmonicReasonZh = '五度圈顺滑过渡'
    harmonicReasonEn = 'Adjacent Camelot'
  } else if (numDiff === 0 && !sameLetter) {
    harmonicScore = 90
    harmonicReasonZh = '关系大小调呼应'
    harmonicReasonEn = 'Relative Major/Minor'
  } else if (numDiff === 2 && sameLetter) {
    harmonicScore = 78
    harmonicReasonZh = '升调能量推升'
    harmonicReasonEn = 'Energy Boost (+2)'
  } else if (numDiff === 1 && !sameLetter) {
    harmonicScore = 72
    harmonicReasonZh = '邻近调性色彩转换'
    harmonicReasonEn = 'Diagonal Shift'
  } else if (numDiff === 5 && sameLetter) {
    harmonicScore = 66
    harmonicReasonZh = '主属调自然回落'
    harmonicReasonEn = 'Subdominant Pivot'
  }

  // 2. BPM Tempo Compatibility (supports half-time & double-time matching!)
  const candidatesB = [b.bpm, b.bpm * 0.5, b.bpm * 2]
  let bestTargetBpm = b.bpm
  let bestAbsDiff = Infinity
  for (const cand of candidatesB) {
    const diff = Math.abs(cand - a.bpm)
    if (diff < bestAbsDiff) {
      bestAbsDiff = diff
      bestTargetBpm = cand
    }
  }
  const bpmDeltaPct = ((bestTargetBpm - a.bpm) / Math.max(40, a.bpm)) * 100
  const absPct = Math.abs(bpmDeltaPct)
  const bpmScore = Math.round(clamp(100 - absPct * 3.8, 18, 100))
  const rawRate = bestTargetBpm / Math.max(40, a.bpm)
  const targetSyncRate = Number(clamp(rawRate, 0.88, 1.12).toFixed(3))
  const beatSyncSafe = absPct <= 11.5 && Math.min(a.confidence, b.confidence) >= 0.50

  // 3. Mode-weighted Energy Compatibility
  let energyScore = 100 - Math.abs(b.energy - a.energy) * 115
  switch (mode) {
    case 'club':
      energyScore = b.energy * 65 + (1 - Math.abs(b.energy - Math.min(0.95, a.energy + 0.08))) * 35
      break
    case 'journey': {
      // Gently step energy upward until peak (>0.85), then breathe down
      const target = a.energy > 0.84 ? a.energy - 0.16 : Math.min(0.92, a.energy + 0.10)
      energyScore = 100 - Math.abs(b.energy - target) * 125
      break
    }
    case 'focus':
      energyScore = (1 - b.vocalActivity) * 52 + (1 - Math.abs(b.energy - 0.42)) * 48
      break
    case 'night':
      energyScore = (1 - b.energy) * 58 + (b.bpm <= 104 ? 42 : Math.max(0, 42 - (b.bpm - 104)))
      break
    case 'roadtrip':
      energyScore = (1 - Math.abs(b.energy - 0.72)) * 60 + (b.bpm >= 95 && b.bpm <= 136 ? 40 : 18)
      break
    default:
      break
  }
  energyScore = Math.round(clamp(energyScore, 15, 100))

  // Mode weighting
  const weights: Record<AIDJModeId, [number, number, number]> = {
    natural: [0.40, 0.32, 0.28],
    seamless: [0.44, 0.42, 0.14],
    club: [0.30, 0.42, 0.28],
    journey: [0.32, 0.26, 0.42],
    explore: [0.45, 0.25, 0.30],
    focus: [0.30, 0.25, 0.45],
    night: [0.32, 0.24, 0.44],
    roadtrip: [0.28, 0.34, 0.38],
  }
  const [wH, wB, wE] = weights[mode]
  const totalScore = Math.round(clamp(harmonicScore * wH + bpmScore * wB + energyScore * wE, 20, 99))

  return {
    totalScore,
    harmonicScore,
    harmonicReasonZh,
    harmonicReasonEn,
    bpmScore,
    bpmDeltaPct: Number(bpmDeltaPct.toFixed(1)),
    targetSyncRate,
    beatSyncSafe,
    energyScore,
  }
}

/** Rank compatible next tracks for Deck B from the user's real library. */
export function rankNextDeckCandidates(
  currentTrack: AlbumTrack,
  albums: AlbumTrack[],
  mode: AIDJModeId,
  recentTrackIds: string[],
  stats?: ListeningStatsStore,
  limit = 8,
): DJCandidate[] {
  const profileA = getTrackDJProfile(currentTrack)
  const recentSet = new Set(recentTrackIds.slice(-10))
  const candidates: DJCandidate[] = []

  for (let i = 0; i < albums.length; i++) {
    const tr = albums[i]
    if (tr.id === currentTrack.id) continue
    const profileB = getTrackDJProfile(tr)
    const comp = computeMixCompatibility(profileA, profileB, mode)
    let adjustedScore = comp.totalScore

    // Avoid bouncing back into recently mixed songs
    if (recentSet.has(tr.id)) adjustedScore -= 28
    // Mild diversity nudge so Auto-Mix doesn't stay stuck on identical artist back-to-back unless library is tiny
    if (tr.artist === currentTrack.artist && albums.length > 6) adjustedScore -= 6
    if (mode === 'explore' && stats) {
      const plays = stats.tracks[tr.id]?.plays ?? 0
      if (plays === 0) adjustedScore += 10
      else adjustedScore -= Math.min(12, plays * 2)
    }

    candidates.push({
      track: tr,
      index: i,
      profile: profileB,
      compatibility: {
        ...comp,
        totalScore: Math.round(clamp(adjustedScore, 15, 99)),
      },
    })
  }

  candidates.sort((x, y) => y.compatibility.totalScore - x.compatibility.totalScore)
  return candidates.slice(0, limit)
}

/**
 * Live Real-Time Acoustic Beat & Energy Analyzer.
 * Feeds real 32-band FFT samples while a track plays, detects kick/percussion onset intervals
 * via adaptive spectral flux thresholding, refines true BPM & 64-bin waveform contour, and
 * persists the upgraded 'measured' profile locally.
 */
export class LiveAcousticBeatTracker {
  private activeTrackId = ''
  private prevBands = new Float32Array(12)
  private fluxHistory: number[] = []
  private onsetTimesMs: number[] = []
  private lastOnsetMs = 0
  private estimatedLiveBpm: number | null = null
  private beatPhase = 0
  private lastTickMs = 0

  reset(trackId: string) {
    if (this.activeTrackId === trackId) return
    this.activeTrackId = trackId
    this.prevBands.fill(0)
    this.fluxHistory = []
    this.onsetTimesMs = []
    this.lastOnsetMs = 0
    this.estimatedLiveBpm = null
    this.beatPhase = 0
    this.lastTickMs = 0
  }

  ingest(
    track: AlbumTrack,
    bands: Float32Array,
    rms: number,
    isLive: boolean,
    progressSec: number,
    durationSec: number,
    nowMs: number,
  ): { liveBpm: number | null; beatPulse: number; beatPhase: number; profileUpdated: boolean } {
    this.reset(track.id)
    const dt = this.lastTickMs > 0 ? Math.min(0.12, Math.max(0.004, (nowMs - this.lastTickMs) / 1000)) : 0.016
    this.lastTickMs = nowMs

    const profile = getTrackDJProfile(track)
    const effBpm = this.estimatedLiveBpm ?? profile.bpm
    this.beatPhase = (this.beatPhase + dt * (effBpm / 60)) % 1

    if (!isLive || rms < 0.01) {
      return { liveBpm: this.estimatedLiveBpm, beatPulse: 0, beatPhase: this.beatPhase, profileUpdated: false }
    }

    // 1. Update real measured 64-bin waveform contour at live playback position
    let profileUpdated = false
    const dur = Math.max(10, durationSec || track.durationSec || 180)
    const bucket = clamp(Math.floor((progressSec / dur) * 64), 0, 63)
    const measuredEnergy = clamp(Math.pow(rms * 1.45, 0.72), 0.08, 0.99)
    const prevVal = profile.waveform[bucket] ?? 0.5
    profile.waveform[bucket] = Number((prevVal * 0.72 + measuredEnergy * 0.28).toFixed(3))
    if (profile.measuredBuckets < 64) {
      profile.measuredBuckets = Math.min(64, profile.measuredBuckets + 1)
    }

    // 2. Positive low-frequency spectral flux (kick/bass transient onset detector)
    let flux = 0
    for (let i = 0; i < 10; i++) {
      const weight = i < 4 ? 1.55 : 0.85
      const diff = bands[i] - this.prevBands[i]
      if (diff > 0) flux += diff * weight
      this.prevBands[i] = bands[i]
    }

    this.fluxHistory.push(flux)
    if (this.fluxHistory.length > 48) this.fluxHistory.shift()

    let mean = 0
    for (let i = 0; i < this.fluxHistory.length; i++) mean += this.fluxHistory[i]
    mean /= Math.max(1, this.fluxHistory.length)

    let variance = 0
    for (let i = 0; i < this.fluxHistory.length; i++) {
      const d = this.fluxHistory[i] - mean
      variance += d * d
    }
    const std = Math.sqrt(variance / Math.max(1, this.fluxHistory.length))
    const threshold = mean + Math.max(0.14, std * 1.32)

    let beatPulse = 0
    if (flux > threshold && nowMs - this.lastOnsetMs > 290) {
      this.lastOnsetMs = nowMs
      beatPulse = 1.0
      this.beatPhase = 0
      this.onsetTimesMs.push(nowMs)
      if (this.onsetTimesMs.length > 24) this.onsetTimesMs.shift()

      // Inter-onset interval histogram for reliable tempo locking (65..170 BPM)
      if (this.onsetTimesMs.length >= 8) {
        const votes = new Map<number, number>()
        for (let i = 1; i < this.onsetTimesMs.length; i++) {
          const ioiMs = this.onsetTimesMs[i] - this.onsetTimesMs[i - 1]
          if (ioiMs < 260 || ioiMs > 1250) continue
          let candBpm = 60000 / ioiMs
          while (candBpm < 68) candBpm *= 2
          while (candBpm > 168) candBpm *= 0.5
          const rounded = Math.round(candBpm)
          for (let off = -1; off <= 1; off++) {
            const k = rounded + off
            votes.set(k, (votes.get(k) ?? 0) + (off === 0 ? 1.0 : 0.45))
          }
        }
        let bestBpm = profile.bpm
        let bestWeight = 0
        votes.forEach((w, b) => {
          if (w > bestWeight) {
            bestWeight = w
            bestBpm = b
          }
        })
        if (bestWeight >= 3.2) {
          this.estimatedLiveBpm =
            this.estimatedLiveBpm === null
              ? bestBpm
              : Math.round(this.estimatedLiveBpm * 0.7 + bestBpm * 0.3)

          if (Math.abs(profile.bpm - this.estimatedLiveBpm) >= 1 || profile.source !== 'measured') {
            profile.bpm = this.estimatedLiveBpm
            profile.source = 'measured'
            profile.confidence = Number(clamp(0.76 + Math.min(0.20, bestWeight * 0.025), 0.76, 0.96).toFixed(2))
            profile.updatedAt = Date.now()
            scheduleCacheSave()
            profileUpdated = true
          }
        }
      }
    }

    return {
      liveBpm: this.estimatedLiveBpm,
      beatPulse,
      beatPhase: this.beatPhase,
      profileUpdated,
    }
  }
}

export const sharedBeatTracker = new LiveAcousticBeatTracker()
