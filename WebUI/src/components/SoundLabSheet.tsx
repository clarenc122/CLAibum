import './sound-glass.css'
import React, { useEffect, useMemo, useRef, useState } from 'react'
import type { ProFinishId, SoundLabFXConfig } from '@/lib/nativeBridge'
import { InfinityLaunch } from './PulseInfinity'
import { infinityDefaults, harmanOrbit, orbitElevation, orbitHz, peakDegrees, spatialLayer } from '@/lib/spatialOrbit'
import { sampleLiveSpectrum } from '@/lib/audioSpectrum'
import { GlassButton, GlassCard } from '@/components/liquid-glass'
import { RangeSlider } from '@/components/liquid-glass/controls/RangeSlider'
import { Switch } from '@/components/liquid-glass/controls/Switch'

const FREQ_LABELS = ['32', '64', '125', '250', '500', '1K', '2K', '4K', '8K', '16K']

export const DEFAULT_SOUND_LAB_FX: SoundLabFXConfig = {
  atmospherePreset: 'off',
  surroundMode: 'off',
  infinityReturnMode: 'off',
  ...infinityDefaults,
  orbitSpeed: 0.9,
  orbitRadius: 0.9,
  elevationDepth: 0.85,
  manualAngleDeg: 0,
  manualElevation: 0,
  playbackRate: 1.0,
  preservePitch: true,
  reverbMix: 0,
  reverbRoom: 'hall',
  vinylCrackle: 0,
  bassPunch: 0,
  stereoWidth: 0,
  harmanTone: false,
  autoLoudness: true,
  spatialDistance: 0.42,
  roomSize: 0.55,
  wallReflection: 0.5,
  earlyReflection: 0.35,
}

const harmanMix = {
  playbackRate: 1.0,
  preservePitch: true,
  reverbMix: 0.16,
  reverbRoom: 'hall',
  vinylCrackle: 0,
  bassPunch: 0.65,
  stereoWidth: 0.65,
  harmanTone: true,
} as const

export const ATMOSPHERE_PRESETS: {
  id: SoundLabFXConfig['atmospherePreset']
  zh: string
  en: string
  subZh: string
  subEn: string
  patch: Partial<SoundLabFXConfig>
}[] = [
  {
    id: 'off',
    zh: '原声直出',
    en: 'Studio Pure',
    subZh: '保留原始录音',
    subEn: 'Original recording',
    patch: {
      atmospherePreset: 'off',
      surroundMode: 'off',
      playbackRate: 1.0,
      preservePitch: true,
      reverbMix: 0,
      reverbRoom: 'hall',
      vinylCrackle: 0,
      bassPunch: 0,
      stereoWidth: 0,
      harmanTone: false,
    },
  },
  {
    id: 'sovereign360',
    zh: '360° 音乐厅',
    en: '360° Sovereign Hall',
    subZh: '人声居中，声场环绕',
    subEn: 'Centered vocals',
    patch: {
      atmospherePreset: 'sovereign360',
      surroundMode: '360',
      orbitSpeed: 0.65,
      orbitRadius: 0.76,
      elevationDepth: 0.8,
      playbackRate: 1.0,
      preservePitch: true,
      reverbMix: 0.36,
      reverbRoom: 'cosmos',
      vinylCrackle: 0,
      bassPunch: 0.72,
      stereoWidth: 0.75,
      harmanTone: true,
    },
  },
  {
    id: 'harman',
    zh: '哈曼卡顿',
    en: 'Harman Cinema',
    subZh: '深沉低频，宽阔声场',
    subEn: 'Deep bass, wide stage',
    patch: {
      atmospherePreset: 'harman',
      surroundMode: 'off',
      ...harmanMix,
    },
  },
  {
    id: 'harman9d',
    zh: '哈曼卡顿 · 9D',
    en: 'Harman · 9D',
    subZh: '360° 环绕 · 垂直 ±50°',
    subEn: '360° orbit · ±50° height',
    patch: {
      atmospherePreset: 'harman9d',
      ...harmanMix,
      ...harmanOrbit,
    },
  },
  {
    id: 'surround8d',
    zh: '8D 水平环绕',
    en: '8D Binaural Orbit',
    subZh: '左右平滑绕行',
    subEn: 'Horizontal motion',
    patch: {
      atmospherePreset: 'surround8d',
      surroundMode: '8d',
      orbitSpeed: 0.72,
      orbitRadius: 0.78,
      elevationDepth: 0,
      playbackRate: 1.0,
      preservePitch: true,
      reverbMix: 0.24,
      reverbRoom: 'hall',
      vinylCrackle: 0,
      bassPunch: 0.48,
      stereoWidth: 0.45,
      harmanTone: true,
    },
  },
  {
    id: 'surround9d',
    zh: '9D 球幕沉浸',
    en: '9D Spherical Dome',
    subZh: '上下起伏，空间混响',
    subEn: 'Height and ambience',
    patch: {
      atmospherePreset: 'surround9d',
      surroundMode: '9d',
      orbitSpeed: 0.68,
      orbitRadius: 0.8,
      elevationDepth: 0.75,
      playbackRate: 1.0,
      preservePitch: true,
      reverbMix: 0.34,
      reverbRoom: 'cosmos',
      vinylCrackle: 0,
      bassPunch: 0.58,
      stereoWidth: 0.65,
      harmanTone: true,
    },
  },
  {
    id: 'slowedReverb',
    zh: 'Slowed + Reverb',
    en: 'Slowed + Reverb',
    subZh: '0.86× 降速 · 长混响',
    subEn: '0.86× · Long reverb',
    patch: {
      atmospherePreset: 'slowedReverb',
      surroundMode: 'off',
      playbackRate: 0.86,
      preservePitch: false,
      reverbMix: 0.52,
      reverbRoom: 'cosmos',
      vinylCrackle: 0,
      bassPunch: 0.45,
      stereoWidth: 0.48,
      harmanTone: false,
    },
  },
  {
    id: 'bathroom',
    zh: '浴室氛围版',
    en: 'Bathroom Echo',
    subZh: '0.96× 降速 · 清亮回声',
    subEn: '0.96× · Bright echo',
    patch: {
      atmospherePreset: 'bathroom',
      surroundMode: 'off',
      playbackRate: 0.96,
      preservePitch: true,
      reverbMix: 0.62,
      reverbRoom: 'bathroom',
      vinylCrackle: 0,
      bassPunch: 0.25,
      stereoWidth: 0.35,
      harmanTone: false,
    },
  },
  {
    id: 'gramophone',
    zh: '深夜留声机',
    en: 'Midnight Vinyl',
    subZh: '0.94× 降速 · 黑胶底噪',
    subEn: '0.94× · Vinyl grain',
    patch: {
      atmospherePreset: 'gramophone',
      surroundMode: 'off',
      playbackRate: 0.94,
      preservePitch: false,
      reverbMix: 0.32,
      reverbRoom: 'vinyl',
      vinylCrackle: 0.26,
      bassPunch: 0.2,
      stereoWidth: 0.15,
      harmanTone: false,
    },
  },
]

export const EQ_PRESETS: Record<string, { zh: string; en: string; descZh: string; descEn: string; bands: number[] }> = {
  flat: {
    zh: '原声直出',
    en: 'Flat',
    descZh: '忠实还原母带原始曲线',
    descEn: 'Uncolored studio reference',
    bands: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
  },
  vinyl: {
    zh: '黑胶暖声',
    en: 'Vinyl Warmth',
    descZh: '醇厚中低频与柔和模拟高频',
    descEn: 'Warm analog lows & silky highs',
    bands: [2.5, 3.0, 2.0, 1.0, 0.5, 0.0, -0.5, -1.5, -2.5, -3.5],
  },
  midnight: {
    zh: '深夜低音',
    en: 'Midnight Bass',
    descZh: '深潜低频包裹，适合深夜独听',
    descEn: 'Deep sub-bass for late nights',
    bands: [5.5, 4.5, 3.0, 1.0, -0.5, -1.0, 0.0, 1.0, 1.5, 1.0],
  },
  vocal: {
    zh: '人声清澈',
    en: 'Vocal Clarity',
    descZh: '突出中频人声细节与临场感',
    descEn: 'Crisp vocal presence & detail',
    bands: [-2.0, -1.5, -0.5, 1.5, 3.5, 4.0, 3.0, 1.5, 0.5, 0.0],
  },
  hall: {
    zh: '影院声场',
    en: 'Concert Hall',
    descZh: '宽阔空气感与环绕延展',
    descEn: 'Spacious stage & airy treble',
    bands: [3.0, 2.0, 1.0, 0.0, -0.5, 0.5, 2.0, 3.0, 3.5, 2.5],
  },
  electronic: {
    zh: '脉冲电音',
    en: 'Electronic',
    descZh: '饱满鼓点与锐利高音瞬态',
    descEn: 'Punchy kicks & sparkling highs',
    bands: [4.5, 4.0, 2.0, 0.0, -1.5, 0.5, 2.5, 3.5, 4.5, 4.0],
  },
}

