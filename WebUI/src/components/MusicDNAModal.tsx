import React, { useEffect, useMemo, useState } from 'react'
import { GlassButton, GlassCard } from '@/components/liquid-glass'
import type { AlbumTrack } from '@/data/albums'
import { sampleLiveSpectrum } from '@/lib/audioSpectrum'
import { aetherEngine } from '@/lib/aetherEngine'

export interface MusicDNAModalProps {
  open: boolean
  onClose: () => void
  darkMode: boolean
  lang: 'zh' | 'en'
  accentHex: string
  album: AlbumTrack
  allAlbums: AlbumTrack[]
  playing: boolean
  progressSec: number
  onSeek: (sec: number) => void
  onSelectTrack: (trackId: string) => void
}

interface DNAProfile {
  bpm: number
  musicalKey: string
  styleZh: string
  styleEn: string
  moodZh: string
  moodEn: string
  sceneZh: string
  sceneEn: string
  axes: {
    energy: number
    bass: number
    brightness: number
    rhythm: number
    space: number
    dynamics: number
  }
  vocalRatio: number
  structure: { id: string; zh: string; en: string; startFrac: number; endFrac: number; color: string }[]
}

const KEYS = ['C Minor', 'D Minor', 'E Minor', 'F# Minor', 'G Minor', 'A Minor', 'C Major', 'D Major', 'F Major', 'G Major', 'Bb Major', 'Eb Major']

function stableHash(input: string): number {
  let h = 2166136261
  for (let i = 0; i < input.length; i++) {
    h ^= input.charCodeAt(i)
    h = Math.imul(h, 16777619)
  }
  return Math.abs(h)
}

