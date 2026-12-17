import React, { useMemo, useState } from 'react'
import { GlassButton, GlassCard } from '@/components/liquid-glass'

export interface TrackListenStat {
  id: string
  title: string
  artist: string
  album: string
  artwork?: string
  plays: number
  seconds: number
}

export interface ListeningStatsStore {
  totalSeconds: number
  totalPlays: number
  hourHistogram: number[]
  tracks: Record<string, TrackListenStat>
}

export const EMPTY_STATS: ListeningStatsStore = {
  totalSeconds: 0,
  totalPlays: 0,
  hourHistogram: new Array(24).fill(0),
  tracks: {},
}

export interface ListeningInsightsModalProps {
  open: boolean
  onClose: () => void
  darkMode: boolean
  lang: 'zh' | 'en'
  accentHex: string
  stats: ListeningStatsStore
  fallbackTracks: { id: string; title: string; artist: string; album: string; artwork?: string }[]
  onSavePoster: (dataUrl: string, filename: string) => void
  onOpenTimeMachine?: () => void
}

function getPersona(hourHistogram: number[], lang: 'zh' | 'en') {
  let peakHour = 22
  let peakVal = -1
  for (let h = 0; h < 24; h++) {
    if ((hourHistogram[h] ?? 0) > peakVal) {
      peakVal = hourHistogram[h] ?? 0
      peakHour = h
    }
  }
  if (peakHour >= 22 || peakHour < 5) {
    return {
      title: lang === 'zh' ? '深夜黑胶漫游者' : 'Midnight Vinyl Drifter',
      subtitle: lang === 'zh' ? '夜深人静时，是你与音乐最贴近的时刻' : 'Your deepest listening happens after dark',
    }
  }
  if (peakHour >= 5 && peakHour < 12) {
    return {
      title: lang === 'zh' ? '晨光律动收藏家' : 'Morning Rhythm Collector',
      subtitle: lang === 'zh' ? '用清透声场开启每一天的灵感' : 'You set the tone of your day with music',
    }
  }
  if (peakHour >= 12 && peakHour < 18) {
    return {
      title: lang === 'zh' ? '午后液态沉浸者' : 'Afternoon Flow Seeker',
      subtitle: lang === 'zh' ? '在阳光与节拍之间保持专注心流' : 'Steady afternoon focus powered by rhythm',
    }
  }
  return {
    title: lang === 'zh' ? '黄昏氛围鉴赏家' : 'Twilight Sound Curator',
    subtitle: lang === 'zh' ? '在日落与晚风里收集动人旋律' : 'Curating golden-hour soundtracks every evening',
  }
}

