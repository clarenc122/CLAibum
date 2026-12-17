import { HugeiconsIcon } from '@hugeicons/react'
import { Album02Icon, PauseIcon, PlayIcon } from '@hugeicons/core-free-icons'
import { memo, useCallback, useEffect, useState } from 'react'

import { AlbumArtwork } from '@/components/CoverFlow'
import { RefractionGrid } from '@/components/RefractionGrid'
import { GlassActionButton, GlassButton, GlassCard, GlassTabs } from '@/components/liquid-glass'
import { RangeSlider } from '@/components/liquid-glass/controls/RangeSlider'
import type { AlbumTrack, ThemeAccent } from '@/data/albums'
import { t, type AppLanguage } from '@/lib/i18n'
import { isNativeHost, postNative } from '@/lib/nativeBridge'

type RpmMode = '33' | '45' | '78'

type VinylViewProps = {
  lang: AppLanguage
  darkMode: boolean
  album: AlbumTrack
  playing: boolean
  onTogglePlay: () => void
  onOpen3D?: () => void
  onOpenGuide?: () => void
  accent: ThemeAccent
  showGrid: boolean
  ultraMode?: boolean
}

function readStoredNumber(key: string, fallback: number): number {
  try {
    const raw = localStorage.getItem(key)
    if (raw === null) return fallback
    const n = Number(raw)
    return Number.isFinite(n) ? n : fallback
  } catch {
    return fallback
  }
}

