import React, { useEffect, useMemo, useRef, useState } from 'react'
import type {
  ProConfig,
  ProDiscMaterialId,
  ProFinishId,
  SoundLabFXConfig,
  UltraVisualizerId,
} from '@/lib/nativeBridge'
import { drawUltraVisualizerFrame, resolveChromaticPalette } from '@/components/UltraStageBackdrop'
import { sampleLiveSpectrum } from '@/lib/audioSpectrum'
import { GlassButton, GlassCard, GlassTabs } from '@/components/liquid-glass'
import { RangeSlider } from '@/components/liquid-glass/controls/RangeSlider'
import { Switch } from '@/components/liquid-glass/controls/Switch'

export const DEFAULT_PRO_CONFIG: ProConfig = {
  enabled: true,
  finish: 'iridescent',
  discMaterial: 'holoPrism',
  islandGlow: true,
  timeKey: true,
  customColors: ['#8b5cf6', '#06b6d4', '#ec4899'],
  edgeAura: 0.58,
  stageVisualizer: 'holoRing',
}

export type ProRitualId = 'cyberDrive' | 'iridescentSlow' | 'auroraHall' | 'morningChameleon'

export interface ProRitualSpec {
  id: ProRitualId
  zh: string
  en: string
  subZh: string
  subEn: string
  atmospherePreset: 'sovereign360' | 'slowedReverb' | 'harman' | 'off'
  finish: ProFinishId
  discMaterial: ProDiscMaterialId
  darkMode: boolean
  particleStyle: 'starlight' | 'aurora' | 'prism' | 'sakura'
  stageVisualizer: UltraVisualizerId
  previewGrad: string
}

export const PRO_RITUALS: ProRitualSpec[] = [
  {
    id: 'cyberDrive',
    zh: '赛博夜航 · 360° 极速',
    en: 'Cyber Night Drive · 360°',
    subZh: '360° 穹顶殿堂 + 赛博全息按钮 + 霓虹电镀黑胶 + 全息星环投影',
    subEn: '360° Atmos · Cyber Holo · Neon Obsidian Disc · Holo Ring Stage',
    atmospherePreset: 'sovereign360',
    finish: 'cyberHolo',
    discMaterial: 'neonObsidian',
    darkMode: true,
    particleStyle: 'starlight',
    stageVisualizer: 'holoRing',
    previewGrad: 'linear-gradient(135deg, #2b0f26 0%, #3a1252 48%, #0c2c44 100%)',
  },
  {
    id: 'iridescentSlow',
    zh: '幻彩星云 · Slowed 漫游',
    en: 'Iridescent Cloud · Slowed',
    subZh: 'Slowed + Reverb (0.86×) + 幻彩星虹涂装 + 全息棱镜盘 + 赛博丝带舞台',
    subEn: 'Slowed+Reverb 0.86× · Iridescent · Holo Prism · Cyber Ribbon',
    atmospherePreset: 'slowedReverb',
    finish: 'iridescent',
    discMaterial: 'holoPrism',
    darkMode: true,
    particleStyle: 'aurora',
    stageVisualizer: 'cyberRibbon',
    previewGrad: 'linear-gradient(135deg, #1d1545 0%, #0d3b4c 52%, #3d1238 100%)',
  },
  {
    id: 'auroraHall',
    zh: '极光殿堂 · 哈曼参考',
    en: 'Aurora Reference Hall',
    subZh: '哈曼卡顿 · 殿堂 + 极光幻境渐变 + 冰晶琉璃盘 + 量子流体极光',
    subEn: 'Harman Cinema · Aurora Mint · Crystal Glass · Liquid Plasma',
    atmospherePreset: 'harman',
    finish: 'auroraMint',
    discMaterial: 'crystalGlass',
    darkMode: true,
    particleStyle: 'prism',
    stageVisualizer: 'liquidPlasma',
    previewGrad: 'linear-gradient(135deg, #063b2d 0%, #0a3656 54%, #2d1852 100%)',
  },
  {
    id: 'morningChameleon',
    zh: '清晨棱镜 · 封面随心变色',
    en: 'Morning Chameleon · Light',
    subZh: '纯净原声 + 封面自适应幻彩 + 通透白天模式 + 飘落樱瓣',
    subEn: 'Studio Pure · Cover Chameleon · Crisp Light Mode · Sakura',
    atmospherePreset: 'off',
    finish: 'chameleon',
    discMaterial: 'crystalGlass',
    darkMode: false,
    particleStyle: 'sakura',
    stageVisualizer: 'off',
    previewGrad: 'linear-gradient(135deg, #ede9fe 0%, #cffafe 50%, #fce7f3 100%)',
  },
]

const FINISH_CARDS: {
  id: ProFinishId
  zh: string
  en: string
  descZh: string
  descEn: string
  btnClass: string
}[] = [
  {
    id: 'iridescent',
    zh: '幻彩星虹',
    en: 'Iridescent Aurora',
    descZh: '紫晶 → 冰青 → 霓粉 → 翠光四色流动极光渐变（默认旗舰）',
    descEn: 'Flowing 4-color violet, cyan, pink & emerald prism',
    btnClass: 'ultra-btn-iridescent',
  },
  {
    id: 'cyberHolo',
    zh: '赛博全息',
    en: 'Cyber Holo',
    descZh: '电光玫红、紫罗兰与量子青的高能赛博全息流体光泽',
    descEn: 'High-contrast electric magenta, violet & quantum cyan',
    btnClass: 'ultra-btn-cyberHolo',
  },
  {
    id: 'auroraMint',
    zh: '极光幻境',
    en: 'Aurora Mint',
    descZh: '翡翠极光、冰川蓝与暮光紫交织的通透呼吸色彩',
    descEn: 'Dreamy glacial mint, sky blue, lavender & coral blend',
    btnClass: 'ultra-btn-auroraMint',
  },
  {
    id: 'chameleon',
    zh: '封面实时幻彩',
    en: 'Cover Chameleon',
    descZh: '每切一首歌实时提取专辑封面灵魂主色调同步全局 UI',
    descEn: 'Extracts active album cover hues live on every track',
    btnClass: 'ultra-btn-chameleon',
  },
  {
    id: 'custom',
    zh: '三色自研调色盘',
    en: 'Custom 3-Color Mix',
    descZh: '自由调制任意三种渐变色彩，打造全网独一无二的个人涂装',
    descEn: 'Pick your own 3 chromatic colors with live flow gradient',
    btnClass: 'ultra-btn-custom',
  },
]