const SLEEP_OPTIONS = [
  { minutes: 0, zh: '关闭', en: 'Off' },
  { minutes: 15, zh: '15 分钟', en: '15m' },
  { minutes: 30, zh: '30 分钟', en: '30m' },
  { minutes: 45, zh: '45 分钟', en: '45m' },
  { minutes: 60, zh: '60 分钟', en: '60m' },
]

const ROOM_OPTIONS: { id: SoundLabFXConfig['reverbRoom']; zh: string; en: string }[] = [
  { id: 'cosmos', zh: '星穹大厅', en: 'Cosmos' },
  { id: 'hall', zh: '音乐厅', en: 'Concert' },
  { id: 'bathroom', zh: '浴室瓷砖', en: 'Bathroom' },
  { id: 'vinyl', zh: '暖木留声', en: 'Warm Wood' },
]

const SURROUND_MODES: { id: SoundLabFXConfig['surroundMode']; zh: string; en: string }[] = [
  { id: 'off', zh: '关闭', en: 'Off' },
  { id: '8d', zh: '8D 水平', en: '8D Orbit' },
  { id: '9d', zh: '9D 球幕', en: '9D Dome' },
  { id: '360', zh: '360° 超感', en: '360° Atmos' },
  { id: 'manual', zh: '定点声场', en: 'Manual' },
]

export interface SoundLabSheetProps {
  open: boolean
  onClose: () => void
  darkMode: boolean
  lang: 'zh' | 'en'
  accentHex: string
  proEnabled?: boolean
  proFinish?: ProFinishId
  customColors?: [string, string, string]
  playing: boolean
  eqPreset: string
  eqBands: number[]
  fx: SoundLabFXConfig
  crossfade: number
  sleepRemainingSec: number
  onSelectPreset: (presetId: string) => void
  onChangeBands: (bands: number[]) => void
  onSelectAtmospherePreset: (presetId: SoundLabFXConfig['atmospherePreset']) => void
  onUpdateFX: (patch: Partial<SoundLabFXConfig>) => void
  onChangeCrossfade: (sec: number) => void
  onSetSleepTimer: (minutes: number) => void
  onOpenInfinity: () => void
  onOpenSpatialStudio?: () => void
  initialTab?: 'atmosphere' | 'eq'
}

type ProAudioSlot = {
  label: string
  fx: SoundLabFXConfig
  eqBands: number[]
}

const ProLiveSpectrum: React.FC<{
  playing: boolean
  darkMode: boolean
  accentHex: string
  proFinish: ProFinishId
  customColors?: [string, string, string]
  fx: SoundLabFXConfig
  eqBands: number[]
  abActive: boolean
  lang: 'zh' | 'en'
}> = ({ playing, darkMode, accentHex, proFinish, customColors, abActive, lang }) => {
  const canvasRef = useRef<HTMLCanvasElement | null>(null)
  const statusRef = useRef<HTMLSpanElement | null>(null)
  const dotRef = useRef<HTMLSpanElement | null>(null)

  useEffect(() => {
    let raf = 0
    let tick = 0
    const draw = () => {
      raf = requestAnimationFrame(draw)
      const canvas = canvasRef.current
      if (!canvas) return
      const ctx = canvas.getContext('2d')
      if (!ctx) return
      const dpr = Math.min(2, window.devicePixelRatio || 1)
      const w = canvas.clientWidth || 560
      const h = 52
      if (canvas.width !== Math.round(w * dpr) || canvas.height !== Math.round(h * dpr)) {
        canvas.width = Math.round(w * dpr)
        canvas.height = Math.round(h * dpr)
      }
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0)
      ctx.clearRect(0, 0, w, h)

      const spec = sampleLiveSpectrum(playing)
      const count = 32
      const gap = 4
      const barW = Math.max(4, (w - gap * (count - 1)) / count)

      const grad = ctx.createLinearGradient(0, 0, w, 0)
      if (abActive) {
        grad.addColorStop(0, '#94a3b8')
        grad.addColorStop(1, '#64748b')
      } else if (proFinish === 'cyberHolo') {
        grad.addColorStop(0, '#f43f5e')
        grad.addColorStop(0.5, '#c026d3')
        grad.addColorStop(1, '#06b6d4')
      } else if (proFinish === 'auroraMint') {
        grad.addColorStop(0, '#10b981')
        grad.addColorStop(0.5, '#0ea5e9')
        grad.addColorStop(1, '#a855f7')
      } else if (proFinish === 'custom' && customColors) {
        grad.addColorStop(0, customColors[0])
        grad.addColorStop(0.5, customColors[1])
        grad.addColorStop(1, customColors[2])
      } else if (proFinish === 'chameleon') {
        grad.addColorStop(0, accentHex)
        grad.addColorStop(0.5, '#38bdf8')
        grad.addColorStop(1, '#c084fc')
      } else {
        grad.addColorStop(0, '#8b5cf6')
        grad.addColorStop(0.35, '#06b6d4')
        grad.addColorStop(0.7, '#ec4899')
        grad.addColorStop(1, '#34d399')
      }

      for (let i = 0; i < count; i++) {
        const val = spec.isLive ? spec.bins[i] : 0.03
        const pk = spec.isLive ? spec.peaks[i] : 0.03
        const bh = Math.max(2.5, Math.min(h - 6, val * (h - 6)))
        const x = i * (barW + gap)
        const y = h - bh
        ctx.fillStyle = grad
        ctx.globalAlpha = spec.isLive ? 0.94 : 0.28
        ctx.beginPath()
        ctx.roundRect(x, y, barW, bh, 2.5)
        ctx.fill()

        if (spec.isLive && pk > 0.05) {
          const py = Math.max(1, h - Math.min(h - 4, pk * (h - 6)) - 3)
          ctx.fillStyle = darkMode ? 'rgba(255,255,255,0.88)' : 'rgba(15,23,42,0.72)'
          ctx.beginPath()
          ctx.roundRect(x, py, barW, 2, 1)
          ctx.fill()
        }
      }
      ctx.globalAlpha = 1

      tick++
      if (tick % 4 === 0 && statusRef.current && dotRef.current) {
        if (abActive) {
          dotRef.current.className = 'inline-block size-2 rounded-full bg-slate-400'
          statusRef.current.textContent = lang === 'zh'
            ? '正在对比原声'
            : 'Original mix'
        } else if (spec.isLive) {
          dotRef.current.className = 'inline-block size-2 rounded-full bg-emerald-400 shadow-[0_0_8px_#34d399]'
          statusRef.current.textContent = lang === 'zh'
            ? `低频 ${Math.round(spec.bass * 100)}%`
            : `Bass ${Math.round(spec.bass * 100)}%`
        } else {
          dotRef.current.className = 'inline-block size-2 rounded-full bg-amber-400/75'
          statusRef.current.textContent = lang === 'zh'
            ? '频谱待机'
            : 'Spectrum idle'
        }
      }
    }
    raf = requestAnimationFrame(draw)
    return () => cancelAnimationFrame(raf)
  }, [playing, darkMode, accentHex, proFinish, customColors?.[0], customColors?.[1], customColors?.[2], abActive, lang])

  return (
    <div
      className={`sound-fft rounded-[18px] border px-3.5 py-2.5 ${
        darkMode ? 'border-white/10 bg-black/28' : 'border-slate-900/10 bg-white/80'
      }`}
    >
      <div className="mb-1.5 flex items-center justify-between text-[11px] font-semibold">
        <span className="flex items-center gap-1.5">
          <span ref={dotRef} className="inline-block size-2 rounded-full bg-amber-400/75" />
          <span ref={statusRef}>
            {abActive
              ? lang === 'zh'
                ? '真实 32 段 FFT 声谱（A/B 原声对比中）'
                : 'Real 32-Band FFT (A/B Bypass)'
              : lang === 'zh'
                ? '真实 32 段实时 FFT 声谱分析仪'
                : 'Real 32-Band Live FFT Spectrum'}
          </span>
        </span>
        <span className="tabular-nums opacity-65">32 Hz – 16 kHz</span>
      </div>
      <canvas ref={canvasRef} className="h-[52px] w-full" />
    </div>
  )
}

function buildSmoothPath(points: { x: number; y: number }[]): string {
  if (points.length < 2) return ''
  let d = `M ${points[0].x.toFixed(1)} ${points[0].y.toFixed(1)}`
  for (let i = 0; i < points.length - 1; i++) {
    const p0 = points[Math.max(0, i - 1)]
    const p1 = points[i]
    const p2 = points[i + 1]
    const p3 = points[Math.min(points.length - 1, i + 2)]
    const cp1x = p1.x + (p2.x - p0.x) / 6
    const cp1y = p1.y + (p2.y - p0.y) / 6
    const cp2x = p2.x - (p3.x - p1.x) / 6
    const cp2y = p2.y - (p3.y - p1.y) / 6
    d += ` C ${cp1x.toFixed(1)} ${cp1y.toFixed(1)}, ${cp2x.toFixed(1)} ${cp2y.toFixed(1)}, ${p2.x.toFixed(1)} ${p2.y.toFixed(1)}`
  }
  return d
}

