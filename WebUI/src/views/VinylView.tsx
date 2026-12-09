import { HugeiconsIcon } from '@hugeicons/react'
import { PauseIcon, PlayIcon } from '@hugeicons/core-free-icons'
import { memo, useEffect, useState } from 'react'

import { AlbumArtwork } from '@/components/CoverFlow'
import { RefractionGrid } from '@/components/RefractionGrid'
import { GlassBadge, GlassButton, GlassCard, GlassTabs } from '@/components/liquid-glass'
import { RangeSlider } from '@/components/liquid-glass/controls/RangeSlider'
import type { AlbumTrack, ThemeAccent } from '@/data/albums'

type RpmMode = '33' | '45' | '78'

const RPM_OPTIONS = [
  { value: '33', label: '33 RPM 暖声' },
  { value: '45', label: '45 RPM 母带' },
  { value: '78', label: '78 RPM 典藏' },
] as const

type VinylViewProps = {
  album: AlbumTrack
  playing: boolean
  onTogglePlay: () => void
  accent: ThemeAccent
  showGrid: boolean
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
  album,
  playing,
  onTogglePlay,
  accent,
  showGrid,
}: VinylViewProps) {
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
  }, [rpm, stageWidth, amethystReverb, subBass])

  const spinSeconds = rpm === '33' ? '14s' : rpm === '45' ? '9s' : '5.5s'
  const glowSpread = Math.round(30 + (subBass / 100) * 55)
  const glowAlpha = (0.22 + (amethystReverb / 100) * 0.48).toFixed(2)
  const rimAlpha = (0.28 + (stageWidth / 100) * 0.52).toFixed(2)

  return (
    <section className="relative flex min-h-0 flex-col justify-between gap-5 overflow-auto px-8 pt-2 pb-6">
      {showGrid && <RefractionGrid className="absolute top-6 left-1/2 -z-10 -translate-x-1/2" />}

      {/* Top Row: Speed Mode Tabs + Disc Play Toggle */}
      <div className="flex flex-wrap items-center justify-between gap-3">
        <GlassTabs<RpmMode>
          aria-label="晶盘转速模式"
          size="md"
          value={rpm}
          onValueChange={setRpm}
          options={RPM_OPTIONS}
        />

        <GlassButton
          size="md"
          material="tinted"
          className={accent.buttonBgClass}
          icon={<HugeiconsIcon icon={playing ? PauseIcon : PlayIcon} />}
          iconPosition="start"
          onClick={onTogglePlay}
        >
          {playing ? '暂停晶盘' : '启动晶盘'}
        </GlassButton>
      </div>

      {/* Main CRYSTAL Optical Disc Stage + Real-Time Acoustic Controls */}
      <div className="grid grid-cols-1 items-center gap-8 lg:grid-cols-[minmax(0,1.1fr)_minmax(0,0.9fr)]">
        {/* Left: CRYSTAL Logo-Inspired Translucent Sleeve + Spinning Optical Crystal Disc */}
        <div className="relative isolate flex h-[340px] items-center justify-center">
          <div
            aria-hidden
            className="pointer-events-none absolute inset-0 -z-10 rounded-[36px] transition-all duration-300"
            style={{
              background: `radial-gradient(circle at 46% 50%, ${accent.primaryAura}, ${accent.secondaryAura} ${Math.round(35 + (stageWidth / 100) * 30)}%, transparent 74%)`,
            }}
          />

          <div className="relative flex items-center">
            {/* Optical Crystal Disc (No cliché black vinyl grooves — luminous translucent prismatic crystal) */}
            <div
              className="relative -mr-32 flex size-[268px] items-center justify-center rounded-full border border-white/55 transition-shadow duration-300"
              style={{
                background:
                  'radial-gradient(circle at 38% 34%, rgba(255,255,255,0.72) 0%, rgba(196,181,253,0.34) 46%, rgba(56,189,248,0.28) 100%)',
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
                    'linear-gradient(135deg, rgba(255,255,255,0.42) 0%, transparent 45%, rgba(165,243,252,0.45) 100%)',
                }}
              />
              <div className="flex size-24 items-center justify-center rounded-full border border-white/55 bg-white/18">
                <div className="size-10 rounded-full border border-white/60 bg-violet-400/50 shadow-[0_0_20px_rgba(237,233,254,0.9)]" />
              </div>
            </div>

            {/* Front Frosted Translucent Sleeve (34px outer = 24px inner + 10px padding) */}
            <div className="relative z-10 -ml-16 size-[260px] overflow-hidden rounded-[34px] border border-white/35 bg-white/12 p-2.5 shadow-[0_28px_60px_rgba(0,0,0,0.55)] backdrop-blur-2xl">
              <div className="size-full overflow-hidden rounded-[24px]">
                <AlbumArtwork kind={album.artworkKind} title={album.title} artworkUrl={album.artworkUrl} />
              </div>
              <div
                aria-hidden
                className="pointer-events-none absolute inset-0 rounded-[inherit]"
                style={{
                  background:
                    'linear-gradient(155deg, rgba(255,255,255,0.28) 0%, rgba(255,255,255,0.03) 34%, transparent 65%)',
                }}
              />
            </div>
          </div>
        </div>

        {/* Right: GlassCard Readout + WebGL2 RangeSlider Tone Engine */}
        <div className="relative isolate flex flex-col gap-5 rounded-[28px] p-2">
          <div
            aria-hidden
            className="pointer-events-none absolute inset-0 -z-10 rounded-[28px]"
            style={{
              background: `radial-gradient(ellipse at 70% 28%, ${accent.primaryAura}, transparent 68%)`,
            }}
          />

          <GlassCard className="flex items-center justify-between gap-4 p-5">
            <div>
              <div className="flex items-center gap-2.5">
                <span className="text-[16px] font-bold">{album.title}</span>
                <GlassBadge className={accent.badgeBgClass}>192kHz</GlassBadge>
              </div>
              <p className="mt-1 text-[13px] opacity-65">
                {album.artist} · {album.dynamicRange} · {album.bitrate}
              </p>
            </div>
            <span className="text-[13px] font-semibold tabular-nums opacity-75">{rpm} RPM</span>
          </GlassCard>

          <div className="flex flex-col gap-4 rounded-[26px] border border-white/10 bg-white/[0.04] p-5">
            <RangeSlider
              label="声场宽度 (Soundstage)"
              value={stageWidth}
              onChange={setStageWidth}
              size="sm"
              color={accent.hex}
            />
            <RangeSlider
              label="紫晶光学混响 (Amethyst Reverb)"
              value={amethystReverb}
              onChange={setAmethystReverb}
              size="sm"
              color={accent.hex}
            />
            <RangeSlider
              label="低频下潜 (Sub-Bass Depth)"
              value={subBass}
              onChange={setSubBass}
              size="sm"
              color={accent.hex}
            />
          </div>
        </div>
      </div>
    </section>
  )
})
