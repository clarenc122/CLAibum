import React, { useEffect, useMemo, useRef, useState } from 'react'
import { GlassButton, GlassCard } from '@/components/liquid-glass'
import { RangeSlider } from '@/components/liquid-glass/controls/RangeSlider'
import { Switch } from '@/components/liquid-glass/controls/Switch'
import type { AlbumTrack } from '@/data/albums'
import { sampleLiveSpectrum } from '@/lib/audioSpectrum'
import { aetherEngine } from '@/lib/aetherEngine'
import {
  AI_DJ_MODES,
  computeMixCompatibility,
  getTrackDJProfile,
  sharedBeatTracker,
  type AIDJModeId,
  type DJCandidate,
  type TrackDJProfile,
  type TransitionCurveId,
} from '@/lib/aiDjEngine'

export interface AIDJState {
  enabled: boolean
  mode: AIDJModeId
  beatSync: boolean
  transitionSec: number
  curve: TransitionCurveId
  transitioning: boolean
  transitionProgress: number // 0..1
  crossfader: number // 0 = A, 1 = B
}

export interface AIDJConsoleModalProps {
  open: boolean
  onClose: () => void
  darkMode: boolean
  lang: 'zh' | 'en'
  accentHex: string
  deckATrack: AlbumTrack
  deckBTrack: AlbumTrack | null
  candidates: DJCandidate[]
  playing: boolean
  progressSec: number
  durationSec: number
  playbackRate: number
  eqBands: number[]
  djState: AIDJState
  onToggleAutoMix: (enabled: boolean) => void
  onChangeMode: (mode: AIDJModeId) => void
  onToggleBeatSync: (enabled: boolean) => void
  onChangeTransitionSec: (sec: number) => void
  onChangeCurve: (curve: TransitionCurveId) => void
  onSelectDeckB: (trackId: string) => void
  onShuffleDeckB: () => void
  onManualCrossfadeDrag: (val: number) => void
  onTriggerMixNow: () => void
  onSeekDeckA: (sec: number) => void
  onTogglePlay: () => void
  onChangeIsolatorEQ: (low: number, mid: number, high: number) => void
}

function hexToRgb(hex: string): [number, number, number] {
  const clean = hex.replace('#', '')
  const n = parseInt(clean.length === 3 ? clean.split('').map((c) => c + c).join('') : clean, 16)
  if (Number.isNaN(n)) return [99, 102, 241]
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255]
}

function formatClock(sec: number) {
  const s = Math.max(0, Math.floor(sec))
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`
}

/** Sculpted animated vinyl/CDJ platter with concentric micro-grooves, live artwork & progress ring */
const TurntablePlatter: React.FC<{
  side: 'A' | 'B'
  track: AlbumTrack | null
  profile: TrackDJProfile | null
  spinning: boolean
  rpmScale: number
  progressFrac: number
  accentHex: string
  darkMode: boolean
  lang: 'zh' | 'en'
  beatPulse: number
}> = ({ side, track, profile, spinning, rpmScale, progressFrac, accentHex, darkMode, lang, beatPulse }) => {
  const platterRef = useRef<HTMLDivElement | null>(null)
  const angleRef = useRef(0)
  const spinRef = useRef(spinning)
  spinRef.current = spinning
  const rpmRef = useRef(rpmScale)
  rpmRef.current = rpmScale

  useEffect(() => {
    return aetherEngine.subscribe(
      `AETHER.DJ_PLATTER_${side}`,
      (_now, dt) => {
        if (spinRef.current) {
          // 33.3 RPM ≈ 200 deg/s, visual comfort ~115 deg/s
          angleRef.current = (angleRef.current + dt * 115 * rpmRef.current) % 360
        }
        if (platterRef.current) {
          platterRef.current.style.transform = `rotate(${angleRef.current.toFixed(2)}deg)`
        }
      },
      28,
    )
  }, [side])

  const ringColor = side === 'A' ? accentHex : '#ec4899'
  const r = 68
  const circ = 2 * Math.PI * r
  const dashOffset = circ * (1 - Math.max(0, Math.min(1, progressFrac)))

  return (
    <div className="relative mx-auto flex size-[156px] items-center justify-center select-none">
      {/* Subtle reactive halo */}
      <div
        className="pointer-events-none absolute inset-1 rounded-full transition-transform duration-150"
        style={{
          background: `radial-gradient(circle, ${ringColor}${spinning ? '38' : '16'} 0%, transparent 72%)`,
          transform: `scale(${1 + beatPulse * 0.08})`,
        }}
      />

      {/* Progress / Cue outer SVG ring */}
      <svg className="pointer-events-none absolute inset-0 -rotate-90" viewBox="0 0 156 156">
        <circle
          cx="78"
          cy="78"
          r={r}
          fill="none"
          stroke={darkMode ? 'rgba(255,255,255,0.10)' : 'rgba(15,23,42,0.10)'}
          strokeWidth="3.2"
        />
        <circle
          cx="78"
          cy="78"
          r={r}
          fill="none"
          stroke={ringColor}
          strokeWidth="3.2"
          strokeLinecap="round"
          strokeDasharray={circ}
          strokeDashoffset={dashOffset}
          style={{ transition: 'stroke-dashoffset 180ms linear' }}
        />
      </svg>

      {/* Spinning vinyl platter */}
      <div
        ref={platterRef}
        className="relative flex size-[126px] items-center justify-center rounded-full shadow-xl"
        style={{
          background:
            'repeating-radial-gradient(circle at center, #0e1118 0px, #0e1118 2px, #191f2e 3px, #121622 4.5px)',
          boxShadow: darkMode
            ? 'inset 0 0 0 1.5px rgba(255,255,255,0.16), 0 12px 26px rgba(0,0,0,0.55)'
            : 'inset 0 0 0 1.5px rgba(255,255,255,0.35), 0 10px 22px rgba(15,23,42,0.22)',
        }}
      >
        {/* Specular conic sheen */}
        <div
          className="pointer-events-none absolute inset-0 rounded-full opacity-40"
          style={{
            background:
              'conic-gradient(from 35deg, transparent 0deg, rgba(255,255,255,0.22) 38deg, transparent 84deg, transparent 190deg, rgba(255,255,255,0.15) 225deg, transparent 275deg)',
          }}
        />
        {/* Strobe cue dot on rim */}
        <span
          className="absolute top-1.5 left-1/2 size-1.5 -translate-x-1/2 rounded-full"
          style={{ background: ringColor, boxShadow: `0 0 8px ${ringColor}` }}
        />
        {/* Center album artwork label */}
        <div className="relative size-[62px] overflow-hidden rounded-full border-2 border-white/25 bg-slate-900 shadow-inner">
          {track?.artworkUrl ? (
            <img src={track.artworkUrl} alt={track.title} className="size-full object-cover" />
          ) : (
            <div
              className="flex size-full items-center justify-center text-[11px] font-bold text-white/80"
              style={{ background: `linear-gradient(135deg, ${ringColor}, #0f172a)` }}
            >
              {side}
            </div>
          )}
          {/* Spindle pin */}
          <span className="absolute top-1/2 left-1/2 size-2.5 -translate-x-1/2 -translate-y-1/2 rounded-full border border-white/50 bg-[#0b0e17]" />
        </div>
      </div>

      {/* Bottom Deck status pill */}
      <div
        className={`absolute -bottom-1.5 rounded-full border px-2 py-0.5 font-mono text-[9.5px] font-bold tracking-wider uppercase backdrop-blur-md ${
          darkMode ? 'border-white/15 bg-black/75 text-white/90' : 'border-slate-900/15 bg-white/90 text-slate-900'
        }`}
      >
        DECK {side} · {profile ? `${profile.bpm} BPM` : lang === 'zh' ? '待装盘' : 'IDLE'}
      </div>
    </div>
  )
}