const AtmosphereGlyph: React.FC<{ id: SoundLabFXConfig['atmospherePreset']; active: boolean }> = ({ id, active }) => {
  const stroke = active ? 'currentColor' : 'currentColor'
  switch (id) {
    case 'off':
      return (
        <svg viewBox="0 0 24 24" className="size-4" fill="none" stroke={stroke} strokeWidth="1.9" strokeLinecap="round">
          <circle cx="12" cy="12" r="7.5" />
          <circle cx="12" cy="12" r="2.2" fill="currentColor" stroke="none" />
        </svg>
      )
    case 'sovereign360':
      return (
        <svg viewBox="0 0 24 24" className="size-4" fill="none" stroke={stroke} strokeWidth="1.75" strokeLinecap="round">
          <circle cx="12" cy="12" r="8.5" />
          <ellipse cx="12" cy="12" rx="8.5" ry="3.2" transform="rotate(-24 12 12)" />
          <ellipse cx="12" cy="12" rx="8.5" ry="3.2" transform="rotate(24 12 12)" />
          <circle cx="12" cy="12" r="2.2" fill="currentColor" stroke="none" />
        </svg>
      )
    case 'harman':
      return (
        <svg viewBox="0 0 24 24" className="size-4" fill="none" stroke={stroke} strokeWidth="1.85" strokeLinecap="round">
          <path d="M5 15.5a7 7 0 0 1 14 0" />
          <path d="M8 15.5a4 4 0 0 1 8 0" />
          <circle cx="12" cy="16" r="1.8" fill="currentColor" stroke="none" />
          <path d="M4 19h16" />
        </svg>
      )
    case 'slowedReverb':
      return (
        <svg viewBox="0 0 24 24" className="size-4" fill="none" stroke={stroke} strokeWidth="1.8" strokeLinecap="round">
          <path d="M18.5 14.2A6.8 6.8 0 0 1 9.8 5.5a7.2 7.2 0 1 0 8.7 8.7Z" />
          <path d="M15.5 5.5v3M14 7h3" />
        </svg>
      )
    case 'bathroom':
      return (
        <svg viewBox="0 0 24 24" className="size-4" fill="none" stroke={stroke} strokeWidth="1.8" strokeLinecap="round">
          <path d="M12 3.8C9.2 7.8 6.8 11 6.8 14a5.2 5.2 0 0 0 10.4 0c0-3-2.4-6.2-5.2-10.2Z" />
          <path d="M9.7 14.3a2.4 2.4 0 0 0 2.4 2.3" />
        </svg>
      )
    case 'gramophone':
      return (
        <svg viewBox="0 0 24 24" className="size-4" fill="none" stroke={stroke} strokeWidth="1.8" strokeLinecap="round">
          <circle cx="11" cy="12.5" r="7.2" />
          <circle cx="11" cy="12.5" r="2.1" />
          <path d="M18.5 5.5l-3.4 4.8" />
        </svg>
      )
    case 'surround8d':
      return (
        <svg viewBox="0 0 24 24" className="size-4" fill="none" stroke={stroke} strokeWidth="1.8" strokeLinecap="round">
          <ellipse cx="12" cy="12" rx="9" ry="4.4" />
          <circle cx="12" cy="12" r="2.1" />
          <circle cx="20.4" cy="12" r="1.5" fill="currentColor" stroke="none" />
        </svg>
      )
    case 'harman9d':
    case 'surround9d':
      return (
        <svg viewBox="0 0 24 24" className="size-4" fill="none" stroke={stroke} strokeWidth="1.75" strokeLinecap="round">
          <circle cx="12" cy="12" r="8.2" />
          <ellipse cx="12" cy="12" rx="8.2" ry="3.4" />
          <ellipse cx="12" cy="12" rx="3.4" ry="8.2" />
          <circle cx="12" cy="12" r="1.8" fill="currentColor" stroke="none" />
        </svg>
      )
    default:
      return (
        <svg viewBox="0 0 24 24" className="size-4" fill="none" stroke={stroke} strokeWidth="1.8" strokeLinecap="round">
          <path d="M4 12h3l2-5 4 10 2-5h5" />
        </svg>
      )
  }
}