const INSPIRE_PALETTES: [string, string, string][] = [
  ['#8b5cf6', '#06b6d4', '#ec4899'],
  ['#f43f5e', '#fb923c', '#a855f7'],
  ['#10b981', '#0ea5e9', '#6366f1'],
  ['#ec4899', '#8b5cf6', '#38bdf8'],
  ['#06b6d4', '#3b82f6', '#f472b6'],
  ['#6366f1', '#14b8a6', '#f59e0b'],
]

const DISC_MATERIALS: { id: ProDiscMaterialId; zh: string; en: string; swatch: string }[] = [
  { id: 'holoPrism', zh: '全息棱镜彩盘', en: 'Holo Prism', swatch: 'linear-gradient(135deg, #8b5cf6, #38bdf8, #ec4899)' },
  { id: 'crystalGlass', zh: '冰晶琉璃盘', en: 'Crystal Glass', swatch: 'linear-gradient(135deg, #e0f2fe, #7dd3fc, #bae6fd)' },
  { id: 'neonObsidian', zh: '霓虹电镀黑胶', en: 'Neon Obsidian', swatch: 'linear-gradient(135deg, #1e1b4b, #ec4899, #06b6d4)' },
  { id: 'standard', zh: '经典黑胶', en: 'Classic Vinyl', swatch: 'linear-gradient(135deg, #18181b, #3f3f46, #09090b)' },
]

const VISUALIZER_MODES: { id: UltraVisualizerId; zh: string; en: string; descZh: string; descEn: string }[] = [
  { id: 'holoRing', zh: '全息音频星环', en: 'Holo Ring', descZh: '64 束炫彩射线环绕脉冲', descEn: '64 radial chromatic spectrum rays' },
  { id: 'cyberRibbon', zh: '赛博波形丝带', en: 'Cyber Ribbon', descZh: '多层流光霓虹声波飘带', descEn: 'Layered neon harmonic sine ribbons' },
  { id: 'prismMatrix', zh: '极光粒子矩阵', en: 'Prism Matrix', descZh: '彩虹音柱与镜面玻璃倒影', descEn: '42-band prism bars with reflection' },
  { id: 'liquidPlasma', zh: '量子流体极光', en: 'Liquid Plasma', descZh: '呼吸融合的三原色空间星云', descEn: 'Morphing tri-color spatial orbs' },
]

export interface ProStudioSheetProps {
  open: boolean
  onClose: () => void
  darkMode: boolean
  lang: 'zh' | 'en'
  accentHex: string
  playing: boolean
  proConfig: ProConfig
  onUpdatePro: (patch: Partial<ProConfig>) => void
  soundLabFX: SoundLabFXConfig
  onUpdateFX: (patch: Partial<SoundLabFXConfig>) => void
  onSelectAtmospherePreset: (presetId: SoundLabFXConfig['atmospherePreset']) => void
  onApplyRitual: (ritual: ProRitualSpec) => void
  onOpen3DRoom: () => void
  trackTitle: string
  trackArtist: string
  trackAlbum: string
  trackArtwork?: string
  trackFormat?: string
  surroundMode: string
  lyricLines: string[]
  onSavePosterPng: (base64: string, filename: string) => void
}

type PosterThemeId = 'ultraHolo' | 'crystalLight' | 'midnightAura'

const PrismGlyph: React.FC<{ className?: string }> = ({ className = 'size-5' }) => (
  <svg viewBox="0 0 24 24" className={className} fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
    <path d="M12 3l8.5 5v8L12 21l-8.5-5V8L12 3Z" />
    <path d="M12 3v9m0 0l8.5-4M12 12L3.5 8m8.5 4v9" />
  </svg>
)

const RitualGlyph: React.FC<{ id: ProRitualId }> = ({ id }) => {
  switch (id) {
    case 'cyberDrive':
      return (
        <svg viewBox="0 0 24 24" className="size-5" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round">
          <path d="M13 3L5 14h6l-1 7 9-11h-6l0-7Z" />
        </svg>
      )
    case 'iridescentSlow':
      return (
        <svg viewBox="0 0 24 24" className="size-5" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round">
          <path d="M18 14.5A6.5 6.5 0 0 1 9.5 6a7 7 0 1 0 8.5 8.5Z" />
          <path d="M8 19l-1 2M13 19l-1 2M18 19l-1 2" />
        </svg>
      )
    case 'auroraHall':
      return (
        <svg viewBox="0 0 24 24" className="size-5" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round">
          <circle cx="12" cy="12" r="8" />
          <circle cx="12" cy="12" r="3" />
          <path d="M12 2v2M12 20v2M2 12h2M20 12h2" />
        </svg>
      )
    case 'morningChameleon':
      return (
        <svg viewBox="0 0 24 24" className="size-5" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round">
          <circle cx="12" cy="12" r="4.5" />
          <path d="M12 3v2.2M12 18.8V21M3 12h2.2M18.8 12H21M5.6 5.6l1.6 1.6M16.8 16.8l1.6 1.6M18.4 5.6l-1.6 1.6M7.2 16.8l-1.6 1.6" />
        </svg>
      )
  }
}

