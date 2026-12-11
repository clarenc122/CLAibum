import { HugeiconsIcon } from '@hugeicons/react'
import { Album02Icon, PauseIcon, PlayIcon } from '@hugeicons/core-free-icons'
import { memo, useCallback, useEffect, useState } from 'react'

import { AlbumArtwork } from '@/components/CoverFlow'
import { FeatureGuide } from '@/components/FeatureGuide'
import { RefractionGrid } from '@/components/RefractionGrid'
import { GlassButton, GlassCard, GlassTabs } from '@/components/liquid-glass'
import { RangeSlider } from '@/components/liquid-glass/controls/RangeSlider'
import type { AlbumTrack, ThemeAccent } from '@/data/albums'
import { t, type AppLanguage } from '@/lib/i18n'
import { isNativeHost, postNative } from '@/lib/nativeBridge'

type RpmMode = '33' | '45' | '78'

type VinylViewProps = {
  lang: AppLanguage
  album: AlbumTrack
  playing: boolean
  onTogglePlay: () => void
  onOpen3D?: () => void
  onOpenGuide?: () => void
  accent: ThemeAccent
  showGrid: boolean
  darkMode?: boolean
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
  album,
  playing,
  onTogglePlay,
  onOpen3D,
  onOpenGuide,
  accent,
  showGrid,
  darkMode = false,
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
  const glowSpread = Math.round(28 + (subBass / 100) * 52)
  const glowAlpha = (0.20 + (amethystReverb / 100) * 0.44).toFixed(2)
  const rimAlpha = (0.28 + (stageWidth / 100) * 0.50).toFixed(2)

  return (
    <section className="relative flex min-h-0 flex-col gap-4 overflow-y-auto overflow-x-hidden px-6 pt-2 pb-6 min-[1180px]:px-8">
      {/* Rounded ambient wash: fades to the page white on every edge, no flat bands. */}
      {!darkMode && <div
        aria-hidden
        className="pointer-events-none absolute top-1/2 left-1/2 -z-10 h-[620px] w-[760px] -translate-x-1/2 -translate-y-1/2 rounded-full opacity-0 [animation:vinyl-ambient-in_900ms_ease-out_forwards]"
        style={{
          background: `radial-gradient(ellipse at center, ${accent.primaryAura} 0%, ${accent.secondaryAura} 34%, transparent 70%)`,
        }}
      />}
      {showGrid && <RefractionGrid className="absolute top-6 left-1/2 -z-10 -translate-x-1/2" />}

      {/* Top Row: Speed Mode Tabs + 3D Space & Disc Play Toggle */}
      <div className="relative z-20 flex shrink-0 flex-wrap items-center justify-between gap-x-5 gap-y-2.5">
        <div className="min-w-0 shrink overflow-hidden">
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
            <GlassButton
              size="md"
              material="clear"
              icon={<HugeiconsIcon icon={Album02Icon} />}
              iconPosition="start"
              onClick={onOpen3D}
            >
              {t(lang, '3D 专辑空间', '3D Album Room')}
            </GlassButton>
          )}
          <GlassButton
            size={narrow ? 'sm' : 'md'}
            material="tinted"
            className={accent.buttonBgClass}
            icon={<HugeiconsIcon icon={playing ? PauseIcon : PlayIcon} />}
            iconPosition="start"
            onClick={onTogglePlay}
          >
            {playing ? t(lang, '暂停晶盘', 'Pause Disc') : t(lang, '启动晶盘', 'Spin Disc')}
          </GlassButton>
        </div>
      </div>

      {/* Centered CLAibum Optical Disc Stage + Real-Time Acoustic Controls */}
      <div className="flex flex-1 items-center justify-center py-2">
        <div className="grid w-full max-w-[1040px] grid-cols-1 items-center gap-10 lg:grid-cols-[minmax(0,1.08fr)_minmax(0,0.92fr)]">
          {/* Left: Sleeve on left + translucent crystal disc emerging cleanly on the right (clickable to toggle play) */}
          <div className="relative isolate flex h-[292px] items-center justify-center min-[1180px]:h-[340px]">
            <div
              aria-hidden
              className="pointer-events-none absolute -inset-2 -z-10 rounded-[42px] opacity-60 transition-all duration-300 min-[1180px]:-inset-4 min-[1180px]:opacity-70"
              style={{
                background: `radial-gradient(circle at 50% 50%, ${accent.primaryAura} 0%, ${accent.secondaryAura} ${Math.round(18 + (stageWidth / 100) * 14)}%, transparent 42%)`,
              }}
            />

            <button
              type="button"
              onClick={onTogglePlay}
              aria-label={playing ? '暂停晶盘播放' : '启动晶盘播放'}
              title={playing ? '点击暂停播放' : '点击启动晶盘播放'}
              className="group relative flex cursor-pointer items-center rounded-[30px] text-left transition-transform duration-300 hover:scale-[1.015] active:scale-[0.99] outline-none focus-visible:ring-2 focus-visible:ring-violet-400"
            >
              {/* Front Frosted Translucent Sleeve */}
              <div className="relative z-10 size-[210px] overflow-hidden rounded-[30px] border border-white/[0.10] bg-white/[0.03] p-1 shadow-[0_16px_36px_rgba(0,0,0,0.30),inset_0_1px_0_rgba(255,255,255,0.20)] backdrop-blur-xl min-[1180px]:size-[256px] min-[1180px]:rounded-[32px] min-[1180px]:p-1.5 min-[1180px]:border-white/[0.14] min-[1180px]:shadow-[0_28px_64px_rgba(0,0,0,0.46),inset_0_1px_0_rgba(255,255,255,0.24)]">
                <div className="size-full overflow-hidden rounded-[26px] min-[1180px]:rounded-[26px]">
                  <AlbumArtwork kind={album.artworkKind} title={album.title} artworkUrl={album.artworkUrl} />
                </div>
                <div
                  aria-hidden
                  className="pointer-events-none absolute inset-0 rounded-[inherit]"
                  style={{
                    background:
                      'linear-gradient(155deg, rgba(255,255,255,0.22) 0%, rgba(255,255,255,0.03) 34%, transparent 65%)',
                  }}
                />
              </div>

              {/* Optical Crystal Disc emerging from the right side of the sleeve */}
              <div
                className="relative -ml-[86px] flex size-[202px] items-center justify-center rounded-full border border-white/35 transition-shadow duration-300 min-[1180px]:-ml-28 min-[1180px]:size-[246px] min-[1180px]:border-white/50"
                style={{
                  background:
                    'radial-gradient(circle at 38% 34%, rgba(255,255,255,0.68) 0%, rgba(196,181,253,0.30) 46%, rgba(56,189,248,0.24) 100%)',
                  boxShadow: `0 0 ${glowSpread}px rgba(139, 92, 246, ${glowAlpha})`,
                  animation: `spin ${spinSeconds} linear infinite`,
                  animationPlayState: playing ? 'running' : 'paused',
                }}
              >
                <div
                  aria-hidden
                  className="pointer-events-none absolute inset-3 rounded-full border"
                  style={{
                    borderColor: `rgba(255, 255, 255, ${rimAlpha})`,
                    background:
                      'linear-gradient(135deg, rgba(255,255,255,0.40) 0%, transparent 45%, rgba(165,243,252,0.40) 100%)',
                  }}
                />
                <div className="flex size-20 items-center justify-center rounded-full border border-white/55 bg-white/18">
                  <div className="size-8 rounded-full border border-white/60 bg-violet-400/50 shadow-[0_0_20px_rgba(237,233,254,0.9)]" />
                </div>
              </div>
            </button>
          </div>

          {/* Right: Clean GlassCard Readout + WebGL2 RangeSlider Tone Engine */}
          <div className="relative flex flex-col gap-5">
            <GlassCard className="flex items-center justify-between gap-4 p-5">
              <div className="min-w-0 flex-1">
                <div className="flex min-w-0 items-center gap-2.5">
                  <span className="truncate text-[16px] font-bold">{album.title}</span>
                  <span
                    className={`inline-flex shrink-0 items-center whitespace-nowrap rounded-full border border-white/20 px-2.5 py-0.5 text-[11px] font-semibold tracking-wide shadow-sm ${accent.badgeBgClass}`}
                  >
                    192kHz
                  </span>
                </div>
                <p className="mt-1 truncate text-[13px] opacity-65">
                  {album.artist} · {album.dynamicRange} · {album.bitrate}
                </p>
              </div>
              <div className="shrink-0 text-right">
                <span className="block text-[13px] font-semibold tabular-nums opacity-80">{rpm} RPM</span>
                <span className="block text-[11px] opacity-55">{rpmPresets[rpm].toneLabel}</span>
              </div>
            </GlassCard>

            <div className="flex flex-col gap-4 rounded-[26px] border border-white/10 bg-white/[0.04] p-5">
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

      <FeatureGuide
        lang={lang}
        title={t(lang, '什么是「黑胶晶盘与 3D 专辑空间」？', 'What is Vinyl Studio & 3D Room?')}
        summary={t(
          lang,
          '模拟 33 / 45 / 78 RPM 唱机转速与光学混响声场，并支持一键进入原生 3D 立体专辑空间。',
          'Simulates classic 33 / 45 / 78 RPM turntable dynamics, soundstage optics, and an interactive 3D Vinyl Room.',
        )}
        whatItIs={t(
          lang,
          '晶盘展台将当前专辑化为可点击控播的紫晶黑胶唱盘，通过转速预设与三段声场滑块塑造不同听感与光晕氛围。',
          'Vinyl Studio turns your active album into an interactive turntable with curated acoustic presets and a native 3D room viewer.',
        )}
        steps={
          lang === 'en'
            ? [
                'Choose 33 RPM (Warm), 45 RPM (Master), or 78 RPM (Archive) to load matched speed & tone presets.',
                'Click the spinning vinyl disc directly (or top-right Play button) to start or pause playback.',
                'Click "3D Vinyl Room" in the top-right to explore your album collection in interactive 3D space.',
              ]
            : [
                '在左上角切换 33 RPM 暖声 / 45 RPM 母带 / 78 RPM 典藏，自动应用对应音色与转速。',
                '直接点击左侧转动唱片（或右上角播放按钮）即可快速控播，拖动右侧滑块可实时微调声场与低频。',
                '点击右上角「3D 专辑空间」进入原生 3D 立体唱片室自由旋转查看专辑。',
              ]
        }
        tips={[
          t(lang, '点击唱片即可播放/暂停', 'Click Disc to Play/Pause'),
          t(lang, '调音参数自动保存', 'Auto-saved Presets'),
        ]}
        onOpenFullGuide={onOpenGuide}
      />
    </section>
  )
})