const SpatialStageRadar: React.FC<{
  fx: SoundLabFXConfig
  darkMode: boolean
  accentHex: string
  playing: boolean
  lang: 'zh' | 'en'
  onManualMove: (angleDeg: number, radius: number) => void
}> = ({ fx, darkMode, accentHex, playing, lang, onManualMove }) => {
  const canvasRef = useRef<HTMLCanvasElement | null>(null)
  const draggingRef = useRef(false)
  const phaseRef = useRef(0)
  const trailRef = useRef<{ x: number; y: number; elev: number }[]>([])
  const [liveReadout, setLiveReadout] = useState({ az: 0, elev: 0 })

  useEffect(() => {
    let raf = 0
    let lastTs = performance.now()
    let readoutTick = 0

    const draw = (ts: number) => {
      raf = requestAnimationFrame(draw)
      const canvas = canvasRef.current
      if (!canvas) return
      const ctx = canvas.getContext('2d')
      if (!ctx) return

      const dpr = Math.min(2, window.devicePixelRatio || 1)
      const size = 188
      if (canvas.width !== size * dpr || canvas.height !== size * dpr) {
        canvas.width = size * dpr
        canvas.height = size * dpr
      }
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0)
      ctx.clearRect(0, 0, size, size)

      const cx = size / 2
      const cy = size / 2
      const maxR = size * 0.41

      const dt = Math.min(0.08, Math.max(0.001, (ts - lastTs) / 1000))
      lastTs = ts

      // Advance phase when 8D/9D/360 is active (gentle preview motion even when paused)
      if (fx.surroundMode === '8d' || fx.surroundMode === '9d' || fx.surroundMode === '360') {
        const speedMul = playing ? 1.0 : 0.45
        phaseRef.current = (phaseRef.current + dt * Math.PI * 2 * orbitHz * fx.orbitSpeed * speedMul) % (Math.PI * 200)
      }

      // Compute current 3D orb coordinates
      let theta = 0
      let elev = 0
      let radNorm = fx.surroundMode === 'off' ? 0 : Math.max(0.18, fx.orbitRadius)
      if (fx.surroundMode === 'manual') {
        theta = (fx.manualAngleDeg * Math.PI) / 180
        elev = fx.manualElevation
      } else if (fx.surroundMode === '8d') {
        theta = phaseRef.current
        elev = 0
      } else if (fx.surroundMode === '9d' || fx.surroundMode === '360') {
        theta = phaseRef.current
        elev = orbitElevation(theta, fx.elevationDepth)
      }

      // Project onto radar (theta=0 is top/front, +90deg is right)
      const elevCompress = 1 - Math.abs(elev) * 0.24
      const orbX = cx + Math.sin(theta) * maxR * radNorm * elevCompress
      const orbY = cy - Math.cos(theta) * maxR * radNorm * elevCompress

      if (fx.surroundMode !== 'off') {
        trailRef.current.push({ x: orbX, y: orbY, elev })
        if (trailRef.current.length > 34) trailRef.current.shift()
      } else if (trailRef.current.length > 0) {
        trailRef.current = []
      }

      // Background subtle radial field
      const bgGrad = ctx.createRadialGradient(cx, cy, 4, cx, cy, maxR * 1.15)
      if (darkMode) {
        bgGrad.addColorStop(0, `${accentHex}24`)
        bgGrad.addColorStop(0.65, `${accentHex}0a`)
        bgGrad.addColorStop(1, 'rgba(0,0,0,0)')
      } else {
        bgGrad.addColorStop(0, `${accentHex}22`)
        bgGrad.addColorStop(0.65, `${accentHex}08`)
        bgGrad.addColorStop(1, 'rgba(255,255,255,0)')
      }
      ctx.fillStyle = bgGrad
      ctx.beginPath()
      ctx.arc(cx, cy, maxR * 1.12, 0, Math.PI * 2)
      ctx.fill()

      // Concentric spatial rings
      const gridColor = darkMode ? 'rgba(255,255,255,0.13)' : 'rgba(15,23,42,0.14)'
      ctx.strokeStyle = gridColor
      ctx.lineWidth = 1
      ;[0.35, 0.68, 1.0].forEach((f, idx) => {
        ctx.save()
        if (idx === 1) ctx.setLineDash([3, 3])
        ctx.beginPath()
        ctx.arc(cx, cy, maxR * f, 0, Math.PI * 2)
        ctx.stroke()
        ctx.restore()
      })

      // Crosshairs
      ctx.beginPath()
      ctx.moveTo(cx - maxR, cy)
      ctx.lineTo(cx + maxR, cy)
      ctx.moveTo(cx, cy - maxR)
      ctx.lineTo(cx, cy + maxR)
      ctx.stroke()

      // Active orbit guide ring
      if (fx.surroundMode !== 'off') {
        ctx.save()
        ctx.strokeStyle = `${accentHex}55`
        ctx.lineWidth = 1.25
        ctx.beginPath()
        ctx.arc(cx, cy, maxR * radNorm, 0, Math.PI * 2)
        ctx.stroke()
        ctx.restore()
      }

      // Cardinal labels
      ctx.fillStyle = darkMode ? 'rgba(255,255,255,0.48)' : 'rgba(15,23,42,0.52)'
      ctx.font = '600 9.5px -apple-system, BlinkMacSystemFont, sans-serif'
      ctx.textAlign = 'center'
      ctx.textBaseline = 'middle'
      ctx.fillText(lang === 'zh' ? '前' : 'F', cx, cy - maxR - 9)
      ctx.fillText(lang === 'zh' ? '后' : 'R', cx, cy + maxR + 9)
      ctx.fillText('L', cx - maxR - 9, cy)
      ctx.fillText('R', cx + maxR + 9, cy)

      // Center listener head + headphones silhouette
      ctx.save()
      ctx.strokeStyle = darkMode ? 'rgba(255,255,255,0.75)' : 'rgba(15,23,42,0.78)'
      ctx.fillStyle = darkMode ? 'rgba(255,255,255,0.14)' : 'rgba(15,23,42,0.08)'
      ctx.lineWidth = 1.6
      ctx.beginPath()
      ctx.arc(cx, cy, 11, 0, Math.PI * 2)
      ctx.fill()
      ctx.stroke()
      // Ear cups
      ctx.fillStyle = accentHex
      ctx.beginPath()
      ctx.roundRect(cx - 14.5, cy - 4.5, 3.6, 9, 1.8)
      ctx.roundRect(cx + 10.9, cy - 4.5, 3.6, 9, 1.8)
      ctx.fill()
      // Nose direction dot
      ctx.fillStyle = darkMode ? '#ffffff' : '#0f172a'
      ctx.beginPath()
      ctx.arc(cx, cy - 12.2, 1.8, 0, Math.PI * 2)
      ctx.fill()
      ctx.restore()

      // Comet trail & glowing sound source orb
      if (fx.surroundMode !== 'off') {
        const trail = trailRef.current
        for (let i = 1; i < trail.length; i++) {
          const frac = i / trail.length
          const p0 = trail[i - 1]
          const p1 = trail[i]
          ctx.strokeStyle = accentHex
          ctx.globalAlpha = frac * frac * 0.65
          ctx.lineWidth = 1.4 + frac * 3.2
          ctx.lineCap = 'round'
          ctx.beginPath()
          ctx.moveTo(p0.x, p0.y)
          ctx.lineTo(p1.x, p1.y)
          ctx.stroke()
        }
        ctx.globalAlpha = 1

        // 9D elevation halo ring (expands when floating overhead)
        const orbScale = 1 + elev * 0.34
        const outerR = Math.max(8, 13 * orbScale)
        const orbGlow = ctx.createRadialGradient(orbX, orbY, 1, orbX, orbY, outerR * 1.9)
        orbGlow.addColorStop(0, `${accentHex}cc`)
        orbGlow.addColorStop(0.55, `${accentHex}38`)
        orbGlow.addColorStop(1, `${accentHex}00`)
        ctx.fillStyle = orbGlow
        ctx.beginPath()
        ctx.arc(orbX, orbY, outerR * 1.9, 0, Math.PI * 2)
        ctx.fill()

        if (fx.surroundMode === '9d' || fx.surroundMode === '360' || Math.abs(elev) > 0.05) {
          ctx.strokeStyle = elev >= 0 ? '#38bdf8' : '#a78bfa'
          ctx.lineWidth = 1.6
          ctx.beginPath()
          ctx.arc(orbX, orbY, outerR, 0, Math.PI * 2)
          ctx.stroke()
        }

        // Secondary counter-orbiting Sky Halo orb in 9D / 360° mode!
        if (fx.surroundMode === '9d' || fx.surroundMode === '360') {
          const theta2 = -theta * (fx.surroundMode === '360' ? 0.85 : 0.72) + Math.PI * 0.5
          const elev2 = Math.cos(theta * 1.15) * fx.elevationDepth
          const skyX = cx + Math.sin(theta2) * maxR * radNorm * 0.94
          const skyY = cy - Math.cos(theta2) * maxR * radNorm * 0.94
          const skyGlow = ctx.createRadialGradient(skyX, skyY, 1, skyX, skyY, 14)
          skyGlow.addColorStop(0, 'rgba(56, 189, 248, 0.9)')
          skyGlow.addColorStop(1, 'rgba(56, 189, 248, 0)')
          ctx.fillStyle = skyGlow
          ctx.beginPath()
          ctx.arc(skyX, skyY, 14, 0, Math.PI * 2)
          ctx.fill()
          ctx.fillStyle = elev2 >= 0 ? '#7dd3fc' : '#c4b5fd'
          ctx.beginPath()
          ctx.arc(skyX, skyY, 3.6, 0, Math.PI * 2)
          ctx.fill()
        }

        // Core orb
        ctx.fillStyle = accentHex
        ctx.beginPath()
        ctx.arc(orbX, orbY, 5.4 * orbScale, 0, Math.PI * 2)
        ctx.fill()
        ctx.fillStyle = '#ffffff'
        ctx.beginPath()
        ctx.arc(orbX, orbY, 2.3 * orbScale, 0, Math.PI * 2)
        ctx.fill()
      }

      readoutTick++
      if (readoutTick % 8 === 0) {
        const azDeg = Math.round((((theta * 180) / Math.PI) % 360 + 360) % 360)
        const elDeg = Math.round(elev * 75)
        setLiveReadout({ az: azDeg, elev: elDeg })
      }
    }

    raf = requestAnimationFrame(draw)
    return () => cancelAnimationFrame(raf)
  }, [fx, darkMode, accentHex, playing, lang])

  const handlePointer = (clientX: number, clientY: number) => {
    const canvas = canvasRef.current
    if (!canvas) return
    const rect = canvas.getBoundingClientRect()
    const x = clientX - rect.left - rect.width / 2
    const y = clientY - rect.top - rect.height / 2
    const maxR = rect.width * 0.41
    const dist = Math.min(1, Math.max(0.15, Math.hypot(x, y) / maxR))
    let deg = (Math.atan2(x, -y) * 180) / Math.PI
    if (deg < 0) deg += 360
    onManualMove(Math.round(deg), Number(dist.toFixed(2)))
  }

  return (
    <div className="flex flex-col items-center">
      <div className="flex items-center gap-2.5">
        <canvas
          ref={canvasRef}
          className="size-[188px] cursor-crosshair touch-none select-none"
          onPointerDown={(e) => {
            draggingRef.current = true
            ;(e.currentTarget as HTMLCanvasElement).setPointerCapture(e.pointerId)
            handlePointer(e.clientX, e.clientY)
          }}
          onPointerMove={(e) => {
            if (!draggingRef.current) return
            handlePointer(e.clientX, e.clientY)
          }}
          onPointerUp={() => {
            draggingRef.current = false
          }}
        />
        {/* Live Vertical Dome Elevation Bar (头顶 ↕ 耳平 ↕ 胸底) */}
        <div className="flex h-[156px] flex-col items-center justify-between py-1">
          <span className={`text-[9px] font-bold ${darkMode ? 'text-sky-300/85' : 'text-sky-700'}`}>
            {lang === 'zh' ? '头顶' : 'TOP'}
          </span>
          <div className={`relative h-[112px] w-2 overflow-hidden rounded-full ${darkMode ? 'bg-white/12' : 'bg-slate-900/12'}`}>
            <div className={`absolute top-1/2 right-0 left-0 h-px ${darkMode ? 'bg-white/25' : 'bg-slate-900/25'}`} />
            {fx.surroundMode !== 'off' && (
              <div
                className="absolute right-0 left-0 h-3 -translate-y-1/2 rounded-full shadow-sm transition-[top] duration-75"
                style={{
                  top: `${Math.max(8, Math.min(92, 50 - (liveReadout.elev / 75) * 44))}%`,
                  background: liveReadout.elev >= 0 ? '#38bdf8' : accentHex,
                  boxShadow: `0 0 8px ${liveReadout.elev >= 0 ? '#38bdf8' : accentHex}`,
                }}
              />
            )}
          </div>
          <span className={`text-[9px] font-bold ${darkMode ? 'text-violet-300/85' : 'text-violet-700'}`}>
            {lang === 'zh' ? '胸底' : 'LOW'}
          </span>
        </div>
      </div>
      <div className={`mt-1 flex items-center gap-2 text-[10.5px] font-medium tabular-nums ${darkMode ? 'text-white/60' : 'text-neutral-700'}`}>
        {fx.surroundMode === 'off' ? (
          <span>{lang === 'zh' ? '点击雷达可拖放定点声源' : 'Drag radar to place sound'}</span>
        ) : (
          <>
            <span>{lang === 'zh' ? `方位 ${liveReadout.az}°` : `AZ ${liveReadout.az}°`}</span>
            <span className="opacity-40">·</span>
            <span>
              {lang === 'zh'
                ? `高度 ${liveReadout.elev >= 0 ? `+${liveReadout.elev}° 穹顶` : `${liveReadout.elev}° 潜底`}`
                : `EL ${liveReadout.elev >= 0 ? `+${liveReadout.elev}°` : `${liveReadout.elev}°`}`}
            </span>
          </>
        )}
      </div>
    </div>
  )
}