export const AIDJConsoleModal: React.FC<AIDJConsoleModalProps> = ({
  open,
  onClose,
  darkMode,
  lang,
  accentHex,
  deckATrack,
  deckBTrack,
  candidates,
  playing,
  progressSec,
  durationSec,
  playbackRate,
  eqBands,
  djState,
  onToggleAutoMix,
  onChangeMode,
  onToggleBeatSync,
  onChangeTransitionSec,
  onChangeCurve,
  onSelectDeckB,
  onShuffleDeckB,
  onManualCrossfadeDrag,
  onTriggerMixNow,
  onSeekDeckA,
  onTogglePlay,
  onChangeIsolatorEQ,
}) => {
  const beatCanvasRef = useRef<HTMLCanvasElement | null>(null)
  const [beatPulse, setBeatPulse] = useState(0)
  const [profileTick, setProfileTick] = useState(0)

  const effDuration = Math.max(15, durationSec || deckATrack.durationSec || 180)
  const profileA = useMemo(() => {
    void profileTick
    return getTrackDJProfile(deckATrack)
  }, [deckATrack, profileTick])

  const profileB = useMemo(() => {
    void profileTick
    return deckBTrack ? getTrackDJProfile(deckBTrack) : null
  }, [deckBTrack, profileTick])

  const compat = useMemo(() => {
    if (!profileB) return null
    return computeMixCompatibility(profileA, profileB, djState.mode)
  }, [profileA, profileB, djState.mode])

  // Derive current 3-band isolator gains from 10-band EQ
  const lowGain = useMemo(() => Number((((eqBands[0] ?? 0) + (eqBands[1] ?? 0) + (eqBands[2] ?? 0)) / 3).toFixed(1)), [eqBands])
  const midGain = useMemo(() => Number((((eqBands[3] ?? 0) + (eqBands[4] ?? 0) + (eqBands[5] ?? 0) + (eqBands[6] ?? 0)) / 4).toFixed(1)), [eqBands])
  const highGain = useMemo(() => Number((((eqBands[7] ?? 0) + (eqBands[8] ?? 0) + (eqBands[9] ?? 0)) / 3).toFixed(1)), [eqBands])

  // Close on Esc
  useEffect(() => {
    if (!open) return
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onClose()
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [open, onClose])

  const playingRef = useRef(playing)
  playingRef.current = playing
  const deckARef = useRef(deckATrack)
  deckARef.current = deckATrack
  const progressRef = useRef(progressSec)
  progressRef.current = progressSec
  const durRef = useRef(effDuration)
  durRef.current = effDuration
  const djStateRef = useRef(djState)
  djStateRef.current = djState
  const profileARef = useRef(profileA)
  profileARef.current = profileA
  const profileBRef = useRef(profileB)
  profileBRef.current = profileB

  // Center Beat-Grid Synchronization Rail & Live FFT Beat Tracker Canvas (unified aetherEngine!)
  useEffect(() => {
    if (!open) return
    const [ar, ag, ab] = hexToRgb(accentHex)
    let phaseB = 0
    let smoothPulse = 0
    let lastUiPulseTs = 0

    return aetherEngine.subscribe(
      'AETHER.AI_DJ_BEATGRID',
      (now, dt) => {
        const spec = sampleLiveSpectrum(playingRef.current)
        const trackerRes = sharedBeatTracker.ingest(
          deckARef.current,
          spec.bins,
          spec.rms,
          spec.isLive,
          progressRef.current,
          durRef.current,
          now,
        )
        if (trackerRes.profileUpdated) {
          setProfileTick((t) => t + 1)
        }
        smoothPulse = Math.max(trackerRes.beatPulse, smoothPulse * Math.pow(0.08, dt))
        if (now - lastUiPulseTs > 75) {
          lastUiPulseTs = now
          setBeatPulse(smoothPulse)
        }

        const pB = profileBRef.current
        const st = djStateRef.current
        const bpmA = profileARef.current.bpm
        const bpmB = pB ? pB.bpm : bpmA
        const effBpmB = st.beatSync ? bpmA : bpmB
        if (playingRef.current) {
          phaseB = (phaseB + dt * (effBpmB / 60)) % 1
        }
        const phaseA = trackerRes.beatPhase
        const lockedPhaseB = st.beatSync ? phaseA : phaseB

        const canvas = beatCanvasRef.current
        if (!canvas) return
        const rect = canvas.getBoundingClientRect()
        if (rect.width < 20 || rect.height < 20) return
        const dpr = Math.min(window.devicePixelRatio || 1, 2)
        const tw = Math.round(rect.width * dpr)
        const th = Math.round(rect.height * dpr)
        if (canvas.width !== tw || canvas.height !== th) {
          canvas.width = tw
          canvas.height = th
        }
        const ctx = canvas.getContext('2d')
        if (!ctx) return

        ctx.save()
        ctx.scale(dpr, dpr)
        const W = rect.width
        const H = rect.height
        ctx.clearRect(0, 0, W, H)

        const midX = W * 0.5
        const railA = H * 0.30
        const railB = H * 0.72
        const beatSpan = 34

        // Subtle rail tracks
        ctx.fillStyle = darkMode ? 'rgba(255,255,255,0.05)' : 'rgba(15,23,42,0.06)'
        ctx.fillRect(0, railA - 8, W, 16)
        ctx.fillRect(0, railB - 8, W, 16)

        // Draw scrolling beat ticks for Deck A (accent) & Deck B (magenta)
        const drawTicks = (y: number, phase: number, colorRgb: string, activeWeight: number) => {
          const offset = phase * beatSpan
          for (let k = -6; k <= 6; k++) {
            const x = midX + k * beatSpan - offset
            if (x < -10 || x > W + 10) continue
            const distNorm = 1 - Math.min(1, Math.abs(x - midX) / (W * 0.52))
            const isDownbeat = ((k % 4) + 4) % 4 === 0
            const h = isDownbeat ? 14 : 8
            ctx.fillStyle = `rgba(${colorRgb},${(0.22 + distNorm * 0.72) * activeWeight})`
            ctx.beginPath()
            ctx.roundRect(x - (isDownbeat ? 1.8 : 1.1), y - h * 0.5, isDownbeat ? 3.6 : 2.2, h, 1.5)
            ctx.fill()
          }
        }

        drawTicks(railA, phaseA, `${ar},${ag},${ab}`, 1 - st.crossfader * 0.55)
        drawTicks(railB, lockedPhaseB, '236,72,153', 0.45 + st.crossfader * 0.55)

        // Center beat playhead hair-line
        ctx.strokeStyle = darkMode ? 'rgba(255,255,255,0.75)' : 'rgba(15,23,42,0.75)'
        ctx.lineWidth = 1.6
        ctx.beginPath()
        ctx.moveTo(midX, 3)
        ctx.lineTo(midX, H - 3)
        ctx.stroke()

        // Active transition glow band
        if (st.transitioning) {
          const g = ctx.createLinearGradient(0, 0, W, 0)
          g.addColorStop(0, `rgba(${ar},${ag},${ab},0.22)`)
          g.addColorStop(0.5, 'rgba(255,255,255,0.16)')
          g.addColorStop(1, 'rgba(236,72,153,0.28)')
          ctx.fillStyle = g
          ctx.fillRect(0, 0, W, H)
        }

        ctx.restore()
      },
      27,
    )
  }, [open, accentHex, darkMode])

  if (!open) return null

  const cardSurface = darkMode ? 'border-white/10 bg-white/[0.04]' : 'border-slate-900/10 bg-white/75'
  const mutedText = darkMode ? 'text-white/60' : 'text-neutral-600'
  const remainingSec = Math.max(0, effDuration - progressSec)
  const secsUntilAutoMix = Math.max(0, remainingSec - djState.transitionSec)
  const deckAProgressFrac = Math.max(0, Math.min(1, progressSec / effDuration))
  const outroFrac = Math.max(0.65, Math.min(0.95, 1 - djState.transitionSec / effDuration))

  return (
    <div
      className={`fixed inset-0 z-[118] flex items-center justify-center p-4 backdrop-blur-md ${
        darkMode ? 'bg-black/60' : 'bg-slate-900/24'
      }`}
      onClick={onClose}
    >
      <GlassCard
        blur={22}
        tint={darkMode ? 0.78 : 0.90}
        optics={{
          dispersion: 0.24,
          refraction: 1.15,
          rim: 1.38,
          saturation: 1.44,
          borderColor: accentHex,
          borderAlpha: darkMode ? 0.36 : 0.24,
        }}
        className={`relative flex max-h-[92vh] w-full max-w-[1120px] flex-col overflow-hidden !rounded-[30px] shadow-2xl ${
          darkMode ? 'text-white' : 'text-neutral-950'
        }`}
        onClick={(e) => e.stopPropagation()}
      >
        {/* Header */}
        <div className="flex flex-wrap items-center justify-between gap-3 border-b border-current/10 px-6 py-4">
          <div className="flex items-center gap-3">
            <div
              className="flex size-9 items-center justify-center rounded-2xl border border-white/15"
              style={{ background: `linear-gradient(135deg, ${accentHex}44, #ec489933)` }}
            >
              <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8">
                <circle cx="8" cy="12" r="5" />
                <circle cx="8" cy="12" r="1.4" fill="currentColor" />
                <circle cx="17" cy="12" r="4" opacity="0.7" />
                <path d="M12 4v16" opacity="0.35" />
              </svg>
            </div>
            <div>
              <div className="flex items-center gap-2">
                <h3 className="text-[16px] font-bold tracking-tight">
                  {lang === 'zh' ? 'ULTRA 智能双盘 AI DJ 混音台' : 'ULTRA Dual-Deck AI DJ Console'}
                </h3>
                <span
                  className={`rounded-full px-2 py-0.5 text-[10px] font-bold tracking-[0.1em] uppercase ${
                    djState.enabled ? 'bg-emerald-500 text-white' : 'bg-white/12 text-current opacity-70'
                  }`}
                >
                  {djState.enabled
                    ? lang === 'zh' ? 'AUTO-MIX 运行中' : 'AUTO-MIX LIVE'
                    : lang === 'zh' ? '手动混音模式' : 'MANUAL DECK'}
                </span>
              </div>
              <p className={`mt-0.5 text-[11.5px] ${mutedText}`}>
                {lang === 'zh'
                  ? '本地实时 BPM / 能量分析 · Camelot 五度圈谐波选曲 · 自动节拍对齐与平滑无缝连播'
                  : 'Local BPM & energy telemetry · Camelot harmonic selection · Beat-synced auto crossfade'}
              </p>
            </div>
          </div>

          <div className="flex flex-wrap items-center gap-3">
            <div className={`flex items-center gap-2 rounded-full border px-3 py-1.5 ${cardSurface}`}>
              <span className="text-[11.5px] font-semibold">
                {lang === 'zh' ? 'AI 自动连播混音' : 'Auto-Mix'}
              </span>
              <Switch
                size="sm"
                label=""
                theme={darkMode ? 'dark' : 'light'}
                color={accentHex}
                checked={djState.enabled}
                onChange={onToggleAutoMix}
              />
            </div>
            <GlassButton size="sm" material="clear" onClick={onClose}>
              {lang === 'zh' ? '后台保持并关闭' : 'Minimize'}
            </GlassButton>
          </div>
        </div>

        {/* Scrollable Console Body */}
        <div className="flex-1 space-y-4 overflow-y-auto p-5">
          {/* Mode Ribbon (8 DJ Modes) */}
          <div className="flex flex-wrap items-center gap-1.5">
            {AI_DJ_MODES.map((m) => {
              const active = djState.mode === m.id
              return (
                <button
                  key={m.id}
                  type="button"
                  title={lang === 'zh' ? m.descZh : m.descEn}
                  onClick={() => onChangeMode(m.id)}
                  className={`cursor-pointer rounded-full border px-3 py-1 text-[11.5px] font-semibold transition ${
                    active
                      ? 'border-white/30 text-white shadow-sm'
                      : darkMode
                        ? 'border-white/10 bg-white/[0.04] text-white/75 hover:bg-white/10'
                        : 'border-slate-900/10 bg-slate-900/[0.04] text-slate-800 hover:bg-slate-900/[0.09]'
                  }`}
                  style={active ? { background: `linear-gradient(135deg, ${accentHex}, #ec4899)` } : undefined}
                >
                  {lang === 'zh' ? m.nameZh : m.nameEn}
                </button>
              )
            })}
          </div>

          {/* 3-Column Dual-Turntable Console: Deck A | Center Mixer | Deck B */}
          <div className="grid grid-cols-1 gap-4 lg:grid-cols-[1fr_0.92fr_1fr]">
            {/* DECK A (Live On-Air) */}
            <div className={`flex flex-col gap-3 rounded-[22px] border p-4 ${cardSurface}`}>
              <div className="flex items-start justify-between gap-2">
                <div className="min-w-0">
                  <div className="flex items-center gap-1.5">
                    <span
                      className="inline-block size-2 rounded-full"
                      style={{ background: playing ? '#34d399' : '#94a3b8' }}
                    />
                    <span className="text-[10.5px] font-bold tracking-[0.12em] uppercase opacity-75">
                      DECK A · {lang === 'zh' ? '正在主输出' : 'ON AIR'}
                    </span>
                    <span
                      className={`rounded-full px-1.5 py-0.5 font-mono text-[9.5px] ${
                        profileA.source === 'measured'
                          ? 'bg-emerald-500/20 text-emerald-400'
                          : 'bg-white/10 opacity-70'
                      }`}
                    >
                      {profileA.source === 'measured'
                        ? lang === 'zh' ? '实时测速' : 'LIVE BPM'
                        : lang === 'zh' ? '曲库初估' : 'EST.'}
                    </span>
                  </div>
                  <h4 className="mt-1 truncate text-[14.5px] font-bold">{deckATrack.title}</h4>
                  <p className={`truncate text-[11.5px] ${mutedText}`}>{deckATrack.artist}</p>
                </div>
                <div className="shrink-0 text-right font-mono">
                  <div className="text-[14px] font-bold" style={{ color: accentHex }}>
                    {profileA.camelot.label}
                  </div>
                  <div className={`text-[10px] ${mutedText}`}>{profileA.camelot.keyName}</div>
                </div>
              </div>

              <TurntablePlatter
                side="A"
                track={deckATrack}
                profile={profileA}
                spinning={playing}
                rpmScale={playbackRate}
                progressFrac={deckAProgressFrac}
                accentHex={accentHex}
                darkMode={darkMode}
                lang={lang}
                beatPulse={beatPulse}
              />

              {/* Deck A Interactive 64-bar Energy Waveform + Outro Trigger Zone */}
              <div className="space-y-1">
                <div className="flex items-center justify-between font-mono text-[10px] opacity-75">
                  <span>{formatClock(progressSec)}</span>
                  <span>
                    {lang === 'zh' ? '能量' : 'ENG'} {Math.round(profileA.energy * 100)}% · {profileA.loudnessLUFS} LUFS
                  </span>
                  <span>-{formatClock(remainingSec)}</span>
                </div>
                <div
                  role="slider"
                  aria-label="Deck A Waveform Scrub"
                  aria-valuemin={0}
                  aria-valuemax={Math.round(effDuration)}
                  aria-valuenow={Math.round(progressSec)}
                  tabIndex={0}
                  onClick={(e) => {
                    const rect = e.currentTarget.getBoundingClientRect()
                    const frac = Math.max(0, Math.min(1, (e.clientX - rect.left) / rect.width))
                    onSeekDeckA(frac * effDuration)
                  }}
                  className={`relative flex h-[44px] cursor-pointer items-end gap-[2px] overflow-hidden rounded-[12px] border px-1.5 py-1 ${
                    darkMode ? 'border-white/10 bg-black/35' : 'border-slate-900/10 bg-slate-900/[0.05]'
                  }`}
                >
                  {/* Auto-Mix Outro Trigger Window Shade */}
                  <div
                    className="pointer-events-none absolute top-0 right-0 bottom-0 bg-pink-500/15"
                    style={{ width: `${Math.round((1 - outroFrac) * 100)}%` }}
                  />
                  {profileA.waveform.map((val, i) => {
                    const frac = i / 63
                    const played = frac <= deckAProgressFrac
                    const inOutro = frac >= outroFrac
                    return (
                      <span
                        key={i}
                        className="flex-1 rounded-full transition-colors"
                        style={{
                          height: `${Math.max(14, Math.round(val * 100))}%`,
                          background: inOutro
                            ? played
                              ? '#ec4899'
                              : 'rgba(236,72,153,0.45)'
                            : played
                              ? accentHex
                              : darkMode
                                ? 'rgba(255,255,255,0.22)'
                                : 'rgba(15,23,42,0.22)',
                        }}
                      />
                    )
                  })}
                  {/* Live Playhead */}
                  <span
                    className="pointer-events-none absolute top-0 bottom-0 w-[2px] bg-white shadow-[0_0_8px_#fff]"
                    style={{ left: `${deckAProgressFrac * 100}%` }}
                  />
                </div>
              </div>

              {/* Deck A 3-Band Isolator EQ + Play/Pause */}
              <div className="space-y-2 border-t border-current/10 pt-2.5">
                <div className="flex items-center justify-between text-[11px]">
                  <span className="font-semibold opacity-85">
                    {lang === 'zh' ? 'Deck A 三段隔离均衡 (真实 EQ)' : 'Deck A 3-Band Isolator EQ'}
                  </span>
                  <div className="flex items-center gap-2">
                    <button
                      type="button"
                      onClick={() => onChangeIsolatorEQ(0, 0, 0)}
                      className={`cursor-pointer text-[10px] underline-offset-2 hover:underline ${mutedText}`}
                    >
                      {lang === 'zh' ? '归零' : 'Flat'}
                    </button>
                    <button
                      type="button"
                      onClick={onTogglePlay}
                      className="cursor-pointer rounded-full px-2.5 py-0.5 text-[10.5px] font-bold text-white"
                      style={{ background: accentHex }}
                    >
                      {playing ? (lang === 'zh' ? '暂停' : 'Pause') : (lang === 'zh' ? '播放' : 'Play')}
                    </button>
                  </div>
                </div>
                <div className="grid grid-cols-3 gap-2.5">
                  {[
                    { label: 'LOW', val: lowGain, onSet: (v: number) => onChangeIsolatorEQ(v, midGain, highGain) },
                    { label: 'MID', val: midGain, onSet: (v: number) => onChangeIsolatorEQ(lowGain, v, highGain) },
                    { label: 'HIGH', val: highGain, onSet: (v: number) => onChangeIsolatorEQ(lowGain, midGain, v) },
                  ].map((b) => (
                    <div key={b.label} className="space-y-1">
                      <div className="flex items-center justify-between font-mono text-[10px]">
                        <span className="opacity-70">{b.label}</span>
                        <span>{b.val > 0 ? `+${b.val}` : b.val}dB</span>
                      </div>
                      <RangeSlider
                        label=""
                        showValue={false}
                        size="sm"
                        min={-12}
                        max={6}
                        step={0.5}
                        value={b.val}
                        onChange={b.onSet}
                        theme={darkMode ? 'dark' : 'light'}
                        color={accentHex}
                      />
                    </div>
                  ))}
                </div>
              </div>
            </div>

            {/* CENTER MIXER & BEAT-SYNC BRIDGE */}
            <div className={`flex flex-col justify-between gap-3 rounded-[22px] border p-4 ${cardSurface}`}>
              {/* Harmonic Compatibility Ring */}
              <div className="text-center">
                <div className="text-[10.5px] font-bold tracking-[0.14em] uppercase opacity-65">
                  {lang === 'zh' ? '智能谐波混音引擎' : 'HARMONIC MIX ENGINE'}
                </div>
                {compat ? (
                  <>
                    <div className="mt-1.5 flex items-baseline justify-center gap-1.5 font-mono">
                      <span
                        className="text-[32px] font-extrabold tracking-tight"
                        style={{
                          color:
                            compat.totalScore >= 85
                              ? '#34d399'
                              : compat.totalScore >= 70
                                ? accentHex
                                : '#f59e0b',
                        }}
                      >
                        {compat.totalScore}%
                      </span>
                      <span className={`text-[11px] font-semibold ${mutedText}`}>
                        {lang === 'zh' ? '契合度' : 'MATCH'}
                      </span>
                    </div>
                    <div className="mt-0.5 text-[12px] font-semibold">
                      {profileA.camelot.label} → {profileB?.camelot.label} ·{' '}
                      {lang === 'zh' ? compat.harmonicReasonZh : compat.harmonicReasonEn}
                    </div>
                    <div className={`mt-1 flex items-center justify-center gap-2 font-mono text-[10.5px] ${mutedText}`}>
                      <span>
                        BPM {compat.bpmDeltaPct >= 0 ? '+' : ''}{compat.bpmDeltaPct}%
                      </span>
                      <span>·</span>
                      <span>
                        {lang === 'zh' ? '能量匹配' : 'ENG'} {compat.energyScore}%
                      </span>
                    </div>
                  </>
                ) : (
                  <p className={`mt-3 text-[12px] ${mutedText}`}>
                    {lang === 'zh' ? '曲库至少需要 2 首歌曲以启动双盘混音' : 'Need at least 2 tracks in library'}
                  </p>
                )}
              </div>

              {/* Live Beat-Grid Phase Alignment Visualizer */}
              <div className="space-y-1">
                <div className="flex items-center justify-between text-[10px] font-semibold opacity-75">
                  <span>{lang === 'zh' ? '实时节拍相位对齐轨' : 'BEAT-GRID PHASE RAIL'}</span>
                  <span className="font-mono">
                    {djState.beatSync && compat?.beatSyncSafe
                      ? `${playbackRate.toFixed(2)}× SYNC`
                      : lang === 'zh'
                        ? '自由节拍'
                        : 'FREE'}
                  </span>
                </div>
                <div
                  className={`h-[56px] w-full overflow-hidden rounded-[12px] border ${
                    darkMode ? 'border-white/10 bg-black/45' : 'border-slate-900/10 bg-slate-900/[0.06]'
                  }`}
                >
                  <canvas ref={beatCanvasRef} className="h-full w-full" />
                </div>
                {compat && !compat.beatSyncSafe && (
                  <p className="text-center text-[10px] text-amber-400">
                    {lang === 'zh'
                      ? '两曲节奏跨度较大，过渡时将自动退回柔和等功率交叉淡化'
                      : 'Large BPM gap — auto-falling back to smooth equal-power crossfade'}
                  </p>
                )}
              </div>

              {/* Beat Sync + Transition Duration + Curve */}
              <div className="space-y-2.5">
                <div className="flex items-center justify-between gap-2">
                  <button
                    type="button"
                    disabled={!compat?.beatSyncSafe}
                    onClick={() => onToggleBeatSync(!djState.beatSync)}
                    className={`flex-1 cursor-pointer rounded-xl border px-3 py-2 text-[11.5px] font-bold transition disabled:cursor-not-allowed disabled:opacity-40 ${
                      djState.beatSync && compat?.beatSyncSafe
                        ? 'border-emerald-400/50 bg-emerald-500/20 text-emerald-300'
                        : darkMode
                          ? 'border-white/12 bg-white/[0.05] text-white/80 hover:bg-white/10'
                          : 'border-slate-900/12 bg-slate-900/[0.04] text-slate-800 hover:bg-slate-900/[0.09]'
                    }`}
                  >
                    {djState.beatSync && compat?.beatSyncSafe
                      ? lang === 'zh' ? '节拍已锁定 SYNC' : 'BEAT SYNCED'
                      : lang === 'zh' ? '开启节拍同步' : 'Beat Sync'}
                  </button>
                  <div className="flex items-center gap-1">
                    {[4, 6, 8, 12].map((sec) => (
                      <button
                        key={sec}
                        type="button"
                        onClick={() => onChangeTransitionSec(sec)}
                        className={`cursor-pointer rounded-lg border px-2 py-1.5 font-mono text-[10.5px] font-semibold transition ${
                          djState.transitionSec === sec
                            ? 'border-white/30 text-white'
                            : darkMode
                              ? 'border-white/10 bg-white/[0.04] text-white/70 hover:bg-white/10'
                              : 'border-slate-900/10 bg-slate-900/[0.04] text-slate-700 hover:bg-slate-900/[0.09]'
                        }`}
                        style={djState.transitionSec === sec ? { background: accentHex } : undefined}
                      >
                        {sec}s
                      </button>
                    ))}
                  </div>
                </div>

                {/* Transition Curve Pills */}
                <div className="grid grid-cols-3 gap-1.5">
                  {(
                    [
                      { id: 'equalPower', zh: '平滑等功率', en: 'Equal Power' },
                      { id: 'filterSweep', zh: '滤波过渡', en: 'Filter Sweep' },
                      { id: 'beatDrop', zh: '节奏切入', en: 'Beat Drop' },
                    ] as const
                  ).map((c) => {
                    const active = djState.curve === c.id
                    return (
                      <button
                        key={c.id}
                        type="button"
                        onClick={() => onChangeCurve(c.id)}
                        className={`cursor-pointer rounded-lg border py-1 text-[10.5px] font-semibold transition ${
                          active
                            ? 'border-white/25 bg-white/15'
                            : darkMode
                              ? 'border-white/10 bg-white/[0.03] text-white/65 hover:bg-white/[0.08]'
                              : 'border-slate-900/10 bg-slate-900/[0.03] text-slate-700 hover:bg-slate-900/[0.07]'
                        }`}
                      >
                        {lang === 'zh' ? c.zh : c.en}
                      </button>
                    )
                  })}
                </div>
              </div>

              {/* Manual Crossfader + Instant Mix Button */}
              <div className="space-y-2.5 border-t border-current/10 pt-3">
                <div className="flex items-center justify-between font-mono text-[10.5px] font-bold">
                  <span style={{ color: accentHex }}>A {Math.round((1 - djState.crossfader) * 100)}%</span>
                  <span className={mutedText}>
                    {djState.transitioning
                      ? lang === 'zh' ? '混音过渡中…' : 'MIXING…'
                      : djState.enabled
                        ? lang === 'zh'
                          ? `距自动衔接 ${formatClock(secsUntilAutoMix)}`
                          : `Auto in ${formatClock(secsUntilAutoMix)}`
                        : 'CROSSFADER'}
                  </span>
                  <span className="text-pink-400">B {Math.round(djState.crossfader * 100)}%</span>
                </div>
                <RangeSlider
                  label=""
                  showValue={false}
                  size="sm"
                  min={0}
                  max={100}
                  step={1}
                  value={Math.round(djState.crossfader * 100)}
                  onChange={(v: number) => onManualCrossfadeDrag(v / 100)}
                  theme={darkMode ? 'dark' : 'light'}
                  color={accentHex}
                />
                <GlassButton
                  size="md"
                  material="tinted"
                  disabled={!deckBTrack || djState.transitioning}
                  onClick={onTriggerMixNow}
                  className="w-full justify-center !text-white"
                  style={{
                    background: `linear-gradient(135deg, ${accentHex}, #ec4899)`,
                  }}
                >
                  {djState.transitioning
                    ? lang === 'zh'
                      ? `正在平滑混入 Deck B (${Math.round(djState.transitionProgress * 100)}%)…`
                      : `Mixing into Deck B (${Math.round(djState.transitionProgress * 100)}%)…`
                    : lang === 'zh'
                      ? '立即平滑过渡切入 Deck B'
                      : 'Smooth Mix Into Deck B Now'}
                </GlassButton>
              </div>
            </div>

            {/* DECK B (Next Up / Cue) */}
            <div className={`flex flex-col gap-3 rounded-[22px] border p-4 ${cardSurface}`}>
              <div className="flex items-start justify-between gap-2">
                <div className="min-w-0">
                  <div className="flex items-center gap-1.5">
                    <span className="inline-block size-2 rounded-full bg-pink-400" />
                    <span className="text-[10.5px] font-bold tracking-[0.12em] uppercase opacity-75">
                      DECK B · {lang === 'zh' ? '智能下一首就绪' : 'UP NEXT CUE'}
                    </span>
                  </div>
                  <h4 className="mt-1 truncate text-[14.5px] font-bold">
                    {deckBTrack?.title ?? (lang === 'zh' ? '等待候选曲目' : 'No Track Queued')}
                  </h4>
                  <p className={`truncate text-[11.5px] ${mutedText}`}>
                    {deckBTrack?.artist ?? '—'}
                  </p>
                </div>
                <div className="shrink-0 text-right font-mono">
                  <div className="text-[14px] font-bold text-pink-400">
                    {profileB?.camelot.label ?? '--'}
                  </div>
                  <div className={`text-[10px] ${mutedText}`}>
                    {profileB?.camelot.keyName ?? ''}
                  </div>
                </div>
              </div>

              <TurntablePlatter
                side="B"
                track={deckBTrack}
                profile={profileB}
                spinning={djState.transitioning || djState.crossfader > 0.2}
                rpmScale={1}
                progressFrac={djState.transitioning ? djState.transitionProgress : 0}
                accentHex={accentHex}
                darkMode={darkMode}
                lang={lang}
                beatPulse={djState.transitioning ? beatPulse : 0}
              />

              {/* Deck B Intro Energy Preview Waveform */}
              {profileB && deckBTrack && (
                <div className="space-y-1">
                  <div className="flex items-center justify-between font-mono text-[10px] opacity-75">
                    <span>{lang === 'zh' ? `前奏 ${profileB.introEndSec}s` : `Intro ${profileB.introEndSec}s`}</span>
                    <span>
                      {lang === 'zh' ? '能量' : 'ENG'} {Math.round(profileB.energy * 100)}% · {profileB.loudnessLUFS} LUFS
                    </span>
                    <span>{formatClock(deckBTrack.durationSec)}</span>
                  </div>
                  <div
                    className={`relative flex h-[44px] items-end gap-[2px] overflow-hidden rounded-[12px] border px-1.5 py-1 ${
                      darkMode ? 'border-white/10 bg-black/35' : 'border-slate-900/10 bg-slate-900/[0.05]'
                    }`}
                  >
                    <div
                      className="pointer-events-none absolute top-0 bottom-0 left-0 bg-emerald-400/15"
                      style={{
                        width: `${Math.min(30, Math.round((profileB.introEndSec / Math.max(30, deckBTrack.durationSec)) * 100))}%`,
                      }}
                    />
                    {profileB.waveform.map((val, i) => (
                      <span
                        key={i}
                        className="flex-1 rounded-full"
                        style={{
                          height: `${Math.max(14, Math.round(val * 100))}%`,
                          background:
                            i < 8
                              ? 'rgba(52,211,153,0.72)'
                              : darkMode
                                ? 'rgba(236,72,153,0.42)'
                                : 'rgba(219,39,119,0.42)',
                        }}
                      />
                    ))}
                  </div>
                </div>
              )}

              {/* Deck B Quick Shuffle */}
              <div className="flex items-center justify-between border-t border-current/10 pt-2.5 text-[11px]">
                <span className={mutedText}>
                  {profileB
                    ? lang === 'zh'
                      ? `置信度 ${Math.round(profileB.confidence * 100)}% · 本地缓存已就绪`
                      : `Confidence ${Math.round(profileB.confidence * 100)}% · Cached`
                    : '—'}
                </span>
                <button
                  type="button"
                  onClick={onShuffleDeckB}
                  className={`cursor-pointer rounded-full border px-2.5 py-1 text-[11px] font-semibold transition ${
                    darkMode
                      ? 'border-white/15 bg-white/[0.06] text-white/85 hover:bg-white/14'
                      : 'border-slate-900/15 bg-slate-900/[0.05] text-slate-800 hover:bg-slate-900/[0.10]'
                  }`}
                >
                  {lang === 'zh' ? '换一首推荐' : 'Next Match'}
                </button>
              </div>
            </div>
          </div>

          {/* Ranked Harmonic Next-Track Recommendations */}
          <div className={`rounded-[20px] border p-4 ${cardSurface}`}>
            <div className="mb-2.5 flex items-center justify-between">
              <span className="text-[12.5px] font-bold">
                {lang === 'zh' ? 'AI 智能推荐衔接曲单（按 BPM · 五度圈调性 · 能量曲线实时排序）' : 'AI Harmonic Next-Track Recommendations'}
              </span>
              <span className={`text-[11px] ${mutedText}`}>
                {lang === 'zh' ? '点击任意曲目即刻装入 Deck B' : 'Click any track to load onto Deck B'}
              </span>
            </div>
            <div className="grid grid-cols-1 gap-2 sm:grid-cols-2 lg:grid-cols-3">
              {candidates.slice(0, 6).map((c) => {
                const isLoaded = deckBTrack?.id === c.track.id
                return (
                  <button
                    key={c.track.id}
                    type="button"
                    onClick={() => onSelectDeckB(c.track.id)}
                    className={`flex cursor-pointer items-center gap-2.5 rounded-[14px] border p-2 text-left transition ${
                      isLoaded
                        ? 'border-pink-400/55 bg-pink-500/14'
                        : darkMode
                          ? 'border-white/10 bg-white/[0.03] hover:bg-white/[0.08]'
                          : 'border-slate-900/10 bg-slate-900/[0.03] hover:bg-slate-900/[0.07]'
                    }`}
                  >
                    <div className="size-10 shrink-0 overflow-hidden rounded-lg bg-slate-800">
                      {c.track.artworkUrl ? (
                        <img src={c.track.artworkUrl} alt={c.track.title} className="size-full object-cover" />
                      ) : (
                        <div className="flex size-full items-center justify-center text-[10px] font-bold text-white/60">
                          DJ
                        </div>
                      )}
                    </div>
                    <div className="min-w-0 flex-1">
                      <div className="truncate text-[12px] font-semibold">{c.track.title}</div>
                      <div className={`truncate text-[10.5px] ${mutedText}`}>
                        {c.track.artist} · {c.profile.bpm} BPM · {c.profile.camelot.label}
                      </div>
                    </div>
                    <div className="shrink-0 text-right">
                      <div
                        className="font-mono text-[12px] font-bold"
                        style={{ color: c.compatibility.totalScore >= 85 ? '#34d399' : accentHex }}
                      >
                        {c.compatibility.totalScore}%
                      </div>
                      <div className={`text-[9.5px] ${mutedText}`}>
                        {isLoaded
                          ? lang === 'zh' ? '已在 B 盘' : 'Loaded'
                          : lang === 'zh' ? c.compatibility.harmonicReasonZh.slice(0, 4) : c.compatibility.harmonicReasonEn.slice(0, 6)}
                      </div>
                    </div>
                  </button>
                )
              })}
            </div>
          </div>
        </div>
      </GlassCard>
    </div>
  )
}
