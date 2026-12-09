import { HugeiconsIcon } from '@hugeicons/react'
import {
  MinimizeScreenIcon,
  NextIcon,
  PauseIcon,
  PlayIcon,
  PreviousIcon,
} from '@hugeicons/core-free-icons'
import { memo, useEffect, useRef } from 'react'

import { AlbumArtwork } from '@/components/CoverFlow'
import { FeatureGuide } from '@/components/FeatureGuide'
import { RefractionGrid } from '@/components/RefractionGrid'
import {
  GlassButton,
  GlassButtonGroup,
  GlassButtonGroupItem,
  GlassCard,
} from '@/components/liquid-glass'
import type { AlbumTrack, ThemeAccent } from '@/data/albums'
import { t, type AppLanguage } from '@/lib/i18n'

type TheaterViewProps = {
  lang: AppLanguage
  album: AlbumTrack
  playing: boolean
  lyricIndex?: number
  onTogglePlay: () => void
  onPrev: () => void
  onNext: () => void
  onExit: () => void
  onOpenGuide?: () => void
  accent: ThemeAccent
  showGrid: boolean
}

export const TheaterView = memo(function TheaterView({
  lang,
  album,
  playing,
  lyricIndex = -1,
  onTogglePlay,
  onPrev,
  onNext,
  onExit,
  onOpenGuide,
  accent,
  showGrid,
}: TheaterViewProps) {
  const activeLineRef = useRef<HTMLDivElement | null>(null)
  const resolvedIdx =
    lyricIndex >= 0 && lyricIndex < album.lyrics.length
      ? lyricIndex
      : Math.min(1, Math.max(0, album.lyrics.length - 1))

  useEffect(() => {
    activeLineRef.current?.scrollIntoView({ block: 'nearest', behavior: 'smooth' })
  }, [resolvedIdx, album.id])

  return (
    <section className="relative flex min-h-0 flex-col justify-between overflow-hidden px-12 pt-8 pb-6">
      {showGrid && <RefractionGrid className="absolute bottom-2 left-1/2 -z-10 -translate-x-1/2" />}

      {/* Top Exit Bar */}
      <div className="flex items-center justify-between">
        <div className="flex items-center gap-3">
          <img src="./crystal-logo.png" alt="CLAibum" className="size-8 rounded-lg object-contain" />
          <span className="text-[13px] font-semibold tracking-[0.16em] opacity-80">
            {t(lang, 'CLAibum 沉浸展厅', 'CLAibum Theater')}
          </span>
          <span
            className={`inline-flex shrink-0 items-center whitespace-nowrap rounded-full border border-white/20 px-2.5 py-0.5 text-[11px] font-semibold tracking-wide shadow-sm ${accent.badgeBgClass}`}
          >
            Studio
          </span>
        </div>

        <GlassButton
          size="lg"
          material="clear"
          icon={<HugeiconsIcon icon={MinimizeScreenIcon} />}
          iconPosition="start"
          onClick={onExit}
        >
          {t(lang, '退出展厅', 'Exit Theater')}
        </GlassButton>
      </div>

      {/* Center Stage: Giant Artwork + Live Lyrics & GlassCard Spec */}
      <div className="mx-auto grid w-full max-w-5xl grid-cols-1 items-center gap-12 lg:grid-cols-[380px_minmax(0,1fr)]">
        <div className="relative flex justify-center">
          <div
            aria-hidden
            className="pointer-events-none absolute -inset-10 -z-10 rounded-full"
            style={{
              background: `radial-gradient(circle, ${album.glowRgba} 0%, ${accent.secondaryAura} 48%, transparent 72%)`,
            }}
          />
          <div className="size-[340px] overflow-hidden rounded-[34px] border border-white/30 shadow-[0_32px_90px_rgba(0,0,0,0.75)]">
            <AlbumArtwork kind={album.artworkKind} title={album.title} artworkUrl={album.artworkUrl} />
          </div>
        </div>

        <div className="flex flex-col gap-6">
          <div>
            <h2 className="text-[32px] font-bold tracking-tight">{album.title}</h2>
            <p className="mt-1 text-[15px] opacity-65">
              {album.artist} · {album.album}（{album.year}）
            </p>
          </div>

          <div className="flex max-h-[260px] flex-col gap-3 overflow-y-auto rounded-[26px] border border-white/10 bg-white/[0.04] p-5">
            {album.lyrics.map((item, idx) => {
              const active = idx === resolvedIdx
              return (
                <div
                  key={`${idx}-${item.time}`}
                  ref={active ? activeLineRef : undefined}
                  className={`flex items-baseline gap-4 transition-all duration-300 ${
                    active ? 'text-[18px] font-semibold opacity-100' : 'text-[15px] opacity-55'
                  }`}
                >
                  <span className="w-10 shrink-0 text-[12px] tabular-nums opacity-60">{item.time}</span>
                  <span>{item.line}</span>
                </div>
              )
            })}
          </div>

          <div className="flex flex-wrap items-center justify-between gap-4">
            <GlassCard className="px-4 py-2.5 text-[12px] font-medium">
              {album.format} · {album.bitrate} · {album.dynamicRange}
            </GlassCard>

            <GlassButtonGroup size="lg" material="clear" aria-label="展厅播控">
              <GlassButtonGroupItem aria-label="上一首" className="px-0" onClick={onPrev}>
                <HugeiconsIcon icon={PreviousIcon} />
              </GlassButtonGroupItem>
              <GlassButtonGroupItem aria-label={playing ? '暂停' : '播放'} className="px-0" onClick={onTogglePlay}>
                <HugeiconsIcon icon={playing ? PauseIcon : PlayIcon} />
              </GlassButtonGroupItem>
              <GlassButtonGroupItem aria-label="下一首" className="px-0" onClick={onNext}>
                <HugeiconsIcon icon={NextIcon} />
              </GlassButtonGroupItem>
            </GlassButtonGroup>
          </div>
        </div>
      </div>

      <div className="flex items-center justify-end">
        <FeatureGuide
          lang={lang}
          variant="popover"
          buttonLabel={t(lang, '展厅小教程', 'Theater Guide')}
          triggerClassName="h-9 px-3.5 text-[12.5px]"
          title={t(lang, '什么是「沉浸展厅」？', 'What is Theater Mode?')}
          summary={t(lang, '全屏纯净聆听空间。', 'Fullscreen distraction-free listening stage.')}
          whatItIs={t(
            lang,
            '沉浸展厅隐藏侧边栏与浏览器式控件，专注呈现超大专辑封面、实时高亮歌词与极简播放控制。',
            'Theater Mode clears navigation chrome to focus on oversized artwork, auto-scrolling lyrics, and clean transport controls.',
          )}
          steps={
            lang === 'en'
              ? [
                  'Follow highlighted lines on the right panel; lyrics scroll smoothly in sync with the track.',
                  'Use bottom transport buttons (or Space / ← / → keys) to pause or switch songs.',
                  'Click "Exit Theater" at top-right or press ESC / ⌘⇧F to return.',
                ]
              : [
                  '右侧歌词列表会自动随播放进度高亮滚动。',
                  '使用右下角播控组（或空格 / ← / → 方向键）即可切歌与暂停。',
                  '点击右上角「退出展厅」或按 ESC / ⌘⇧F 可随时返回主窗口。',
                ]
          }
          tips={['⌘⇧F', 'ESC', 'Space', '← / →']}
          onOpenFullGuide={onOpenGuide}
        />
      </div>
    </section>
  )
})
