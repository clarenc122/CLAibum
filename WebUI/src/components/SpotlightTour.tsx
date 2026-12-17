import { memo, useCallback, useEffect, useLayoutEffect, useMemo, useState } from 'react'

import { t, type AppLanguage } from '@/lib/i18n'

export type TourScope = 'home' | 'library' | 'vinyl' | 'services' | 'theater'

export type SpotlightStep = {
  target: string
  title: string
  description: string
  preferredSide?: 'bottom' | 'top' | 'right' | 'left'
  radius?: number
  padding?: number
}

const STORAGE_PREFIX = 'claibum.tour.v1.done.'

export function isTourCompleted(scope: TourScope): boolean {
  try {
    return localStorage.getItem(`${STORAGE_PREFIX}${scope}`) === '1'
  } catch {
    return false
  }
}

export function markTourCompleted(scope: TourScope): void {
  try {
    localStorage.setItem(`${STORAGE_PREFIX}${scope}`, '1')
  } catch {
    // ignore storage errors
  }
}

export function resetAllTours(): void {
  try {
    const scopes: TourScope[] = ['home', 'library', 'vinyl', 'services', 'theater']
    for (const s of scopes) {
      localStorage.removeItem(`${STORAGE_PREFIX}${s}`)
    }
  } catch {
    // ignore storage errors
  }
}