export const ListeningInsightsModal: React.FC<ListeningInsightsModalProps> = ({
  open,
  onClose,
  darkMode,
  lang,
  accentHex,
  stats,
  fallbackTracks,
  onSavePoster,
  onOpenTimeMachine,
}) => {
  const [exporting, setExporting] = useState(false)

  const topTracks = useMemo(() => {
    const list = Object.values(stats.tracks).sort((a, b) => b.plays - a.plays || b.seconds - a.seconds)
    if (list.length > 0) return list.slice(0, 5)
    return fallbackTracks.slice(0, 5).map((t) => ({
      id: t.id,
      title: t.title,
      artist: t.artist,
      album: t.album,
      artwork: t.artwork,
      plays: 1,
      seconds: 180,
    }))
  }, [stats.tracks, fallbackTracks])

  const persona = useMemo(() => getPersona(stats.hourHistogram, lang), [stats.hourHistogram, lang])
  const totalMinutes = Math.max(1, Math.round(stats.totalSeconds / 60))
  const totalPlays = Math.max(topTracks.length, stats.totalPlays)

  if (!open) return null

  const handleExportPoster = async () => {
    setExporting(true)
    try {
      const canvas = document.createElement('canvas')
      canvas.width = 1080
      canvas.height = 1440
      const ctx = canvas.getContext('2d')
      if (!ctx) return

      // Rich deep cosmic gradient background
      const bg = ctx.createLinearGradient(0, 0, 1080, 1440)
      bg.addColorStop(0, '#090912')
      bg.addColorStop(0.45, '#131026')
      bg.addColorStop(1, '#07070d')
      ctx.fillStyle = bg
      ctx.fillRect(0, 0, 1080, 1440)

      // Accent radial glow
      const glow = ctx.createRadialGradient(540, 420, 40, 540, 420, 520)
      glow.addColorStop(0, `${accentHex}70`)
      glow.addColorStop(1, 'rgba(0,0,0,0)')
      ctx.fillStyle = glow
      ctx.fillRect(0, 0, 1080, 1440)

      // Liquid Glass Card Frame
      ctx.fillStyle = 'rgba(255,255,255,0.06)'
      ctx.strokeStyle = 'rgba(255,255,255,0.18)'
      ctx.lineWidth = 2
      ctx.beginPath()
      ctx.roundRect(72, 72, 936, 1296, 48)
      ctx.fill()
      ctx.stroke()

      // Brand header
      ctx.fillStyle = 'rgba(255,255,255,0.92)'
      ctx.font = '700 34px -apple-system, BlinkMacSystemFont, sans-serif'
      ctx.fillText('CLAibum', 124, 152)
      ctx.fillStyle = 'rgba(255,255,255,0.5)'
      ctx.font = '500 24px -apple-system, BlinkMacSystemFont, sans-serif'
      ctx.fillText(lang === 'zh' ? '专属黑胶听歌年鉴' : 'VINYL LISTENING REPORT', 124, 192)

      // Stylized Vinyl Disc
      const cx = 540
      const cy = 470
      ctx.beginPath()
      ctx.arc(cx, cy, 220, 0, Math.PI * 2)
      ctx.fillStyle = '#0c0c10'
      ctx.fill()
      ctx.strokeStyle = 'rgba(255,255,255,0.14)'
      ctx.lineWidth = 3
      ctx.stroke()
      for (let r = 195; r >= 105; r -= 16) {
        ctx.beginPath()
        ctx.arc(cx, cy, r, 0, Math.PI * 2)
        ctx.strokeStyle = 'rgba(255,255,255,0.06)'
        ctx.lineWidth = 1.5
        ctx.stroke()
      }
      ctx.beginPath()
      ctx.arc(cx, cy, 86, 0, Math.PI * 2)
      ctx.fillStyle = accentHex
      ctx.fill()
      ctx.beginPath()
      ctx.arc(cx, cy, 16, 0, Math.PI * 2)
      ctx.fillStyle = '#090912'
      ctx.fill()

      // Persona title
      ctx.textAlign = 'center'
      ctx.fillStyle = '#ffffff'
      ctx.font = '800 46px -apple-system, BlinkMacSystemFont, sans-serif'
      ctx.fillText(persona.title, 540, 775)
      ctx.fillStyle = 'rgba(255,255,255,0.68)'
      ctx.font = '500 24px -apple-system, BlinkMacSystemFont, sans-serif'
      ctx.fillText(persona.subtitle, 540, 822)

      // Stats Row
      ctx.textAlign = 'left'
      ctx.fillStyle = 'rgba(255,255,255,0.08)'
      ctx.beginPath()
      ctx.roundRect(124, 870, 396, 132, 24)
      ctx.roundRect(560, 870, 396, 132, 24)
      ctx.fill()

      ctx.fillStyle = '#ffffff'
      ctx.font = '800 44px -apple-system, BlinkMacSystemFont, sans-serif'
      ctx.fillText(`${totalMinutes} min`, 156, 940)
      ctx.fillText(`${totalPlays}`, 592, 940)
      ctx.fillStyle = 'rgba(255,255,255,0.58)'
      ctx.font = '500 22px -apple-system, BlinkMacSystemFont, sans-serif'
      ctx.fillText(lang === 'zh' ? '累计沉浸时长' : 'Listening Time', 156, 978)
      ctx.fillText(lang === 'zh' ? '播放曲目次数' : 'Tracks Played', 592, 978)

      // Top Tracks
      ctx.fillStyle = 'rgba(255,255,255,0.52)'
      ctx.font = '700 22px -apple-system, BlinkMacSystemFont, sans-serif'
      ctx.fillText(lang === 'zh' ? '最常循环 TOP 3' : 'TOP ROTATION', 124, 1068)

      topTracks.slice(0, 3).forEach((trk, idx) => {
        const y = 1126 + idx * 66
        ctx.fillStyle = accentHex
        ctx.font = '800 26px -apple-system, BlinkMacSystemFont, sans-serif'
        ctx.fillText(`0${idx + 1}`, 124, y)
        ctx.fillStyle = '#ffffff'
        ctx.font = '700 26px -apple-system, BlinkMacSystemFont, sans-serif'
        const title = trk.title.length > 26 ? `${trk.title.slice(0, 26)}…` : trk.title
        ctx.fillText(title, 184, y)
        ctx.fillStyle = 'rgba(255,255,255,0.55)'
        ctx.font = '500 20px -apple-system, BlinkMacSystemFont, sans-serif'
        ctx.fillText(trk.artist, 184, y + 28)
      })

      ctx.fillStyle = 'rgba(255,255,255,0.38)'
      ctx.font = '500 20px -apple-system, BlinkMacSystemFont, sans-serif'
      ctx.fillText('CLAibum · Liquid Audio Player for macOS', 124, 1326)

      const dataUrl = canvas.toDataURL('image/png')
      onSavePoster(dataUrl, `CLAibum-Vinyl-Report-${new Date().toISOString().slice(0, 10)}.png`)
    } finally {
      setExporting(false)
    }
  }

  return (
    <div
      className={`fixed inset-0 z-[115] flex items-center justify-center p-4 backdrop-blur-md ${darkMode ? 'bg-black/45' : 'bg-slate-900/20'}`}
      onClick={onClose}
    >
      <GlassCard
        blur={18}
        tint={darkMode ? 0.74 : 0.88}
        optics={{
          dispersion: 0.2,
          refraction: 1.1,
          rim: 1.3,
          saturation: 1.4,
          borderColor: accentHex,
          borderAlpha: darkMode ? 0.34 : 0.22,
        }}
        className={`relative w-full max-w-[560px] !rounded-[30px] p-6 shadow-2xl ${
          darkMode ? 'text-white' : 'text-neutral-950'
        }`}
        onClick={(e) => e.stopPropagation()}
      >
        <div className="relative z-[1]">
          <div className="flex items-center justify-between">
            <div>
              <h3 className="text-[17px] font-bold tracking-tight">
                {lang === 'zh' ? '专属黑胶听歌报告' : 'Vinyl Listening Insights'}
              </h3>
              <p className={`mt-0.5 text-[12px] ${darkMode ? 'opacity-65' : 'text-neutral-700'}`}>
                {lang === 'zh'
                  ? 'WebGL2 液态报告面板 · 本地静默记录偏好，一键生成高清海报'
                  : 'WebGL2 liquid card · Private on-device listening stats & HD vinyl poster'}
              </p>
            </div>
            <div className="flex items-center gap-1.5">
              {onOpenTimeMachine && (
                <GlassButton
                  size="sm"
                  material="clear"
                  onClick={() => {
                    onClose()
                    onOpenTimeMachine()
                  }}
                >
                  {lang === 'zh' ? '音乐时光机' : 'Time Machine'}
                </GlassButton>
              )}
              <GlassButton size="sm" material="clear" onClick={onClose}>
                {lang === 'zh' ? '关闭' : 'Close'}
              </GlassButton>
            </div>
          </div>

          {/* Persona Card */}
          <div
            className={`mt-4 rounded-[22px] border p-4 ${
              darkMode
                ? 'border-white/15 text-white'
                : 'border-slate-900/10 text-neutral-950 shadow-sm'
            }`}
            style={{
              background: darkMode
                ? `linear-gradient(135deg, ${accentHex}66, rgba(15,15,28,0.88))`
                : `linear-gradient(135deg, ${accentHex}24, rgba(255,255,255,0.92))`,
            }}
          >
            <div className={`text-[11px] font-semibold tracking-wider uppercase ${darkMode ? 'opacity-75' : 'text-neutral-600'}`}>
              {lang === 'zh' ? '你的音乐人格' : 'YOUR SOUND PERSONA'}
            </div>
            <div className="mt-1 text-[20px] font-extrabold">{persona.title}</div>
            <div className={`mt-0.5 text-[12.5px] ${darkMode ? 'opacity-80' : 'text-neutral-700'}`}>{persona.subtitle}</div>
            <div className="mt-3 flex gap-4 text-[12px]">
              <div>
                <span className="text-[18px] font-bold tabular-nums">{totalMinutes}</span>{' '}
                <span className={darkMode ? 'opacity-75' : 'text-neutral-700'}>{lang === 'zh' ? '分钟沉浸' : 'mins'}</span>
              </div>
              <div>
                <span className="text-[18px] font-bold tabular-nums">{totalPlays}</span>{' '}
                <span className={darkMode ? 'opacity-75' : 'text-neutral-700'}>{lang === 'zh' ? '次播放' : 'plays'}</span>
              </div>
            </div>
          </div>

          {/* Top Tracks */}
          <div className="mt-4">
            <div className={`text-[12px] font-semibold ${darkMode ? 'opacity-65' : 'text-neutral-700'}`}>
              {lang === 'zh' ? '最常循环曲目' : 'Top Rotation'}
            </div>
            <div className="mt-2 space-y-1.5">
              {topTracks.slice(0, 4).map((trk, i) => (
                <div
                  key={trk.id}
                  className={`flex items-center justify-between rounded-[14px] border px-3 py-2 text-[12.5px] ${
                    darkMode ? 'border-white/8 bg-white/[0.04]' : 'border-slate-900/8 bg-white/75'
                  }`}
                >
                  <div className="flex min-w-0 items-center gap-2.5">
                    <span className="w-5 text-center font-bold tabular-nums" style={{ color: accentHex }}>
                      {i + 1}
                    </span>
                    <div className="min-w-0">
                      <div className="truncate font-semibold">{trk.title}</div>
                      <div className={`truncate text-[11px] ${darkMode ? 'opacity-60' : 'text-neutral-600'}`}>{trk.artist}</div>
                    </div>
                  </div>
                  <span className={`shrink-0 text-[11px] font-semibold tabular-nums ${darkMode ? 'opacity-65' : 'text-neutral-700'}`}>
                    {trk.plays} {lang === 'zh' ? '次' : 'plays'}
                  </span>
                </div>
              ))}
            </div>
          </div>

          {/* Export Poster CTA */}
          <div className="mt-5 flex items-center justify-end gap-2">
            <GlassButton
              size="md"
              material="tinted"
              disabled={exporting}
              onClick={handleExportPoster}
              className="!text-white"
              style={{ backgroundColor: accentHex }}
            >
              {exporting
                ? lang === 'zh'
                  ? '正在生成海报…'
                  : 'Rendering Poster…'
                : lang === 'zh'
                  ? '一键保存高清黑胶海报 (PNG)'
                  : 'Export HD Vinyl Poster (PNG)'}
            </GlassButton>
          </div>
        </div>
      </GlassCard>
    </div>
  )
}
