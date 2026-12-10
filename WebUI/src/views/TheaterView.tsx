import { HugeiconsIcon } from '@hugeicons/react'
import {
  MinimizeScreenIcon,
} from '@hugeicons/core-free-icons'
import { memo, useEffect, useRef } from 'react'

import { AlbumArtwork } from '@/components/CoverFlow'
import { FeatureGuide } from '@/components/FeatureGuide'
import { RefractionGrid } from '@/components/RefractionGrid'
import {
  GlassButton,
  GlassCard,
} from '@/components/liquid-glass'
import type { AlbumTrack, ThemeAccent } from '@/data/albums'
import type { AdaptiveLayoutMode } from '@/lib/adaptive-layout'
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
  layoutMode?: AdaptiveLayoutMode
}

export const TheaterView = memo(function TheaterView({
  lang,
  album,
  lyricIndex = -1,
  onExit,
  onOpenGuide,
  accent,
  showGrid,
  layoutMode = 'expanded',
}: TheaterViewProps) {
  const compact = layoutMode !== 'expanded'
  const minimal = layoutMode === 'minimum'
  const artworkSize = minimal ? 190 : compact ? 270 : 340
  const activeLineRef = useRef<HTMLDivElement | null>(null)
  const lyricsRef = useRef<HTMLDivElement | null>(null)
  const resolvedIdx =
    lyricIndex >= 0 && lyricIndex < album.lyrics.length
      ? lyricIndex
      : Math.min(1, Math.max(0, album.lyrics.length - 1))

  useEffect(() => {
    const box = lyricsRef.current
    const line = activeLineRef.current
    if (!box || !line) return
    const half = box.clientHeight / 2
    box.style.paddingTop = `${half}px`
    box.style.paddingBottom = `${half}px`
    const frame = window.requestAnimationFrame(() => {
      const target = line.offsetTop - half + line.offsetHeight / 2
      box.scrollTo({ top: Math.max(0, target), behavior: 'smooth' })
    })
    return () => window.cancelAnimationFrame(frame)
  }, [resolvedIdx, album.id])

  useEffect(() => {
    const box = lyricsRef.current
    if (!box) return
    let timer: number | undefined
    const onWheel = () => {
      box.classList.add('is-user-scrolling')
      window.clearTimeout(timer)
      timer = window.setTimeout(() => box.classList.remove('is-user-scrolling'), 1400)
    }
    box.addEventListener('wheel', onWheel, { passive: true })
    return () => {
      box.removeEventListener('wheel', onWheel)
      window.clearTimeout(timer)
    }
  }, [])

  return (
    <section className={`relative flex min-h-0 flex-col overflow-hidden ${minimal ? 'pl-12 pr-6 pt-3 pb-2' : compact ? 'pl-10 pr-6 pt-5 pb-4' : 'px-12 pt-8 pb-6'}`}>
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
            Studio
          </span>
        </div>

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
            className="pointer-events-none absolute -inset-10 -z-10 rounded-full"
            style={{
              background: `radial-gradient(circle, ${album.glowRgba} 0%, ${accent.secondaryAura} 48%, transparent 72%)`,
            }}
          />
          <div
            className="overflow-hidden border border-white/30 shadow-[0_32px_90px_rgba(0,0,0,0.75)]"
            style={{ width: artworkSize, height: artworkSize, borderRadius: minimal ? 22 : 34 }}
          >
            <AlbumArtwork kind={album.artworkKind} title={album.title} artworkUrl={album.artworkUrl} />
          </div>
        </div>

        <div className={`flex min-w-0 flex-col ${minimal ? 'gap-2' : compact ? 'gap-4' : 'gap-6'}`}>
          <div>
            <h2 className={`${minimal ? 'text-[22px]' : compact ? 'text-[27px]' : 'text-[32px]'} font-bold tracking-tight`}>{album.title}</h2>
            <p className={`mt-1 opacity-65 ${minimal ? 'text-[13px]' : 'text-[15px]'}`}>
              {album.artist} · {album.album}（{album.year}）
            </p>
          </div>

          <div ref={lyricsRef}
            className={`lyrics-scroll relative flex flex-col overflow-y-auto rounded-[26px] border border-white/10 bg-white/[0.04]  ${minimal ? 'max-h-[240px] gap-2 px-3' : compact ? 'max-h-[250px] gap-2.5 px-4' : 'max-h-[260px] gap-3 px-5'}`}>
            {album.lyrics.map((item, idx) => {
              const active = idx === resolvedIdx
              return (
                <div
                  key={`${idx}-${item.time}`}
                  ref={active ? activeLineRef : undefined}
                  className={`flex items-baseline gap-4 transition-all duration-300 ${
                    active ? `${minimal ? 'text-[16px]' : 'text-[18px]'} font-semibold opacity-100` : `${minimal ? 'text-[13px]' : 'text-[15px]'} opacity-55`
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

          </div>
        </div>
      </div>
      </div>

      <div className={`flex items-center justify-end ${minimal ? 'hidden' : ''}`}>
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