export function getTourSteps(scope: TourScope, lang: AppLanguage): SpotlightStep[] {
  switch (scope) {
    case 'home':
      return [
        {
          target: 'tour-playlist',
          title: t(lang, '切换音源与歌单', 'Switch Playlists & Sources'),
          description: t(
            lang,
            '点击这里可在 QQ 音乐、网易云音乐、Apple Music 与本地无损曲库之间随时切换歌单。',
            'Click here anytime to switch between QQ Music, NetEase, Apple Music, and your local lossless library.',
          ),
          preferredSide: 'bottom',
          radius: 999,
          padding: 5,
        },
        {
          target: 'tour-search',
          title: t(lang, '智能搜索与语音点歌', 'Smart Search & Voice'),
          description: t(
            lang,
            '按 ⌘K 快速搜歌名、歌手或专辑，也可以点击右侧麦克风按钮直接说出想听的歌曲。',
            'Press ⌘K to search tracks, artists, or albums, or click the mic button to filter by voice.',
          ),
          preferredSide: 'bottom',
          radius: 999,
          padding: 6,
        },
        {
          target: 'tour-coverflow',
          title: t(lang, '3D 封面流与触控板手势', '3D Cover Flow & Trackpad'),
          description: t(
            lang,
            '在 Mac 触控板上双指左右滑动或按 ← / → 方向键即可丝滑切换专辑，点击任意封面立即播放。',
            'Swipe left or right with two fingers on your Mac trackpad (or press ← / →) to browse covers, and click any cover to play.',
          ),
          preferredSide: 'bottom',
          radius: 24,
          padding: 8,
        },
        {
          target: 'tour-play-actions',
          title: t(lang, '一键播放与母带详情', 'Play Track & Details'),
          description: t(
            lang,
            '点击「播放此曲」或按空格键即可控播；点击「详情」可查看母带格式、声场与歌单序号。',
            'Click Play Track (or press Space) to start playback, and open Details to inspect format and index info.',
          ),
          preferredSide: 'top',
          radius: 999,
          padding: 8,
        },
        {
          target: 'tour-3d-room',
          title: t(lang, '3D 液态玻璃空间 & 沉浸展厅', '3D Room & Immersive Theater'),
          description: t(
            lang,
            '进入 3D 专辑空间体验全透明液态玻璃声波共振可视化，或用双指张开 / ⌘⇧F 进入全屏沉浸展厅。',
            'Launch the 3D Room for the futuristic liquid-glass acoustic visualizer, or pinch out / press ⌘⇧F for Theater Mode.',
          ),
          preferredSide: 'right',
          radius: 16,
          padding: 6,
        },
        {
          target: 'tour-player-dock',
          title: t(lang, '液态玻璃底栏播控', 'Liquid Glass Player Dock'),
          description: t(
            lang,
            '随时拖动进度条精准跳转、点击喇叭图标一键静音或在音量区双指滚轮微调音量。完成后此引导将自动消失。',
            'Drag the seek bar to jump smoothly, click the speaker to mute, or scroll over volume. This guide disappears once finished.',
          ),
          preferredSide: 'top',
          radius: 30,
          padding: 6,
        },
      ]

    case 'library':
      return [
        {
          target: 'tour-lib-filters',
          title: t(lang, '按音质与收藏筛选', 'Filter by Quality & Collection'),
          description: t(
            lang,
            '使用顶部分类胶囊，在全部专辑、母带无损、最近收藏与高解析音质之间一键筛选。',
            'Use these tabs to filter your catalog across All Albums, Lossless, Recent, and Hi-Res tiers.',
          ),
          preferredSide: 'bottom',
          radius: 999,
          padding: 6,
        },
        {
          target: 'tour-lib-actions',
          title: t(lang, '导入本地音乐与切换视图', 'Import Local Audio & Views'),
          description: t(
            lang,
            '可随时导入电脑里的 FLAC / WAV / ALAC / MP3 文件，并自由切换正序倒序与卡片架/紧凑列表。',
            'Import local FLAC/WAV/ALAC/MP3 files anytime, toggle sort order, or switch between Grid and List layouts.',
          ),
          preferredSide: 'bottom',
          radius: 999,
          padding: 6,
        },
        {
          target: 'tour-lib-playall',
          title: t(lang, '一键播放全部曲库', 'Play Entire Collection'),
          description: t(
            lang,
            '点击即可按当前筛选结果顺序播放全部曲目，也可以直接点击下方任意专辑卡片单独点播。',
            'Start playing the filtered collection in sequence, or click any album card below directly.',
          ),
          preferredSide: 'bottom',
          radius: 999,
          padding: 6,
        },
      ]

    case 'vinyl':
      return [
        {
          target: 'tour-vinyl-rpm',
          title: t(lang, '切换黑胶转速调音预设', 'Turntable RPM Presets'),
          description: t(
            lang,
            '在 33 RPM 暖声、45 RPM 母带与 78 RPM 典藏之间切换，自动联动转速与声场光晕调音。',
            'Switch between 33 RPM Warm, 45 RPM Master, and 78 RPM Archive to load curated speed and tone profiles.',
          ),
          preferredSide: 'bottom',
          radius: 999,
          padding: 6,
        },
        {
          target: 'tour-vinyl-3d',
          title: t(lang, '进入 3D 液态玻璃空间', 'Enter 3D Liquid Glass Room'),
          description: t(
            lang,
            '点击这里进入原生 3D 舞台，体验环形、星云、画廊、幕墙与沉浸 5 种空间布局及全透明声波共振盘。',
            'Open the native 3D stage with 5 interactive spatial layouts and the transparent liquid-glass resonator.',
          ),
          preferredSide: 'bottom',
          radius: 999,
          padding: 6,
        },
        {
          target: 'tour-vinyl-sliders',
          title: t(lang, '声场与紫晶混响微调', 'Acoustic & Reverb Sliders'),
          description: t(
            lang,
            '拖动滑块实时调节声场宽度、紫晶光学混响与低频下潜，参数会自动保存；点击左侧晶盘即可控播。',
            'Fine-tune Soundstage Width, Amethyst Reverb, and Sub-Bass Depth live; click the spinning disc to play or pause.',
          ),
          preferredSide: 'left',
          radius: 26,
          padding: 6,
        },
      ]

    case 'services':
      return [
        {
          target: 'tour-svc-cards',
          title: t(lang, '连接多平台音乐服务', 'Connect Music Platforms'),
          description: t(
            lang,
            '点击「立即接入」登录 QQ 音乐、网易云音乐或 Apple Music，打开右上角开关即可自动同步个人歌单。',
            'Click Connect to sign in to QQ Music, NetEase, or Apple Music, and toggle Auto-Sync to keep playlists fresh.',
          ),
          preferredSide: 'bottom',
          radius: 30,
          padding: 6,
        },
        {
          target: 'tour-svc-accordions',
          title: t(lang, '解码优先级与离线缓存说明', 'Decoding & Caching Strategy'),
          description: t(
            lang,
            '展开这里可查看无损直读优先级、WebGL2 色彩联动与封面预加载机制，所有登录会话均仅保存在本机。',
            'Expand to inspect lossless decoding priority, WebGL2 color sync, and local-only session privacy.',
          ),
          preferredSide: 'top',
          radius: 26,
          padding: 6,
        },
      ]

    case 'theater':
      return [
        {
          target: 'tour-theater-lyrics',
          title: t(lang, '实时高亮滚动歌词', 'Live Synced Lyrics'),
          description: t(
            lang,
            '歌词会随播放进度自动居中高亮滚动，在触控板上双指左右滑即可直接切上一首或下一首。',
            'Lyrics scroll and highlight smoothly with playback. Swipe left or right with two fingers to switch tracks.',
          ),
          preferredSide: 'left',
          radius: 26,
          padding: 6,
        },
        {
          target: 'tour-theater-exit',
          title: t(lang, '随时退出沉浸展厅', 'Exit Theater Anytime'),
          description: t(
            lang,
            '点击这里、按 ESC / ⌘⇧F 或在触控板上双指捏合即可返回主工作台。',
            'Click here, press ESC / ⌘⇧F, or pinch in on your trackpad to return to the main studio.',
          ),
          preferredSide: 'bottom',
          radius: 999,
          padding: 6,
        },
      ]
  }
}