export const SoundLabSheet: React.FC<SoundLabSheetProps> = ({
  open,
  onClose,
  darkMode,
  lang,
  accentHex,
  proEnabled = true,
  proFinish = 'iridescent',
  customColors,
  playing,
  eqPreset,
  eqBands,
  fx,
  crossfade,
  sleepRemainingSec,
  onSelectPreset,
  onChangeBands,
  onSelectAtmospherePreset,
  onUpdateFX,
  onChangeCrossfade,
  onSetSleepTimer,
  onOpenInfinity,
  onOpenSpatialStudio,
  initialTab = 'atmosphere',
}) => {
  const [activeTab, setActiveTab] = useState<'atmosphere' | 'space' | 'eq'>(initialTab)
  useEffect(() => {
    if (open) setActiveTab(initialTab)
  }, [open, initialTab])
  const [abComparing, setAbComparing] = useState(false)
  const abSnapshotRef = useRef<{ fx: SoundLabFXConfig; eqBands: number[] } | null>(null)
  const [proSlots, setProSlots] = useState<(ProAudioSlot | null)[]>(() => {
    try {
      const raw = localStorage.getItem('crystal.proAudioSlots.v1')
      if (raw) {
        const parsed = JSON.parse(raw) as (ProAudioSlot | null)[]
        if (Array.isArray(parsed) && parsed.length === 3) return parsed
      }
    } catch { /* ignore */ }
    return [null, null, null]
  })

  const startABCompare = () => {
    if (abComparing) return
    abSnapshotRef.current = { fx: { ...fx }, eqBands: [...eqBands] }
    setAbComparing(true)
    onUpdateFX({
      atmospherePreset: 'off',
      surroundMode: 'off',
      playbackRate: 1.0,
      preservePitch: true,
      reverbMix: 0,
      vinylCrackle: 0,
      bassPunch: 0,
      stereoWidth: 0,
      harmanTone: false,
    })
    onChangeBands(EQ_PRESETS.flat.bands)
  }

  const endABCompare = () => {
    if (!abComparing || !abSnapshotRef.current) return
    const snap = abSnapshotRef.current
    abSnapshotRef.current = null
    setAbComparing(false)
    onUpdateFX(snap.fx)
    onChangeBands(snap.eqBands)
  }

  const saveProSlot = (idx: number) => {
    const label = fx.surroundMode === 'infinity' ? 'Infinity' :
      fx.surroundMode === '360'
        ? '360°'
        : fx.surroundMode === '9d'
          ? '9D'
          : fx.harmanTone
            ? 'Harman'
            : fx.playbackRate < 0.95
              ? 'Slowed'
              : `Slot ${idx + 1}`
    const next = [...proSlots]
    next[idx] = { label, fx: { ...fx }, eqBands: [...safeBands] }
    setProSlots(next)
    try { localStorage.setItem('crystal.proAudioSlots.v1', JSON.stringify(next)) } catch { /* ignore */ }
  }

  const loadProSlot = (idx: number) => {
    const slot = proSlots[idx]
    if (!slot) return
    onUpdateFX(slot.fx)
    onChangeBands(slot.eqBands)
  }
  const safeBands = eqBands.length === 10 ? eqBands : EQ_PRESETS.flat.bands
  const width = 540
  const height = 140
  const padX = 24
  const padY = 18

  const { linePath, areaPath, pts } = useMemo(() => {
    const stepX = (width - padX * 2) / 9
    const points = safeBands.map((db, idx) => {
      const clamped = Math.max(-12, Math.min(12, db))
      const x = padX + idx * stepX
      const norm = (12 - clamped) / 24
      const y = padY + norm * (height - padY * 2)
      return { x, y, db: clamped }
    })
    const line = buildSmoothPath(points)
    const area = `${line} L ${points[points.length - 1].x.toFixed(1)} ${height} L ${points[0].x.toFixed(1)} ${height} Z`
    return { linePath: line, areaPath: area, pts: points }
  }, [safeBands])

  if (!open) return null

  const formatSleep = (sec: number) => {
    const m = Math.floor(sec / 60)
    const s = sec % 60
    return `${m}:${String(s).padStart(2, '0')}`
  }

  const cardSurface = darkMode
    ? 'border-white/10 bg-white/[0.04]'
    : 'border-slate-900/10 bg-white/75'
  const mutedText = darkMode ? 'text-white/60' : 'text-neutral-700'
  const subtlePill = darkMode
    ? 'border-white/12 bg-white/[0.05] text-white/80 hover:bg-white/10'
    : 'border-slate-900/12 bg-slate-900/[0.04] text-neutral-800 hover:bg-slate-900/[0.09]'

  const orbitActive = fx.surroundMode === '9d'
  const orbitSeconds = (1 / (orbitHz * fx.orbitSpeed)).toFixed(1)
  const elevation = Math.round(fx.elevationDepth * peakDegrees)
  const spatialControl = (
    <div className={`flex flex-wrap items-center justify-between gap-2 rounded-[16px] border px-3.5 py-3 ${cardSurface}`}>
      <Switch
        size="sm"
        label={lang === 'zh' ? '9D 空间音频' : '9D Spatial Audio'}
        theme={darkMode ? 'dark' : 'light'}
        color={accentHex}
        checked={orbitActive}
        onChange={(enabled) => onUpdateFX(spatialLayer(fx, enabled))}
      />
      <span className={`text-[11.5px] tabular-nums ${mutedText}`}>
        {orbitActive
          ? `360° · ±${elevation}° · ${orbitSeconds}${lang === 'zh' ? ' 秒/圈' : ' s/orbit'}`
          : lang === 'zh' ? '360° 环绕 · 保留当前调音和 EQ' : '360° orbit · Keeps your tone and EQ'}
      </span>
    </div>
  )

  return (
    <div
      className={`fixed inset-0 z-[115] flex items-center justify-center p-4 backdrop-blur-md ${darkMode ? 'bg-black/48' : 'bg-slate-900/20'}`}
      onClick={onClose}
    >
      <GlassCard
        blur={24}
        tint={darkMode ? 0.34 : 0.48}
        optics={{
          dispersion: 0.22,
          refraction: 1.12,
          rim: 1.35,
          saturation: 1.45,
          borderColor: accentHex,
          borderAlpha: darkMode ? 0.34 : 0.22,
        }}
        className={`sound-shell relative flex h-[min(660px,92vh)] w-full max-w-[872px] flex-col overflow-hidden !rounded-[30px] shadow-2xl ${
          darkMode ? 'text-white' : 'text-neutral-950'
        }`}
        onClick={(e) => e.stopPropagation()}
      >
        <div className="sound-glow relative z-[1] flex min-h-0 flex-1 flex-col overflow-hidden">
          {/* Header */}
          <div className="flex flex-wrap items-center justify-between gap-3 border-b border-current/10 px-6 py-4">
            <h3 className="flex items-center gap-3 text-[21px] font-semibold tracking-tight">
              <svg width="28" height="28" viewBox="0 0 28 28" fill="none" stroke={darkMode ? '#9cdfff' : accentHex} strokeWidth="2.6" strokeLinecap="round" aria-hidden="true">
                <path d="M3 12v4M8.5 6v16M14 2v24M19.5 8v12M25 11v6"/>
              </svg>
              {lang === 'zh' ? '声学实验室' : 'Sound Lab'}
              <span className="rounded-full border border-current/20 px-2 py-1 text-[10px] tracking-[.15em] opacity-75">ULTRA</span>
            </h3>
            <div className="flex flex-wrap items-center gap-2">
              {proEnabled && onOpenSpatialStudio && (
                <GlassButton
                  size="sm"
                  material="tinted"
                  className="!text-white"
                  style={{ backgroundColor: accentHex }}
                  onClick={() => {
                    onClose()
                    onOpenSpatialStudio()
                  }}
                >
                  {lang === 'zh' ? '3D 空间工作台' : '3D Spatial Studio'}
                </GlassButton>
              )}
              {proEnabled && (
                <GlassButton
                  size="sm"
                  material="clear"
                  onPointerDown={startABCompare}
                  onPointerUp={endABCompare}
                  onPointerLeave={endABCompare}
                  onPointerCancel={endABCompare}
                  className={abComparing ? '!text-amber-400' : ''}
                  title={lang === 'zh' ? '按住瞬间切回原声，松开恢复音效' : 'Hold to hear bypassed original'}
                >
                  {abComparing
                    ? lang === 'zh' ? '原声对比中…' : 'Bypassing…'
                    : lang === 'zh' ? '按住对比' : 'Hold A/B'}
                </GlassButton>
              )}
              <GlassButton size="sm" material="clear" onClick={onClose}>
                {lang === 'zh' ? '完成' : 'Done'}
              </GlassButton>
            </div>
          </div>

          {/* Scrollable Body */}
          <div className="sound-scroll min-h-0 flex-1 space-y-4 overflow-y-auto px-6 py-4">
          <div className="sound-hero">
          {proEnabled && (
            <InfinityLaunch fx={fx} playing={playing} lang={lang} active={fx.surroundMode === 'infinity'} onClick={onOpenInfinity} />
          )}
          {proEnabled && (
            <ProLiveSpectrum
              playing={playing}
              darkMode={darkMode}
              accentHex={accentHex}
              proFinish={proFinish}
              customColors={customColors}
              fx={fx}
              eqBands={safeBands}
              abActive={abComparing}
              lang={lang}
            />
          )}
          </div>
          <div className="sound-tabs" role="group" aria-label={lang === 'zh' ? '声学设置' : 'Sound settings'}>
            {([
              ['atmosphere', '音效预设', 'Presets'],
              ['space', '空间调节', 'Spatial'],
              ['eq', '均衡与定时', 'EQ & Timer'],
            ] as const).map(([id, zh, en]) => (
              <button key={id} type="button" aria-pressed={activeTab === id} onClick={() => setActiveTab(id)}>
                {lang === 'zh' ? zh : en}
              </button>
            ))}
          </div>
          {activeTab === 'atmosphere' ? (
            <>
              {/* 1. One-Click Atmosphere Transformation Cards */}
              <div>
                <div className="mb-2 flex items-center justify-between">
                  <span className="text-[12.5px] font-bold tracking-wide">
                    {lang === 'zh' ? '选择音效' : 'Choose a sound'}
                  </span>
                  {fx.atmospherePreset !== 'off' && (
                    <button data-lab-control=""
                      type="button"
                      onClick={() => onSelectAtmospherePreset('off')}
                      className={`text-[11.5px] font-semibold hover:underline ${mutedText}`}
                    >
                      {lang === 'zh' ? '还原' : 'Reset Pure'}
                    </button>
                  )}
                </div>
                <div className="grid grid-cols-2 gap-3 sm:grid-cols-3">
                  {ATMOSPHERE_PRESETS.map((preset) => {
                    const active = fx.atmospherePreset === preset.id
                    return (
                      <button data-lab-control="" key={preset.id} aria-pressed={active}
                        onClick={() => onSelectAtmospherePreset(preset.id)}
                        className="sound-preset rounded-[19px] !h-auto !px-3 !py-4 !justify-start"
                        style={active ? {backgroundColor: accentHex + 'a8'} : undefined}>
                        <span className="flex items-center gap-3 whitespace-normal text-left">
                          <span className="sound-glyph"><AtmosphereGlyph id={preset.id} active={active} /></span>
                          <span>
                            <b className="block text-[13px] font-semibold">{lang === 'zh' ? preset.zh : preset.en}</b>
                            <span className="mt-1 block text-[11px] font-normal opacity-75">{lang === 'zh' ? preset.subZh : preset.subEn}</span>
                          </span>
                        </span>
                      </button>
                    )
                  })}
                </div>
              </div>

              {proEnabled && (
                <div className={`flex flex-wrap items-center justify-between gap-2 rounded-[16px] border px-3.5 py-2.5 ${cardSurface}`}>
                  <span className="text-[11.5px] font-bold">
                    {lang === 'zh' ? '我的方案' : 'My mixes'}
                  </span>
                  <div className="flex flex-wrap gap-2">
                    {[0, 1, 2].map((idx) => {
                      const slot = proSlots[idx]
                      return (
                        <div key={idx} className="mix-slot">
                          <button disabled={!slot} onClick={() => loadProSlot(idx)} className="!text-[12px]">
                            {slot ? `${['I', 'II', 'III'][idx]} · ${slot.label}` : `${lang === 'zh' ? '方案' : 'Slot'} ${['I', 'II', 'III'][idx]}`}
                          </button>
                          <span aria-hidden="true" />
                          <button onClick={() => saveProSlot(idx)}
                            aria-label={(lang === 'zh' ? '保存到方案 ' : 'Save to slot ') + (idx + 1)}
                            className="!text-[12px]">
                            {lang === 'zh' ? '保存' : 'Save'}
                          </button>
                        </div>
                      )
                    })}
                  </div>
                </div>
              )}
            </>
          ) : activeTab === 'space' ? (
            <>
              {/* 2. Tunable 8D / 9D Immersive Surround Deck */}
              <div className={`rounded-[20px] border p-4 ${cardSurface}`}>
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div>
                    <div className="text-[13px] font-bold">
                      {lang === 'zh' ? '环绕声场' : '8D / 9D Immersive Surround Engine'}
                    </div>
                    <div className={`text-[11px] ${mutedText}`}>
                      {lang === 'zh'
                        ? '戴上耳机，拖动声源调整方位。'
                        : 'Binaural ITD + head shadow + 9D overhead elevation modeling (best with headphones)'}
                    </div>
                  </div>
                  <div className="flex flex-wrap gap-2">
                    {SURROUND_MODES.map((m) => {
                      const active = fx.surroundMode === m.id
                      return (
                        <button data-lab-control=""
                          key={m.id}
                          type="button"
                          onClick={() => {
                            if (active) return
                            if (m.id === '9d' || (orbitActive && m.id === 'off')) {
                              onUpdateFX(spatialLayer(fx, m.id === '9d'))
                            } else {
                              onUpdateFX({
                                surroundMode: m.id,
                                atmospherePreset: m.id === '360' ? 'sovereign360' : m.id === '8d' ? 'surround8d' : 'custom',
                              })
                            }
                          }}
                          className={`rounded-full border !px-3 py-1 text-[11px] font-semibold transition ${
                            active ? 'border-transparent text-white shadow-sm' : subtlePill
                          }`}
                          aria-pressed={active}
                          style={active ? { background: accentHex } : undefined}
                        >
                          {lang === 'zh' ? m.zh : m.en}
                        </button>
                      )
                    })}
                  </div>
                </div>

                {fx.surroundMode === 'infinity' ? (
                  <button data-lab-control="" className="mt-3 w-full cursor-pointer py-2 text-sm font-semibold" onClick={onOpenInfinity}>
                    {lang === 'zh' ? '调整 Pulse Infinity 空间震波 →' : 'Adjust Pulse Infinity →'}
                  </button>
                ) : (
                <div className="mt-3.5 grid grid-cols-1 items-center gap-4 sm:grid-cols-[232px_1fr]">
                  <SpatialStageRadar
                    fx={fx}
                    darkMode={darkMode}
                    accentHex={accentHex}
                    playing={playing}
                    lang={lang}
                    onManualMove={(angleDeg, radius) => {
                      onUpdateFX({
                        surroundMode: 'manual',
                        atmospherePreset: 'custom',
                        manualAngleDeg: angleDeg,
                        orbitRadius: radius,
                      })
                    }}
                  />

                  <div className="space-y-3">
                    <div>
                      <div className="mb-1 flex items-center justify-between text-[12px] font-semibold">
                        <span>{lang === 'zh' ? '环绕旋转速度' : 'Orbit Speed'}</span>
                        <span className="tabular-nums opacity-75">{fx.orbitSpeed.toFixed(2)}×</span>
                      </div>
                      <RangeSlider
                        label=""
                        showValue={false}
                        size="sm"
                        min={20}
                        max={250}
                        step={5}
                        value={Math.round(fx.orbitSpeed * 100)}
                        onChange={(v) =>
                          onUpdateFX({
                            orbitSpeed: v / 100,
                            surroundMode: fx.surroundMode === 'off' ? '8d' : fx.surroundMode,
                            atmospherePreset: 'custom',
                          })
                        }
                        theme={darkMode ? 'dark' : 'light'}
                        color={accentHex}
                      />
                    </div>

                    <div>
                      <div className="mb-1 flex items-center justify-between text-[12px] font-semibold">
                        <span>{lang === 'zh' ? '空间环绕半径' : 'Spatial Radius'}</span>
                        <span className="tabular-nums opacity-75">{Math.round(fx.orbitRadius * 100)}%</span>
                      </div>
                      <RangeSlider
                        label=""
                        showValue={false}
                        size="sm"
                        min={15}
                        max={100}
                        step={2}
                        value={Math.round(fx.orbitRadius * 100)}
                        onChange={(v) =>
                          onUpdateFX({
                            orbitRadius: v / 100,
                            surroundMode: fx.surroundMode === 'off' ? '8d' : fx.surroundMode,
                            atmospherePreset: 'custom',
                          })
                        }
                        theme={darkMode ? 'dark' : 'light'}
                        color={accentHex}
                      />
                    </div>

                    {fx.surroundMode === 'manual' ? (
                      <div>
                        <div className="mb-1 flex items-center justify-between text-[12px] font-semibold">
                          <span>{lang === 'zh' ? '定点垂直高度 (9D 穹顶)' : 'Manual Elevation'}</span>
                          <span className="tabular-nums opacity-75">
                            {fx.manualElevation >= 0
                              ? `+${Math.round(fx.manualElevation * 100)}%`
                              : `${Math.round(fx.manualElevation * 100)}%`}
                          </span>
                        </div>
                        <RangeSlider
                          label=""
                          showValue={false}
                          size="sm"
                          min={-100}
                          max={100}
                          step={5}
                          value={Math.round(fx.manualElevation * 100)}
                          onChange={(v) =>
                            onUpdateFX({
                              manualElevation: v / 100,
                              atmospherePreset: 'custom',
                            })
                          }
                          theme={darkMode ? 'dark' : 'light'}
                          color={accentHex}
                        />
                      </div>
                    ) : (
                      <div>
                        <div className="mb-1 flex items-center justify-between text-[12px] font-semibold">
                          <span>{lang === 'zh' ? '9D 穹顶起伏深度' : '9D Overhead Dome Depth'}</span>
                          <span className="tabular-nums opacity-75">±{elevation}°</span>
                        </div>
                        <RangeSlider
                          label=""
                          showValue={false}
                          size="sm"
                          min={0}
                          max={Math.floor(peakDegrees)}
                          step={1}
                          value={elevation}
                          onChange={(v) =>
                            onUpdateFX({
                              elevationDepth: v / peakDegrees,
                              surroundMode: '9d',
                              atmospherePreset: 'custom',
                            })
                          }
                          theme={darkMode ? 'dark' : 'light'}
                          color={accentHex}
                        />
                      </div>
                    )}
                  </div>
                </div>
                )}
              </div>

              {/* 2.5 Harman Kardon Acoustic & Tactile Sub-Bass Engine */}
              <div className={`rounded-[20px] border p-4 ${cardSurface}`}>
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div>
                    <div className="text-[13px] font-bold">
                      {lang === 'zh' ? '哈曼卡顿调音' : 'Harman Acoustics · Tactile Sub-Bass & Wide Stage'}
                    </div>
                    <div className={`text-[11px] ${mutedText}`}>
                      {lang === 'zh'
                        ? '68Hz 深潜低频谐波震动 + Logic-7 中侧声场拓宽 + 哈曼清透人声空气感（耳机与外放皆震撼）'
                        : '68Hz tactile sub-bass vibration + Logic-7 M/S widening + Harman crystal vocal clarity'}
                    </div>
                  </div>
                  <div className="flex items-center gap-2">
                    <span className="text-[11.5px] font-semibold opacity-80">
                      {lang === 'zh' ? '哈曼调音' : 'Harman'}
                    </span>
                    <Switch
                      size="sm"
                      label=""
                      theme={darkMode ? 'dark' : 'light'}
                      color={accentHex}
                      checked={fx.harmanTone}
                      onChange={(next) => onUpdateFX({ harmanTone: next, atmospherePreset: 'custom' })}
                    />
                  </div>
                </div>

                <div className="mt-3">{spatialControl}</div>
                <div className="mt-3 grid grid-cols-1 gap-3 sm:grid-cols-2">
                  <div>
                    <div className="mb-1 flex items-center justify-between text-[12px] font-semibold">
                      <span>{lang === 'zh' ? '重低音震动冲击' : 'Sub-Bass Vibration Punch'}</span>
                      <span className="tabular-nums opacity-75">{Math.round((fx.bassPunch ?? 0) * 100)}%</span>
                    </div>
                    <RangeSlider
                      label=""
                      showValue={false}
                      size="sm"
                      min={0}
                      max={100}
                      step={2}
                      value={Math.round((fx.bassPunch ?? 0) * 100)}
                      onChange={(v) =>
                        onUpdateFX({
                          bassPunch: v / 100,
                          atmospherePreset: 'custom',
                        })
                      }
                      theme={darkMode ? 'dark' : 'light'}
                      color={accentHex}
                    />
                  </div>

                  <div>
                    <div className="mb-1 flex items-center justify-between text-[12px] font-semibold">
                      <span>{lang === 'zh' ? 'Logic-7 全景声场宽度' : 'Logic-7 Panoramic Width'}</span>
                      <span className="tabular-nums opacity-75">{Math.round((fx.stereoWidth ?? 0) * 100)}%</span>
                    </div>
                    <RangeSlider
                      label=""
                      showValue={false}
                      size="sm"
                      min={0}
                      max={100}
                      step={2}
                      value={Math.round((fx.stereoWidth ?? 0) * 100)}
                      onChange={(v) =>
                        onUpdateFX({
                          stereoWidth: v / 100,
                          atmospherePreset: 'custom',
                        })
                      }
                      theme={darkMode ? 'dark' : 'light'}
                      color={accentHex}
                    />
                  </div>
                </div>
              </div>

              {/* 3. Slowed / Reverb / Vinyl Fine-Tuning Deck */}
              <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
                {/* Speed & Varispeed Pitch */}
                <div className={`rounded-[18px] border p-3.5 ${cardSurface}`}>
                  <div className="mb-1.5 flex items-center justify-between text-[12.5px] font-semibold">
                    <span>{lang === 'zh' ? '变速 / Slowed 引擎' : 'Speed / Slowed Engine'}</span>
                    <span className="tabular-nums opacity-80">{fx.playbackRate.toFixed(2)}×</span>
                  </div>
                  <RangeSlider
                    label=""
                    showValue={false}
                    size="sm"
                    min={65}
                    max={135}
                    step={1}
                    value={Math.round(fx.playbackRate * 100)}
                    onChange={(v) =>
                      onUpdateFX({
                        playbackRate: v / 100,
                        atmospherePreset: 'custom',
                      })
                    }
                    theme={darkMode ? 'dark' : 'light'}
                    color={accentHex}
                  />
                  <div className="mt-2.5 flex flex-wrap items-center justify-between gap-1.5">
                    <div className="flex gap-1">
                      {[0.82, 0.88, 1.0, 1.15].map((r) => {
                        const active = Math.abs(fx.playbackRate - r) < 0.015
                        return (
                          <button data-lab-control=""
                            key={r}
                            type="button"
                            onClick={() => onUpdateFX({ playbackRate: r, atmospherePreset: 'custom' })}
                            className={`rounded-full border px-2 py-0.5 text-[10.5px] font-semibold tabular-nums transition ${
                              active ? 'border-transparent text-white' : subtlePill
                            }`}
                            aria-pressed={active}
                            style={active ? { background: accentHex } : undefined}
                          >
                            {r.toFixed(2)}×
                          </button>
                        )
                      })}
                    </div>
                    <button data-lab-control=""
                      type="button"
                      onClick={() => onUpdateFX({ preservePitch: !fx.preservePitch, atmospherePreset: 'custom' })}
                      className={`rounded-full border px-2.5 py-0.5 text-[10.5px] font-semibold transition ${
                        !fx.preservePitch ? 'border-transparent text-white' : subtlePill
                      }`}
                      style={!fx.preservePitch ? { background: accentHex } : undefined}
                    >
                      {!fx.preservePitch
                        ? lang === 'zh' ? '磁带变调感' : 'Tape Pitch'
                        : lang === 'zh' ? '保持原调' : 'Keep Pitch'}
                    </button>
                  </div>
                </div>

                {/* Space Reverb & Vinyl Grain */}
                <div className={`rounded-[18px] border p-3.5 ${cardSurface}`}>
                  <div className="mb-1.5 flex items-center justify-between text-[12.5px] font-semibold">
                    <span>{lang === 'zh' ? '空间脉冲混响' : 'Spatial Reverb'}</span>
                    <span className="tabular-nums opacity-80">{Math.round(fx.reverbMix * 100)}%</span>
                  </div>
                  <RangeSlider
                    label=""
                    showValue={false}
                    size="sm"
                    min={0}
                    max={85}
                    step={2}
                    value={Math.round(fx.reverbMix * 100)}
                    onChange={(v) =>
                      onUpdateFX({
                        reverbMix: v / 100,
                        atmospherePreset: 'custom',
                      })
                    }
                    theme={darkMode ? 'dark' : 'light'}
                    color={accentHex}
                  />
                  <div className="mt-2.5 flex flex-wrap gap-1">
                    {ROOM_OPTIONS.map((room) => {
                      const active = fx.reverbRoom === room.id
                      return (
                        <button data-lab-control=""
                          key={room.id}
                          type="button"
                          onClick={() =>
                            onUpdateFX({
                              reverbRoom: room.id,
                              reverbMix: fx.reverbMix < 0.12 ? 0.36 : fx.reverbMix,
                              atmospherePreset: 'custom',
                            })
                          }
                          className={`rounded-full border px-2.5 py-0.5 text-[10.5px] font-semibold transition ${
                            active ? 'border-transparent text-white' : subtlePill
                          }`}
                          aria-pressed={active}
                          style={active ? { background: accentHex } : undefined}
                        >
                          {lang === 'zh' ? room.zh : room.en}
                        </button>
                      )
                    })}
                  </div>
                </div>
              </div>

              {/* 4. Vinyl Crackle + Cross-Platform Auto-Loudness Bar */}
              <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
                <div className={`rounded-[18px] border p-3.5 ${cardSurface}`}>
                  <div className="mb-1.5 flex items-center justify-between text-[12.5px] font-semibold">
                    <span>{lang === 'zh' ? '黑胶留声机底噪质感' : 'Vinyl Crackle Texture'}</span>
                    <span className="tabular-nums opacity-80">{Math.round((fx.vinylCrackle / 0.6) * 100)}%</span>
                  </div>
                  <RangeSlider
                    label=""
                    showValue={false}
                    size="sm"
                    min={0}
                    max={60}
                    step={2}
                    value={Math.round(fx.vinylCrackle * 100)}
                    onChange={(v) =>
                      onUpdateFX({
                        vinylCrackle: v / 100,
                        atmospherePreset: 'custom',
                      })
                    }
                    theme={darkMode ? 'dark' : 'light'}
                    color={accentHex}
                  />
                  <p className={`mt-1.5 text-[10.5px] ${mutedText}`}>
                    {lang === 'zh' ? '模拟真实黑胶暖音滚降与细微唱针颗粒感' : 'Analog warmth roll-off & subtle needle dust'}
                  </p>
                </div>

                {/* Cross-Platform Auto-Loudness Normalizer */}
                <div className={`flex flex-col justify-between rounded-[18px] border p-3.5 ${cardSurface}`}>
                  <div className="flex items-start justify-between gap-3">
                    <div>
                      <div className="text-[12.5px] font-bold">
                        {lang === 'zh' ? '跨平台音量自动均衡' : 'Cross-Platform Loudness Leveler'}
                      </div>
                      <p className={`mt-0.5 text-[11px] leading-snug ${mutedText}`}>
                        {lang === 'zh'
                          ? '实时 RMS 响度对齐（-14 LUFS）+ 柔膝防破音，消除本地 FLAC / QQ 音乐 / 网易云切歌炸耳'
                          : 'Real-time -14 LUFS RMS leveling + soft limiter across FLAC, QQ Music & NetEase'}
                      </p>
                    </div>
                    <Switch
                      size="sm"
                      label=""
                      theme={darkMode ? 'dark' : 'light'}
                      color={accentHex}
                      checked={fx.autoLoudness}
                      onChange={(next) => onUpdateFX({ autoLoudness: next })}
                    />
                  </div>
                </div>
              </div>
            </>
          ) : (
            <>
              {/* TAB 2: 10-Band Liquid EQ & Sleep Timer */}
              {spatialControl}
              <div className="flex flex-wrap gap-2">
                {Object.entries(EQ_PRESETS).map(([id, preset]) => {
                  const active = eqPreset === id
                  return (
                    <button data-lab-control=""
                      key={id}
                      type="button"
                      onClick={() => onSelectPreset(id)}
                      className={`rounded-full border px-3 py-1 text-[12px] font-semibold transition ${
                        active ? 'border-transparent text-white shadow-sm' : subtlePill
                      }`}
                      aria-pressed={active}
                      style={active ? { background: accentHex } : undefined}
                    >
                      {lang === 'zh' ? preset.zh : preset.en}
                    </button>
                  )
                })}
              </div>

              {/* Liquid Curve SVG Visualizer */}
              <div
                className={`rounded-[20px] border p-3.5 ${
                  darkMode ? 'border-white/10 bg-black/25' : 'border-slate-900/10 bg-white/80'
                }`}
              >
                <svg viewBox={`0 0 ${width} ${height}`} className="h-[132px] w-full overflow-visible">
                  <defs>
                    <linearGradient id="claibumEqFill" x1="0" y1="0" x2="0" y2="1">
                      <stop offset="0%" stopColor={accentHex} stopOpacity="0.42" />
                      <stop offset="100%" stopColor={accentHex} stopOpacity="0.02" />
                    </linearGradient>
                  </defs>
                  <line
                    x1={padX}
                    y1={height / 2}
                    x2={width - padX}
                    y2={height / 2}
                    stroke="currentColor"
                    strokeOpacity="0.18"
                    strokeDasharray="4 4"
                  />
                  <path d={areaPath} fill="url(#claibumEqFill)" />
                  <path
                    d={linePath}
                    fill="none"
                    stroke={accentHex}
                    strokeWidth="2.8"
                    strokeLinecap="round"
                    style={{ filter: `drop-shadow(0 0 8px ${accentHex})` }}
                  />
                  {pts.map((pt, idx) => (
                    <g key={idx}>
                      <circle cx={pt.x} cy={pt.y} r="5.5" fill={accentHex} />
                      <circle cx={pt.x} cy={pt.y} r="2.3" fill="#ffffff" />
                    </g>
                  ))}
                </svg>

                {/* 10 Vertical Band Sliders */}
                <div className="mt-2 grid grid-cols-10 gap-1">
                  {safeBands.map((val, idx) => (
                    <div key={FREQ_LABELS[idx]} className="flex flex-col items-center gap-1">
                      <span className={`text-[10px] font-semibold tabular-nums ${mutedText}`}>
                        {val > 0 ? `+${val.toFixed(0)}` : val.toFixed(0)}
                      </span>
                      <input
                        type="range"
                        min={-12}
                        max={12}
                        step={0.5}
                        value={val}
                        aria-label={`${FREQ_LABELS[idx]}Hz`}
                        onChange={(e) => {
                          const next = [...safeBands]
                          next[idx] = parseFloat(e.target.value)
                          onChangeBands(next)
                        }}
                        className="h-16 w-2 cursor-pointer accent-current"
                        style={{ writingMode: 'vertical-lr', direction: 'rtl', accentColor: accentHex }}
                      />
                      <span className={`text-[10px] font-medium ${mutedText}`}>{FREQ_LABELS[idx]}</span>
                    </div>
                  ))}
                </div>
              </div>

              {/* Crossfade & Sleep Timer */}
              <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
                <div className={`rounded-[18px] border p-3.5 ${cardSurface}`}>
                  <div className="mb-1.5 flex items-center justify-between text-[12.5px] font-semibold">
                    <span>{lang === 'zh' ? '无缝切歌淡入淡出' : 'Seamless Crossfade'}</span>
                    <span className="tabular-nums opacity-75">
                      {crossfade <= 0 ? (lang === 'zh' ? '关闭' : 'Off') : `${crossfade.toFixed(1)}s`}
                    </span>
                  </div>
                  <RangeSlider
                    label=""
                    showValue={false}
                    size="sm"
                    min={0}
                    max={80}
                    step={5}
                    value={Math.round(crossfade * 10)}
                    onChange={(v) => onChangeCrossfade(v / 10)}
                    theme={darkMode ? 'dark' : 'light'}
                    color={accentHex}
                  />
                </div>

                <div className={`rounded-[18px] border p-3.5 ${cardSurface}`}>
                  <div className="flex items-center justify-between text-[12.5px] font-semibold">
                    <span>{lang === 'zh' ? '睡眠定时（渐弱暂停）' : 'Sleep Timer'}</span>
                    {sleepRemainingSec > 0 && (
                      <span
                        className="rounded-full px-2 py-0.5 text-[11px] font-bold text-white tabular-nums"
                        style={{ background: accentHex }}
                      >
                        {formatSleep(sleepRemainingSec)}
                      </span>
                    )}
                  </div>
                  <div className="sleep-options mt-2">
                    {SLEEP_OPTIONS.map((opt) => {
                      const active =
                        (opt.minutes === 0 && sleepRemainingSec === 0) ||
                        (opt.minutes > 0 && sleepRemainingSec > 0 && Math.ceil(sleepRemainingSec / 60) === opt.minutes)
                      return (
                        <button data-lab-control=""
                          key={opt.minutes}
                          type="button"
                          onClick={() => onSetSleepTimer(opt.minutes)}
                          className={`rounded-full border px-2.5 py-0.5 text-[11px] font-semibold transition ${
                            active ? 'border-transparent text-white' : subtlePill
                          }`}
                          aria-pressed={active}
                          style={active ? { background: accentHex } : undefined}
                        >
                          {lang === 'zh' ? opt.zh : opt.en}
                        </button>
                      )
                    })}
                  </div>
                </div>
              </div>
            </>
          )}
          </div>
        </div>
      </GlassCard>
    </div>
  )
}