export const ProStudioSheet: React.FC<ProStudioSheetProps> = ({
  open,
  onClose,
  darkMode,
  lang,
  accentHex,
  playing,
  proConfig,
  onUpdatePro,
  soundLabFX,
  onUpdateFX,
  onSelectAtmospherePreset,
  onApplyRitual,
  onOpen3DRoom,
  trackTitle,
  trackArtist,
  trackAlbum,
  trackArtwork,
  trackFormat,
  surroundMode,
  lyricLines,
  onSavePosterPng,
}) => {
  const [tab, setTab] = useState<'finishes' | 'visualizer' | 'rituals' | 'poster'>('finishes')
  const [previewViz, setPreviewViz] = useState<UltraVisualizerId>(() =>
    proConfig.stageVisualizer === 'off' ? 'holoRing' : proConfig.stageVisualizer,
  )
  const [posterTheme, setPosterTheme] = useState<PosterThemeId>('ultraHolo')
  const [selectedLines, setSelectedLines] = useState<string[]>([])
  const [customQuote, setCustomQuote] = useState('')
  const previewCanvasRef = useRef<HTMLCanvasElement | null>(null)
  const vizCanvasRef = useRef<HTMLCanvasElement | null>(null)
  const vizTelemetryRef = useRef<HTMLSpanElement | null>(null)

  const serialNo = useMemo(() => {
    let h = 1042
    for (let i = 0; i < trackTitle.length; i++) h = (h * 31 + trackTitle.charCodeAt(i)) % 99999
    return String(h).padStart(5, '0')
  }, [trackTitle])

  const defaultLyrics = useMemo(() => {
    const clean = lyricLines.map((s) => s.trim()).filter((s) => s.length > 0 && !s.startsWith('['))
    return clean.slice(0, 12)
  }, [lyricLines])

  useEffect(() => {
    setSelectedLines(defaultLyrics.slice(0, 2))
    setCustomQuote('')
  }, [trackTitle, defaultLyrics])

  useEffect(() => {
    if (proConfig.stageVisualizer !== 'off') {
      setPreviewViz(proConfig.stageVisualizer)
    }
  }, [proConfig.stageVisualizer])

  // Live 60fps Generative Visualizer inside Tab 2 (100% Real 32-Band FFT)
  const palette = resolveChromaticPalette(proConfig.finish, proConfig.customColors, accentHex)
  useEffect(() => {
    if (!open || tab !== 'visualizer') return
    let raf = 0
    let frameTick = 0
    const draw = (ts: number) => {
      raf = requestAnimationFrame(draw)
      const canvas = vizCanvasRef.current
      if (!canvas) return
      const ctx = canvas.getContext('2d')
      if (!ctx) return
      const dpr = Math.min(2, window.devicePixelRatio || 1)
      const w = canvas.clientWidth || 580
      const h = 210
      if (canvas.width !== Math.round(w * dpr) || canvas.height !== Math.round(h * dpr)) {
        canvas.width = Math.round(w * dpr)
        canvas.height = Math.round(h * dpr)
      }
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0)
      drawUltraVisualizerFrame(
        ctx,
        w,
        h,
        ts,
        previewViz,
        palette,
        playing,
        darkMode,
        soundLabFX.bassPunch ?? 0.35,
        false,
      )
      frameTick++
      if (frameTick % 4 === 0 && vizTelemetryRef.current) {
        const s = sampleLiveSpectrum(playing)
        vizTelemetryRef.current.textContent = s.isLive
          ? `LIVE 32-BAND FFT · BASS ${Math.round(s.bass * 100)}% · MID ${Math.round(s.mid * 100)}% · HIGH ${Math.round(s.treble * 100)}%`
          : lang === 'zh'
            ? 'STANDBY · 等待真实音频信号'
            : 'STANDBY · WAITING FOR AUDIO'
      }
    }
    raf = requestAnimationFrame(draw)
    return () => cancelAnimationFrame(raf)
  }, [open, tab, previewViz, palette[0], palette[1], palette[2], playing, darkMode, soundLabFX.bassPunch, lang])

  const activeQuoteLines = useMemo(() => {
    if (customQuote.trim().length > 0) {
      return customQuote.trim().split('\n').slice(0, 3)
    }
    if (selectedLines.length > 0) return selectedLines.slice(0, 3)
    return [
      lang === 'zh' ? '在炫彩声浪与光影中，听见空间的每一次呼吸。' : 'Breathe inside the chromatic prism of sound.',
    ]
  }, [customQuote, selectedLines, lang])

  const drawPoster = (canvas: HTMLCanvasElement, w: number, h: number, artworkImg: HTMLImageElement | null) => {
    const ctx = canvas.getContext('2d')
    if (!ctx) return
    canvas.width = w
    canvas.height = h
    const s = w / 1080
    const [p1, p2, p3] = palette

    const bg = ctx.createLinearGradient(0, 0, w, h)
    if (posterTheme === 'ultraHolo') {
      bg.addColorStop(0, '#070812')
      bg.addColorStop(0.5, '#130e26')
      bg.addColorStop(1, '#081523')
    } else if (posterTheme === 'crystalLight') {
      bg.addColorStop(0, '#f4f7fc')
      bg.addColorStop(0.55, '#e8effa')
      bg.addColorStop(1, '#f5eefa')
    } else {
      bg.addColorStop(0, '#070918')
      bg.addColorStop(0.5, '#161133')
      bg.addColorStop(1, '#081322')
    }
    ctx.fillStyle = bg
    ctx.fillRect(0, 0, w, h)

    // Chromatic atmospheric nebula glow
    const glow = ctx.createRadialGradient(w * 0.45, h * 0.32, 20 * s, w * 0.45, h * 0.32, 560 * s)
    if (posterTheme === 'ultraHolo') {
      glow.addColorStop(0, `${p2}48`)
      glow.addColorStop(0.5, `${p1}28`)
      glow.addColorStop(1, 'rgba(0,0,0,0)')
    } else if (posterTheme === 'crystalLight') {
      glow.addColorStop(0, `${p1}38`)
      glow.addColorStop(1, 'rgba(255,255,255,0)')
    } else {
      glow.addColorStop(0, `${accentHex}55`)
      glow.addColorStop(1, 'rgba(0,0,0,0)')
    }
    ctx.fillStyle = glow
    ctx.fillRect(0, 0, w, h)

    const isLightPoster = posterTheme === 'crystalLight'
    const fgPrimary = isLightPoster ? '#0f172a' : '#f8fafc'
    const fgMuted = isLightPoster ? 'rgba(15,23,42,0.58)' : 'rgba(248,250,252,0.58)'

    const frameGrad = ctx.createLinearGradient(0, 0, w, h)
    frameGrad.addColorStop(0, p1)
    frameGrad.addColorStop(0.5, p2)
    frameGrad.addColorStop(1, p3)

    ctx.strokeStyle = posterTheme === 'ultraHolo' ? frameGrad : isLightPoster ? 'rgba(15,23,42,0.14)' : 'rgba(255,255,255,0.18)'
    ctx.globalAlpha = posterTheme === 'ultraHolo' ? 0.55 : 1
    ctx.lineWidth = 3.5 * s
    ctx.strokeRect(46 * s, 46 * s, w - 92 * s, h - 92 * s)
    ctx.globalAlpha = 1

    // Header badge
    ctx.fillStyle = frameGrad
    ctx.font = `700 ${26 * s}px -apple-system, BlinkMacSystemFont, sans-serif`
    ctx.textAlign = 'left'
    ctx.fillText('CLAibum ULTRA STUDIO  ·  HOLO CARD', 88 * s, 114 * s)

    ctx.fillStyle = fgMuted
    ctx.font = `600 ${24 * s}px ui-monospace, SFMono-Regular, monospace`
    ctx.textAlign = 'right'
    ctx.fillText(`NO.${serialNo}`, w - 88 * s, 114 * s)

    // Peeking prismatic vinyl disc behind sleeve
    const discX = w * 0.61
    const discY = 470 * s
    const discR = 268 * s
    ctx.save()
    ctx.beginPath()
    ctx.arc(discX, discY, discR, 0, Math.PI * 2)
    const discGrad = ctx.createRadialGradient(discX, discY, 20 * s, discX, discY, discR)
    discGrad.addColorStop(0, '#1e1b4b')
    discGrad.addColorStop(0.58, '#0b0e18')
    discGrad.addColorStop(1, '#1d2d44')
    ctx.fillStyle = discGrad
    ctx.fill()
    for (let r = 95; r < 258; r += 11) {
      ctx.strokeStyle = posterTheme === 'ultraHolo' ? (r % 22 === 0 ? `${p2}2e` : `${p3}22`) : 'rgba(255,255,255,0.09)'
      ctx.lineWidth = 1.5 * s
      ctx.beginPath()
      ctx.arc(discX, discY, r * s, 0, Math.PI * 2)
      ctx.stroke()
    }
    ctx.fillStyle = frameGrad
    ctx.beginPath()
    ctx.arc(discX, discY, 52 * s, 0, Math.PI * 2)
    ctx.fill()
    ctx.fillStyle = isLightPoster ? '#f4f7fc' : '#080910'
    ctx.beginPath()
    ctx.arc(discX, discY, 13 * s, 0, Math.PI * 2)
    ctx.fill()
    ctx.restore()

    // Cover Artwork Sleeve
    const artSize = 536 * s
    const artX = 112 * s
    const artY = 202 * s
    ctx.save()
    ctx.shadowColor = 'rgba(0,0,0,0.45)'
    ctx.shadowBlur = 46 * s
    ctx.shadowOffsetY = 22 * s
    ctx.beginPath()
    ctx.roundRect(artX, artY, artSize, artSize, 32 * s)
    ctx.clip()
    if (artworkImg) {
      ctx.drawImage(artworkImg, artX, artY, artSize, artSize)
    } else {
      const fb = ctx.createLinearGradient(artX, artY, artX + artSize, artY + artSize)
      fb.addColorStop(0, p1)
      fb.addColorStop(0.5, p2)
      fb.addColorStop(1, p3)
      ctx.fillStyle = fb
      ctx.fillRect(artX, artY, artSize, artSize)
    }
    ctx.restore()

    ctx.strokeStyle = posterTheme === 'ultraHolo' ? frameGrad : 'rgba(255,255,255,0.28)'
    ctx.lineWidth = 2.5 * s
    ctx.beginPath()
    ctx.roundRect(artX, artY, artSize, artSize, 32 * s)
    ctx.stroke()

    ctx.textAlign = 'left'
    ctx.fillStyle = fgPrimary
    ctx.font = `800 ${54 * s}px -apple-system, BlinkMacSystemFont, sans-serif`
    const trimmedTitle = trackTitle.length > 22 ? `${trackTitle.slice(0, 21)}…` : trackTitle
    ctx.fillText(trimmedTitle, 92 * s, 855 * s)

    ctx.fillStyle = frameGrad
    ctx.font = `600 ${32 * s}px -apple-system, BlinkMacSystemFont, sans-serif`
    ctx.fillText(`${trackArtist}  ·  ${trackAlbum}`, 92 * s, 912 * s)

    ctx.strokeStyle = isLightPoster ? 'rgba(15,23,42,0.12)' : 'rgba(255,255,255,0.15)'
    ctx.lineWidth = 2 * s
    ctx.beginPath()
    ctx.moveTo(92 * s, 962 * s)
    ctx.lineTo(w - 92 * s, 962 * s)
    ctx.stroke()

    ctx.fillStyle = fgMuted
    ctx.font = `600 ${22 * s}px -apple-system, BlinkMacSystemFont, sans-serif`
    ctx.fillText('LYRIC EXCERPT', 92 * s, 1020 * s)

    ctx.fillStyle = fgPrimary
    ctx.font = `600 ${40 * s}px -apple-system, BlinkMacSystemFont, sans-serif`
    activeQuoteLines.forEach((line, idx) => {
      const clipped = line.length > 24 ? `${line.slice(0, 23)}…` : line
      ctx.fillText(clipped, 92 * s, (1096 + idx * 72) * s)
    })

    ctx.fillStyle = isLightPoster ? 'rgba(15,23,42,0.06)' : 'rgba(255,255,255,0.05)'
    ctx.beginPath()
    ctx.roundRect(88 * s, 1410 * s, w - 176 * s, 118 * s, 24 * s)
    ctx.fill()

    const spatialTag =
      surroundMode === '360'
        ? '360° SOVEREIGN ATMOS'
        : surroundMode === '9d'
          ? '9D SPHERICAL DOME'
          : surroundMode === '8d'
            ? '8D BINAURAL ORBIT'
            : 'HARMAN MASTERING'
    ctx.fillStyle = frameGrad
    ctx.font = `700 ${24 * s}px -apple-system, BlinkMacSystemFont, sans-serif`
    ctx.fillText(`${trackFormat || 'HI-RES LOSSLESS'}  ·  ${spatialTag}`, 124 * s, 1462 * s)

    ctx.fillStyle = fgMuted
    ctx.font = `500 ${21 * s}px -apple-system, BlinkMacSystemFont, sans-serif`
    ctx.fillText('Crafted with CLAibum Ultra Studio Engine', 124 * s, 1500 * s)
  }

  useEffect(() => {
    if (!open || tab !== 'poster') return
    const canvas = previewCanvasRef.current
    if (!canvas) return
    let cancelled = false
    const render = (img: HTMLImageElement | null) => {
      if (!cancelled) drawPoster(canvas, 540, 810, img)
    }
    if (!trackArtwork) {
      render(null)
      return
    }
    const img = new Image()
    img.crossOrigin = 'anonymous'
    img.onload = () => render(img)
    img.onerror = () => render(null)
    img.src = trackArtwork
    return () => {
      cancelled = true
    }
  }, [open, tab, posterTheme, trackTitle, trackArtist, trackAlbum, trackArtwork, trackFormat, surroundMode, activeQuoteLines, accentHex, proConfig.finish, proConfig.customColors])

  const handleExportPoster = () => {
    const offscreen = document.createElement('canvas')
    const finishExport = (img: HTMLImageElement | null) => {
      drawPoster(offscreen, 1080, 1620, img)
      const dataUrl = offscreen.toDataURL('image/png')
      const safeName = `${trackTitle.replace(/[/\\?%*:|"<>]/g, '-') || 'CLAibum'}-Ultra-Card.png`
      onSavePosterPng(dataUrl, safeName)
    }
    if (!trackArtwork) {
      finishExport(null)
      return
    }
    const img = new Image()
    img.crossOrigin = 'anonymous'
    img.onload = () => finishExport(img)
    img.onerror = () => finishExport(null)
    img.src = trackArtwork
  }

  if (!open) return null

  const cardSurface = darkMode ? 'border-white/10 bg-white/[0.04]' : 'border-slate-900/10 bg-white/80'
  const mutedText = darkMode ? 'text-white/60' : 'text-neutral-700'
  const subtlePill = darkMode
    ? 'border-white/12 bg-white/[0.05] text-white/80 hover:bg-white/10'
    : 'border-slate-900/12 bg-slate-900/[0.04] text-neutral-800 hover:bg-slate-900/[0.09]'

  const isDreamSlow = Math.abs(soundLabFX.playbackRate - 0.85) < 0.02 && !soundLabFX.preservePitch
  const isNightcore = Math.abs(soundLabFX.playbackRate - 1.18) < 0.02
  const isSubDrop = (soundLabFX.bassPunch ?? 0) >= 0.72
  const isHallBloom = soundLabFX.reverbMix >= 0.42
  const isAtmos360 = soundLabFX.surroundMode === '360'

  return (
    <div
      className={`fixed inset-0 z-[118] flex items-center justify-center p-4 backdrop-blur-md ${darkMode ? 'bg-black/52' : 'bg-slate-900/22'}`}
      onClick={onClose}
    >
      <GlassCard
        blur={18}
        tint={darkMode ? 0.74 : 0.88}
        optics={{
          dispersion: 0.24,
          refraction: 1.12,
          rim: 1.35,
          saturation: 1.45,
          borderColor: palette[0],
          borderAlpha: darkMode ? 0.38 : 0.25,
        }}
        className={`relative flex max-h-[88vh] w-full max-w-[820px] flex-col overflow-hidden !rounded-[30px] shadow-2xl ${
          darkMode ? 'text-white' : 'text-neutral-950'
        }`}
        onClick={(e) => e.stopPropagation()}
      >
        <div className="relative z-[1] flex min-h-0 flex-1 flex-col overflow-hidden">
          {/* Header */}
          <div className="flex flex-wrap items-center justify-between gap-3 border-b border-current/10 px-6 py-4">
            <div className="flex items-center gap-3">
              <div className={`flex size-10 items-center justify-center rounded-2xl ultra-badge-${proConfig.finish}`}>
                <PrismGlyph className="size-5" />
              </div>
              <div>
                <div className="flex items-center gap-2">
                  <h3 className="text-[17px] font-bold tracking-tight">
                    {lang === 'zh' ? 'CLAibum Ultra Studio · 液态炫彩工坊' : 'CLAibum Ultra Studio'}
                  </h3>
                  <span className={`rounded-full px-2 py-0.5 text-[10px] font-extrabold tracking-wider ultra-badge-${proConfig.finish}`}>
                    ULTRA
                  </span>
                </div>
                <p className={`text-[11.5px] ${mutedText}`}>
                  {lang === 'zh'
                    ? 'WebGL2 液态玻璃材质、真实 32 频段 FFT 投影舞台、Live 混音垫与全息海报卡'
                    : 'WebGL2 liquid glass optics, real 32-band FFT stage, Live FX pad & holo poster'}
                </p>
              </div>
            </div>
            <div className="flex flex-wrap items-center gap-2">
              <GlassTabs
                size="sm"
                value={tab}
                onValueChange={(v) => setTab(v)}
                aria-label="Ultra Studio Sections"
                options={[
                  { value: 'finishes', label: lang === 'zh' ? '炫彩涂装' : 'Finishes' },
                  { value: 'visualizer', label: lang === 'zh' ? '视觉舞台' : 'Visualizer' },
                  { value: 'rituals', label: lang === 'zh' ? '混音 & 仪式' : 'FX & Rituals' },
                  { value: 'poster', label: lang === 'zh' ? '全息海报卡' : 'Holo Card' },
                ]}
              />
              <GlassButton size="sm" material="clear" onClick={onClose}>
                {lang === 'zh' ? '完成' : 'Done'}
              </GlassButton>
            </div>
          </div>

          {/* Body */}
          <div className="flex-1 space-y-4 overflow-y-auto px-6 py-5">
            {tab === 'finishes' && (
              <>
                {/* Master Ultra Studio Switch */}
                <div className={`flex items-center justify-between gap-4 rounded-[20px] border p-4 ${cardSurface}`}>
                  <div>
                    <div className="text-[13.5px] font-bold">
                      {lang === 'zh' ? '开启 Ultra Studio 炫彩交互引擎' : 'Enable Ultra Studio Chromatic Engine'}
                    </div>
                    <p className={`mt-0.5 text-[11.5px] ${mutedText}`}>
                      {lang === 'zh'
                        ? '解锁流动液态玻璃炫彩按钮、全息 3D 黑胶材质、灵动岛彩光边框、边缘流光与 FFT 视觉舞台'
                        : 'Activates liquid chromatic buttons, holo 3D disc, Island rim & real FFT stage'}
                    </p>
                  </div>
                  <Switch
                    size="sm"
                    label=""
                    theme={darkMode ? 'dark' : 'light'}
                    color={palette[0]}
                    checked={proConfig.enabled}
                    onChange={(next) => onUpdatePro({ enabled: next })}
                  />
                </div>

              {/* 5 Chromatic Button Finishes */}
              <div>
                <div className="mb-2 text-[12.5px] font-bold">
                  {lang === 'zh' ? 'Ultra 炫彩流体涂装（点击即时切换全站按钮风格）' : 'Ultra Flowing Chromatic Finishes'}
                </div>
                <div className="grid grid-cols-1 gap-2.5 sm:grid-cols-2">
                  {FINISH_CARDS.map((card) => {
                    const active = proConfig.enabled && proConfig.finish === card.id
                    return (
                      <button
                        key={card.id}
                        type="button"
                        onClick={() => onUpdatePro({ enabled: true, finish: card.id })}
                        className={`flex flex-col items-start gap-2 rounded-[18px] border p-3.5 text-left transition ${
                          active
                            ? darkMode
                              ? 'border-white/38 bg-white/[0.08] shadow-lg'
                              : 'border-slate-900/30 bg-white shadow-md'
                            : cardSurface
                        }`}
                      >
                        <div className="flex w-full items-center justify-between gap-2">
                          <span className="text-[13px] font-bold">{lang === 'zh' ? card.zh : card.en}</span>
                          <span className={`shrink-0 rounded-full px-3 py-1 text-[10.5px] font-bold ${card.btnClass}`}>
                            {lang === 'zh' ? '播放此曲' : 'Play Track'}
                          </span>
                        </div>
                        <p className={`text-[11px] leading-snug ${mutedText}`}>
                          {lang === 'zh' ? card.descZh : card.descEn}
                        </p>
                      </button>
                    )
                  })}
                </div>

                {/* Custom 3-Color Chromatic Mixer */}
                {proConfig.finish === 'custom' && (
                  <div className={`mt-2.5 flex flex-wrap items-center justify-between gap-3 rounded-[18px] border p-3.5 ${cardSurface}`}>
                    <div className="flex items-center gap-3">
                      <span className="text-[12px] font-bold">
                        {lang === 'zh' ? '三色自由混彩：' : 'Custom Triad:'}
                      </span>
                      {([0, 1, 2] as const).map((idx) => (
                        <label key={idx} className="flex cursor-pointer items-center gap-1.5 text-[11px] tabular-nums">
                          <input
                            type="color"
                            value={proConfig.customColors[idx]}
                            onChange={(e) => {
                              const next: [string, string, string] = [...proConfig.customColors] as [string, string, string]
                              next[idx] = e.target.value
                              onUpdatePro({ enabled: true, finish: 'custom', customColors: next })
                            }}
                            className="size-7 cursor-pointer rounded-lg border-0 bg-transparent p-0"
                          />
                          <span className={mutedText}>{proConfig.customColors[idx].toUpperCase()}</span>
                        </label>
                      ))}
                    </div>
                    <GlassButton
                      size="sm"
                      material="clear"
                      onClick={() => {
                        const pick = INSPIRE_PALETTES[Math.floor(Math.random() * INSPIRE_PALETTES.length)]
                        onUpdatePro({ enabled: true, finish: 'custom', customColors: pick })
                      }}
                    >
                      {lang === 'zh' ? '随机灵感炫彩' : 'Inspire Me'}
                    </GlassButton>
                  </div>
                )}
              </div>

              {/* Window Edge Chromatic Aura */}
              <div className={`rounded-[18px] border p-3.5 ${cardSurface}`}>
                <div className="flex items-center justify-between text-[12.5px] font-bold">
                  <span>{lang === 'zh' ? 'Ultra 窗口边缘流光氛围（随低音实时律动）' : 'Ultra Window Edge Chromatic Aura'}</span>
                  <span className="tabular-nums opacity-75">{Math.round((proConfig.edgeAura ?? 0.58) * 100)}%</span>
                </div>
                <div className="mt-2">
                  <RangeSlider
                    label=""
                    showValue={false}
                    size="sm"
                    min={0}
                    max={100}
                    step={1}
                    value={Math.round((proConfig.edgeAura ?? 0.58) * 100)}
                    onChange={(val) => onUpdatePro({ edgeAura: val / 100 })}
                    theme={darkMode ? 'dark' : 'light'}
                    color={palette[0]}
                  />
                </div>
              </div>

              {/* 3D Vinyl Materials */}
              <div className={`rounded-[20px] border p-4 ${cardSurface}`}>
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div>
                    <div className="text-[13px] font-bold">
                      {lang === 'zh' ? 'Ultra 限定 3D 黑胶唱片材质' : 'Ultra Exclusive 3D Vinyl Material'}
                    </div>
                    <p className={`text-[11px] ${mutedText}`}>
                      {lang === 'zh'
                        ? '在原生 3D 专辑空间实时渲染全息棱镜、冰晶琉璃与霓虹电镀盘面'
                        : 'Holographic prism, crystal glass & neon chrome PBR disc in 3D Room'}
                    </p>
                  </div>
                  <GlassButton
                    size="sm"
                    material="clear"
                    onClick={() => {
                      onClose()
                      onOpen3DRoom()
                    }}
                  >
                    {lang === 'zh' ? '进入 3D 空间查看' : 'Open 3D Room'}
                  </GlassButton>
                </div>
                <div className="mt-3 grid grid-cols-2 gap-2 sm:grid-cols-4">
                  {DISC_MATERIALS.map((mat) => {
                    const active = proConfig.discMaterial === mat.id
                    return (
                      <button
                        key={mat.id}
                        type="button"
                        onClick={() => onUpdatePro({ enabled: true, discMaterial: mat.id })}
                        className={`flex items-center gap-2 rounded-[14px] border px-2.5 py-2 text-left text-[11.5px] font-semibold transition ${
                          active ? 'border-transparent text-white shadow-sm' : subtlePill
                        }`}
                        style={active ? { background: accentHex } : undefined}
                      >
                        <span className="size-4 shrink-0 rounded-full border border-white/30" style={{ background: mat.swatch }} />
                        <span className="truncate">{lang === 'zh' ? mat.zh : mat.en}</span>
                      </button>
                    )
                  })}
                </div>
              </div>

              {/* Island Glow & Time Key */}
              <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
                <div className={`flex items-center justify-between gap-3 rounded-[18px] border p-3.5 ${cardSurface}`}>
                  <div>
                    <div className="text-[12.5px] font-bold">
                      {lang === 'zh' ? '灵动岛 Ultra 炫彩流光边框' : 'Dynamic Island Ultra Rim'}
                    </div>
                    <p className={`mt-0.5 text-[11px] ${mutedText}`}>
                      {lang === 'zh' ? '顶部灵动岛同步点亮炫彩渐变轮廓微光' : 'Syncs Dynamic Island border with Ultra finish'}
                    </p>
                  </div>
                  <Switch
                    size="sm"
                    label=""
                    theme={darkMode ? 'dark' : 'light'}
                    color={palette[0]}
                    checked={proConfig.islandGlow}
                    onChange={(next) => onUpdatePro({ islandGlow: next })}
                  />
                </div>

                <div className={`flex items-center justify-between gap-3 rounded-[18px] border p-3.5 ${cardSurface}`}>
                  <div>
                    <div className="text-[12.5px] font-bold">
                      {lang === 'zh' ? '节日「时光钥匙」全天候解锁' : 'Seasonal Time Key'}
                    </div>
                    <p className={`mt-0.5 text-[11px] ${mutedText}`}>
                      {lang === 'zh' ? '无视日期限制，随时启用圣诞飘雪与樱花限定皮肤' : 'Unlock Christmas & Blossom editions anytime'}
                    </p>
                  </div>
                  <Switch
                    size="sm"
                    label=""
                    theme={darkMode ? 'dark' : 'light'}
                    color={palette[1]}
                    checked={proConfig.timeKey}
                    onChange={(next) => onUpdatePro({ timeKey: next })}
                  />
                </div>
              </div>
            </>
          )}

          {tab === 'visualizer' && (
            <div className="space-y-4">
              <div
                className={`relative overflow-hidden rounded-[22px] border p-3 ${
                  darkMode ? 'border-white/12 bg-black/38' : 'border-slate-900/12 bg-slate-950/92 text-white'
                }`}
              >
                <div className="mb-1.5 flex items-center justify-between px-1 text-[10.5px] font-semibold tracking-wider text-white/75">
                  <span ref={vizTelemetryRef} className="tabular-nums">
                    {playing ? 'LIVE 32-BAND FFT' : lang === 'zh' ? 'STANDBY · 等待真实音频信号' : 'STANDBY · WAITING FOR AUDIO'}
                  </span>
                  <span className="opacity-65">60 FPS · REAL AUDIO TELEMETRY</span>
                </div>
                <canvas ref={vizCanvasRef} className="h-[210px] w-full rounded-[16px]" />
              </div>

              <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
                {VISUALIZER_MODES.map((m) => {
                  const active = previewViz === m.id
                  const projected = proConfig.stageVisualizer === m.id
                  return (
                    <button
                      key={m.id}
                      type="button"
                      onClick={() => {
                        setPreviewViz(m.id)
                        if (proConfig.stageVisualizer !== 'off') {
                          onUpdatePro({ enabled: true, stageVisualizer: m.id })
                        }
                      }}
                      className={`flex flex-col items-start rounded-[16px] border p-3 text-left transition ${
                        active ? 'border-transparent text-white shadow-md' : cardSurface
                      }`}
                      style={active ? { background: accentHex } : undefined}
                    >
                      <div className="flex w-full items-center justify-between">
                        <span className="text-[12.5px] font-bold">{lang === 'zh' ? m.zh : m.en}</span>
                        {projected && (
                          <span className="rounded-full bg-white/25 px-1.5 py-0.5 text-[9px] font-bold">
                            {lang === 'zh' ? '舞台中' : 'LIVE'}
                          </span>
                        )}
                      </div>
                      <span className={`mt-1 text-[10.5px] ${active ? 'text-white/85' : mutedText}`}>
                        {lang === 'zh' ? m.descZh : m.descEn}
                      </span>
                    </button>
                  )
                })}
              </div>

              <div className={`flex flex-wrap items-center justify-between gap-3 rounded-[18px] border p-4 ${cardSurface}`}>
                <div>
                  <div className="text-[13px] font-bold">
                    {lang === 'zh' ? '投影为主页动态舞台背景' : 'Project to Home Stage Backdrop'}
                  </div>
                  <p className={`text-[11px] ${mutedText}`}>
                    {lang === 'zh'
                      ? '开启后选中的 60fps 炫彩视效将实时渲染在主舞台 Cover Flow 背后，听歌看盘更有临场感'
                      : 'Projects this 60fps generative visualizer subtly behind the main Cover Flow stage'}
                  </p>
                </div>
                <div className="flex items-center gap-2">
                  {proConfig.stageVisualizer !== 'off' && (
                    <GlassButton size="sm" material="clear" onClick={() => onUpdatePro({ stageVisualizer: 'off' })}>
                      {lang === 'zh' ? '关闭投影' : 'Turn Off'}
                    </GlassButton>
                  )}
                  <span className={`ultra-liquid-pill ultra-btn-${proConfig.finish}`}>
                    <GlassButton
                      size="sm"
                      material="clear"
                      tint={0.08}
                      className="!text-white"
                      onClick={() =>
                        onUpdatePro({
                          enabled: true,
                          stageVisualizer: proConfig.stageVisualizer === previewViz ? 'off' : previewViz,
                        })
                      }
                    >
                      {proConfig.stageVisualizer === previewViz
                        ? lang === 'zh' ? '已投影到主页（点击关闭）' : 'Projected on Stage'
                        : lang === 'zh' ? '立即投影到主页背景' : 'Project to Stage'}
                    </GlassButton>
                  </span>
                </div>
              </div>
            </div>
          )}

          {tab === 'rituals' && (
            <div className="space-y-4">
              {/* Ultra Live FX Performance Pad */}
              <div className={`rounded-[20px] border p-4 ${cardSurface}`}>
                <div className="mb-2.5 flex items-center justify-between">
                  <div>
                    <div className="text-[13px] font-bold">
                      {lang === 'zh' ? 'Ultra Live FX 即时打击垫（DJ 台）' : 'Ultra Live FX Performance Pad'}
                    </div>
                    <p className={`text-[11px] ${mutedText}`}>
                      {lang === 'zh'
                        ? '像打碟一样随时叠加或取消效果，听歌过程中 0 延迟即时响应'
                        : 'Instant tactile toggles layered live over your active playback'}
                    </p>
                  </div>
                </div>
                <div className="grid grid-cols-2 gap-2.5 sm:grid-cols-3">
                  {[
                    {
                      active: isDreamSlow,
                      zh: '梦幻 0.85× 减速',
                      en: 'Dream 0.85× Slow',
                      onClick: () =>
                        onUpdateFX(
                          isDreamSlow
                            ? { playbackRate: 1.0, preservePitch: true, atmospherePreset: 'custom' }
                            : { playbackRate: 0.85, preservePitch: false, atmospherePreset: 'custom' },
                        ),
                    },
                    {
                      active: isNightcore,
                      zh: 'Nightcore 1.18× 燃速',
                      en: 'Nightcore 1.18×',
                      onClick: () =>
                        onUpdateFX(
                          isNightcore
                            ? { playbackRate: 1.0, preservePitch: true, atmospherePreset: 'custom' }
                            : { playbackRate: 1.18, preservePitch: false, atmospherePreset: 'custom' },
                        ),
                    },
                    {
                      active: isSubDrop,
                      zh: '重低音震感拉满',
                      en: 'Sub-Bass Impact',
                      onClick: () =>
                        onUpdateFX({
                          bassPunch: isSubDrop ? 0 : 0.86,
                          harmanTone: !isSubDrop || soundLabFX.harmanTone,
                          atmospherePreset: 'custom',
                        }),
                    },
                    {
                      active: isHallBloom,
                      zh: '星穹大厅混响',
                      en: 'Cosmos Hall Bloom',
                      onClick: () =>
                        onUpdateFX({
                          reverbMix: isHallBloom ? 0 : 0.48,
                          reverbRoom: 'cosmos',
                          atmospherePreset: 'custom',
                        }),
                    },
                    {
                      active: isAtmos360,
                      zh: '360° 穹顶环绕',
                      en: '360° Sovereign Dome',
                      onClick: () =>
                        onUpdateFX({
                          surroundMode: isAtmos360 ? 'off' : '360',
                          atmospherePreset: 'custom',
                        }),
                    },
                    {
                      active: false,
                      zh: '一键还原纯净原声',
                      en: 'Reset Pure Master',
                      onClick: () => onSelectAtmospherePreset('off'),
                    },
                  ].map((pad) => (
                    <span
                      key={pad.zh}
                      className={pad.active ? `ultra-liquid-pill w-full !rounded-[16px] ultra-btn-${proConfig.finish}` : 'inline-flex w-full'}
                    >
                      <GlassButton
                        size="md"
                        material="clear"
                        tint={pad.active ? 0.08 : undefined}
                        className={`w-full justify-center !rounded-[16px] text-[12px] ${pad.active ? '!text-white' : ''}`}
                        onClick={pad.onClick}
                      >
                        {lang === 'zh' ? pad.zh : pad.en}
                      </GlassButton>
                    </span>
                  ))}
                </div>
              </div>

              {/* 4 Curated Ultra Atmospheric Rituals */}
              <div>
                <div className="mb-2 text-[12.5px] font-bold">
                  {lang === 'zh' ? '一键全链路视听情景仪式' : 'One-Click Chromatic Atmospheric Rituals'}
                </div>
                <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
                  {PRO_RITUALS.map((ritual) => (
                    <button
                      key={ritual.id}
                      type="button"
                      onClick={() => onApplyRitual(ritual)}
                      style={{ background: ritual.previewGrad }}
                      className={`group flex flex-col justify-between rounded-[20px] border p-4 text-left transition hover:scale-[1.01] ${
                        ritual.darkMode ? 'border-white/15 text-white' : 'border-slate-900/15 text-slate-900'
                      }`}
                    >
                      <div className="flex w-full items-center justify-between">
                        <span className="text-[14px] font-bold">{lang === 'zh' ? ritual.zh : ritual.en}</span>
                        <span className="rounded-xl bg-current/10 p-2">
                          <RitualGlyph id={ritual.id} />
                        </span>
                      </div>
                      <p className={`mt-2.5 text-[11px] leading-relaxed ${ritual.darkMode ? 'text-white/75' : 'text-slate-700'}`}>
                        {lang === 'zh' ? ritual.subZh : ritual.subEn}
                      </p>
                      <div className="mt-3 flex items-center justify-between text-[11px] font-semibold opacity-85">
                        <span>{lang === 'zh' ? '立即进入仪式 →' : 'Activate Ritual →'}</span>
                      </div>
                    </button>
                  ))}
                </div>
              </div>
            </div>
          )}

          {tab === 'poster' && (
            <div className="grid grid-cols-1 gap-5 sm:grid-cols-[248px_1fr]">
              <div className="flex flex-col items-center">
                <canvas
                  ref={previewCanvasRef}
                  className="w-[236px] rounded-[18px] border border-current/15 shadow-xl"
                  style={{ aspectRatio: '2 / 3' }}
                />
                <span className={`mt-3 w-[236px] ultra-liquid-pill ultra-btn-${proConfig.finish}`}>
                  <GlassButton
                    size="md"
                    material="clear"
                    tint={0.08}
                    className="w-full justify-center !text-white"
                    onClick={handleExportPoster}
                  >
                    {lang === 'zh' ? '保存 1080P 全息藏品卡' : 'Save 1080p Holo Card PNG'}
                  </GlassButton>
                </span>
              </div>

              <div className="space-y-3.5">
                <div>
                  <div className="mb-1.5 text-[12px] font-bold">{lang === 'zh' ? '藏品卡版式主题' : 'Card Theme'}</div>
                  <div className="flex flex-wrap gap-1.5">
                    {[
                      { id: 'ultraHolo' as const, zh: '全息炫彩棱镜', en: 'Ultra Holo' },
                      { id: 'crystalLight' as const, zh: '水晶棱镜白', en: 'Crystal Light' },
                      { id: 'midnightAura' as const, zh: '深空极光', en: 'Midnight Aura' },
                    ].map((t) => (
                      <button
                        key={t.id}
                        type="button"
                        onClick={() => setPosterTheme(t.id)}
                        className={`rounded-full border px-3 py-1 text-[11.5px] font-semibold transition ${
                          posterTheme === t.id ? 'border-transparent text-white shadow-sm' : subtlePill
                        }`}
                        style={posterTheme === t.id ? { background: accentHex } : undefined}
                      >
                        {lang === 'zh' ? t.zh : t.en}
                      </button>
                    ))}
                  </div>
                </div>

                {defaultLyrics.length > 0 && (
                  <div>
                    <div className="mb-1.5 text-[12px] font-bold">
                      {lang === 'zh' ? '点击勾选歌词金句（最多 3 句）' : 'Pick up to 3 lyric lines'}
                    </div>
                    <div className="flex max-h-36 flex-wrap gap-1.5 overflow-y-auto pr-1">
                      {defaultLyrics.map((line, i) => {
                        const checked = selectedLines.includes(line)
                        return (
                          <button
                            key={i}
                            type="button"
                            onClick={() => {
                              setCustomQuote('')
                              setSelectedLines((prev) =>
                                prev.includes(line)
                                  ? prev.filter((x) => x !== line)
                                  : prev.length >= 3
                                    ? [...prev.slice(1), line]
                                    : [...prev, line],
                              )
                            }}
                            className={`rounded-xl border px-2.5 py-1 text-left text-[11px] transition ${
                              checked ? 'border-transparent text-white' : subtlePill
                            }`}
                            style={checked ? { background: accentHex } : undefined}
                          >
                            {line}
                          </button>
                        )
                      })}
                    </div>
                  </div>
                )}

                <div>
                  <div className="mb-1.5 text-[12px] font-bold">
                    {lang === 'zh' ? '或自定义印刻短句（支持换行）' : 'Custom engraved quote'}
                  </div>
                  <textarea
                    rows={3}
                    value={customQuote}
                    onChange={(e) => setCustomQuote(e.target.value)}
                    placeholder={lang === 'zh' ? '留空则自动使用勾选的歌词金句…' : 'Leave blank to use picked lyric lines…'}
                    className={`w-full rounded-[14px] border p-2.5 text-[12px] outline-none ${
                      darkMode
                        ? 'border-white/12 bg-black/25 text-white placeholder:text-white/35'
                        : 'border-slate-900/12 bg-white text-neutral-900 placeholder:text-neutral-400'
                    }`}
                  />
                </div>
              </div>
            </div>
          )}
          </div>
        </div>
      </GlassCard>
    </div>
  )
}