type RectBox = { top: number; left: number; width: number; height: number }

type SpotlightTourProps = {
  scope: TourScope
  lang: AppLanguage
  darkMode: boolean
  accentHex: string
  onFinish: () => void
}

export const SpotlightTour = memo(function SpotlightTour({
  scope,
  lang,
  darkMode,
  accentHex,
  onFinish,
}: SpotlightTourProps) {
  const steps = useMemo(() => getTourSteps(scope, lang), [scope, lang])
  const [stepIdx, setStepIdx] = useState(0)
  const [targetRect, setTargetRect] = useState<RectBox | null>(null)
  const [viewport, setViewport] = useState(() => ({
    w: typeof window !== 'undefined' ? window.innerWidth : 1280,
    h: typeof window !== 'undefined' ? window.innerHeight : 800,
  }))

  const activeStep = steps[Math.min(stepIdx, steps.length - 1)]
  const targetAttr = activeStep?.target ?? ''
  const targetPad = activeStep?.padding ?? 6

  const completeAndClose = useCallback(() => {
    markTourCompleted(scope)
    onFinish()
  }, [scope, onFinish])

  // Reset step index if scope changes
  useEffect(() => {
    setStepIdx(0)
  }, [scope])

  // Measure target element rect on step change, resize, or scroll (shallow-compared to prevent render loops)
  const measureTarget = useCallback(() => {
    if (!targetAttr) return
    const el = document.querySelector(`[data-tour="${targetAttr}"]`) as HTMLElement | null
    if (!el) {
      setTargetRect((prev) => (prev === null ? prev : null))
      return
    }
    const r = el.getBoundingClientRect()
    if (r.width < 2 || r.height < 2) {
      setTargetRect((prev) => (prev === null ? prev : null))
      return
    }
    const next: RectBox = {
      top: Math.round(Math.max(4, r.top - targetPad)),
      left: Math.round(Math.max(4, r.left - targetPad)),
      width: Math.round(r.width + targetPad * 2),
      height: Math.round(r.height + targetPad * 2),
    }
    setTargetRect((prev) =>
      prev &&
      prev.top === next.top &&
      prev.left === next.left &&
      prev.width === next.width &&
      prev.height === next.height
        ? prev
        : next,
    )
    const w = window.innerWidth
    const h = window.innerHeight
    setViewport((prev) => (prev.w === w && prev.h === h ? prev : { w, h }))
  }, [targetAttr, targetPad])

  useLayoutEffect(() => {
    measureTarget()
    const raf = window.requestAnimationFrame(measureTarget)
    const timer = window.setTimeout(measureTarget, 180)
    window.addEventListener('resize', measureTarget)
    window.addEventListener('scroll', measureTarget, true)
    return () => {
      window.cancelAnimationFrame(raf)
      window.clearTimeout(timer)
      window.removeEventListener('resize', measureTarget)
      window.removeEventListener('scroll', measureTarget, true)
    }
  }, [measureTarget])

  // Keyboard navigation: ESC to skip, Right/Enter for next, Left for back
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.preventDefault()
        e.stopPropagation()
        completeAndClose()
      } else if (e.key === 'ArrowRight' || e.key === 'Enter') {
        e.preventDefault()
        e.stopPropagation()
        if (stepIdx >= steps.length - 1) completeAndClose()
        else setStepIdx((i) => i + 1)
      } else if (e.key === 'ArrowLeft') {
        e.preventDefault()
        e.stopPropagation()
        setStepIdx((i) => Math.max(0, i - 1))
      }
    }
    window.addEventListener('keydown', onKey, true)
    return () => window.removeEventListener('keydown', onKey, true)
  }, [stepIdx, steps.length, completeAndClose])

  if (!activeStep) return null

  // Compute smart non-clipping popover card position anchored near the highlighted target
  const cardWidth = Math.min(364, viewport.w - 32)
  const estCardHeight = 205
  const gap = 14
  const margin = 16

  let cardTop = Math.max(margin, (viewport.h - estCardHeight) / 2)
  let cardLeft = Math.max(margin, (viewport.w - cardWidth) / 2)

  if (targetRect) {
    const pref = activeStep.preferredSide ?? 'bottom'
    const spaceBelow = viewport.h - (targetRect.top + targetRect.height) - margin
    const spaceAbove = targetRect.top - margin
    const spaceRight = viewport.w - (targetRect.left + targetRect.width) - margin
    const spaceLeft = targetRect.left - margin

    const centerX = targetRect.left + targetRect.width / 2 - cardWidth / 2
    const centerY = targetRect.top + targetRect.height / 2 - estCardHeight / 2

    if (pref === 'right' && spaceRight >= cardWidth + gap) {
      cardLeft = targetRect.left + targetRect.width + gap
      cardTop = Math.min(viewport.h - estCardHeight - margin, Math.max(margin, centerY))
    } else if (pref === 'left' && spaceLeft >= cardWidth + gap) {
      cardLeft = targetRect.left - cardWidth - gap
      cardTop = Math.min(viewport.h - estCardHeight - margin, Math.max(margin, centerY))
    } else if (pref === 'top' && spaceAbove >= estCardHeight + gap) {
      cardTop = targetRect.top - estCardHeight - gap
      cardLeft = Math.min(viewport.w - cardWidth - margin, Math.max(margin, centerX))
    } else if (spaceBelow >= estCardHeight + gap) {
      cardTop = targetRect.top + targetRect.height + gap
      cardLeft = Math.min(viewport.w - cardWidth - margin, Math.max(margin, centerX))
    } else if (spaceAbove >= estCardHeight + gap) {
      cardTop = targetRect.top - estCardHeight - gap
      cardLeft = Math.min(viewport.w - cardWidth - margin, Math.max(margin, centerX))
    } else {
      // Fallback: place below or above whichever has more room, clamped inside viewport
      cardTop =
        spaceBelow >= spaceAbove
          ? Math.min(viewport.h - estCardHeight - margin, targetRect.top + targetRect.height + gap)
          : Math.max(margin, targetRect.top - estCardHeight - gap)
      cardLeft = Math.min(viewport.w - cardWidth - margin, Math.max(margin, centerX))
    }
  }

  const isLast = stepIdx >= steps.length - 1
  const highlightRadius = activeStep.radius ?? 16

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-label={activeStep.title}
      className="fixed inset-0 z-[120] select-none"
    >
      {/* Clickable dimmed backdrop to dismiss tour */}
      <div
        aria-hidden
        onClick={completeAndClose}
        className="fixed inset-0 cursor-pointer"
        style={{
          backgroundColor: targetRect
            ? 'transparent'
            : darkMode
              ? 'rgba(6, 8, 16, 0.58)'
              : 'rgba(15, 23, 42, 0.28)',
        }}
      />

      {/* Spotlight Cutout + Glowing Highlight Ring around the target button */}
      {targetRect && (
        <div
          aria-hidden
          className="pointer-events-none fixed transition-all duration-300 ease-[cubic-bezier(0.22,1,0.36,1)]"
          style={{
            top: targetRect.top,
            left: targetRect.left,
            width: targetRect.width,
            height: targetRect.height,
            borderRadius: highlightRadius,
            border: '2px solid #0a84ff',
            boxShadow: darkMode
              ? '0 0 0 9999px rgba(6, 8, 16, 0.58), 0 0 0 3px rgba(10, 132, 255, 0.28), 0 0 24px rgba(10, 132, 255, 0.45)'
              : '0 0 0 9999px rgba(15, 23, 42, 0.28), 0 0 0 3px rgba(10, 132, 255, 0.26), 0 0 24px rgba(10, 132, 255, 0.35)',
          }}
        />
      )}

      {/* Floating Coachmark Card (Apple / macOS style matching user's reference) */}
      <div
        style={{
          top: cardTop,
          left: cardLeft,
          width: cardWidth,
        }}
        className={`fixed z-[121] rounded-[20px] border p-5 backdrop-blur-2xl transition-all duration-300 ease-[cubic-bezier(0.22,1,0.36,1)] ${
          darkMode
            ? 'border-white/14 bg-[#22252e]/94 text-white shadow-[0_24px_64px_rgba(0,0,0,0.62)]'
            : 'border-black/10 bg-white/95 text-neutral-900 shadow-[0_24px_60px_rgba(15,23,42,0.22)]'
        }`}
      >
        {/* Top Row: Title + Skip pill */}
        <div className="flex items-start justify-between gap-3">
          <h3 className="text-[15.5px] font-bold tracking-tight leading-snug">
            {activeStep.title}
          </h3>
          <button
            type="button"
            onClick={completeAndClose}
            className={`shrink-0 cursor-pointer rounded-full px-3 py-1 text-[12px] font-medium transition-colors outline-none ${
              darkMode
                ? 'bg-white/12 text-white/80 hover:bg-white/20 hover:text-white'
                : 'bg-black/7 text-neutral-600 hover:bg-black/12 hover:text-neutral-900'
            }`}
          >
            {t(lang, '跳过', 'Skip')}
          </button>
        </div>

        {/* Description */}
        <p className="mt-2.5 text-[13px] leading-relaxed opacity-80">
          {activeStep.description}
        </p>

        {/* Progress Dots + Counter */}
        <div className="mt-4 flex items-center justify-between gap-3">
          <div className="flex items-center gap-1.5">
            {steps.map((_, idx) => {
              const active = idx === stepIdx
              return (
                <button
                  key={idx}
                  type="button"
                  aria-label={`${idx + 1} / ${steps.length}`}
                  onClick={() => setStepIdx(idx)}
                  style={
                    active
                      ? { backgroundColor: '#0a84ff' }
                      : undefined
                  }
                  className={`h-1.5 cursor-pointer rounded-full transition-all duration-200 ${
                    active
                      ? 'w-5'
                      : darkMode
                        ? 'w-1.5 bg-white/25 hover:bg-white/45'
                        : 'w-1.5 bg-black/20 hover:bg-black/35'
                  }`}
                />
              )
            })}
          </div>
          <span className="text-[12px] font-medium tabular-nums opacity-55">
            {stepIdx + 1} / {steps.length}
          </span>
        </div>

        {/* Action Row: Back (optional) + Next / Done */}
        <div className="mt-3.5 flex items-center justify-end gap-2">
          {stepIdx > 0 && (
            <button
              type="button"
              onClick={() => setStepIdx((i) => Math.max(0, i - 1))}
              className={`cursor-pointer rounded-full px-3.5 py-1.5 text-[12.5px] font-medium transition-colors outline-none ${
                darkMode
                  ? 'bg-white/10 text-white/85 hover:bg-white/18'
                  : 'bg-black/7 text-neutral-700 hover:bg-black/12'
              }`}
            >
              {t(lang, '上一步', 'Back')}
            </button>
          )}
          <button
            type="button"
            onClick={() => {
              if (isLast) completeAndClose()
              else setStepIdx((i) => i + 1)
            }}
            style={{
              backgroundColor: isLast ? accentHex : '#0a84ff',
            }}
            className="cursor-pointer rounded-full px-4.5 py-1.5 text-[13px] font-semibold text-white shadow-[0_6px_18px_rgba(10,132,255,0.35)] transition-transform duration-150 hover:brightness-110 active:scale-[0.97] outline-none"
          >
            {isLast ? t(lang, '完成', 'Done') : t(lang, '下一步', 'Next')}
          </button>
        </div>
      </div>
    </div>
  )
})
