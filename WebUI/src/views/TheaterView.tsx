import { HugeiconsIcon } from '@hugeicons/react'
import {
  MinimizeScreenIcon,
} from '@hugeicons/core-free-icons'
import { memo } from 'react'

import { SyncedLyrics } from '@/components/SyncedLyrics'
import type { LyricCue } from '@/lib/nativeBridge'
import { AlbumArtwork } from '@/components/CoverFlow'
import { RefractionGrid } from '@/components/RefractionGrid'
import {
  GlassButton,
} from '@/components/liquid-glass'
import type { AlbumTrack, ThemeAccent } from '@/data/albums'
import type { AdaptiveLayoutMode } from '@/lib/adaptive-layout'
import { t, type AppLanguage } from '@/lib/i18n'

type TheaterViewProps = {
  lang: AppLanguage
  darkMode: boolean
  album: AlbumTrack
  playing: boolean
  lyricIndex?: number
  cues: LyricCue[]
  position: number
  duration: number
  onSeek: (seconds: number) => void
  onTogglePlay: () => void
  onPrev: () => void
  onNext: () => void
  onExit: () => void
  onOpenGuide?: () => void
  accent: ThemeAccent
  showGrid: boolean
  layoutMode?: AdaptiveLayoutMode
  ultraMode?: boolean
}

export const TheaterView = memo(function TheaterView({
  lang,
  darkMode,
  album,
  lyricIndex = -1,
  cues, position, duration, playing, onSeek,
  onExit,
  onOpenGuide: _onOpenGuide,
  accent,
  showGrid,
  layoutMode = 'expanded',
  ultraMode = false,
}: TheaterViewProps) {
  const compact = layoutMode !== 'expanded'
  const minimal = layoutMode === 'minimum'
  const artworkSize = minimal ? 190 : compact ? 270 : 340
  return (
    <section className={`relative flex min-h-0 flex-1 flex-col overflow-hidden ${minimal ? 'pl-12 pr-6 pt-3 pb-2' : compact ? 'pl-10 pr-6 pt-5 pb-4' : 'px-12 pt-8 pb-6'}`}>
      {showGrid && <RefractionGrid className="absolute bottom-2 left-1/2 -z-10 -translate-x-1/2" />}

      {/* Top Exit Bar */}
      <div className="flex items-center justify-between pt-8">
        <div className="flex items-center gap-3">
          <img src="./crystal-logo.png" alt="CLAibum" className={`${minimal ? 'size-6' : 'size-8'} rounded-lg object-contain`} />
          <span className="text-[13px] font-semibold tracking-[0.16em] opacity-80">
            {minimal ? t(lang, '展厅', 'Theater') : t(lang, 'CLAibum 沉浸展厅', 'CLAibum Theater')}
          </span>
          <span
            className={`inline-flex shrink-0 items-center whitespace-nowrap rounded-full border border-white/20 px-2.5 py-0.5 text-[11px] font-semibold tracking-wide shadow-sm ${accent.badgeBgClass}`}
          >
            {ultraMode ? t(lang, '心灵仙境 · ULTRA', 'Wonderland · ULTRA') : 'Studio'}
          </span>
        </div>

        <div data-tour="tour-theater-exit" className="shrink-0">
          <GlassButton
            size={minimal ? 'md' : 'lg'}
            material="clear"
            className="shrink-0"
            icon={<HugeiconsIcon icon={MinimizeScreenIcon} />}
            iconPosition="start"
            onClick={onExit}
          >
            {minimal ? t(lang, '退出', 'Exit') : t(lang, '退出展厅', 'Exit Theater')}
          </GlassButton>
        </div>
      </div>

      {/* Center Stage: Giant Artwork + Live Lyrics & GlassCard Spec */}
      <div className="flex min-h-0 flex-1 items-center justify-center py-1">
      <div
        className="mx-auto grid w-full max-w-5xl items-center"
        style={{
          gridTemplateColumns: minimal ? '190px minmax(0,1fr)' : compact ? '270px minmax(0,1fr)' : '380px minmax(0,1fr)',
          gap: minimal ? 20 : compact ? 32 : 48,
        }}
      >
        <div className="relative flex min-w-0 justify-center">
          <div
            aria-hidden
            className="pointer-events-none absolute -inset-12 -z-10 rounded-full"
            style={{
              background: ultraMode
                ? 'radial-gradient(circle, rgba(34,211,238,0.34) 0%, rgba(167,139,250,0.26) 44%, transparent 72%)'
                : `radial-gradient(circle, ${album.glowRgba} 0%, ${accent.secondaryAura} 48%, transparent 72%)`,
              transform: ultraMode ? 'scale(calc(1 + var(--ultra-beat, 0) * 0.14))' : undefined,
            }}
          />
          <div
            className={`overflow-hidden border ${
              ultraMode ? 'ultra-prism-ring' : ''
            } ${
              darkMode
                ? 'border-white/30 shadow-[0_32px_90px_rgba(0,0,0,0.75)]'
                : 'border-white/80 shadow-[0_24px_64px_rgba(15,23,42,0.22)]'
            }`}
            style={{ width: artworkSize, height: artworkSize, borderRadius: minimal ? 22 : 34 }}
          >
            <AlbumArtwork kind={album.artworkKind} title={album.title} artworkUrl={album.artworkUrl} />
          </div>
        </div>

        <div className={`flex min-w-0 flex-col ${minimal ? 'gap-2' : compact ? 'gap-4' : 'gap-6'}`}>
          <div>
            <h2
              className={`${minimal ? 'text-[22px]' : compact ? 'text-[27px]' : 'text-[32px]'} font-bold tracking-tight ${
                darkMode ? 'text-white' : 'text-neutral-950 [text-shadow:0_1px_12px_rgba(255,255,255,0.65)]'
              }`}
            >
              {album.title}
            </h2>
            <p
              className={`mt-1 font-medium ${minimal ? 'text-[13px]' : 'text-[15px]'} ${
                darkMode ? 'opacity-65' : 'text-neutral-800/90 [text-shadow:0_1px_10px_rgba(255,255,255,0.55)]'
              }`}
            >
              {[album.artist, album.album].filter(Boolean).join(' · ')}
            </p>
          </div>

          <SyncedLyrics key={album.id} cues={cues} position={position} duration={duration}
            playing={playing} pageIndex={lyricIndex} lang={lang} darkMode={darkMode} compact={compact} onSeek={onSeek} />
        </div>
      </div>
      </div>

    </section>
  )
})
