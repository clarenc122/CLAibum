export type GlassStylePresetId = 'liquid' | 'frosted' | 'crystal' | 'mist'

export type GlassMaterialConfig = {
  preset: GlassStylePresetId
  blur: number   // 6..36 px
  tint: number   // 16..84 (%)
  rimGlow: number // 0..100 (%) — subtle border visibility, never bright glare
}

export type GlassStylePresetMeta = {
  id: GlassStylePresetId
  zh: string
  en: string
  descZh: string
  descEn: string
  defaults: Pick<GlassMaterialConfig, 'blur' | 'tint' | 'rimGlow'>
  saturation: number
  swatch: string
}

export const GLASS_STYLE_PRESETS: GlassStylePresetMeta[] = [
  {
    id: 'liquid',
    zh: '通透玻璃',
    en: 'Clear Glass',
    descZh: '轻盈通透，与液态玻璃控件自然融合',
    descEn: 'Airy translucency paired cleanly with liquid-glass controls',
    defaults: { blur: 22, tint: 46, rimGlow: 36 },
    saturation: 1.5,
    swatch: 'linear-gradient(135deg, rgba(255,255,255,0.72), rgba(167,139,250,0.34), rgba(56,189,248,0.38))',
  },
  {
    id: 'frosted',
    zh: '丝绒磨砂',
    en: 'Velvet Frosted',
    descZh: '温润细腻的建筑级统一毛玻璃',
    descEn: 'Architectural silk frost with balanced legibility',
    defaults: { blur: 28, tint: 60, rimGlow: 32 },
    saturation: 1.38,
    swatch: 'linear-gradient(135deg, rgba(241,245,249,0.85), rgba(203,213,225,0.58))',
  },
  {
    id: 'crystal',
    zh: '晶透薄纱',
    en: 'Thin Crystal',
    descZh: '更低雾度，最大程度透出背景氛围光',
    descEn: 'Lower frost haze letting ambient light shine through',
    defaults: { blur: 14, tint: 30, rimGlow: 28 },
    saturation: 1.62,
    swatch: 'linear-gradient(135deg, rgba(186,230,253,0.65), rgba(244,114,182,0.34), rgba(255,255,255,0.70))',
  },
  {
    id: 'mist',
    zh: '极简柔雾',
    en: 'Soft Mist',
    descZh: '克制沉稳，突出专辑与播放状态栏',
    descEn: 'Restrained soft veil that foregrounds album art',
    defaults: { blur: 34, tint: 74, rimGlow: 24 },
    saturation: 1.22,
    swatch: 'linear-gradient(135deg, rgba(248,250,252,0.92), rgba(226,232,240,0.72))',
  },
]

export const DEFAULT_GLASS_CONFIG: GlassMaterialConfig = {
  preset: 'liquid',
  blur: 22,
  tint: 46,
  rimGlow: 36,
}

export function getGlassPresetMeta(id: GlassStylePresetId): GlassStylePresetMeta {
  return GLASS_STYLE_PRESETS.find((p) => p.id === id) ?? GLASS_STYLE_PRESETS[0]
}

/**
 * Syncs unified frosted glass CSS variables on `:root` so the docked sidebar,
 * bottom playback status bar, and all secondary panels share one calm material
 * with restrained, non-glaring edges.
 */
export function applyUnifiedGlassCssVars(config: GlassMaterialConfig): void {
  if (typeof document === 'undefined') return
  const root = document.documentElement
  const meta = getGlassPresetMeta(config.preset)
  const blurPx = Math.max(6, Math.min(40, Math.round(config.blur)))
  const tintNorm = Math.max(0.16, Math.min(0.84, config.tint / 100))
  const rimNorm = Math.max(0, Math.min(1, config.rimGlow / 100))

  root.style.setProperty('--claibum-glass-blur', `${blurPx}px`)
  root.style.setProperty('--claibum-glass-sat', `${Math.round(meta.saturation * 100)}%`)
  root.style.setProperty('--claibum-glass-alpha-light', Math.min(0.86, Math.max(0.32, tintNorm * 1.08)).toFixed(3))
  root.style.setProperty('--claibum-glass-alpha-dark', Math.min(0.82, Math.max(0.32, tintNorm * 1.02)).toFixed(3))
  // Restrained low-brightness borders: enough to clearly frame the status bar, never bright glare
  root.style.setProperty('--claibum-glass-border-light', (0.045 + rimNorm * 0.085).toFixed(3))
  root.style.setProperty('--claibum-glass-border-dark', (0.055 + rimNorm * 0.095).toFixed(3))
}