export const VinylView = memo(function VinylView({
  lang,
  darkMode,
  album,
  playing,
  onTogglePlay,
  onOpen3D,
  onOpenGuide: _onOpenGuide,
  accent,
  showGrid,
  ultraMode = false,
}: VinylViewProps) {
  const [narrow, setNarrow] = useState(() => (typeof window === 'undefined' ? false : window.innerWidth < 1180))
  useEffect(() => {
    const onResize = () => setNarrow(window.innerWidth < 1180)
    window.addEventListener('resize', onResize)
    return () => window.removeEventListener('resize', onResize)
  }, [])

  const rpmOptions = [
    { value: '33', label: t(lang, '33 RPM 暖声', '33 RPM Warm') },
    { value: '45', label: t(lang, '45 RPM 母带', '45 RPM Master') },
    { value: '78', label: t(lang, '78 RPM 典藏', '78 RPM Archive') },
  ] as const

  const rpmPresets: Record<
    RpmMode,
    { stageWidth: number; reverb: number; subBass: number; toneLabel: string }
  > = {
    '33': { stageWidth: 72, reverb: 64, subBass: 80, toneLabel: t(lang, '暖声调音', 'Warm Tone') },
    '45': { stageWidth: 76, reverb: 48, subBass: 64, toneLabel: t(lang, '母带直出', 'Studio Direct') },
    '78': { stageWidth: 56, reverb: 30, subBass: 42, toneLabel: t(lang, '典藏复古', 'Vintage Crisp') },
  }

  const [rpm, setRpm] = useState<RpmMode>(() => {
    try {
      const saved = localStorage.getItem('crystal.vinyl.rpm')
      if (saved === '33' || saved === '45' || saved === '78') return saved
    } catch {
      // ignore storage errors
    }
    return '45'
  })
  const [stageWidth, setStageWidth] = useState(() => readStoredNumber('crystal.vinyl.stageWidth', 76))
  const [amethystReverb, setAmethystReverb] = useState(() => readStoredNumber('crystal.vinyl.reverb', 48))
  const [subBass, setSubBass] = useState(() => readStoredNumber('crystal.vinyl.subBass', 64))

  useEffect(() => {
    try {
      localStorage.setItem('crystal.vinyl.rpm', rpm)
      localStorage.setItem('crystal.vinyl.stageWidth', String(stageWidth))
      localStorage.setItem('crystal.vinyl.reverb', String(amethystReverb))
      localStorage.setItem('crystal.vinyl.subBass', String(subBass))
    } catch {
      // ignore storage errors
    }
    if (isNativeHost) {
      postNative({
        type: 'setVinylProfile',
        rpm,
        stageWidth,
        reverb: amethystReverb,
        subBass,
      })
    }
  }, [rpm, stageWidth, amethystReverb, subBass])

  const handleRpmChange = useCallback((next: RpmMode) => {
    const preset = rpmPresets[next]
    setRpm(next)
    setStageWidth(preset.stageWidth)
    setAmethystReverb(preset.reverb)
    setSubBass(preset.subBass)
  }, [])

  const spinSeconds = rpm === '33' ? '14s' : rpm === '45' ? '9s' : '5.5s'
  const glowSpread = Math.round(30 + (subBass / 100) * 56)
  const glowAlpha = (0.24 + (amethystReverb / 100) * 0.44).toFixed(2)
  const rimAlpha = (0.30 + (stageWidth / 100) * 0.50).toFixed(2)

  return (
    <section className="relative flex min-h-0 flex-col gap-4 overflow-y-auto overflow-x-hidden px-6 pt-2 pb-6 min-[1180px]:px-8">
      {showGrid && <RefractionGrid className="absolute top-6 left-1/2 -z-10 -translate-x-1/2" />}

      {/* Top Row: Speed Mode Tabs + 3D Space & Disc Play Toggle */}
      <div className="relative z-20 flex shrink-0 flex-wrap items-center justify-between gap-x-5 gap-y-2.5">
        <div data-tour="tour-vinyl-rpm" className="min-w-0 shrink overflow-hidden">
          <GlassTabs<RpmMode>
            aria-label={t(lang, '晶盘转速模式', 'Turntable RPM')}
            size={narrow ? 'sm' : 'md'}
            value={rpm}
            onValueChange={handleRpmChange}
            options={rpmOptions}
          />
        </div>

        <div className="relative z-20 flex shrink-0 items-center gap-2.5">
          {onOpen3D && (
            <div data-tour="tour-vinyl-3d">
              <GlassButton
                size="md"
                material="clear"
                icon={<HugeiconsIcon icon={Album02Icon} />}
                iconPosition="start"
                onClick={onOpen3D}
              >
                {t(lang, '3D 专辑空间', '3D Album Room')}
              </GlassButton>
            </div>
          )}
          <GlassActionButton
            size={narrow ? 'sm' : 'md'}
            material="clear"
            icon={<HugeiconsIcon icon={playing ? PauseIcon : PlayIcon} />}
            pendingLabel={playing ? t(lang, '制动中', 'Stopping') : t(lang, '启转中', 'Spinning')}
            successLabel={playing ? t(lang, '已暂停', 'Paused') : t(lang, '运转中', 'Playing')}
            resetAfter={1200}
            onAction={async () => {
              onTogglePlay()
              await new Promise((r) => setTimeout(r, 240))
            }}
          >
            {playing ? t(lang, '暂停晶盘', 'Pause Disc') : t(lang, '启动晶盘', 'Spin Disc')}
          </GlassActionButton>
        </div>
      </div>

      {/* Centered CLAibum Optical Disc Stage + Real-Time Acoustic Controls */}
      <div className="flex flex-1 items-center justify-center py-2">
        <div className="grid w-full max-w-[1040px] grid-cols-1 items-center gap-10 lg:grid-cols-[minmax(0,1.08fr)_minmax(0,0.92fr)]">
          {/* Left: Sleeve on left + translucent holographic crystal disc emerging on the right */}
          <div className="relative isolate flex h-[292px] items-center justify-center min-[1180px]:h-[340px]">
            <div
              aria-hidden
              className="pointer-events-none absolute left-1/2 top-1/2 -z-10 h-[360px] w-[360px] -translate-x-1/2 -translate-y-1/2 rounded-full opacity-0 [animation:vinyl-aura-in_800ms_ease-out_forwards] min-[1180px]:h-[480px] min-[1180px]:w-[480px]"
              style={{
                background: ultraMode
                  ? 'radial-gradient(circle at 50% 50%, rgba(34,211,238,0.42) 0%, rgba(167,139,250,0.34) 24%, rgba(244,114,182,0.22) 42%, transparent 62%)'
                  : `radial-gradient(circle at 50% 50%, ${accent.primaryAura} 0%, ${accent.secondaryAura} ${Math.round(18 + (stageWidth / 100) * 14)}%, transparent 45%)`,
                transform: ultraMode ? 'translate(0, 0) scale(calc(1 + var(--ultra-beat, 0) * 0.14))' : undefined,
              }}
            />

            <button
              type="button"
              onClick={onTogglePlay}
              aria-label={playing ? '暂停晶盘播放' : '启动晶盘播放'}
              title={playing ? '点击暂停播放' : '点击启动晶盘播放'}
              className="group relative flex cursor-pointer items-center rounded-[30px] text-left transition-transform duration-300 hover:scale-[1.02] active:scale-[0.99] outline-none focus-visible:ring-2 focus-visible:ring-violet-400"
            >
              {/* Front Frosted Translucent Sleeve */}
              <div
                className={`relative z-10 size-[210px] overflow-hidden rounded-[30px] border p-1 backdrop-blur-xl min-[1180px]:size-[256px] min-[1180px]:rounded-[32px] min-[1180px]:p-1.5 ${
                  ultraMode ? 'ultra-prism-ring' : ''
                } ${
                  darkMode
                    ? 'border-white/[0.14] bg-white/[0.04] shadow-[0_18px_42px_rgba(0,0,0,0.38),inset_0_1px_0_rgba(255,255,255,0.22)] min-[1180px]:border-white/[0.16] min-[1180px]:shadow-[0_28px_64px_rgba(0,0,0,0.52),inset_0_1px_0_rgba(255,255,255,0.26)]'
                    : 'border-white/80 bg-white/75 shadow-[0_18px_42px_rgba(15,23,42,0.16),inset_0_1px_0_rgba(255,255,255,0.92)] min-[1180px]:shadow-[0_24px_56px_rgba(15,23,42,0.20),inset_0_1px_0_rgba(255,255,255,0.96)]'
                }`}
              >
                <div className="size-full overflow-hidden rounded-[26px]">
                  <AlbumArtwork kind={album.artworkKind} title={album.title} artworkUrl={album.artworkUrl} />
                </div>
                <div
                  aria-hidden
                  className="pointer-events-none absolute inset-0 rounded-[inherit]"
                  style={{
                    background:
                      'linear-gradient(155deg, rgba(255,255,255,0.24) 0%, rgba(255,255,255,0.03) 34%, transparent 65%)',
                  }}
                />
              </div>

              {/* Optical Crystal Disc emerging from the right side of the sleeve */}
              <div
                className={`relative -ml-[86px] flex size-[202px] items-center justify-center rounded-full border transition-shadow duration-300 min-[1180px]:-ml-28 min-[1180px]:size-[246px] ${
                  darkMode
                    ? ultraMode ? 'border-cyan-200/55' : 'border-white/35 min-[1180px]:border-white/50'
                    : 'border-white/85 min-[1180px]:border-white/90'
                }`}
                style={{
                  background: ultraMode
                    ? darkMode
                      ? 'conic-gradient(from 0deg, rgba(34,211,238,0.86), rgba(139,92,246,0.78), rgba(244,114,182,0.75), rgba(45,212,191,0.80), rgba(14,20,46,0.94), rgba(56,189,248,0.85), rgba(192,132,252,0.78), rgba(34,211,238,0.86))'
                      : 'conic-gradient(from 0deg, rgba(165,243,252,0.95), rgba(196,181,253,0.92), rgba(251,207,232,0.92), rgba(153,246,228,0.94), rgba(245,248,255,0.96), rgba(165,243,252,0.95))'
                    : darkMode
                      ? `conic-gradient(from 0deg, rgba(22,24,46,0.92), ${accent.hex}66, rgba(56,189,248,0.45), rgba(22,24,46,0.92), rgba(236,72,153,0.45), rgba(22,24,46,0.92))`
                      : `conic-gradient(from 0deg, rgba(242,246,255,0.94), ${accent.hex}55, rgba(56,189,248,0.42), rgba(238,242,252,0.95), rgba(244,114,182,0.40), rgba(242,246,255,0.94))`,
                  boxShadow: ultraMode
                    ? `0 0 ${glowSpread + 18}px rgba(34,211,238,0.42), 0 0 ${glowSpread + 28}px rgba(167,139,250,0.34), inset 0 0 28px rgba(255,255,255,0.62)`
                    : darkMode
                      ? `0 0 ${glowSpread}px ${accent.hex}55, inset 0 0 24px rgba(255,255,255,${glowAlpha})`
                      : `0 12px ${Math.round(glowSpread * 0.85)}px rgba(15,23,42,0.14), 0 0 ${Math.round(glowSpread * 0.65)}px ${accent.hex}36, inset 0 0 22px rgba(255,255,255,0.85)`,
                  animation: `spin ${spinSeconds} linear infinite`,
                  animationPlayState: playing ? 'running' : 'paused',
                }}
              >
                <div
                  aria-hidden
                  className="pointer-events-none absolute inset-3 rounded-full border"
                  style={{
                    borderColor: darkMode
                      ? `rgba(255, 255, 255, ${rimAlpha})`
                      : `rgba(15, 23, 42, ${(Number(rimAlpha) * 0.22).toFixed(2)})`,
                    background: darkMode
                      ? 'repeating-radial-gradient(circle at center, transparent 0px, transparent 4px, rgba(255,255,255,0.07) 5px, transparent 6px)'
                      : 'repeating-radial-gradient(circle at center, transparent 0px, transparent 4px, rgba(15,23,42,0.065) 5px, transparent 6px)',
                  }}
                />
                <div
                  className={`flex size-20 items-center justify-center rounded-full border backdrop-blur-md ${
                    darkMode
                      ? 'border-white/55 bg-[#0b0d1a]/80'
                      : 'border-slate-900/15 bg-white/88 shadow-sm'
                  }`}
                >
                  <div
                    className="size-8 rounded-full border border-white/75"
                    style={{
                      backgroundColor: `${accent.hex}${darkMode ? 'aa' : 'cc'}`,
                      boxShadow: `0 0 18px ${accent.hex}88`,
                    }}
                  />
                </div>
              </div>
            </button>
          </div>

          {/* Right: Clean GlassCard Readout + WebGL2 RangeSlider Tone Engine */}
          <div className="relative flex flex-col gap-5">
            <GlassCard
              className={`flex items-center justify-between gap-4 border p-5 ${
                darkMode
                  ? 'border-white/15 shadow-[0_16px_42px_rgba(0,0,0,0.32)]'
                  : 'border-slate-900/10 shadow-[0_12px_32px_rgba(15,23,42,0.09)]'
              }`}
            >
              <div className="min-w-0 flex-1">
                <div className="flex min-w-0 items-center gap-2.5">
                  <span className="truncate text-[16px] font-bold">{album.title}</span>
                  <span
                    className={`inline-flex shrink-0 items-center whitespace-nowrap rounded-full border border-white/20 px-2.5 py-0.5 text-[11px] font-semibold tracking-wide shadow-sm ${accent.badgeBgClass}`}
                  >
                    192kHz
                  </span>
                </div>
                <p className={`mt-1 truncate text-[13px] ${darkMode ? 'opacity-65' : 'text-neutral-700'}`}>
                  {album.artist} · {album.dynamicRange} · {album.bitrate}
                </p>
              </div>
              <div className="shrink-0 text-right">
                <span className={`block text-[13px] font-semibold tabular-nums ${darkMode ? 'opacity-85' : 'text-neutral-900'}`}>{rpm} RPM</span>
                <span className={`block text-[11px] ${darkMode ? 'opacity-55' : 'text-neutral-600'}`}>{rpmPresets[rpm].toneLabel}</span>
              </div>
            </GlassCard>

            <div
              data-tour="tour-vinyl-sliders"
              className={`flex flex-col gap-4 rounded-[26px] border p-5 backdrop-blur-xl ${
                darkMode
                  ? 'border-white/12 bg-white/[0.045] shadow-[0_12px_32px_rgba(0,0,0,0.26),inset_0_1px_0_rgba(255,255,255,0.10)]'
                  : 'border-slate-900/10 bg-white/82 text-neutral-950 shadow-[0_10px_28px_rgba(15,23,42,0.08),inset_0_1px_0_rgba(255,255,255,0.92)]'
              }`}
            >
              <RangeSlider
                label={t(lang, '声场宽度 (Soundstage)', 'Soundstage Width')}
                value={stageWidth}
                onChange={setStageWidth}
                size="sm"
                color={accent.hex}
              />
              <RangeSlider
                label={t(lang, '紫晶光学混响 (Amethyst Reverb)', 'Amethyst Optics Reverb')}
                value={amethystReverb}
                onChange={setAmethystReverb}
                size="sm"
                color={accent.hex}
              />
              <RangeSlider
                label={t(lang, '低频下潜 (Sub-Bass Depth)', 'Sub-Bass Depth')}
                value={subBass}
                onChange={setSubBass}
                size="sm"
                color={accent.hex}
              />
            </div>
          </div>
        </div>
      </div>
    </section>
  )
})