function buildDeterministicDNA(album: AlbumTrack): DNAProfile {
  const hay = `${album.title} ${album.album} ${album.artist} ${album.format}`.toLowerCase()
  const h = stableHash(`${album.id}|${album.title}|${album.artist}`)

  const isSlowed = /slowed|reverb|降速|空灵|浴室/.test(hay)
  const isPhonk = /phonk|drift|funk|brazil/.test(hay)
  const isElectro = /dj|remix|edm|house|techno|bass|club|explicit/.test(hay)
  const isAmbient = /ambient|rain|sleep|night|dream|piano|lofi|chill|钢琴|轻音乐/.test(hay)
  const isLive = /live|concert|现场|acoustic|unplugged/.test(hay)

  let bpm = 98 + (h % 28)
  let styleZh = '流行 · 现代制作'
  let styleEn = 'Contemporary Pop'
  let moodZh = '深邃 · 沉浸叙事'
  let moodEn = 'Reflective & Immersive'
  let sceneZh = '通勤漫步 / 深夜独处'
  let sceneEn = 'Evening Drive / Solo Focus'
  let energy = 0.62
  let bass = 0.58
  let brightness = 0.56
  let rhythm = 0.64
  let space = 0.54
  let dynamics = 0.62
  let vocalRatio = 0.68

  if (isSlowed) {
    bpm = 74 + (h % 18)
    styleZh = '氛围降速 · Slowed + Reverb'
    styleEn = 'Atmospheric Slowed + Reverb'
    moodZh = '迷离 · 深夜空灵'
    moodEn = 'Dreamy & Nocturnal'
    sceneZh = '深夜放空 / 雨夜思绪'
    sceneEn = 'Late Night / Rainy Reflection'
    energy = 0.44
    bass = 0.78
    brightness = 0.36
    rhythm = 0.48
    space = 0.92
    dynamics = 0.58
    vocalRatio = 0.52
  } else if (isPhonk) {
    bpm = 122 + (h % 26)
    styleZh = '暗黑节奏 · Phonk / Drift'
    styleEn = 'Dark Phonk / Drift'
    moodZh = '冷峻 · 强律动冲击'
    moodEn = 'Kinetic & High-Drive'
    sceneZh = '夜驱驾驶 / 高强度运动'
    sceneEn = 'Night Drive / Workout'
    energy = 0.88
    bass = 0.94
    brightness = 0.52
    rhythm = 0.92
    space = 0.48
    dynamics = 0.45
    vocalRatio = 0.32
  } else if (isElectro) {
    bpm = 118 + (h % 20)
    styleZh = '电子律动 · Electronic / Club'
    styleEn = 'Electronic / Dance'
    moodZh = '炽热 · 能量攀升'
    moodEn = 'Energetic & Uplifting'
    sceneZh = '律动派对 / 灵感冲刺'
    sceneEn = 'Energy Boost / Creative Flow'
    energy = 0.84
    bass = 0.86
    brightness = 0.74
    rhythm = 0.88
    space = 0.66
    dynamics = 0.52
    vocalRatio = 0.42
  } else if (isAmbient) {
    bpm = 68 + (h % 18)
    styleZh = '氛围器乐 · Ambient / Acoustic'
    styleEn = 'Ambient / Cinematic'
    moodZh = '宁静 · 疗愈松弛'
    moodEn = 'Calm & Meditative'
    sceneZh = '专注阅读 / 助眠冥想'
    sceneEn = 'Deep Study / Sleep Fade'
    energy = 0.28
    bass = 0.36
    brightness = 0.48
    rhythm = 0.30
    space = 0.90
    dynamics = 0.82
    vocalRatio = 0.18
  } else if (isLive) {
    bpm = 88 + (h % 32)
    styleZh = '现场原声 · Live / Acoustic'
    styleEn = 'Live / Acoustic'
    moodZh = '温暖 · 临场呼吸感'
    moodEn = 'Warm & Organic'
    sceneZh = '静听品鉴 / 午后咖啡'
    sceneEn = 'Audiophile Listening / Lounge'
    energy = 0.66
    bass = 0.52
    brightness = 0.72
    rhythm = 0.62
    space = 0.84
    dynamics = 0.86
    vocalRatio = 0.78
  }

  // Deterministic micro-variance from track identity (never random)
  const v = ((h % 100) / 100 - 0.5) * 0.12
  const clamp = (x: number) => Math.max(0.14, Math.min(0.98, x))

  return {
    bpm,
    musicalKey: KEYS[h % KEYS.length],
    styleZh,
    styleEn,
    moodZh,
    moodEn,
    sceneZh,
    sceneEn,
    axes: {
      energy: clamp(energy + v),
      bass: clamp(bass - v * 0.5),
      brightness: clamp(brightness + v * 0.8),
      rhythm: clamp(rhythm + v * 0.6),
      space: clamp(space - v * 0.4),
      dynamics: clamp(dynamics + v * 0.5),
    },
    vocalRatio: clamp(vocalRatio + v * 0.4),
    structure: [
      { id: 'intro', zh: '前奏', en: 'Intro', startFrac: 0, endFrac: 0.12, color: '#64748b' },
      { id: 'verse', zh: '主歌', en: 'Verse', startFrac: 0.12, endFrac: 0.36, color: '#38bdf8' },
      { id: 'chorus1', zh: '副歌', en: 'Chorus', startFrac: 0.36, endFrac: 0.58, color: '#8b5cf6' },
      { id: 'bridge', zh: '桥段', en: 'Bridge', startFrac: 0.58, endFrac: 0.72, color: '#ec4899' },
      { id: 'drop', zh: '高潮', en: 'Climax', startFrac: 0.72, endFrac: 0.88, color: '#06b6d4' },
      { id: 'outro', zh: '尾奏', en: 'Outro', startFrac: 0.88, endFrac: 1.0, color: '#475569' },
    ],
  }
}

