import React, { useMemo } from 'react'

const FREQ_LABELS = ['32', '64', '125', '250', '500', '1K', '2K', '4K', '8K', '16K']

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

export interface SoundLabSheetProps {
  open: boolean
  onClose: () => void
  darkMode: boolean
  lang: 'zh' | 'en'
  accentHex: string
  eqPreset: string
  eqBands: number[]
  crossfade: number
  sleepRemainingSec: number
  onSelectPreset: (presetId: string) => void
  onChangeBands: (bands: number[]) => void
  onChangeCrossfade: (sec: number) => void
  onSetSleepTimer: (minutes: number) => void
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

export const SoundLabSheet: React.FC<SoundLabSheetProps> = ({
  open,
  onClose,
  darkMode,
  lang,
  accentHex,
  eqPreset,
  eqBands,
  crossfade,
  sleepRemainingSec,
  onSelectPreset,
  onChangeBands,
  onChangeCrossfade,
  onSetSleepTimer,
}) => {
  const safeBands = eqBands.length === 10 ? eqBands : EQ_PRESETS.flat.bands
  const width = 520
  const height = 144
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

  return (
    <div
      className="fixed inset-0 z-[115] flex items-center justify-center bg-black/45 p-4 backdrop-blur-md"
      onClick={onClose}
    >
      <div
        className={`w-full max-w-[600px] rounded-[28px] border p-6 shadow-2xl ${
          darkMode
            ? 'glass-panel-dark border-white/15 text-white'
            : 'glass-panel-light border-black/10 text-zinc-900'
        }`}
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between">
          <div>
            <h3 className="text-[17px] font-bold tracking-tight">
              {lang === 'zh' ? '声学实验室 · 10 段液态均衡器' : 'Acoustic Lab · 10-Band Liquid EQ'}
            </h3>
            <p className="mt-0.5 text-[12px] opacity-60">
              {lang === 'zh'
                ? '实时液态曲线调音、切歌无缝淡入淡出与睡眠定时'
                : 'Liquid curve equalizer, seamless crossfade & sleep timer'}
            </p>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="rounded-full border border-current/15 bg-current/[0.06] px-3 py-1 text-[12px] font-medium hover:bg-current/[0.12]"
          >
            {lang === 'zh' ? '完成' : 'Done'}
          </button>
        </div>

        {/* Presets */}
        <div className="mt-4 flex flex-wrap gap-1.5">
          {Object.entries(EQ_PRESETS).map(([id, preset]) => {
            const active = eqPreset === id
            return (
              <button
                key={id}
                type="button"
                onClick={() => onSelectPreset(id)}
                className={`rounded-full border px-3 py-1 text-[12px] font-semibold transition ${
                  active
                    ? 'border-transparent text-white shadow-sm'
                    : darkMode
                      ? 'border-white/12 bg-white/[0.05] text-white/80 hover:bg-white/10'
                      : 'border-black/10 bg-black/[0.04] text-zinc-700 hover:bg-black/[0.08]'
                }`}
                style={active ? { background: accentHex } : undefined}
              >
                {lang === 'zh' ? preset.zh : preset.en}
              </button>
            )
          })}
        </div>

        {/* Liquid Curve SVG Visualizer */}
        <div
          className={`mt-4 rounded-[20px] border p-3 ${
            darkMode ? 'border-white/10 bg-black/25' : 'border-black/8 bg-white/50'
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
                <span className="text-[10px] font-semibold tabular-nums opacity-65">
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
                <span className="text-[10px] font-medium opacity-55">{FREQ_LABELS[idx]}</span>
              </div>
            ))}
          </div>
        </div>

        {/* Crossfade & Sleep Timer */}
        <div className="mt-4 grid grid-cols-1 gap-3 sm:grid-cols-2">
          <div
            className={`rounded-[18px] border p-3.5 ${
              darkMode ? 'border-white/10 bg-white/[0.04]' : 'border-black/8 bg-black/[0.03]'
            }`}
          >
            <div className="flex items-center justify-between text-[12.5px] font-semibold">
              <span>{lang === 'zh' ? '无缝切歌淡入淡出' : 'Seamless Crossfade'}</span>
              <span className="tabular-nums opacity-75">
                {crossfade <= 0 ? (lang === 'zh' ? '关闭' : 'Off') : `${crossfade.toFixed(1)}s`}
              </span>
            </div>
            <input
              type="range"
              min={0}
              max={8}
              step={0.5}
              value={crossfade}
              onChange={(e) => onChangeCrossfade(parseFloat(e.target.value))}
              className="mt-2.5 w-full cursor-pointer"
              style={{ accentColor: accentHex }}
            />
          </div>

          <div
            className={`rounded-[18px] border p-3.5 ${
              darkMode ? 'border-white/10 bg-white/[0.04]' : 'border-black/8 bg-black/[0.03]'
            }`}
          >
            <div className="flex items-center justify-between text-[12.5px] font-semibold">
              <span>{lang === 'zh' ? '睡眠定时（渐弱暂停）' : 'Sleep Timer'}</span>
              {sleepRemainingSec > 0 && (
                <span className="rounded-full px-2 py-0.5 text-[11px] font-bold text-white tabular-nums" style={{ background: accentHex }}>
                  {formatSleep(sleepRemainingSec)}
                </span>
              )}
            </div>
            <div className="mt-2 flex flex-wrap gap-1.5">
              {SLEEP_OPTIONS.map((opt) => {
                const active =
                  (opt.minutes === 0 && sleepRemainingSec === 0) ||
                  (opt.minutes > 0 && sleepRemainingSec > 0 && Math.ceil(sleepRemainingSec / 60) === opt.minutes)
                return (
                  <button
                    key={opt.minutes}
                    type="button"
                    onClick={() => onSetSleepTimer(opt.minutes)}
                    className={`rounded-full border px-2.5 py-0.5 text-[11px] font-semibold transition ${
                      active
                        ? 'border-transparent text-white'
                        : 'border-current/15 bg-current/[0.05] opacity-80 hover:opacity-100'
                    }`}
                    style={active ? { background: accentHex } : undefined}
                  >
                    {lang === 'zh' ? opt.zh : opt.en}
                  </button>
                )
              })}
            </div>
          </div>
        </div>
      </div>
    </div>
  )
}