function formatClock(sec: number) {
  const s = Math.max(0, Math.floor(sec))
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`
}

export const MusicDNAModal: React.FC<MusicDNAModalProps> = ({
  open,
  onClose,
  darkMode,
  lang,
  accentHex,
  album,
  allAlbums,
  playing,
  progressSec,
  onSeek,
  onSelectTrack,
}) => {
  const baseDna = useMemo(() => buildDeterministicDNA(album), [album])
  const [liveEnergy, setLiveEnergy] = useState<{ bass: number; mid: number; treble: number; isLive: boolean }>({
    bass: 0,
    mid: 0,
    treble: 0,
    isLive: false,
  })

  useEffect(() => {
    if (!open) return
    let last = 0
    return aetherEngine.subscribe(
      'AETHER.DNA_LIVE',
      (now) => {
        if (now - last < 110) return
        last = now
        const s = sampleLiveSpectrum(playing)
        setLiveEnergy({ bass: s.bass, mid: s.mid, treble: s.treble, isLive: s.isLive })
      },
      38,
    )
  }, [open, playing])

  const similarTracks = useMemo(() => {
    const curHay = `${album.title} ${album.artist} ${album.album}`.toLowerCase()
    const words = curHay.split(/[\s·()\-_/]+/).filter((w) => w.length >= 2)
    return allAlbums
      .filter((a) => a.id !== album.id)
      .map((a) => {
        let score = 0
        if (a.artist === album.artist) score += 45
        if (a.album === album.album) score += 28
        if (a.year === album.year) score += 10
        const hay = `${a.title} ${a.artist} ${a.album}`.toLowerCase()
        for (const w of words) {
          if (hay.includes(w)) score += 14
        }
        return { track: a, score }
      })
      .sort((a, b) => b.score - a.score)
      .slice(0, 6)
  }, [album, allAlbums])

  if (!open) return null

  // Blend deterministic profile gently with real live FFT balance when playing
  const axesList = [
    {
      key: 'energy',
      label: lang === 'en' ? 'Energy' : '能量',
      val: liveEnergy.isLive ? Math.min(0.98, baseDna.axes.energy * 0.72 + (liveEnergy.bass + liveEnergy.mid) * 0.35) : baseDna.axes.energy,
    },
    {
      key: 'bass',
      label: lang === 'en' ? 'Low End' : '低频',
      val: liveEnergy.isLive ? Math.min(0.98, baseDna.axes.bass * 0.65 + liveEnergy.bass * 0.5) : baseDna.axes.bass,
    },
    {
      key: 'brightness',
      label: lang === 'en' ? 'Air / Treble' : '高频亮度',
      val: liveEnergy.isLive ? Math.min(0.98, baseDna.axes.brightness * 0.68 + liveEnergy.treble * 0.5) : baseDna.axes.brightness,
    },
    { key: 'rhythm', label: lang === 'en' ? 'Rhythm' : '节奏密度', val: baseDna.axes.rhythm },
    { key: 'space', label: lang === 'en' ? 'Space' : '空间氛围', val: baseDna.axes.space },
    { key: 'dynamics', label: lang === 'en' ? 'Dynamics' : '动态张力', val: baseDna.axes.dynamics },
  ]

  const cx = 110
  const cy = 110
  const maxR = 76
  const polygonPoints = axesList
    .map((ax, i) => {
      const ang = (i / axesList.length) * Math.PI * 2 - Math.PI / 2
      const r = ax.val * maxR
      return `${(cx + Math.cos(ang) * r).toFixed(1)},${(cy + Math.sin(ang) * r).toFixed(1)}`
    })
    .join(' ')

  const dur = Math.max(30, album.durationSec || 180)
  const progFrac = Math.max(0, Math.min(1, progressSec / dur))

  return (
    <div
      className="fixed inset-0 z-[90] flex items-center justify-center bg-black/55 p-4 backdrop-blur-md"
      onClick={onClose}
    >
      <div className="w-full max-w-[780px]" onClick={(e) => e.stopPropagation()}>
        <GlassCard
          blur={24}
          tint={darkMode ? 0.68 : 0.92}
          className={`!rounded-[28px] p-5 shadow-[0_28px_80px_rgba(0,0,0,0.55)] ${
            darkMode ? 'text-white' : 'text-neutral-950'
          }`}
        >
          {/* Header */}
          <div className="flex items-start justify-between gap-4">
            <div className="flex min-w-0 items-center gap-3.5">
              <div className="size-14 shrink-0 overflow-hidden rounded-2xl border border-current/15 bg-current/5">
                {album.artworkUrl && (
                  <img src={album.artworkUrl} alt={album.title} className="h-full w-full object-cover" />
                )}
              </div>
              <div className="min-w-0">
                <div className="flex items-center gap-2">
                  <span className="rounded-full border border-cyan-400/40 bg-cyan-500/15 px-2 py-0.5 text-[10px] font-bold tracking-wider text-cyan-600 uppercase dark:text-cyan-300">
                    MUSIC DNA
                  </span>
                  <span className="text-[10.5px] opacity-55">
                    {liveEnergy.isLive
                      ? lang === 'en'
                        ? 'Live FFT + Metadata Estimate'
                        : '实时频谱 + 曲目特征估算'
                      : lang === 'en'
                        ? 'Metadata Heuristic Estimate'
                        : '基于曲目特征估算（播放时接入实时频谱）'}
                  </span>
                </div>
                <h3 className="mt-1 truncate text-[17px] font-bold">{album.title}</h3>
                <p className="truncate text-[12px] opacity-65">
                  {album.artist} · {album.album}
                </p>
              </div>
            </div>
            <button
              type="button"
              onClick={onClose}
              className="cursor-pointer rounded-full px-3 py-1 text-[12px] font-medium opacity-70 transition hover:bg-current/10 hover:opacity-100"
            >
              {lang === 'en' ? 'Close' : '关闭'}
            </button>
          </div>

          {/* Body: Radar + Key DNA Metrics */}
          <div className="mt-4 grid grid-cols-1 gap-4 md:grid-cols-[230px_minmax(0,1fr)]">
            {/* Radar Chart */}
            <div className="flex flex-col items-center justify-center rounded-2xl border border-current/10 bg-current/[0.03] p-3">
              <svg viewBox="0 0 220 220" className="size-[205px]">
                {[0.33, 0.66, 1.0].map((ring) => (
                  <polygon
                    key={ring}
                    fill="none"
                    stroke="currentColor"
                    strokeOpacity={darkMode ? 0.14 : 0.12}
                    strokeWidth="1"
                    points={axesList
                      .map((_, i) => {
                        const ang = (i / axesList.length) * Math.PI * 2 - Math.PI / 2
                        const r = ring * maxR
                        return `${(cx + Math.cos(ang) * r).toFixed(1)},${(cy + Math.sin(ang) * r).toFixed(1)}`
                      })
                      .join(' ')}
                  />
                ))}
                {axesList.map((ax, i) => {
                  const ang = (i / axesList.length) * Math.PI * 2 - Math.PI / 2
                  const lx = cx + Math.cos(ang) * (maxR + 20)
                  const ly = cy + Math.sin(ang) * (maxR + 17)
                  return (
                    <g key={ax.key}>
                      <line
                        x1={cx}
                        y1={cy}
                        x2={cx + Math.cos(ang) * maxR}
                        y2={cy + Math.sin(ang) * maxR}
                        stroke="currentColor"
                        strokeOpacity="0.12"
                      />
                      <text
                        x={lx}
                        y={ly}
                        textAnchor="middle"
                        dominantBaseline="middle"
                        fill="currentColor"
                        fillOpacity="0.72"
                        fontSize="9.5"
                        fontWeight="600"
                      >
                        {ax.label}
                      </text>
                    </g>
                  )
                })}
                <polygon
                  points={polygonPoints}
                  fill={`${accentHex}38`}
                  stroke={accentHex}
                  strokeWidth="2"
                />
                {axesList.map((ax, i) => {
                  const ang = (i / axesList.length) * Math.PI * 2 - Math.PI / 2
                  const r = ax.val * maxR
                  return (
                    <circle
                      key={`dot-${ax.key}`}
                      cx={cx + Math.cos(ang) * r}
                      cy={cy + Math.sin(ang) * r}
                      r="3"
                      fill={accentHex}
                    />
                  )
                })}
              </svg>
            </div>

            {/* Key Acoustic DNA Cards */}
            <div className="flex flex-col gap-2.5">
              <div className="grid grid-cols-3 gap-2">
                <div className="rounded-2xl border border-current/10 bg-current/[0.035] p-2.5">
                  <div className="text-[10px] opacity-55">{lang === 'en' ? 'Est. BPM' : '节奏估算 BPM'}</div>
                  <div className="mt-0.5 text-[18px] font-bold tabular-nums">{baseDna.bpm}</div>
                </div>
                <div className="rounded-2xl border border-current/10 bg-current/[0.035] p-2.5">
                  <div className="text-[10px] opacity-55">{lang === 'en' ? 'Est. Key' : '调性估计'}</div>
                  <div className="mt-0.5 text-[16px] font-bold">{baseDna.musicalKey}</div>
                </div>
                <div className="rounded-2xl border border-current/10 bg-current/[0.035] p-2.5">
                  <div className="text-[10px] opacity-55">{lang === 'en' ? 'Vocal Ratio' : '人声占比估计'}</div>
                  <div className="mt-0.5 text-[18px] font-bold tabular-nums">{Math.round(baseDna.vocalRatio * 100)}%</div>
                </div>
              </div>

              <div className="grid grid-cols-1 gap-1.5 rounded-2xl border border-current/10 bg-current/[0.03] p-3 text-[12px]">
                <div className="flex items-center justify-between gap-2">
                  <span className="opacity-55">{lang === 'en' ? 'Style Signature' : '音乐风格特征'}</span>
                  <span className="font-semibold">{lang === 'en' ? baseDna.styleEn : baseDna.styleZh}</span>
                </div>
                <div className="flex items-center justify-between gap-2">
                  <span className="opacity-55">{lang === 'en' ? 'Emotional Tone' : '情绪倾向'}</span>
                  <span className="font-semibold">{lang === 'en' ? baseDna.moodEn : baseDna.moodZh}</span>
                </div>
                <div className="flex items-center justify-between gap-2">
                  <span className="opacity-55">{lang === 'en' ? 'Recommended Context' : '建议播放场景'}</span>
                  <span className="font-semibold">{lang === 'en' ? baseDna.sceneEn : baseDna.sceneZh}</span>
                </div>
                <div className="flex items-center justify-between gap-2">
                  <span className="opacity-55">{lang === 'en' ? 'Format / DR' : '音频规格 / 动态'}</span>
                  <span className="font-mono text-[11px] opacity-85">
                    {album.format} · {album.dynamicRange || '暂不可用'}
                  </span>
                </div>
              </div>

              {/* Interactive Clickable Song Structure Timeline */}
              <div className="rounded-2xl border border-current/10 bg-current/[0.03] p-3">
                <div className="mb-1.5 flex items-center justify-between text-[11px]">
                  <span className="font-semibold opacity-85">
                    {lang === 'en' ? 'Structure Timeline (Click to Jump)' : '歌曲结构时间轴（点击段落立即跳转播放）'}
                  </span>
                  <span className="font-mono text-[10.5px] opacity-60 tabular-nums">
                    {formatClock(progressSec)} / {formatClock(dur)}
                  </span>
                </div>
                <div className="relative flex h-8 w-full overflow-hidden rounded-xl border border-current/10">
                  {baseDna.structure.map((seg) => {
                    const widthPct = (seg.endFrac - seg.startFrac) * 100
                    const active = progFrac >= seg.startFrac && progFrac < seg.endFrac
                    return (
                      <button
                        key={seg.id}
                        type="button"
                        onClick={() => onSeek(Math.round(seg.startFrac * dur))}
                        style={{
                          width: `${widthPct}%`,
                          backgroundColor: active ? `${seg.color}55` : `${seg.color}22`,
                        }}
                        className="flex h-full cursor-pointer items-center justify-center border-r border-current/10 text-[10.5px] font-semibold transition last:border-r-0 hover:brightness-125"
                        title={`${lang === 'en' ? seg.en : seg.zh} (${formatClock(seg.startFrac * dur)})`}
                      >
                        <span className="truncate px-1">{lang === 'en' ? seg.en : seg.zh}</span>
                      </button>
                    )
                  })}
                  {/* Live Playhead */}
                  <div
                    aria-hidden
                    className="pointer-events-none absolute top-0 bottom-0 w-0.5 bg-white shadow-[0_0_8px_#fff]"
                    style={{ left: `${progFrac * 100}%` }}
                  />
                </div>
              </div>
            </div>
          </div>

          {/* Similar Tracks from Real Library */}
          {similarTracks.length > 0 && (
            <div className="mt-4 border-t border-current/10 pt-3">
              <div className="mb-2 text-[11.5px] font-semibold opacity-75">
                {lang === 'en' ? 'Similar Tracks in Your Library' : '曲库中基因相近的曲目（点击立即播放）'}
              </div>
              <div className="grid grid-cols-2 gap-2 sm:grid-cols-3">
                {similarTracks.map(({ track }) => (
                  <button
                    key={track.id}
                    type="button"
                    onClick={() => {
                      onSelectTrack(track.id)
                      onClose()
                    }}
                    className="flex cursor-pointer items-center gap-2.5 rounded-2xl border border-current/10 bg-current/[0.03] p-2 text-left transition hover:border-current/25 hover:bg-current/[0.08]"
                  >
                    <div className="size-9 shrink-0 overflow-hidden rounded-lg bg-current/10">
                      {track.artworkUrl && (
                        <img src={track.artworkUrl} alt={track.title} className="h-full w-full object-cover" />
                      )}
                    </div>
                    <div className="min-w-0 flex-1">
                      <div className="truncate text-[12px] font-semibold">{track.title}</div>
                      <div className="truncate text-[10.5px] opacity-60">{track.artist}</div>
                    </div>
                  </button>
                ))}
              </div>
            </div>
          )}

          <div className="mt-3 flex justify-end">
            <GlassButton size="sm" material="clear" onClick={onClose}>
              {lang === 'en' ? 'Done' : '完成'}
            </GlassButton>
          </div>
        </GlassCard>
      </div>
    </div>
  )
}
