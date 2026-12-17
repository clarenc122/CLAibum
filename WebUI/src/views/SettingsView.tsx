import { HugeiconsIcon } from '@hugeicons/react'
import {
  ArrowReloadHorizontalIcon,
  Delete02Icon,
  InformationCircleIcon,
  PlayIcon,
  SparklesIcon,
} from '@hugeicons/core-free-icons'
import { memo, useCallback, useEffect, useMemo, useRef, useState, type PointerEvent as ReactPointerEvent, type ReactNode } from 'react'

import type { ParticleStyle } from '@/components/AmbientParticles'
import { SeasonalMiniPreview } from '@/components/SeasonalOverlay'
import { RefractionGrid } from '@/components/RefractionGrid'
import {
  SEASONAL_EDITIONS,
  type SeasonalAutoSwitchMode,
  type SeasonalEditionId,
  type SeasonalOwnershipMap,
  type SeasonalSceneDensity,
  type UnlockableSeasonId,
  type WinterSceneElements,
} from '@/lib/seasonal'
import { GlassButton, GlassTabs } from '@/components/liquid-glass'
import { RangeSlider } from '@/components/liquid-glass/controls/RangeSlider'
import { Switch } from '@/components/liquid-glass/controls/Switch'
import {
  GlassDialog,
  GlassDialogClose,
  GlassDialogContent,
  GlassDialogDescription,
  GlassDialogFooter,
  GlassDialogTitle,
  GlassDialogTrigger,
} from '@/components/liquid-glass/glass-dialog'
import { GlassSelect } from '@/components/liquid-glass/glass-select'
import { toast } from '@/components/liquid-glass/glass-toast'
import { THEME_ACCENTS, type ThemeAccent, type ThemeAccentKey } from '@/data/albums'
import { t, type AppLanguage } from '@/lib/i18n'
import {
  DEFAULT_GLASS_CONFIG,
  GLASS_STYLE_PRESETS,
  type GlassMaterialConfig,
  type GlassStylePresetId,
} from '@/lib/glass-theme'
import { updateAdaptivePreferences, useAdaptiveLayout, type SidebarPreference } from '@/lib/adaptive-layout'
import { postNative, type IslandDisplays, type IslandMode, type IslandStyle, type NativeAudioDevice, type NativeUpdateState } from '@/lib/nativeBridge'

export type CoverSpacingMode = 'compact' | 'medium' | 'wide'
export type CoverTiltMode = 'subtle' | 'classic' | 'dramatic'
export type UiScaleMode = 'compact' | 'standard' | 'large'
export type StartupPageKey = 'home' | 'library' | 'vinyl' | 'services'
export type DefaultHomeViewMode = 'coverflow' | 'grid'
export type UpdateChannel = 'stable' | 'beta'
export type BgPresetId = 'none' | 'custom' | 'nebula' | 'aurora' | 'sakura' | 'obsidian' | 'sunset'
export type Vinyl3DStyleId = 'arcane' | 'cyber' | 'sakura' | 'solar' | 'emerald' | 'classic' | 'custom'
export type Vinyl3DFormId = 'vinyl' | 'armillary' | 'lotus' | 'prism' | 'vortex' | 'chrono'
export type Vinyl3DParticleFormId = 'stardust' | 'galaxy' | 'flow' | 'cosmos' | 'supernova' | 'vortex' | 'aurora'
export type Vinyl3DSpectrumStyleId = 'bars' | 'wave' | 'orbs' | 'off'
export type IgnitionModeId = 'odyssey' | 'full' | 'lite' | 'logoOnly' | 'direct'
export type IgnitionSpeedId = 'fast' | 'standard' | 'cinematic'
export type IgnitionThemeId = 'orbital' | 'amethyst' | 'sakura' | 'solar' | 'emerald'
export type IgnitionStyleId = 'grandOdyssey' | 'orbital' | 'liquidGlass' | 'acousticWave' | 'eclipseHalo'
export type LegacyPerfMode = 'auto' | 'simplified' | 'full'

export type SettingsCategoryId =
  | 'studio'
  | 'appearance'
  | 'layout'
  | 'island'
  | 'audio'
  | 'trackpad'
  | 'general'
  | 'storage'
  | 'updates'
  | 'legal'

const LANGUAGE_OPTIONS = [
  { value: 'zh', label: '中文' },
  { value: 'en', label: 'English' },
] as const

const ACCENT_ORDER: ThemeAccentKey[] = ['violet', 'sapphire', 'aurora', 'rose', 'amber', 'emerald']

type LegalDocument = {
  id: string
  title: string
  summary: string
  updatedAt: string
  paragraphs: string[]
}

function buildLegalDocuments(lang: AppLanguage, appVersion: string): LegalDocument[] {
  return [
    {
      id: 'disclaimer',
      title: t(lang, '免责声明', 'Disclaimer'),
      summary: t(
        lang,
        '第三方平台播放、开源软件担保与版权归属说明',
        'Third-party playback, open-source warranty & copyright ownership',
      ),
      updatedAt: '2026-12-09',
      paragraphs:
        lang === 'en'
          ? [
              '1. CLAibum is an open-source desktop audio player and spatial visualization app (MIT License). It does not bundle, host, or distribute any copyrighted third-party music or artwork.',
              '2. When connecting third-party music platforms (such as QQ Music, NetEase Cloud Music, or Apple Music), all streams, playlists, lyrics, and artwork are retrieved directly under your own signed-in session; copyrights remain with their respective rights holders.',
              '3. Do not use CLAibum to bypass regional restrictions, membership gates, DRM protections, or perform bulk scraping/redistribution. Users bear sole responsibility for complying with each platform’s Terms of Service.',
              '4. Provided "AS-IS" without warranty of any kind, express or implied, including merchantability or fitness for a particular purpose.',
            ]
          : [
              '1. CLAibum 为开源桌面音频播放与视觉体验工具（遵循 MIT 开源协议），不内置、不托管、亦不分发任何受版权保护的第三方商业音频或专辑封面资源。',
              '2. 当你连接或登录第三方音乐平台（如 QQ 音乐、网易云音乐、Apple Music）时，所有音频流、歌单数据、歌词及封面图像均由你本人授权并直接从对应官方平台读取，相关版权与使用条款归原平台及权利人所有。',
              '3. 请勿使用本软件突破第三方平台的地域限制、会员鉴权、数字版权保护（DRM）或从事批量抓取与商业再分发行为；因违反第三方平台服务条款导致的账号限制或法律风险由使用者自行承担。',
              '4. 本软件按“现状”（AS-IS）提供，不作任何明示或默示的适销性、特定用途适用性担保；在任何情况下，开发者不对因使用或无法使用本软件而导致的直接或间接损失承担责任。',
            ],
    },
    {
      id: 'terms',
      title: t(lang, '用户协议', 'Terms of Service'),
      summary: t(
        lang,
        '使用范围、账号安全与本地资料管理约定',
        'Permitted use, session safety & local library governance',
      ),
      updatedAt: '2026-12-09',
      paragraphs:
        lang === 'en'
          ? [
              '1. Scope of Use: By using CLAibum, you agree to comply with applicable local laws and use the application solely for personal study, research, and lawful music listening.',
              '2. Account & Media Responsibility: You are responsible for safeguarding your platform credentials and verifying lawful ownership/access to any imported local audio files.',
              '3. Open-Source Rights: You may inspect, modify, and redistribute the source code under the MIT License and NOTICE file, provided copyright notices and disclaimers remain intact.',
              '4. Updates & Changes: Maintainers may update playback integrations and release channels as platform specifications evolve.',
            ]
          : [
              '1. 适用范围：使用 CLAibum 即表示你同意遵守本协议及所在国家/地区适用的法律法规，仅将本软件用于个人学习、研究与合法的日常音乐欣赏。',
              '2. 账号与内容规范：你应妥善保管个人平台登录凭证与本地音频文件；对于通过本地导入或外部网页登录获取的内容，你保证自己拥有合法的访问与播放权限。',
              '3. 开源许可权利：你可以在遵守 MIT 开源协议及 NOTICE 声明的前提下自由查看、修改和分发源代码，但须保留原作者版权声明与免责条款。',
              '4. 功能变更与终止：开源维护者有权根据技术演进或平台兼容性调整功能实现与更新通道，并在新版发布说明中予以标注。',
            ],
    },
    {
      id: 'privacy',
      title: t(lang, '隐私政策', 'Privacy Policy'),
      summary: t(
        lang,
        '本机优先、零遥测数据收集、语音与会话隔离机制',
        'Local-first design, zero telemetry & sandboxed storage',
      ),
      updatedAt: '2026-12-09',
      paragraphs:
        lang === 'en'
          ? [
              '1. Zero Telemetry: CLAibum runs no analytics servers and never collects, tracks, or uploads listening history, local file paths, playlists, or personal identities.',
              '2. Isolated Sessions: Music service sign-ins live strictly inside isolated local macOS WKWebsiteDataStore sandboxes on your Mac and can be cleared anytime.',
              '3. Voice Search Privacy: Voice queries invoke Apple’s on-device Speech recognizer where supported, solely to populate search filters locally without external recording uploads.',
              '4. Clearable Local Cache: Artwork caches and preferences stay inside your local Caches and UserDefaults directories and can be wiped here with one click.',
            ]
          : [
              '1. 零遥测、零云端上传：CLAibum 不设任何用户行为统计服务器，不会收集、分析或上传你的收听历史、本地文件路径、歌单列表或个人身份信息。',
              '2. 平台会话隔离：各音乐平台的登录态仅通过独立隔离的沙盒容器（macOS WKWebsiteDataStore）安全保存在你本机的系统应用支持目录内，可随时在“音乐服务”中一键清除。',
              '3. 语音搜索隐私：语音搜索功能优先调用 macOS 本地语音识别（on-device Speech），音频数据仅用于实时检索关键词，不作长期录音保存或上传第三方服务器。',
              '4. 缓存与偏好清理：专辑封面缓存与播放偏好仅存储在本地沙盒与系统 Caches/UserDefaults 中，你可随时在本页面一键清空缓存或恢复默认设置。',
            ],
    },
    {
      id: 'version-license',
      title: t(lang, '版本说明与开源许可', 'Version & Open Source'),
      summary: `CLAibum v${appVersion} · MIT License`,
      updatedAt: '2026-12-09',
      paragraphs:
        lang === 'en'
          ? [
              `Current Version: CLAibum v${appVersion} (macOS Apple Silicon / Universal)`,
              'Release Highlights: Cosmic orbital sunrise splash with ESC skip, multi-platform playlist sync (QQ Music / NetEase / Apple Music), futuristic liquid-glass 3D acoustic room, Mac trackpad & CoreAudio integration, and Apple-style customizable Settings.',
              'Open Source Licenses: Core project released under the MIT License; liquid glass refraction shaders adapted from bilalgursen/liquid-glass (MIT); icons by Hugeicons Free.',
            ]
          : [
              `当前版本：CLAibum v${appVersion}（macOS Apple Silicon / Universal）`,
              '更新亮点：全透明液态玻璃 3D 声波共振空间、Mac 触控板双指手势与 CoreAudio 热插拔适配、苹果系统设置风格自定义中心、宇宙地球日出开屏动画及多平台歌单同步。',
              '开源许可：本项目主体基于 MIT License 开源发布；UI 液态玻璃折射层参考 bilalgursen/liquid-glass（MIT），图标采用 Hugeicons 免费图标集。完整版权声明请参阅仓库根目录 README.md 与 NOTICE.md。',
            ],
    },
  ]
}

// Apple System Settings–style colorful rounded-square icon badges
function AppleBadgeIcon({
  category,
  size = 'sm',
}: {
  category: SettingsCategoryId
  size?: 'sm' | 'lg'
}) {
  const dim = size === 'lg' ? 'size-8 rounded-[9px]' : 'size-[22px] rounded-[6px]'
  const svgDim = size === 'lg' ? 'size-4.5' : 'size-3.5'

  const meta: Record<SettingsCategoryId, { bg: string; glyph: ReactNode }> = {
    studio: {
      bg: 'from-fuchsia-500 via-violet-500 to-cyan-500',
      glyph: (
        <svg viewBox="0 0 20 20" fill="none" className={svgDim} aria-hidden>
          <path
            d="M10 2.6 11.7 7.4 16.5 9.1 11.7 10.8 10 15.6 8.3 10.8 3.5 9.1 8.3 7.4 10 2.6Z"
            fill="currentColor"
          />
          <circle cx="15.4" cy="4.4" r="1.1" fill="currentColor" />
        </svg>
      ),
    },
    appearance: {
      bg: 'from-violet-500 to-indigo-600',
      glyph: (
        <svg viewBox="0 0 20 20" fill="none" className={svgDim} aria-hidden>
          <circle cx="10" cy="10" r="6.2" stroke="currentColor" strokeWidth="1.7" />
          <path d="M10 3.8a6.2 6.2 0 0 1 0 12.4V3.8Z" fill="currentColor" />
        </svg>
      ),
    },
    layout: {
      bg: 'from-sky-400 to-blue-600',
      glyph: (
        <svg viewBox="0 0 20 20" fill="none" className={svgDim} aria-hidden>
          <rect x="2.5" y="3.5" width="15" height="13" rx="2.5" stroke="currentColor" strokeWidth="1.6" />
          <path d="M7.5 3.5v13" stroke="currentColor" strokeWidth="1.6" />
        </svg>
      ),
    },
    island: {
      bg: 'from-indigo-400 to-violet-700',
      glyph: (
        <svg viewBox="0 0 20 20" fill="none" className={svgDim} aria-hidden>
          <rect x="2" y="3.5" width="16" height="11.5" rx="2.5" stroke="currentColor" strokeWidth="1.5" />
          <path d="M7 4h6v1.6c0 1-.6 1.5-1.5 1.5h-3C7.6 7.1 7 6.6 7 5.6z" fill="currentColor" />
          <path d="M7 17.4h6" stroke="currentColor" strokeWidth="1.4" strokeLinecap="round"/>
        </svg>
      ),
    },
    audio: {
      bg: 'from-rose-500 to-pink-600',
      glyph: (
        <svg viewBox="0 0 20 20" fill="none" className={svgDim} aria-hidden>
          <path
            d="M4.5 8.2v3.6h2.7l3.6 3V5.2l-3.6 3H4.5Z"
            fill="currentColor"
          />
          <path
            d="M13.3 7.6a3.4 3.4 0 0 1 0 4.8M15.3 5.7a6 6 0 0 1 0 8.6"
            stroke="currentColor"
            strokeWidth="1.6"
            strokeLinecap="round"
          />
        </svg>
      ),
    },
    trackpad: {
      bg: 'from-teal-400 to-cyan-600',
      glyph: (
        <svg viewBox="0 0 20 20" fill="none" className={svgDim} aria-hidden>
          <rect x="2.5" y="4" width="15" height="12" rx="2.5" stroke="currentColor" strokeWidth="1.6" />
          <path d="M2.5 12.6h15M10 12.6V16" stroke="currentColor" strokeWidth="1.4" />
        </svg>
      ),
    },
    general: {
      bg: 'from-zinc-400 to-zinc-600',
      glyph: (
        <svg viewBox="0 0 20 20" fill="none" className={svgDim} aria-hidden>
          <circle cx="10" cy="10" r="2.7" stroke="currentColor" strokeWidth="1.6" />
          <path
            d="M10 3v1.8M10 15.2V17M3 10h1.8M15.2 10H17M5.05 5.05l1.27 1.27M13.68 13.68l1.27 1.27M14.95 5.05l-1.27 1.27M6.32 13.68l-1.27 1.27"
            stroke="currentColor"
            strokeWidth="1.6"
            strokeLinecap="round"
          />
        </svg>
      ),
    },
    storage: {
      bg: 'from-amber-400 to-orange-600',
      glyph: (
        <svg viewBox="0 0 20 20" fill="none" className={svgDim} aria-hidden>
          <rect x="3" y="4.5" width="14" height="4.5" rx="1.6" stroke="currentColor" strokeWidth="1.6" />
          <rect x="3" y="11" width="14" height="4.5" rx="1.6" stroke="currentColor" strokeWidth="1.6" />
          <circle cx="14" cy="6.75" r="0.9" fill="currentColor" />
          <circle cx="14" cy="13.25" r="0.9" fill="currentColor" />
        </svg>
      ),
    },
    updates: {
      bg: 'from-emerald-400 to-green-600',
      glyph: (
        <svg viewBox="0 0 20 20" fill="none" className={svgDim} aria-hidden>
          <path
            d="M15.5 10a5.5 5.5 0 1 1-1.35-3.62M15.5 4.2v2.8h-2.8"
            stroke="currentColor"
            strokeWidth="1.7"
            strokeLinecap="round"
            strokeLinejoin="round"
          />
        </svg>
      ),
    },
    legal: {
      bg: 'from-blue-500 to-indigo-600',
      glyph: (
        <svg viewBox="0 0 20 20" fill="none" className={svgDim} aria-hidden>
          <path
            d="M10 3.2 4.5 5.5v4.3c0 3.55 2.34 6.26 5.5 7.2 3.16-.94 5.5-3.65 5.5-7.2V5.5L10 3.2Z"
            stroke="currentColor"
            strokeWidth="1.6"
            strokeLinejoin="round"
          />
        </svg>
      ),
    },
  }

  return (
    <span
      className={`inline-flex shrink-0 items-center justify-center bg-gradient-to-b text-white shadow-[0_1px_2px_rgba(0,0,0,0.28),inset_0_1px_0.5px_rgba(255,255,255,0.35)] ${dim} ${meta[category].bg}`}
    >
      {meta[category].glyph}
    </span>
  )
}

function AppleGroup({
  title,
  footer,
  action,
  darkMode,
  children,
}: {
  title?: string
  footer?: string
  action?: ReactNode
  darkMode: boolean
  children: ReactNode
}) {
  return (
    <div className="flex flex-col">
      {(title || action) && (
        <div className="mb-1.5 flex items-center justify-between gap-3 px-3">
          {title ? (
            <h3 className={`text-[12px] font-semibold tracking-wide ${darkMode ? 'opacity-55' : 'text-neutral-700'}`}>{title}</h3>
          ) : (
            <span />
          )}
          {action}
        </div>
      )}
      <div
        className={`rounded-[16px] border px-4 py-1 ${
          darkMode
            ? 'border-white/[0.09] bg-white/[0.04]'
            : 'border-slate-900/[0.08] bg-white/90 shadow-[0_1px_4px_rgba(15,23,42,0.06)]'
        }`}
      >
        <div className={`divide-y ${darkMode ? 'divide-white/[0.065]' : 'divide-slate-900/[0.07]'}`}>
          {children}
        </div>
      </div>
      {footer && <p className={`mt-1.5 px-3 text-[11.5px] leading-relaxed ${darkMode ? 'opacity-48' : 'text-neutral-600'}`}>{footer}</p>}
    </div>
  )
}

function AppleRow({
  title,
  description,
  children,
}: {
  title: string
  description?: string
  children: ReactNode
}) {
  return (
    <div className="flex items-center justify-between gap-4 py-2.5 min-h-[44px]">
      <div className="min-w-0 flex-1">
        <p className="text-[13.5px] font-medium leading-snug">{title}</p>
        {description && (
          <p className="mt-0.5 text-[11.5px] leading-snug opacity-72 dark:opacity-55">{description}</p>
        )}
      </div>
      <div className="shrink-0">{children}</div>
    </div>
  )
}

function NotchGlassSettings({ lang, displays, accent }: {
  lang: AppLanguage
  displays: IslandDisplays
  accent: string
}) {
  const { glassEnabled, glassHeight } = displays
  const start = 100 - glassHeight
  return (
    <div className="flex items-center gap-4 py-3">
      <div aria-hidden className="relative h-[76px] w-[104px] shrink-0 overflow-hidden rounded-[10px] shadow-sm"
        style={{ background: 'radial-gradient(ellipse at 88% 105%, #76cff8, transparent 50%), linear-gradient(150deg,#d6e2ff 4%,#65b2e1 37%,#343ece 59%,#161853 81%)' }}>
        <div className="absolute inset-x-3 top-0 h-[55px] rounded-b-[10px]"
          style={{
            background: glassEnabled
              ? `linear-gradient(180deg, black ${start}%, rgba(0,0,0,0.75) ${start + glassHeight * 0.45}%, rgba(0,0,0,0.08))`
              : 'black',
            boxShadow: glassEnabled ? 'inset 0 -1px 0 #c7edff, inset 0 -4px 6px -3px #c2aaff' : undefined,
          }}>
          <span className="absolute left-2 top-[11px] size-4 rounded-[4px] bg-gradient-to-br from-violet-300 to-indigo-700" />
          <span className="absolute left-[30px] top-[13px] h-[4px] w-9 rounded-full bg-white/90" />
          <span className="absolute left-[30px] top-[21px] h-[3px] w-5 rounded-full bg-white/45" />
          <span className="absolute inset-x-2 top-[32px] h-[2px] rounded-full bg-white/25">
            <span className="block h-full w-1/3 rounded-full bg-white" />
          </span>
        </div>
      </div>
      <div className="min-w-0 flex-1 space-y-2">
        <div className="[&>div]:w-full [&>div]:justify-between">
          <Switch name="notchGlass" size="sm" labelSide="left" color={accent}
            label={t(lang, '刘海底部液态玻璃', 'Liquid Glass at the bottom')}
            description={t(lang, '展开时顶部保持纯黑，底部渐变为透明玻璃。', 'The expanded notch fades from solid black to clear glass.')}
            checked={glassEnabled} onChange={glassEnabled => postNative({ type: 'configureIsland', glassEnabled })} />
        </div>
        {glassEnabled && (
          <RangeSlider size="sm" name="notchGlassHeight" color={accent} min={15} max={45} step={5}
            label={t(lang, '玻璃高度', 'Glass height') + ' · ' + glassHeight + '%'} showValue={false}
            value={glassHeight} onChange={glassHeight => postNative({ type: 'configureIsland', glassHeight })} />
        )}
      </div>
    </div>
  )
}

function AppearancePreviewCard({
  mode,
  label,
  selected,
  accentHex,
  darkMode,
  onClick,
}: {
  mode: 'light' | 'dark' | 'system'
  label: string
  selected: boolean
  accentHex: string
  darkMode: boolean
  onClick: () => void
}) {
  return (
    <button
      type="button"
      onClick={onClick}
      className="group flex flex-col items-center gap-1.5 outline-none cursor-pointer"
    >
      <div
        style={
          selected
            ? {
                boxShadow: `0 0 0 2.5px ${accentHex}`,
              }
            : undefined
        }
        className={`relative h-[56px] w-[86px] overflow-hidden rounded-[10px] border transition-transform duration-150 group-hover:scale-[1.03] ${
          darkMode ? 'border-white/15' : 'border-black/12'
        }`}
      >
        {mode === 'light' && (
          <div className="flex h-full w-full flex-col bg-gradient-to-br from-[#eef2ff] via-[#f8fafc] to-[#e0e7ff] p-1.5">
            <div className="flex gap-1">
              <span className="size-1.5 rounded-full bg-[#ff5f57]" />
              <span className="size-1.5 rounded-full bg-[#febc2e]" />
              <span className="size-1.5 rounded-full bg-[#28c840]" />
            </div>
            <div className="mt-1.5 flex flex-1 gap-1.5">
              <div className="w-5 rounded bg-black/8" />
              <div className="flex-1 rounded bg-white shadow-xs" />
            </div>
          </div>
        )}
        {mode === 'dark' && (
          <div className="flex h-full w-full flex-col bg-gradient-to-br from-[#13152a] via-[#0c0e1c] to-[#1e1b4b] p-1.5">
            <div className="flex gap-1">
              <span className="size-1.5 rounded-full bg-[#ff5f57]" />
              <span className="size-1.5 rounded-full bg-[#febc2e]" />
              <span className="size-1.5 rounded-full bg-[#28c840]" />
            </div>
            <div className="mt-1.5 flex flex-1 gap-1.5">
              <div className="w-5 rounded bg-white/10" />
              <div className="flex-1 rounded bg-white/14" />
            </div>
          </div>
        )}
        {mode === 'system' && (
          <div className="relative flex h-full w-full overflow-hidden">
            <div className="flex h-full w-1/2 flex-col bg-gradient-to-br from-[#eef2ff] to-[#e2e8f0] p-1.5">
              <div className="flex gap-1">
                <span className="size-1.5 rounded-full bg-[#ff5f57]" />
                <span className="size-1.5 rounded-full bg-[#febc2e]" />
              </div>
              <div className="mt-1.5 flex-1 rounded-l bg-white/95" />
            </div>
            <div className="flex h-full w-1/2 flex-col bg-gradient-to-br from-[#13152a] to-[#0b0d17] p-1.5">
              <div className="h-1.5" />
              <div className="mt-1.5 flex-1 rounded-r bg-white/14" />
            </div>
          </div>
        )}
      </div>
      <span
        className={`text-[11.5px] font-medium transition-opacity ${
          selected ? 'opacity-100' : 'opacity-60 group-hover:opacity-90'
        }`}
      >
        {label}
      </span>
    </button>
  )
}

function ShortcutKeycap({ keys, darkMode }: { keys: string; darkMode: boolean }) {
  return (
    <kbd
      className={`inline-flex items-center rounded-[7px] border px-2 py-0.5 font-mono text-[11.5px] font-medium ${
        darkMode
          ? 'border-white/14 bg-white/[0.07] text-white/90'
          : 'border-black/12 bg-black/[0.04] text-neutral-800'
      }`}
    >
      {keys}
    </kbd>
  )
}

export type SettingsViewProps = {
  lang: AppLanguage
  initialCategory?: SettingsCategoryId
  onLanguageChange: (lang: AppLanguage) => void
  darkMode: boolean
  onDarkModeChange: (v: boolean) => void
  appearanceMode: 'system' | 'light' | 'dark'
  onAppearanceModeChange: (mode: 'system' | 'light' | 'dark') => void
  showGrid: boolean
  onShowGridChange: (v: boolean) => void
  themeAccentKey: ThemeAccentKey
  onThemeAccentChange: (k: ThemeAccentKey) => void
  glassConfig: GlassMaterialConfig
  onGlassConfigChange: (patch: Partial<GlassMaterialConfig>) => void
  auraIntensity: number
  onAuraIntensityChange: (pct: number) => void
  uiScale: UiScaleMode
  onUiScaleChange: (scale: UiScaleMode) => void
  coverSpacing: CoverSpacingMode
  onCoverSpacingChange: (spacing: CoverSpacingMode) => void
  coverTilt: CoverTiltMode
  onCoverTiltChange: (tilt: CoverTiltMode) => void
  defaultHomeView: DefaultHomeViewMode
  onDefaultHomeViewChange: (mode: DefaultHomeViewMode) => void
  startupPage: StartupPageKey
  onStartupPageChange: (page: StartupPageKey) => void
  audioDevices: NativeAudioDevice[]
  selectedAudioDevice: string
  onOutputDeviceChange: (deviceId: string) => void
  onRefreshAudioDevices: () => void
  crossfade: number
  onCrossfadeChange: (sec: number) => void
  skipInterval: number
  onSkipIntervalChange: (sec: number) => void
  autoPauseOnDisconnect: boolean
  onAutoPauseOnDisconnectChange: (v: boolean) => void
  autoPauseOnSleep: boolean
  onAutoPauseOnSleepChange: (v: boolean) => void
  islandDisplays: IslandDisplays
  showIsland: boolean
  onShowIslandChange: (value: boolean) => void
  showMenuBarStatus: boolean
  onShowMenuBarStatusChange: (v: boolean) => void
  trackpadSwipeEnabled: boolean
  onTrackpadSwipeEnabledChange: (v: boolean) => void
  swipeSensitivity: number
  onSwipeSensitivityChange: (v: number) => void
  invertSwipeDirection: boolean
  onInvertSwipeDirectionChange: (v: boolean) => void
  pinchToTheater: boolean
  onPinchToTheaterChange: (v: boolean) => void
  exclusiveMode: boolean
  onExclusiveModeChange: (v: boolean) => void
  dynamicAura: boolean
  onDynamicAuraChange: (v: boolean) => void
  preloadLossless: boolean
  onPreloadLosslessChange: (v: boolean) => void
  onClearCache: () => void
  cacheLabel?: string
  cacheCount?: number
  ignitionEnabled: boolean
  onIgnitionEnabledChange: (v: boolean) => void
  ignitionSound: boolean
  onIgnitionSoundChange: (v: boolean) => void
  onReplayIgnition: () => void
  hasCustomBg: boolean
  bgPreset: BgPresetId
  bgBlur: number
  bgDim: number
  onPickBgImage: () => void
  onClearBgImage: () => void
  onBgPresetChange: (preset: BgPresetId) => void
  onBgBlurChange: (px: number) => void
  onBgDimChange: (pct: number) => void
  particleStyle: ParticleStyle
  particleDensity: number
  particleSpeed: number
  particleAudioReactive: boolean
  onParticleStyleChange: (style: ParticleStyle) => void
  onParticleDensityChange: (pct: number) => void
  onParticleSpeedChange: (spd: number) => void
  onParticleAudioReactiveChange: (v: boolean) => void
  seasonalEdition: SeasonalEditionId
  seasonalOwnership: SeasonalOwnershipMap
  seasonalAutoSwitch: SeasonalAutoSwitchMode
  seasonalDensity: number
  seasonalSpeed: number
  seasonalAccumulation: number
  seasonalSceneEnabled: boolean
  seasonalSceneDensity: SeasonalSceneDensity
  winterSceneElements: WinterSceneElements
  seasonalPreviewEdition: UnlockableSeasonId | null
  seasonalPreviewSeconds: number | null
  onSeasonalEditionChange: (edition: SeasonalEditionId) => void
  onPreviewSeasonalEdition: (edition: UnlockableSeasonId) => void
  onStopSeasonalPreview: () => void
  onSeasonalAutoSwitchChange: (mode: SeasonalAutoSwitchMode) => void
  onSeasonalDensityChange: (pct: number) => void
  onSeasonalSpeedChange: (spd: number) => void
  onSeasonalAccumulationChange: (pct: number) => void
  onSeasonalSceneEnabledChange: (enabled: boolean) => void
  onSeasonalSceneDensityChange: (density: SeasonalSceneDensity) => void
  onToggleWinterElement: (key: keyof WinterSceneElements) => void
  onResetSeasonalSettings: () => void
  vinyl3DStyle: Vinyl3DStyleId
  vinyl3DForm: Vinyl3DFormId
  vinyl3DParticleForm: Vinyl3DParticleFormId
  vinyl3DSpectrumStyle: Vinyl3DSpectrumStyleId
  vinyl3DRingCount: number
  vinyl3DShardCount: number
  vinyl3DCustomPrimary: string
  vinyl3DCustomSecondary: string
  vinyl3DCustomAccent: string
  vinyl3DScale: number
  vinyl3DSpinSpeed: number
  vinyl3DParticles: boolean
  vinyl3DShowRings: boolean
  vinyl3DGlow: number
  onVinyl3DStyleChange: (style: Vinyl3DStyleId) => void
  onVinyl3DFormChange: (form: Vinyl3DFormId) => void
  onVinyl3DParticleFormChange: (form: Vinyl3DParticleFormId) => void
  onVinyl3DSpectrumStyleChange: (spec: Vinyl3DSpectrumStyleId) => void
  onVinyl3DRingCountChange: (count: number) => void
  onVinyl3DShardCountChange: (count: number) => void
  onVinyl3DCustomPrimaryChange: (hex: string) => void
  onVinyl3DCustomSecondaryChange: (hex: string) => void
  onVinyl3DCustomAccentChange: (hex: string) => void
  onVinyl3DScaleChange: (scale: number) => void
  onVinyl3DSpinSpeedChange: (spd: number) => void
  onVinyl3DParticlesChange: (v: boolean) => void
  onVinyl3DShowRingsChange: (v: boolean) => void
  onVinyl3DGlowChange: (glow: number) => void
  onOpenVinyl3D?: () => void
  ignitionMode: IgnitionModeId
  ignitionSpeed: IgnitionSpeedId
  ignitionTheme: IgnitionThemeId
  ignitionStyle: IgnitionStyleId
  ignitionSpotlight: number
  ignitionParticles: number
  ignitionVolume: number
  onIgnitionModeChange: (mode: IgnitionModeId) => void
  onIgnitionSpeedChange: (spd: IgnitionSpeedId) => void
  onIgnitionThemeChange: (theme: IgnitionThemeId) => void
  onIgnitionStyleChange: (style: IgnitionStyleId) => void
  onIgnitionSpotlightChange: (pct: number) => void
  onIgnitionParticlesChange: (pct: number) => void
  onIgnitionVolumeChange: (pct: number) => void
  appVersion: string
  appBuild: string
  autoCheckUpdates: boolean
  onAutoCheckUpdatesChange: (v: boolean) => void
  updateChannel: UpdateChannel
  onUpdateChannelChange: (channel: UpdateChannel) => void
  lastUpdateCheck: string
  updateState: NativeUpdateState
  onCheckForUpdates: () => void
  onOpenExternalURL: (url: string) => void
  onInstallUpdate?: (downloadUrl: string, version?: string) => void
  legacyPerfMode: LegacyPerfMode
  legacyPerfActive: boolean
  macOSVersionLabel: string
  isLegacyMacOS: boolean
  onLegacyPerfModeChange: (mode: LegacyPerfMode) => void
  onRunLegacyPerfScript: () => void
  onResetSettings: () => void
  onReplayTours?: () => void
  onOpenGuide?: () => void
  accent: ThemeAccent
}

export const SettingsView = memo(function SettingsView({
  lang,
  initialCategory,
  onLanguageChange,
  darkMode,
  onDarkModeChange: _onDarkModeChange,
  appearanceMode,
  onAppearanceModeChange,
  showGrid,
  onShowGridChange,
  themeAccentKey,
  onThemeAccentChange,
  glassConfig,
  onGlassConfigChange,
  auraIntensity,
  onAuraIntensityChange,
  uiScale,
  onUiScaleChange,
  coverSpacing,
  onCoverSpacingChange,
  coverTilt,
  onCoverTiltChange,
  defaultHomeView,
  onDefaultHomeViewChange,
  startupPage,
  onStartupPageChange,
  audioDevices,
  selectedAudioDevice,
  onOutputDeviceChange,
  onRefreshAudioDevices,
  crossfade,
  onCrossfadeChange,
  skipInterval,
  onSkipIntervalChange,
  autoPauseOnDisconnect,
  onAutoPauseOnDisconnectChange,
  autoPauseOnSleep,
  onAutoPauseOnSleepChange,
  islandDisplays,
  showIsland,
  onShowIslandChange,
  showMenuBarStatus,
  onShowMenuBarStatusChange,
  trackpadSwipeEnabled,
  onTrackpadSwipeEnabledChange,
  swipeSensitivity,
  onSwipeSensitivityChange,
  invertSwipeDirection,
  onInvertSwipeDirectionChange,
  pinchToTheater,
  onPinchToTheaterChange,
  exclusiveMode,
  onExclusiveModeChange,
  dynamicAura,
  onDynamicAuraChange,
  preloadLossless,
  onPreloadLosslessChange,
  onClearCache,
  cacheLabel,
  cacheCount,
  ignitionEnabled,
  onIgnitionEnabledChange,
  ignitionSound,
  onIgnitionSoundChange,
  onReplayIgnition,
  hasCustomBg,
  bgPreset,
  bgBlur,
  bgDim,
  onPickBgImage,
  onClearBgImage,
  onBgPresetChange,
  onBgBlurChange,
  onBgDimChange,
  particleStyle,
  particleDensity,
  particleSpeed,
  particleAudioReactive,
  onParticleStyleChange,
  onParticleDensityChange,
  onParticleSpeedChange,
  onParticleAudioReactiveChange,
  seasonalEdition,
  seasonalOwnership,
  seasonalAutoSwitch,
  seasonalDensity,
  seasonalSpeed,
  seasonalAccumulation,
  seasonalSceneEnabled,
  seasonalSceneDensity,
  winterSceneElements,
  seasonalPreviewEdition,
  seasonalPreviewSeconds,
  onSeasonalEditionChange,
  onPreviewSeasonalEdition,
  onStopSeasonalPreview,
  onSeasonalAutoSwitchChange,
  onSeasonalDensityChange,
  onSeasonalSpeedChange,
  onSeasonalAccumulationChange,
  onSeasonalSceneEnabledChange,
  onSeasonalSceneDensityChange,
  onToggleWinterElement,
  onResetSeasonalSettings,
  vinyl3DStyle,
  vinyl3DForm,
  vinyl3DParticleForm,
  vinyl3DSpectrumStyle,
  vinyl3DRingCount,
  vinyl3DShardCount,
  vinyl3DCustomPrimary,
  vinyl3DCustomSecondary,
  vinyl3DCustomAccent,
  vinyl3DScale,
  vinyl3DSpinSpeed,
  vinyl3DParticles,
  vinyl3DShowRings,
  vinyl3DGlow,
  onVinyl3DStyleChange,
  onVinyl3DFormChange,
  onVinyl3DParticleFormChange,
  onVinyl3DSpectrumStyleChange,
  onVinyl3DRingCountChange,
  onVinyl3DShardCountChange,
  onVinyl3DCustomPrimaryChange,
  onVinyl3DCustomSecondaryChange,
  onVinyl3DCustomAccentChange,
  onVinyl3DScaleChange,
  onVinyl3DSpinSpeedChange,
  onVinyl3DParticlesChange,
  onVinyl3DShowRingsChange,
  onVinyl3DGlowChange,
  onOpenVinyl3D,
  ignitionMode,
  ignitionSpeed,
  ignitionTheme,
  ignitionStyle,
  ignitionSpotlight,
  ignitionParticles,
  ignitionVolume,
  onIgnitionModeChange,
  onIgnitionSpeedChange,
  onIgnitionThemeChange,
  onIgnitionStyleChange,
  onIgnitionSpotlightChange,
  onIgnitionParticlesChange,
  onIgnitionVolumeChange,
  appVersion,
  appBuild,
  autoCheckUpdates,
  onAutoCheckUpdatesChange,
  updateChannel,
  onUpdateChannelChange,
  lastUpdateCheck,
  updateState,
  onCheckForUpdates,
  onOpenExternalURL,
  onInstallUpdate,
  legacyPerfMode,
  legacyPerfActive,
  macOSVersionLabel,
  isLegacyMacOS,
  onLegacyPerfModeChange,
  onRunLegacyPerfScript,
  onResetSettings,
  onReplayTours,
  onOpenGuide,
  accent,
}: SettingsViewProps) {
  const [activeCategory, setActiveCategory] = useState<SettingsCategoryId>(initialCategory ?? 'studio')
  const [searchQuery, setSearchQuery] = useState('')
  const [miniPreviewOverride, setMiniPreviewOverride] = useState<SeasonalEditionId | null>(null)
  const adaptive = useAdaptiveLayout()
  const displayedMiniSeason: SeasonalEditionId =
    seasonalPreviewEdition ?? miniPreviewOverride ?? seasonalEdition

  useEffect(() => {
    if (initialCategory) setActiveCategory(initialCategory)
  }, [initialCategory])

  const categories = useMemo(
    () =>
      [
        {
          id: 'studio' as const,
          group: 0,
          label: t(lang, '个性工坊', 'Visual Studio'),
          subtitle: t(lang, '背景壁纸、粒子特效、3D 黑胶空间与开屏动画定制', 'Wallpaper, particle FX, 3D vinyl & splash studio'),
          keywords: '个性 工坊 自定义 背景 壁纸 图片 模糊 粒子 星尘 樱花 棱镜 极光 火花 3D 黑胶 魔法 赛博 开屏 动画 studio custom background wallpaper particle vinyl 3d splash ignition',
        },
        {
          id: 'appearance' as const,
          group: 0,
          label: t(lang, '外观与视觉', 'Appearance'),
          subtitle: t(lang, '主题模式、强调色、液态光晕与字号比例', 'Theme mode, accent color, liquid aura & scale'),
          keywords: '外观 深色 浅色 自动 主题 强调色 紫晶 钴蓝 极光 玫红 琥珀 翡翠 光晕 网格 字号 dark light theme accent color aura grid font scale',
        },
        {
          id: 'layout' as const,
          group: 0,
          label: t(lang, '布局与封面流', 'Layout & Flow'),
          subtitle: t(lang, '封面间距、景深倾斜角度、侧边栏与控件密度', 'Cover spacing, tilt angle, sidebar & control density'),
          keywords: '布局 封面流 间距 倾斜 侧边栏 紧凑 工具栏 动画 网格 layout coverflow spacing tilt sidebar compact toolbar animation grid',
        },
        {
          id: 'island' as const,
          group: 1,
          label: t(lang, '刘海与显示器', 'Notch & Displays'),
          subtitle: t(lang, '选择播放器出现的屏幕和外观', 'Choose where and how the player appears'),
          keywords: '刘海 灵动岛 显示器 外接 屏幕 主屏 播放器 胶囊 液态玻璃 渐变 反光 透明 notch island display monitor screen pill liquid glass reflection opacity',
        },
        {
          id: 'audio' as const,
          group: 1,
          label: t(lang, '音频与声场', 'Audio & Sound'),
          subtitle: t(lang, 'CoreAudio 输出、淡入过渡、耳机断连与菜单栏播控', 'CoreAudio routing, crossfade, auto-pause & menu bar'),
          keywords: '音频 声卡 输出 耳机 蓝牙 断开 暂停 休眠 淡入 快进 快退 菜单栏 独占 audio coreaudio device output headphone bluetooth sleep crossfade skip menubar exclusive',
        },
        {
          id: 'trackpad' as const,
          group: 1,
          label: t(lang, '触控板与快捷键', 'Trackpad & Keys'),
          subtitle: t(lang, 'Mac 双指横滑灵敏度、方向反转、捏合手势与快捷键', 'Two-finger swipe, sensitivity, pinch & shortcuts'),
          keywords: '触控板 手势 双指 滑动 灵敏度 反转 捏合 沉浸 快捷键 trackpad gesture swipe sensitivity invert pinch theater shortcut keyboard',
        },
        {
          id: 'general' as const,
          group: 2,
          label: t(lang, '通用与启动', 'General & Startup'),
          subtitle: t(lang, '语言、老机性能简化、启动页、开屏与重置', 'Language, legacy Mac perf, startup & reset'),
          keywords: '通用 语言 中文 英文 启动 页面 开屏 动画 音效 重置 恢复默认 老电脑 老机 性能 简化 特效 脚本 macOS 13 14 15 16 general language startup splash intro sound reset legacy performance simplify',
        },
        {
          id: 'storage' as const,
          group: 2,
          label: t(lang, '存储与缓存', 'Storage & Cache'),
          subtitle: t(lang, '高清封面本地磁盘缓存与预加载策略', 'Local artwork disk cache & preloading'),
          keywords: '存储 缓存 封面 清理 空间 预加载 storage cache artwork clear disk preload',
        },
        {
          id: 'updates' as const,
          group: 2,
          label: t(lang, '软件更新', 'Software Update'),
          subtitle: t(lang, '版本信息、自动检查更新与发布通道', 'Version info, automatic checks & release channel'),
          keywords: '更新 版本 通道 稳定 尝鲜 日志 update version channel stable beta release notes',
        },
        {
          id: 'legal' as const,
          group: 2,
          label: t(lang, '隐私与法律', 'Privacy & Legal'),
          subtitle: t(lang, '零遥测隐私承诺、用户协议与 MIT 开源许可', 'Zero-telemetry privacy, terms & MIT license'),
          keywords: '隐私 法律 协议 免责 开源 MIT privacy legal terms disclaimer license',
        },
      ] as const,
    [lang],
  )

  const trimmedQuery = searchQuery.trim().toLowerCase()
  const filteredCategories = useMemo(() => {
    if (!trimmedQuery) return categories
    return categories.filter(
      (c) =>
        c.label.toLowerCase().includes(trimmedQuery) ||
        c.subtitle.toLowerCase().includes(trimmedQuery) ||
        c.keywords.toLowerCase().includes(trimmedQuery),
    )
  }, [categories, trimmedQuery])

  const currentMeta =
    categories.find((c) => c.id === activeCategory) ?? categories[0]

  const fallbackDevices: NativeAudioDevice[] = useMemo(
    () => [{ value: '', label: t(lang, '跟随系统默认输出', 'System Default Output') }],
    [lang],
  )
  const deviceOptions = audioDevices.length > 0 ? audioDevices : fallbackDevices
  const activeDeviceLabel =
    deviceOptions.find((d) => d.value === selectedAudioDevice)?.label ??
    deviceOptions[0]?.label ??
    t(lang, '系统默认输出', 'System Default')

  const cacheSummary =
    cacheLabel ??
    (cacheCount !== undefined
      ? `${cacheCount} ${t(lang, '张高清封面', 'HD covers')}`
      : t(lang, '0 KB · 0 张高清封面', '0 KB · 0 covers'))

  const legalDocs = useMemo(
    () => buildLegalDocuments(lang, appVersion),
    [lang, appVersion],
  )

  const updateBadgeText =
    updateState.status === 'checking'
      ? t(lang, '检查中', 'Checking')
      : updateState.status === 'downloading'
        ? t(lang, `下载中 ${updateState.progress ?? 0}%`, `Downloading ${updateState.progress ?? 0}%`)
        : updateState.status === 'installing'
          ? t(lang, '安装重启中…', 'Installing…')
          : updateState.status === 'available'
            ? t(lang, `新版本 v${updateState.latestVersion ?? ''}`, `New v${updateState.latestVersion ?? ''}`)
            : updateState.status === 'error'
              ? t(lang, '检查失败', 'Check Failed')
              : t(lang, '已是最新', 'Up to Date')

  const updateBadgeClass =
    updateState.status === 'available' || updateState.status === 'downloading' || updateState.status === 'installing'
      ? 'bg-emerald-500/20 text-emerald-400 border-emerald-400/35'
      : updateState.status === 'error'
        ? 'bg-amber-500/20 text-amber-400 border-amber-400/35'
        : accent.badgeBgClass

  const isNarrow = adaptive.mode === 'minimum'

  const catNavRef = useRef<HTMLElement | null>(null)
  const [canScrollTabsLeft, setCanScrollTabsLeft] = useState(false)
  const [canScrollTabsRight, setCanScrollTabsRight] = useState(false)
  const [isDraggingTabs, setIsDraggingTabs] = useState(false)
  const tabDragRef = useRef({
    active: false,
    dragged: false,
    pointerId: -1,
    startX: 0,
    startScrollLeft: 0,
    lastX: 0,
    lastAt: 0,
    velocity: 0,
    suppressClickUntil: 0,
    inertiaRaf: 0,
  })

  const updateTabScrollEdges = useCallback(() => {
    const el = catNavRef.current
    if (!el || !isNarrow) {
      setCanScrollTabsLeft(false)
      setCanScrollTabsRight(false)
      return
    }
    setCanScrollTabsLeft(el.scrollLeft > 2)
    setCanScrollTabsRight(el.scrollLeft + el.clientWidth < el.scrollWidth - 2)
  }, [isNarrow])

  useEffect(() => {
    const el = catNavRef.current
    if (!isNarrow || !el) {
      setCanScrollTabsLeft(false)
      setCanScrollTabsRight(false)
      setIsDraggingTabs(false)
      postNative({ type: 'setHScrollHover', active: false })
      return
    }

    updateTabScrollEdges()
    const onScroll = () => updateTabScrollEdges()
    const onWheel = (e: WheelEvent) => {
      if (tabDragRef.current.inertiaRaf) {
        cancelAnimationFrame(tabDragRef.current.inertiaRaf)
        tabDragRef.current.inertiaRaf = 0
      }
      if (el.scrollWidth <= el.clientWidth + 1) return
      // Two-finger horizontal trackpad scroll: let native macOS inertia scroll smoothly.
      if (Math.abs(e.deltaX) > 0.5) {
        e.stopPropagation()
        return
      }
      // Single-axis vertical mouse wheel / vertical two-finger swipe over the bar: pan horizontally.
      if (Math.abs(e.deltaY) > 0.5) {
        el.scrollLeft += e.deltaY
        e.preventDefault()
        e.stopPropagation()
      }
    }

    el.addEventListener('scroll', onScroll, { passive: true })
    el.addEventListener('wheel', onWheel, { passive: false })

    let ro: ResizeObserver | null = null
    if (typeof ResizeObserver !== 'undefined') {
      ro = new ResizeObserver(() => updateTabScrollEdges())
      ro.observe(el)
    }

    return () => {
      el.removeEventListener('scroll', onScroll)
      el.removeEventListener('wheel', onWheel)
      ro?.disconnect()
      if (tabDragRef.current.inertiaRaf) {
        cancelAnimationFrame(tabDragRef.current.inertiaRaf)
        tabDragRef.current.inertiaRaf = 0
      }
      postNative({ type: 'setHScrollHover', active: false })
    }
  }, [isNarrow, filteredCategories.length, lang, updateTabScrollEdges])

  const handleTabsPointerDown = useCallback(
    (e: ReactPointerEvent<HTMLElement>) => {
      if (!isNarrow || e.button !== 0) return
      const el = catNavRef.current
      if (!el || el.scrollWidth <= el.clientWidth + 1) return
      const d = tabDragRef.current
      if (d.inertiaRaf) {
        cancelAnimationFrame(d.inertiaRaf)
        d.inertiaRaf = 0
      }
      d.active = true
      d.dragged = false
      d.pointerId = e.pointerId
      d.startX = e.clientX
      d.startScrollLeft = el.scrollLeft
      d.lastX = e.clientX
      d.lastAt = performance.now()
      d.velocity = 0
    },
    [isNarrow],
  )

  const handleTabsPointerMove = useCallback(
    (e: ReactPointerEvent<HTMLElement>) => {
      const d = tabDragRef.current
      if (!isNarrow || !d.active || d.pointerId !== e.pointerId) return
      const el = catNavRef.current
      if (!el) return
      const dx = e.clientX - d.startX
      if (!d.dragged && Math.abs(dx) >= 5) {
        d.dragged = true
        setIsDraggingTabs(true)
        try {
          el.setPointerCapture(e.pointerId)
        } catch {
          // ignore if capture is unavailable
        }
      }
      if (d.dragged) {
        el.scrollLeft = d.startScrollLeft - dx
        const now = performance.now()
        const dt = Math.max(4, now - d.lastAt)
        const instVel = (d.lastX - e.clientX) / dt
        d.velocity = d.velocity * 0.55 + instVel * 0.45
        d.lastX = e.clientX
        d.lastAt = now
        e.preventDefault()
      }
    },
    [isNarrow],
  )

  const handleTabsPointerUp = useCallback(
    (e: ReactPointerEvent<HTMLElement>) => {
      const d = tabDragRef.current
      if (!d.active || d.pointerId !== e.pointerId) return
      const el = catNavRef.current
      const wasDragged = d.dragged
      d.active = false
      d.dragged = false
      d.pointerId = -1
      if (wasDragged) {
        d.suppressClickUntil = performance.now() + 260
        setIsDraggingTabs(false)
        if (el) {
          try {
            if (el.hasPointerCapture(e.pointerId)) el.releasePointerCapture(e.pointerId)
          } catch {
            // ignore
          }
          let v = d.velocity
          if (Math.abs(v) > 0.08) {
            const step = () => {
              const prev = el.scrollLeft
              el.scrollLeft += v * 16
              v *= 0.92
              if (Math.abs(v) > 0.03 && Math.abs(el.scrollLeft - prev) > 0.1) {
                d.inertiaRaf = requestAnimationFrame(step)
              } else {
                d.inertiaRaf = 0
              }
            }
            d.inertiaRaf = requestAnimationFrame(step)
          }
        }
      }
    },
    [],
  )

  const scrollTabsBy = useCallback((delta: number) => {
    const el = catNavRef.current
    if (!el) return
    el.scrollBy({ left: delta, behavior: 'smooth' })
  }, [])

  const shortcutsList = useMemo(
    () => [
      { keys: 'Space', label: t(lang, '播放 / 暂停当前曲目', 'Play / Pause') },
      { keys: '← / →', label: t(lang, '切换上一张 / 下一张专辑', 'Previous / Next Album') },
      { keys: '⌘ ↑ / ⌘ ↓', label: t(lang, '增大 / 减小音量', 'Volume Up / Down') },
      { keys: '⌥ ⌘ ↓', label: t(lang, '一键静音 / 恢复音量', 'Mute / Unmute') },
      { keys: '⌘ [ / ⌘ ]', label: t(lang, '切换上一个 / 下一个页面', 'Previous / Next Section') },
      { keys: '⌘ K', label: t(lang, '聚焦全局搜索框', 'Focus Global Search') },
      { keys: '⌘ ⇧ F', label: t(lang, '进入 / 退出沉浸展厅', 'Toggle Immersive Theater') },
      { keys: '⌘ ,', label: t(lang, '打开系统设置', 'Open Settings') },
    ],
    [lang],
  )

  return (
    <section className="relative flex min-h-0 flex-1 overflow-hidden px-5 pt-1 pb-4">
      {showGrid && <RefractionGrid className="absolute top-2 left-1/2 -z-10 -translate-x-1/2" />}

      {/* Apple macOS System Settings Split-View Container */}
      <div
        className={`mx-auto flex min-h-0 w-full max-w-[1060px] flex-1 overflow-hidden rounded-[24px] border backdrop-blur-2xl ${
          isNarrow ? 'flex-col' : 'flex-row'
        } ${
          darkMode
            ? 'border-white/[0.11] bg-[#0b0d1a]/78 shadow-[0_24px_64px_rgba(0,0,0,0.55),inset_0_1px_0_rgba(255,255,255,0.08)]'
            : 'border-slate-900/10 bg-white/84 text-neutral-950 shadow-[0_20px_50px_rgba(15,23,42,0.10),inset_0_1px_0_rgba(255,255,255,0.92)]'
        }`}
      >
        {/* Left Apple Settings Sidebar */}
        <aside
          className={`flex min-w-0 shrink-0 flex-col gap-2.5 p-3 ${
            isNarrow
              ? `overflow-hidden border-b ${darkMode ? 'border-white/[0.07]' : 'border-black/[0.06]'}`
              : `w-[238px] overflow-y-auto border-r ${darkMode ? 'border-white/[0.07] bg-white/[0.02]' : 'border-black/[0.06] bg-black/[0.02]'}`
          }`}
        >
          {/* Apple-style Sidebar Search Field */}
          <div
            className={`flex h-8 items-center gap-2 rounded-[10px] border px-2.5 text-[12.5px] transition-colors ${
              darkMode
                ? 'border-white/[0.09] bg-white/[0.06] focus-within:border-white/25'
                : 'border-black/[0.08] bg-black/[0.04] focus-within:border-black/20'
            }`}
          >
            <svg viewBox="0 0 16 16" fill="none" className="size-3.5 shrink-0 opacity-45" aria-hidden>
              <circle cx="7" cy="7" r="4.8" stroke="currentColor" strokeWidth="1.5" />
              <path d="m10.7 10.7 3 3" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round" />
            </svg>
            <input
              type="text"
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
              placeholder={t(lang, '搜索设置', 'Search')}
              aria-label={t(lang, '搜索设置', 'Search settings')}
              className="w-full min-w-0 bg-transparent text-[12.5px] outline-none placeholder:opacity-45"
            />
            {searchQuery && (
              <button
                type="button"
                onClick={() => setSearchQuery('')}
                aria-label={t(lang, '清空搜索', 'Clear search')}
                className="flex size-4 shrink-0 cursor-pointer items-center justify-center rounded-full bg-current/15 text-[10px] opacity-70 hover:opacity-100"
              >
                ×
              </button>
            )}
          </div>

          {/* Apple ID–style Studio Identity Card */}
          {!isNarrow && (
            <button
              type="button"
              onClick={() => {
                setSearchQuery('')
                setActiveCategory('updates')
              }}
              className={`flex items-center gap-2.5 rounded-[12px] p-2 text-left transition-colors cursor-pointer ${
                darkMode ? 'hover:bg-white/[0.06]' : 'hover:bg-black/[0.045]'
              }`}
            >
              <img
                src="./crystal-logo.png"
                alt="CLAibum"
                className="size-10 shrink-0 rounded-[10px] border border-white/15 object-cover shadow-xs"
              />
              <div className="min-w-0 flex-1">
                <p className="truncate text-[13px] font-semibold leading-tight">CLAibum Studio</p>
                <p className="mt-0.5 truncate text-[11px] opacity-52">
                  v{appVersion} · {activeDeviceLabel}
                </p>
              </div>
            </button>
          )}

          {/* Category List */}
          <div className={isNarrow ? 'relative flex min-w-0 items-center' : 'flex flex-col'}>
            {isNarrow && canScrollTabsLeft && (
              <div
                className={`pointer-events-none absolute inset-y-0 left-0 z-10 flex items-center pr-4 pl-0.5 ${
                  darkMode
                    ? 'bg-gradient-to-r from-[#0b0d1a] via-[#0b0d1a]/88 to-transparent'
                    : 'bg-gradient-to-r from-white via-white/90 to-transparent'
                }`}
              >
                <button
                  type="button"
                  onClick={() => scrollTabsBy(-180)}
                  aria-label={t(lang, '向左滚动分类', 'Scroll categories left')}
                  className={`pointer-events-auto flex size-6 cursor-pointer items-center justify-center rounded-full border backdrop-blur-md transition-all active:scale-90 ${
                    darkMode
                      ? 'border-white/15 bg-white/10 text-white/85 hover:bg-white/20 hover:text-white'
                      : 'border-black/10 bg-black/[0.06] text-neutral-800 hover:bg-black/12'
                  }`}
                >
                  <svg viewBox="0 0 16 16" fill="none" className="size-3.5" aria-hidden>
                    <path d="M10 3.5 5.5 8l4.5 4.5" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round" />
                  </svg>
                </button>
              </div>
            )}
            <nav
              ref={catNavRef}
              data-hscroll={isNarrow ? 'true' : undefined}
              aria-label={t(lang, '设置分类', 'Settings Categories')}
              onPointerEnter={isNarrow ? () => postNative({ type: 'setHScrollHover', active: true }) : undefined}
              onPointerLeave={isNarrow ? () => postNative({ type: 'setHScrollHover', active: false }) : undefined}
              onPointerDown={handleTabsPointerDown}
              onPointerMove={handleTabsPointerMove}
              onPointerUp={handleTabsPointerUp}
              onPointerCancel={handleTabsPointerUp}
              className={
                isNarrow
                  ? `flex w-full min-w-0 select-none gap-1.5 overflow-x-auto pb-0.5 [scrollbar-width:none] [&::-webkit-scrollbar]:hidden ${
                      isDraggingTabs ? 'cursor-grabbing' : 'cursor-grab'
                    }`
                  : 'flex flex-col gap-0.5'
              }
            >
              {filteredCategories.map((cat, idx) => {
                const prevGroup = idx > 0 ? filteredCategories[idx - 1].group : cat.group
                const showDivider = !isNarrow && idx > 0 && cat.group !== prevGroup
                const selected = activeCategory === cat.id
                return (
                  <div key={cat.id} className={isNarrow ? 'shrink-0' : undefined}>
                    {showDivider && (
                      <div
                        className={`my-1.5 mx-2 h-px ${darkMode ? 'bg-white/[0.07]' : 'bg-black/[0.07]'}`}
                      />
                    )}
                    <button
                      type="button"
                      draggable={false}
                      onClick={(e) => {
                        if (performance.now() < tabDragRef.current.suppressClickUntil) {
                          e.preventDefault()
                          return
                        }
                        setActiveCategory(cat.id)
                        if (isNarrow) {
                          e.currentTarget.scrollIntoView({
                            behavior: 'smooth',
                            block: 'nearest',
                            inline: 'nearest',
                          })
                        }
                      }}
                      style={
                        selected
                          ? {
                              backgroundColor: darkMode ? `${accent.hex}36` : `${accent.hex}22`,
                            }
                          : undefined
                      }
                      className={`flex w-full items-center gap-2.5 rounded-[9px] px-2.5 py-1.5 text-[13px] font-medium transition-colors outline-none ${
                        isDraggingTabs ? 'cursor-grabbing' : 'cursor-pointer'
                      } ${
                        selected
                          ? darkMode
                            ? 'text-white'
                            : 'text-neutral-950'
                          : darkMode
                            ? 'text-white/75 hover:bg-white/[0.055] hover:text-white'
                            : 'text-neutral-700 hover:bg-black/[0.045] hover:text-neutral-950'
                      }`}
                    >
                      <AppleBadgeIcon category={cat.id} size="sm" />
                      <span className="truncate">{cat.label}</span>
                      {cat.id === 'updates' && updateState.status === 'available' && (
                        <span className="ml-auto inline-flex size-2 shrink-0 rounded-full bg-rose-500" />
                      )}
                    </button>
                  </div>
                )
              })}
              {filteredCategories.length === 0 && (
                <p className="px-2 py-4 text-center text-[12px] opacity-45">
                  {t(lang, '未找到匹配设置项', 'No matching settings')}
                </p>
              )}
            </nav>
            {isNarrow && canScrollTabsRight && (
              <div
                className={`pointer-events-none absolute inset-y-0 right-0 z-10 flex items-center pr-0.5 pl-4 ${
                  darkMode
                    ? 'bg-gradient-to-l from-[#0b0d1a] via-[#0b0d1a]/88 to-transparent'
                    : 'bg-gradient-to-l from-white via-white/90 to-transparent'
                }`}
              >
                <button
                  type="button"
                  onClick={() => scrollTabsBy(180)}
                  aria-label={t(lang, '向右滚动分类', 'Scroll categories right')}
                  className={`pointer-events-auto flex size-6 cursor-pointer items-center justify-center rounded-full border backdrop-blur-md transition-all active:scale-90 ${
                    darkMode
                      ? 'border-white/15 bg-white/10 text-white/85 hover:bg-white/20 hover:text-white'
                      : 'border-black/10 bg-black/[0.06] text-neutral-800 hover:bg-black/12'
                  }`}
                >
                  <svg viewBox="0 0 16 16" fill="none" className="size-3.5" aria-hidden>
                    <path d="M6 3.5 10.5 8 6 12.5" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round" />
                  </svg>
                </button>
              </div>
            )}
          </div>
        </aside>

        {/* Right Detail Pane */}
        <div className="flex min-h-0 min-w-0 flex-1 flex-col overflow-y-auto px-6 py-5">
          {/* Pane Header */}
          <div className="mb-5 flex items-center justify-between gap-3">
            <div className="flex items-center gap-3">
              <AppleBadgeIcon category={currentMeta.id} size="lg" />
              <div>
                <h2 className="text-[18px] font-bold tracking-tight leading-tight">
                  {currentMeta.label}
                </h2>
                <p className="mt-0.5 text-[12px] opacity-55">{currentMeta.subtitle}</p>
              </div>
            </div>
            {onOpenGuide && (
              <GlassButton
                size="sm"
                material="clear"
                icon={<HugeiconsIcon icon={InformationCircleIcon} />}
                iconPosition="start"
                onClick={onOpenGuide}
              >
                {t(lang, '使用教程', 'Guide')}
              </GlassButton>
            )}
          </div>

          <div className="flex flex-col gap-5 pb-4">
            {/* ==================== 0. VISUAL STUDIO ==================== */}
            {activeCategory === 'studio' && (
              <>
                {/* Unified Liquid Glass Material Studio */}
                <AppleGroup
                  darkMode={darkMode}
                  title={t(lang, '全局液态玻璃材质与布局', 'Unified Liquid Glass Material')}
                  action={
                    <GlassButton
                      size="sm"
                      material="clear"
                      onClick={() => {
                        onGlassConfigChange(DEFAULT_GLASS_CONFIG)
                        toast.success(t(lang, '已恢复默认液态玻璃参数', 'Liquid Glass reset to defaults'))
                      }}
                    >
                      {t(lang, '恢复默认', 'Reset')}
                    </GlassButton>
                  }
                  footer={t(
                    lang,
                    '同一套毛玻璃参数实时统一作用于侧边栏、底部播放状态栏及全站所有面板，搭配内部真液态玻璃控件呈现克制通透的质感。',
                    'One unified frosted glass material drives the sidebar, bottom status dock, and all panels alongside the WebGL liquid-glass controls.',
                  )}
                >
                  <div className="py-3">
                    <div className="grid grid-cols-2 gap-2.5 sm:grid-cols-4">
                      {GLASS_STYLE_PRESETS.map((preset) => {
                        const selected = glassConfig.preset === preset.id
                        return (
                          <button
                            key={preset.id}
                            type="button"
                            onClick={() =>
                              onGlassConfigChange({
                                preset: preset.id as GlassStylePresetId,
                                ...preset.defaults,
                              })
                            }
                            className={`flex cursor-pointer flex-col gap-1.5 rounded-[16px] border p-2.5 text-left transition-all ${
                              selected
                                ? darkMode
                                  ? 'border-white/30 bg-white/[0.10] shadow-sm'
                                  : 'border-violet-500/40 bg-white/80 shadow-sm'
                                : darkMode
                                  ? 'border-white/[0.08] bg-white/[0.03] hover:bg-white/[0.07]'
                                  : 'border-black/[0.07] bg-white/45 hover:bg-white/75'
                            }`}
                          >
                            <div
                              className="h-9 w-full rounded-[10px] border border-white/30 shadow-inner"
                              style={{ background: preset.swatch }}
                            />
                            <div className="text-[12.5px] font-semibold">
                              {lang === 'en' ? preset.en : preset.zh}
                            </div>
                            <div className="line-clamp-2 text-[10.5px] leading-snug opacity-58">
                              {lang === 'en' ? preset.descEn : preset.descZh}
                            </div>
                          </button>
                        )
                      })}
                    </div>
                  </div>

                  <div className="grid grid-cols-1 gap-x-6 gap-y-2 py-3 sm:grid-cols-3">
                    <div>
                      <div className="mb-1.5 flex items-center justify-between text-[12.5px]">
                        <span className="font-medium">{t(lang, '磨砂模糊度', 'Frost Blur')}</span>
                        <span className="tabular-nums opacity-55">{glassConfig.blur} px</span>
                      </div>
                      <RangeSlider
                        label=""
                        showValue={false}
                        value={glassConfig.blur}
                        onChange={(blur) => onGlassConfigChange({ blur })}
                        min={6}
                        max={36}
                        step={1}
                        size="sm"
                        color={accent.hex}
                      />
                    </div>
                    <div>
                      <div className="mb-1.5 flex items-center justify-between text-[12.5px]">
                        <span className="font-medium">{t(lang, '玻璃覆色浓度', 'Glass Tint')}</span>
                        <span className="tabular-nums opacity-55">{glassConfig.tint}%</span>
                      </div>
                      <RangeSlider
                        label=""
                        showValue={false}
                        value={glassConfig.tint}
                        onChange={(tint) => onGlassConfigChange({ tint })}
                        min={16}
                        max={84}
                        step={2}
                        size="sm"
                        color={accent.hex}
                      />
                    </div>
                    <div>
                      <div className="mb-1.5 flex items-center justify-between text-[12.5px]">
                        <span className="font-medium">{t(lang, '状态栏边框柔和度', 'Subtle Edge Line')}</span>
                        <span className="tabular-nums opacity-55">{glassConfig.rimGlow}%</span>
                      </div>
                      <RangeSlider
                        label=""
                        showValue={false}
                        value={glassConfig.rimGlow}
                        onChange={(rimGlow) => onGlassConfigChange({ rimGlow })}
                        min={0}
                        max={100}
                        step={2}
                        size="sm"
                        color={accent.hex}
                      />
                    </div>
                  </div>
                </AppleGroup>

                {/* Background Wallpaper & Presets */}
                <AppleGroup
                  darkMode={darkMode}
                  title={t(lang, '自定义背景壁纸与氛围幕布', 'Custom Background & Spatial Backdrop')}
                  action={
                    <div className="flex items-center gap-1.5">
                      <GlassButton size="sm" material="tinted" className={accent.buttonBgClass} onClick={onPickBgImage}>
                        {hasCustomBg ? t(lang, '更换图片', 'Replace Image') : t(lang, '导入本地图片', 'Choose Image')}
                      </GlassButton>
                      {(hasCustomBg || bgPreset !== 'none') && (
                        <GlassButton size="sm" material="clear" onClick={onClearBgImage}>
                          {t(lang, '清除', 'Reset')}
                        </GlassButton>
                      )}
                    </div>
                  }
                  footer={t(
                    lang,
                    '自定义壁纸与预设氛围会同时应用于主界面与 3D 黑胶空间背景，调节模糊与压暗以获得最佳玻璃通透感。',
                    'Custom wallpaper and presets apply to both the main UI and the 3D Vinyl Room backdrop.',
                  )}
                >
                  <div className="py-3">
                    <div className="grid grid-cols-3 gap-2.5 sm:grid-cols-6">
                      {([
                        { id: 'none', zh: '原生暗夜', en: 'Native', grad: 'linear-gradient(135deg,#080912,#16182c)' },
                        { id: 'nebula', zh: '星云深空', en: 'Nebula', grad: 'linear-gradient(135deg,#1e1b4b,#581c87,#0f172a)' },
                        { id: 'aurora', zh: '极光幻境', en: 'Aurora', grad: 'linear-gradient(135deg,#064e3b,#0e7490,#312e81)' },
                        { id: 'sakura', zh: '樱月微光', en: 'Sakura', grad: 'linear-gradient(135deg,#4c0519,#831843,#1e1b4b)' },
                        { id: 'obsidian', zh: '黑曜流金', en: 'Obsidian', grad: 'linear-gradient(135deg,#09090b,#27272a,#451a03)' },
                        { id: 'sunset', zh: '落日熔金', en: 'Sunset', grad: 'linear-gradient(135deg,#7c2d12,#9d174d,#1e1b4b)' },
                      ] as const).map((item) => {
                        const selected = bgPreset === item.id
                        return (
                          <button
                            key={item.id}
                            type="button"
                            onClick={() => onBgPresetChange(item.id)}
                            style={selected ? { boxShadow: `0 0 0 2px ${accent.hex}` } : undefined}
                            className={`group flex cursor-pointer flex-col overflow-hidden rounded-[12px] border text-left transition-transform hover:scale-[1.03] ${
                              darkMode ? 'border-white/12 bg-white/[0.03]' : 'border-black/10 bg-black/[0.02]'
                            }`}
                          >
                            <div className="h-11 w-full" style={{ background: item.grad }} />
                            <span className="truncate px-2 py-1.5 text-[11px] font-medium">
                              {lang === 'en' ? item.en : item.zh}
                            </span>
                          </button>
                        )
                      })}
                    </div>
                    {hasCustomBg && (
                      <div
                        className={`mt-2.5 flex items-center justify-between rounded-[11px] border px-3 py-2 text-[12px] ${
                          darkMode
                            ? 'border-emerald-400/25 bg-emerald-500/10'
                            : 'border-emerald-600/25 bg-emerald-500/10'
                        }`}
                      >
                        <span className={`font-medium ${darkMode ? 'text-emerald-300' : 'text-emerald-800'}`}>
                          {t(lang, '已加载本地自定义壁纸', 'Custom local wallpaper active')}
                        </span>
                        <button
                          type="button"
                          onClick={() => onBgPresetChange('custom')}
                          className="cursor-pointer text-[11.5px] font-semibold underline opacity-90 hover:opacity-100"
                        >
                          {bgPreset === 'custom' ? t(lang, '当前使用中', 'Active') : t(lang, '切换回自定义图', 'Use Custom')}
                        </button>
                      </div>
                    )}
                  </div>

                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between text-[13px]">
                      <span className="font-medium">{t(lang, '背景景深模糊', 'Backdrop Blur')}</span>
                      <span className="text-[12px] font-medium tabular-nums opacity-55">{bgBlur}px</span>
                    </div>
                    <RangeSlider
                      label=""
                      showValue={false}
                      value={bgBlur}
                      onChange={onBgBlurChange}
                      min={0}
                      max={40}
                      step={1}
                      size="sm"
                      color={accent.hex}
                    />
                  </div>

                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between text-[13px]">
                      <span className="font-medium">{t(lang, '背景暗度遮罩', 'Backdrop Dimming')}</span>
                      <span className="text-[12px] font-medium tabular-nums opacity-55">{bgDim}%</span>
                    </div>
                    <RangeSlider
                      label=""
                      showValue={false}
                      value={bgDim}
                      onChange={onBgDimChange}
                      min={10}
                      max={85}
                      step={1}
                      size="sm"
                      color={accent.hex}
                    />
                  </div>
                </AppleGroup>

                {/* Holiday / Seasonal Limited Editions (Time-gated login unlock) */}
                <AppleGroup
                  darkMode={darkMode}
                  title={t(lang, '节日限定特别模式', 'Seasonal Limited Editions')}
                  action={
                    <GlassButton size="sm" material="clear" onClick={onResetSeasonalSettings}>
                      {t(lang, '重置参数', 'Reset')}
                    </GlassButton>
                  }
                  footer={t(
                    lang,
                    '节日特别模式需在规定日期内登录软件方可永久解锁（圣诞：12月10日–1月5日；春日：3月1日–5月15日）。开启后雪花或樱瓣会飘落覆盖于界面、专辑封面与底栏并自然堆积。',
                    'Limited seasonal editions unlock permanently only when you log in during their event window (Christmas: Dec 10–Jan 5; Spring: Mar 1–May 15). Effects fall across the UI and accumulate on album covers and the dock.',
                  )}
                >
                  {/* Live Miniature Stage Preview */}
                  <div className="py-3">
                    <SeasonalMiniPreview
                      edition={displayedMiniSeason}
                      density={seasonalDensity}
                      speed={seasonalSpeed}
                      accumulation={seasonalAccumulation}
                      sceneEnabled={seasonalSceneEnabled}
                      sceneDensity={seasonalSceneDensity}
                      winterElements={winterSceneElements}
                      darkMode={darkMode}
                      lang={lang}
                    />
                  </div>

                  {/* Edition Cards (None / Christmas Snow / Spring Cherry Blossom) */}
                  <div className="py-3.5">
                    <div className="grid grid-cols-3 gap-3">
                      {/* None */}
                      {(() => {
                        const selected = seasonalEdition === 'off' && !seasonalPreviewEdition
                        return (
                          <div className="flex flex-col items-center text-center">
                            <button
                              type="button"
                              onClick={() => {
                                setMiniPreviewOverride(null)
                                onSeasonalEditionChange('off')
                              }}
                              className={`flex h-[68px] w-full cursor-pointer items-center justify-center rounded-[16px] border-2 transition-all hover:scale-[1.02] ${
                                selected
                                  ? 'border-sky-400 shadow-[0_0_0_3px_rgba(56,189,248,0.22)]'
                                  : darkMode
                                    ? 'border-white/10 bg-white/[0.05]'
                                    : 'border-black/[0.08] bg-black/[0.04]'
                              }`}
                            >
                              <svg viewBox="0 0 24 24" className="h-7 w-7 opacity-65" fill="none" stroke="currentColor" strokeWidth="1.8">
                                <circle cx="12" cy="12" r="8" />
                                <path d="M6.4 6.4L17.6 17.6" strokeLinecap="round" />
                              </svg>
                            </button>
                            <span className="mt-2 text-[12.5px] font-semibold">
                              {t(lang, '关闭', 'None')}
                            </span>
                            <span className="mt-0.5 text-[11px] opacity-48">
                              {t(lang, '常规纯净界面', 'Standard UI')}
                            </span>
                          </div>
                        )
                      })()}

                      {/* Christmas & Spring Limited Editions */}
                      {(['christmas', 'spring'] as const).map((seasonId) => {
                        const meta = SEASONAL_EDITIONS[seasonId]
                        const owned = Boolean(seasonalOwnership[seasonId])
                        const selected = seasonalEdition === seasonId && !seasonalPreviewEdition
                        const isPreviewing = seasonalPreviewEdition === seasonId
                        const isChristmas = seasonId === 'christmas'

                        const cardBg = isChristmas
                          ? 'linear-gradient(145deg, #bae6fd 0%, #60a5fa 48%, #3b82f6 100%)'
                          : 'linear-gradient(145deg, #fff1f6 0%, #fbcfe8 54%, #f9a8d4 100%)'

                        return (
                          <div key={seasonId} className="flex flex-col items-center text-center">
                            <button
                              type="button"
                              onClick={() => {
                                if (owned) {
                                  setMiniPreviewOverride(null)
                                  onSeasonalEditionChange(seasonId)
                                } else {
                                  setMiniPreviewOverride(seasonId)
                                  onSeasonalEditionChange(seasonId)
                                }
                              }}
                              style={{ background: cardBg }}
                              className={`relative flex h-[68px] w-full cursor-pointer items-center justify-center overflow-hidden rounded-[16px] border-2 transition-all hover:scale-[1.02] ${
                                selected
                                  ? isChristmas
                                    ? 'border-[#38bdf8] shadow-[0_0_0_3px_rgba(56,189,248,0.28)]'
                                    : 'border-[#f472b6] shadow-[0_0_0_3px_rgba(244,114,182,0.28)]'
                                  : isPreviewing
                                    ? 'border-pink-400 shadow-[0_0_0_3px_rgba(244,114,182,0.24)]'
                                    : 'border-white/30'
                              } ${!owned ? 'opacity-82 saturate-[0.88]' : ''}`}
                            >
                              {/* Subtle corner glow specks */}
                              {isChristmas ? (
                                <>
                                  <span className="pointer-events-none absolute top-2.5 left-4 h-1.5 w-1.5 rounded-full bg-white/80" />
                                  <span className="pointer-events-none absolute top-3.5 right-4 h-1 w-1 rounded-full bg-white/70" />
                                  <span className="pointer-events-none absolute bottom-3 left-6 h-1 w-1 rounded-full bg-white/60" />
                                  <svg viewBox="0 0 36 36" className="h-9 w-9 text-white drop-shadow-[0_2px_6px_rgba(30,64,175,0.35)]" fill="none" stroke="currentColor" strokeWidth="2.1" strokeLinecap="round">
                                    <path d="M18 4V32M5.9 11L30.1 25M30.1 11L5.9 25" />
                                    <path d="M15 7.5L18 10.5L21 7.5M15 28.5L18 25.5L21 28.5" />
                                    <path d="M9.8 9.2L10.8 13.3L6.8 14.3M26.2 26.8L25.2 22.7L29.2 21.7" />
                                    <path d="M26.2 9.2L25.2 13.3L29.2 14.3M9.8 26.8L10.8 22.7L6.8 21.7" />
                                  </svg>
                                </>
                              ) : (
                                <svg viewBox="0 0 36 36" className="h-9 w-9 drop-shadow-[0_2px_6px_rgba(190,24,93,0.24)]" fill="none">
                                  {[0, 72, 144, 216, 288].map((deg) => (
                                    <g key={deg} transform={`translate(18, 18) rotate(${deg})`}>
                                      <path
                                        d="M0,-2 C-4.2,-5.5 -5.4,-11.2 -2.2,-14.4 C-1,-15 -0.4,-13.2 0,-12 C0.4,-13.2 1,-15 2.2,-14.4 C5.4,-11.2 4.2,-5.5 0,-2 Z"
                                        fill="#f472b6"
                                        fillOpacity="0.88"
                                      />
                                      <path
                                        d="M0,-3.5 C-2,-6 -2.4,-9.5 -0.8,-11.5 C0,-10.5 0,-10.5 0.8,-11.5 C2.4,-9.5 2,-6 0,-3.5 Z"
                                        fill="#fbcfe8"
                                        fillOpacity="0.72"
                                      />
                                    </g>
                                  ))}
                                  <circle cx="18" cy="18" r="2.6" fill="#be185d" opacity="0.78" />
                                  <circle cx="18" cy="18" r="1.2" fill="#fde68a" />
                                </svg>
                              )}

                              {/* Lock badge if not yet owned */}
                              {!owned && (
                                <span className="absolute top-1.5 right-1.5 flex h-5 w-5 items-center justify-center rounded-full bg-black/45 text-white backdrop-blur-sm">
                                  <svg viewBox="0 0 16 16" className="h-3 w-3" fill="none" stroke="currentColor" strokeWidth="1.6">
                                    <rect x="3.5" y="7" width="9" height="6.5" rx="1.6" />
                                    <path d="M5.5 7V5.2a2.5 2.5 0 0 1 5 0V7" />
                                  </svg>
                                </span>
                              )}
                            </button>

                            <span className="mt-2 text-[12.5px] font-semibold">
                              {lang === 'en' ? meta.nameEn : meta.nameZh}
                            </span>

                            {owned ? (
                              <span
                                className={`mt-0.5 text-[11px] font-medium ${
                                  isChristmas ? 'text-sky-400' : 'text-pink-400'
                                }`}
                              >
                                {lang === 'en' ? meta.editionEn : `${meta.editionZh} · 已拥有`}
                              </span>
                            ) : (
                              <div className="mt-0.5 flex flex-col items-center gap-1">
                                <span className="text-[11px] opacity-48">
                                  {lang === 'en' ? 'Not Owned' : `未拥有 · ${meta.windowLabelZh}`}
                                </span>
                                <button
                                  type="button"
                                  onClick={() => {
                                    if (isPreviewing) {
                                      onStopSeasonalPreview()
                                    } else {
                                      setMiniPreviewOverride(seasonId)
                                      onPreviewSeasonalEdition(seasonId)
                                    }
                                  }}
                                  className={`cursor-pointer rounded-full border px-2.5 py-0.5 text-[10.5px] font-medium transition ${
                                    isPreviewing
                                      ? 'border-pink-400/60 bg-pink-500/20 text-pink-300'
                                      : darkMode
                                        ? 'border-white/14 bg-white/[0.06] text-white/75 hover:bg-white/[0.12]'
                                        : 'border-black/12 bg-black/[0.04] text-neutral-700 hover:bg-black/[0.08]'
                                  }`}
                                >
                                  {isPreviewing
                                    ? t(lang, `预览中 ${seasonalPreviewSeconds ?? 0}s`, `Preview ${seasonalPreviewSeconds ?? 0}s`)
                                    : t(lang, '试看 8 秒', 'Preview 8s')}
                                </button>
                              </div>
                            )}
                          </div>
                        )
                      })}
                    </div>
                  </div>

                  {/* Density */}
                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between text-[13px]">
                      <span className="font-medium">{t(lang, '飘落密度', 'Density')}</span>
                      <span className="text-[12px] font-medium tabular-nums opacity-55">{seasonalDensity}%</span>
                    </div>
                    <RangeSlider
                      label=""
                      showValue={false}
                      value={seasonalDensity}
                      onChange={onSeasonalDensityChange}
                      min={10}
                      max={100}
                      step={5}
                      size="sm"
                      color={displayedMiniSeason === 'spring' ? '#ec4899' : '#3b82f6'}
                    />
                  </div>

                  {/* Fall Speed */}
                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between text-[13px]">
                      <span className="font-medium">{t(lang, '飘落速度', 'Fall Speed')}</span>
                      <span className="text-[12px] font-medium tabular-nums opacity-55">{seasonalSpeed.toFixed(1)}×</span>
                    </div>
                    <RangeSlider
                      label=""
                      showValue={false}
                      value={Math.round(seasonalSpeed * 10)}
                      onChange={(v) => onSeasonalSpeedChange(v / 10)}
                      min={3}
                      max={22}
                      step={1}
                      size="sm"
                      color={displayedMiniSeason === 'spring' ? '#ec4899' : '#3b82f6'}
                    />
                  </div>

                  {/* Accumulation */}
                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between text-[13px]">
                      <span className="font-medium">{t(lang, '积雪 / 落瓣厚度', 'Accumulation')}</span>
                      <span className="text-[12px] font-medium tabular-nums opacity-55">{seasonalAccumulation}%</span>
                    </div>
                    <RangeSlider
                      label=""
                      showValue={false}
                      value={seasonalAccumulation}
                      onChange={onSeasonalAccumulationChange}
                      min={0}
                      max={100}
                      step={5}
                      size="sm"
                      color={displayedMiniSeason === 'spring' ? '#ec4899' : '#3b82f6'}
                    />
                  </div>

                  {/* Festive Bottom-Edge Scene Miniatures / Spring Flora */}
                  <AppleRow
                    title={t(lang, '底缘场景微景装饰', 'Bottom-Edge Scene Miniatures')}
                    description={t(
                      lang,
                      '冬日显示雪地小景，春日生长花花草草；仅贴合窗口最底缘，不遮挡任何文字',
                      'Winter snow village or spring swaying flora along the bottom margin — never overlaps text',
                    )}
                  >
                    <Switch
                      label=""
                      size="sm"
                      checked={seasonalSceneEnabled}
                      onChange={onSeasonalSceneEnabledChange}
                      color={displayedMiniSeason === 'spring' ? '#ec4899' : '#3b82f6'}
                    />
                  </AppleRow>

                  {seasonalSceneEnabled && (
                    <div className="space-y-3 py-3">
                      <div className="flex flex-wrap items-center justify-between gap-2">
                        <span className="text-[13px] font-medium">
                          {t(lang, '装饰数量（可多可选少）', 'Scene Density')}
                        </span>
                        <div
                          className={`inline-flex rounded-full border p-0.5 ${
                            darkMode
                              ? 'border-white/10 bg-white/[0.04]'
                              : 'border-black/10 bg-black/[0.03]'
                          }`}
                        >
                          {([
                            { id: 'sparse', zh: '精简 · 少', en: 'Sparse' },
                            { id: 'balanced', zh: '适中', en: 'Balanced' },
                            { id: 'rich', zh: '热闹 · 多', en: 'Lively' },
                          ] as const).map((opt) => {
                            const active = seasonalSceneDensity === opt.id
                            return (
                              <button
                                key={opt.id}
                                type="button"
                                onClick={() => onSeasonalSceneDensityChange(opt.id)}
                                style={
                                  active
                                    ? {
                                        backgroundColor:
                                          displayedMiniSeason === 'spring' ? '#ec4899' : '#3b82f6',
                                      }
                                    : undefined
                                }
                                className={`cursor-pointer rounded-full px-3 py-1 text-[11.5px] font-medium transition ${
                                  active ? 'text-white shadow-sm' : 'opacity-65 hover:opacity-100'
                                }`}
                              >
                                {lang === 'en' ? opt.en : opt.zh}
                              </button>
                            )
                          })}
                        </div>
                      </div>

                      {/* Winter Exclusive Miniature Element Toggles */}
                      <div className="space-y-1.5">
                        <div className="flex items-center justify-between text-[12px]">
                          <span className="font-medium opacity-75">
                            {t(lang, '冬日限定元素自由搭配', 'Winter Edition Elements')}
                          </span>
                          <span className="text-[11px] opacity-48">
                            {t(lang, '春日限定自动生长花花草草', 'Spring grows flowers & grass')}
                          </span>
                        </div>
                        <div className="flex flex-wrap gap-2">
                          {([
                            {
                              key: 'santa',
                              zh: '圣诞老人',
                              en: 'Santa',
                              icon: (
                                <svg viewBox="0 0 20 20" className="h-[15px] w-[15px]" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round" strokeLinejoin="round">
                                  <path d="M4.2 10.6C4.8 6.8 7.4 4.2 10.6 4.2C13 4.2 14.8 5.5 15.8 7.5" fill="currentColor" fillOpacity="0.14" />
                                  <circle cx="16.4" cy="8.4" r="1.4" fill="currentColor" fillOpacity="0.32" />
                                  <rect x="3.5" y="10.4" width="10.6" height="2.4" rx="1.2" fill="currentColor" fillOpacity="0.2" />
                                  <path d="M5.2 12.8C5.4 15.6 7.1 17 8.8 17C10.5 17 12.2 15.6 12.4 12.8" />
                                </svg>
                              ),
                            },
                            {
                              key: 'snowCrew',
                              zh: '推雪 / 清雪小人',
                              en: 'Snow Crew',
                              icon: (
                                <svg viewBox="0 0 20 20" className="h-[15px] w-[15px]" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round" strokeLinejoin="round">
                                  <path d="M14.2 4L7.8 10.4" />
                                  <path d="M12.7 2.8L15.4 5.5" />
                                  <path d="M6.2 9.4L9.2 12.4L6.1 15.5C5.2 16.4 3.8 16.4 3 15.5C2.2 14.7 2.2 13.3 3.1 12.4L6.2 9.4Z" fill="currentColor" fillOpacity="0.18" />
                                  <circle cx="13.8" cy="14.2" r="0.9" fill="currentColor" stroke="none" />
                                  <circle cx="16.2" cy="12" r="0.7" fill="currentColor" stroke="none" opacity="0.7" />
                                </svg>
                              ),
                            },
                            {
                              key: 'reindeer',
                              zh: '小鹿',
                              en: 'Reindeer',
                              icon: (
                                <svg viewBox="0 0 20 20" className="h-[15px] w-[15px]" fill="none" stroke="currentColor" strokeWidth="1.45" strokeLinecap="round" strokeLinejoin="round">
                                  <path d="M7.5 8.5L5.4 4.2M6.4 6.2L4 5.6M12.5 8.5L14.6 4.2M13.6 6.2L16 5.6" />
                                  <path d="M6.4 10.6C6.4 8.9 8 7.8 10 7.8C12 7.8 13.6 8.9 13.6 10.6C13.6 13.2 12.1 16.2 10 16.2C7.9 16.2 6.4 13.2 6.4 10.6Z" fill="currentColor" fillOpacity="0.14" />
                                  <circle cx="10" cy="14.4" r="1.1" fill="currentColor" stroke="none" />
                                </svg>
                              ),
                            },
                            {
                              key: 'trees',
                              zh: '迷你圣诞树',
                              en: 'Mini Trees',
                              icon: (
                                <svg viewBox="0 0 20 20" className="h-[15px] w-[15px]" fill="none" stroke="currentColor" strokeWidth="1.45" strokeLinecap="round" strokeLinejoin="round">
                                  <path d="M10 3.2L13.5 8.2H11.4L14.8 12.4H12.2L15.6 15.8H4.4L7.8 12.4H5.2L8.6 8.2H6.5L10 3.2Z" fill="currentColor" fillOpacity="0.16" />
                                  <path d="M10 15.8V17.8" />
                                </svg>
                              ),
                            },
                            {
                              key: 'gifts',
                              zh: '礼物盒',
                              en: 'Gifts',
                              icon: (
                                <svg viewBox="0 0 20 20" className="h-[15px] w-[15px]" fill="none" stroke="currentColor" strokeWidth="1.45" strokeLinecap="round" strokeLinejoin="round">
                                  <rect x="4" y="8.2" width="12" height="8.6" rx="1.8" fill="currentColor" fillOpacity="0.14" />
                                  <path d="M3.2 8.2H16.8M10 8.2V16.8" />
                                  <path d="M10 8.2C8.4 8.2 6.4 7.4 6.4 5.9C6.4 4.8 7.3 4.2 8.2 4.5C9.2 4.8 9.8 6.4 10 8.2Z" />
                                  <path d="M10 8.2C11.6 8.2 13.6 7.4 13.6 5.9C13.6 4.8 12.7 4.2 11.8 4.5C10.8 4.8 10.2 6.4 10 8.2Z" />
                                </svg>
                              ),
                            },
                          ] as const).map((item) => {
                            const on = winterSceneElements[item.key]
                            return (
                              <button
                                key={item.key}
                                type="button"
                                onClick={() => onToggleWinterElement(item.key)}
                                className={`inline-flex cursor-pointer items-center gap-1.5 rounded-full border px-3 py-1 text-[12px] font-medium transition ${
                                  on
                                    ? darkMode
                                      ? 'border-sky-400/55 bg-sky-500/20 text-sky-200'
                                      : 'border-sky-500/50 bg-sky-500/14 text-sky-900'
                                    : darkMode
                                      ? 'border-white/10 bg-white/[0.03] text-white/45 hover:text-white/75'
                                      : 'border-black/10 bg-black/[0.02] text-neutral-500 hover:text-neutral-800'
                                }`}
                              >
                                <span aria-hidden className="flex items-center justify-center opacity-90">{item.icon}</span>
                                <span>{lang === 'en' ? item.en : item.zh}</span>
                              </button>
                            )
                          })}
                        </div>
                      </div>
                    </div>
                  )}

                  {/* Auto Seasonal Switching */}
                  <AppleRow
                    title={t(lang, '自动随节日切换', 'Auto Skin Switching')}
                    description={t(
                      lang,
                      '在圣诞与春日限定期间自动切换为对应皮肤，其余日期恢复常规界面',
                      'Automatically switch to active holiday edition during its event window',
                    )}
                  >
                    <div className="w-[152px]">
                      <GlassSelect
                        label=""
                        value={seasonalAutoSwitch}
                        onValueChange={(v) => {
                          if (v === 'off' || v === 'auto') onSeasonalAutoSwitchChange(v)
                        }}
                        options={[
                          { value: 'off', label: t(lang, '关闭', 'Off') },
                          { value: 'auto', label: t(lang, '自动切换', 'Auto') },
                        ]}
                        className="w-full"
                      />
                    </div>
                  </AppleRow>
                </AppleGroup>

                {/* Spatial Particle FX */}
                <AppleGroup
                  darkMode={darkMode}
                  title={t(lang, '动态空间天幕与粒子宇宙', 'Monumental Spatial Worlds & GPU Particles')}
                  footer={t(
                    lang,
                    'WebGL2 双通道 GPU 体积光影引擎：全屏光线步进星云/极光/圣光天幕 + 4,500 颗 3D 透视 GPU 粒子云，支持广角镜头鼠标视差与音乐深空律动。',
                    'Dual-pass WebGL2 GPU volumetric world shader + 4,500 3D perspective GPU particles with panoramic cursor parallax and audio-reactive resonance.',
                  )}
                >
                  <div className="py-3">
                    <div className="grid grid-cols-3 gap-2 sm:grid-cols-6">
                      {([
                        {
                          id: 'off',
                          zh: '关闭',
                          en: 'Off',
                          grad: darkMode
                            ? 'radial-gradient(circle at 50% 45%, rgba(255,255,255,0.06), transparent 70%)'
                            : 'radial-gradient(circle at 50% 45%, rgba(15,23,42,0.06), transparent 70%)',
                          icon: (
                            <svg viewBox="0 0 24 24" className="h-[18px] w-[18px]" fill="none" stroke="currentColor" strokeWidth="1.5">
                              <circle cx="12" cy="12" r="7.5" strokeDasharray="3 3" opacity="0.7" />
                              <path d="M8.5 15.5L15.5 8.5" strokeLinecap="round" opacity="0.6" />
                            </svg>
                          ),
                        },
                        {
                          id: 'starlight',
                          zh: '苍穹星海',
                          en: 'Cosmos',
                          grad: darkMode
                            ? 'radial-gradient(circle at 50% 35%, rgba(167,139,250,0.34), rgba(56,189,248,0.12) 55%, transparent 78%)'
                            : 'radial-gradient(circle at 50% 35%, rgba(124,58,237,0.22), rgba(56,189,248,0.10) 55%, transparent 78%)',
                          icon: (
                            <svg viewBox="0 0 24 24" className="h-[18px] w-[18px]" fill="none">
                              <path d="M12 2.5L13.45 9.55L20.5 11L13.45 12.45L12 19.5L10.55 12.45L3.5 11L10.55 9.55L12 2.5Z" fill="currentColor" opacity="0.92" />
                              <circle cx="17.8" cy="6.2" r="1.15" fill="currentColor" opacity="0.65" />
                              <circle cx="6.5" cy="16.8" r="0.9" fill="currentColor" opacity="0.5" />
                            </svg>
                          ),
                        },
                        {
                          id: 'sakura',
                          zh: '浮世樱谷',
                          en: 'Sakura Valley',
                          grad: darkMode
                            ? 'radial-gradient(circle at 50% 35%, rgba(251,182,206,0.34), rgba(244,114,182,0.12) 58%, transparent 78%)'
                            : 'radial-gradient(circle at 50% 35%, rgba(244,114,182,0.24), rgba(251,182,206,0.12) 58%, transparent 78%)',
                          icon: (
                            <svg viewBox="0 0 24 24" className="h-[18px] w-[18px]" fill="none">
                              <path
                                d="M12.2 19.4C8.4 17.6 5.6 14 6.2 9.4C6.6 6.4 8.7 4.7 10.6 5.1C11.4 5.3 11.9 6.2 12.2 7.1C12.5 6.2 13 5.3 13.8 5.1C15.7 4.7 17.8 6.4 18.2 9.4C18.8 14 16 17.6 12.2 19.4Z"
                                fill="currentColor"
                                opacity="0.88"
                              />
                              <path d="M12.2 8.2V16.6" stroke={darkMode ? '#14141d' : '#ffffff'} strokeWidth="0.9" strokeLinecap="round" opacity="0.5" />
                            </svg>
                          ),
                        },
                        {
                          id: 'prism',
                          zh: '圣殿棱晶',
                          en: 'Prism Vault',
                          grad: darkMode
                            ? 'radial-gradient(circle at 50% 35%, rgba(96,165,250,0.32), rgba(192,132,252,0.14) 58%, transparent 78%)'
                            : 'radial-gradient(circle at 50% 35%, rgba(59,130,246,0.22), rgba(168,85,247,0.12) 58%, transparent 78%)',
                          icon: (
                            <svg viewBox="0 0 24 24" className="h-[18px] w-[18px]" fill="none">
                              <path d="M12 3L18.5 11.6L12 21L5.5 11.6L12 3Z" stroke="currentColor" strokeWidth="1.4" fill="currentColor" fillOpacity="0.16" />
                              <path d="M12 3L13.4 11.4L12 21M5.5 11.6L13.4 11.4L18.5 11.6" stroke="currentColor" strokeWidth="1.05" opacity="0.72" />
                            </svg>
                          ),
                        },
                        {
                          id: 'aurora',
                          zh: '冰穹极光',
                          en: 'Polar Aurora',
                          grad: darkMode
                            ? 'radial-gradient(circle at 50% 35%, rgba(52,211,153,0.34), rgba(56,189,248,0.16) 58%, transparent 78%)'
                            : 'radial-gradient(circle at 50% 35%, rgba(16,185,129,0.24), rgba(14,165,233,0.14) 58%, transparent 78%)',
                          icon: (
                            <svg viewBox="0 0 24 24" className="h-[18px] w-[18px]" fill="none" stroke="currentColor" strokeLinecap="round">
                              <path d="M3.5 14.5C6.8 9.2 10.2 16.4 13.8 10.6C16.2 6.8 18.4 9.5 20.5 7.4" strokeWidth="1.7" opacity="0.92" />
                              <path d="M4.2 17.8C7.6 13.2 11.2 19.2 14.8 14.2C17.2 10.8 19.0 13.0 20.4 11.5" strokeWidth="1.2" opacity="0.52" />
                            </svg>
                          ),
                        },
                        {
                          id: 'sparks',
                          zh: '熔星火穹',
                          en: 'Solar Corona',
                          grad: darkMode
                            ? 'radial-gradient(circle at 50% 35%, rgba(251,146,60,0.36), rgba(244,63,94,0.14) 58%, transparent 78%)'
                            : 'radial-gradient(circle at 50% 35%, rgba(249,115,22,0.24), rgba(244,63,94,0.12) 58%, transparent 78%)',
                          icon: (
                            <svg viewBox="0 0 24 24" className="h-[18px] w-[18px]" fill="none">
                              <path d="M13.2 4.2C12.2 8.2 16.2 10.2 14.8 14.8C14.1 17.1 12.1 18.8 10.2 19.5C11.4 16.2 8.4 14.2 9.4 10.4C10.1 7.8 11.6 5.8 13.2 4.2Z" fill="currentColor" opacity="0.9" />
                              <circle cx="17.2" cy="7.2" r="1.2" fill="currentColor" opacity="0.7" />
                              <circle cx="7.4" cy="14.2" r="0.95" fill="currentColor" opacity="0.55" />
                            </svg>
                          ),
                        },
                      ] as const).map((p) => {
                        const selected = particleStyle === p.id
                        return (
                          <button
                            key={p.id}
                            type="button"
                            onClick={() => onParticleStyleChange(p.id)}
                            style={{
                              backgroundImage: p.grad,
                              ...(selected
                                ? {
                                    borderColor: accent.hex,
                                    backgroundColor: `${accent.hex}22`,
                                    boxShadow: `0 0 0 1px ${accent.hex}44 inset`,
                                  }
                                : undefined),
                            }}
                            className={`flex cursor-pointer flex-col items-center gap-1.5 rounded-[12px] border px-2 py-2.5 text-center transition-all hover:scale-[1.03] ${
                              darkMode ? 'border-white/10 bg-white/[0.03]' : 'border-black/10 bg-black/[0.02]'
                            }`}
                          >
                            <span className="flex h-5 w-5 items-center justify-center opacity-90">{p.icon}</span>
                            <span className="text-[11px] font-medium">{lang === 'en' ? p.en : p.zh}</span>
                          </button>
                        )
                      })}
                    </div>
                  </div>

                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between text-[13px]">
                      <span className="font-medium">{t(lang, '粒子密度', 'Particle Density')}</span>
                      <span className="text-[12px] font-medium tabular-nums opacity-55">{particleDensity}%</span>
                    </div>
                    <RangeSlider
                      label=""
                      showValue={false}
                      value={particleDensity}
                      onChange={onParticleDensityChange}
                      min={10}
                      max={100}
                      step={5}
                      size="sm"
                      color={accent.hex}
                    />
                  </div>

                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between text-[13px]">
                      <span className="font-medium">{t(lang, '粒子飘动速度', 'Flow Speed')}</span>
                      <span className="text-[12px] font-medium tabular-nums opacity-55">{particleSpeed.toFixed(1)}×</span>
                    </div>
                    <RangeSlider
                      label=""
                      showValue={false}
                      value={Math.round(particleSpeed * 10)}
                      onChange={(v) => onParticleSpeedChange(v / 10)}
                      min={3}
                      max={22}
                      step={1}
                      size="sm"
                      color={accent.hex}
                    />
                  </div>

                  <AppleRow
                    title={t(lang, '随音乐播放律动加速', 'Audio-Reactive Pulse')}
                    description={t(lang, '播放音乐时自动提升粒子流光亮度与律动速度', 'Boost particle glow and drift speed while music is playing')}
                  >
                    <Switch
                      label=""
                      size="sm"
                      checked={particleAudioReactive}
                      onChange={onParticleAudioReactiveChange}
                      color={accent.hex}
                    />
                  </AppleRow>
                </AppleGroup>

                {/* 3D Vinyl Room Studio */}
                <AppleGroup
                  darkMode={darkMode}
                  title={t(lang, '3D 黑胶空间定制', '3D Vinyl Room Studio')}
                  action={
                    onOpenVinyl3D && (
                      <GlassButton
                        size="sm"
                        material="tinted"
                        className={accent.buttonBgClass}
                        icon={<HugeiconsIcon icon={SparklesIcon} />}
                        iconPosition="start"
                        onClick={onOpenVinyl3D}
                      >
                        {t(lang, '进入 3D 空间', 'Open 3D Room')}
                      </GlassButton>
                    )
                  }
                  footer={t(
                    lang,
                    '所有 3D 唱片外观、轨道光环与浮空星尘粒子均实时同步，也可在 3D 空间内直接调节。',
                    'Changes sync live to the native SceneKit 3D Vinyl Room and can also be tweaked inside the room.',
                  )}
                >
                  {/* 1. 3D Resonator Morphology (6 Distinct 3D Sculptural Forms) */}
                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between">
                      <span className="text-[13px] font-medium">{t(lang, '3D 唱片形态', '3D Resonator Form')}</span>
                      <span className="text-[11.5px] opacity-65">{t(lang, '6 种立体几何形态', '6 Sculptural Forms')}</span>
                    </div>
                    <div className="grid grid-cols-2 gap-2 sm:grid-cols-3">
                      {([
                        { id: 'vinyl', zh: '星阵唱盘', en: 'Arcane Disc', subZh: '经典双层魔法星阵', subEn: 'Classic rune platter' },
                        { id: 'armillary', zh: '天体浑天仪', en: 'Armillary', subZh: '四轴立体星象环笼', subEn: '4-axis celestial cage' },
                        { id: 'lotus', zh: '晶莲光瓣', en: 'Crystal Lotus', subZh: '24 瓣律动折射晶莲', subEn: '24-petal prism bloom' },
                        { id: 'prism', zh: '棱镜浮岛', en: 'Prism Crown', subZh: '18 座悬浮晶石方尖碑', subEn: '18 levitating obelisks' },
                        { id: 'vortex', zh: '黑洞吸积盘', en: 'Event Horizon', subZh: '引力透镜与极轴光束', subEn: 'Warped accretion halo' },
                        { id: 'chrono', zh: '时空星轮', en: 'Chrono Wheel', subZh: '三层陀飞轮机械星齿', subEn: '3-tier tourbillon gears' },
                      ] as const).map((form) => {
                        const selected = vinyl3DForm === form.id
                        return (
                          <button
                            key={form.id}
                            type="button"
                            onClick={() => onVinyl3DFormChange(form.id)}
                            style={
                              selected
                                ? {
                                    borderColor: `${accent.hex}b3`,
                                    backgroundColor: darkMode ? `${accent.hex}22` : `${accent.hex}14`,
                                    boxShadow: `0 0 0 1px ${accent.hex}66`,
                                  }
                                : undefined
                            }
                            className={`flex cursor-pointer items-center gap-2.5 rounded-[13px] border px-3 py-2.5 text-left transition-all hover:scale-[1.015] ${
                              selected
                                ? ''
                                : darkMode
                                  ? 'border-white/10 bg-white/[0.03] hover:bg-white/[0.06]'
                                  : 'border-slate-900/10 bg-slate-900/[0.03] hover:bg-slate-900/[0.06]'
                            }`}
                          >
                            <span
                              className={`flex size-8 shrink-0 items-center justify-center rounded-[10px] border ${
                                selected
                                  ? 'border-transparent text-white'
                                  : darkMode
                                    ? 'border-white/12 bg-white/[0.06] text-white/80'
                                    : 'border-slate-900/10 bg-white text-neutral-800'
                              }`}
                              style={selected ? { backgroundColor: accent.hex } : undefined}
                            >
                              {form.id === 'vinyl' && (
                                <svg viewBox="0 0 24 24" className="size-4.5" fill="none" stroke="currentColor" strokeWidth="1.8">
                                  <circle cx="12" cy="12" r="9" />
                                  <circle cx="12" cy="12" r="5.2" strokeDasharray="2.5 2" />
                                  <circle cx="12" cy="12" r="2" fill="currentColor" />
                                </svg>
                              )}
                              {form.id === 'armillary' && (
                                <svg viewBox="0 0 24 24" className="size-4.5" fill="none" stroke="currentColor" strokeWidth="1.7">
                                  <circle cx="12" cy="12" r="8.5" />
                                  <ellipse cx="12" cy="12" rx="8.5" ry="3.6" transform="rotate(-28 12 12)" />
                                  <ellipse cx="12" cy="12" rx="8.5" ry="3.6" transform="rotate(38 12 12)" />
                                  <circle cx="12" cy="12" r="1.8" fill="currentColor" />
                                </svg>
                              )}
                              {form.id === 'lotus' && (
                                <svg viewBox="0 0 24 24" className="size-4.5" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinejoin="round">
                                  <path d="M12 3L15.2 9.5L21 12L15.2 14.5L12 21L8.8 14.5L3 12L8.8 9.5Z" />
                                  <circle cx="12" cy="12" r="2.2" />
                                </svg>
                              )}
                              {form.id === 'prism' && (
                                <svg viewBox="0 0 24 24" className="size-4.5" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinejoin="round">
                                  <polygon points="12,2.5 16,8 12,21.5 8,8" />
                                  <path d="M4.5 9.5L6.5 6.5L8.2 10.5M19.5 9.5L17.5 6.5L15.8 10.5" />
                                </svg>
                              )}
                              {form.id === 'vortex' && (
                                <svg viewBox="0 0 24 24" className="size-4.5" fill="none" stroke="currentColor" strokeWidth="1.7">
                                  <circle cx="12" cy="12" r="3.6" />
                                  <ellipse cx="12" cy="12" rx="9.5" ry="3.3" transform="rotate(-16 12 12)" />
                                  <path d="M12 2.5v4.5M12 17v4.5" strokeLinecap="round" />
                                </svg>
                              )}
                              {form.id === 'chrono' && (
                                <svg viewBox="0 0 24 24" className="size-4.5" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round">
                                  <circle cx="12" cy="12" r="7.5" strokeDasharray="2.2 2.2" />
                                  <circle cx="12" cy="12" r="4.5" />
                                  <path d="M12 12V7.8M12 12l3.4 2" />
                                </svg>
                              )}
                            </span>
                            <div className="min-w-0 flex-1">
                              <div className="truncate text-[12px] font-semibold">{lang === 'en' ? form.en : form.zh}</div>
                              <div className="truncate text-[10.5px] opacity-65">{lang === 'en' ? form.subEn : form.subZh}</div>
                            </div>
                          </button>
                        )
                      })}
                    </div>
                  </div>

                  {/* 2. 40K Metal GPU Particle Forms (7 Morphologies) */}
                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between">
                      <span className="text-[13px] font-medium">{t(lang, '4 万级 GPU 粒子背景形态', '40K GPU Particle Form')}</span>
                      <span className="text-[11.5px] opacity-65">{t(lang, 'Metal 实时变形', 'Live Metal Morph')}</span>
                    </div>
                    <div className="grid grid-cols-2 gap-1.5 sm:grid-cols-4">
                      {([
                        { id: 'stardust', zh: '专辑星尘', en: 'Stardust' },
                        { id: 'galaxy', zh: '星系旋臂', en: 'Galaxy' },
                        { id: 'flow', zh: '流光星瀑', en: 'Starflow' },
                        { id: 'cosmos', zh: '深空星穹', en: 'Cosmos' },
                        { id: 'supernova', zh: '超新星环', en: 'Supernova' },
                        { id: 'vortex', zh: '虫洞漩涡', en: 'Vortex' },
                        { id: 'aurora', zh: '极光天幕', en: 'Aurora' },
                      ] as const).map((pf) => {
                        const active = vinyl3DParticleForm === pf.id
                        return (
                          <button
                            key={pf.id}
                            type="button"
                            onClick={() => onVinyl3DParticleFormChange(pf.id)}
                            style={
                              active
                                ? { backgroundColor: accent.hex, borderColor: 'transparent', color: '#ffffff' }
                                : undefined
                            }
                            className={`cursor-pointer rounded-[10px] border px-2.5 py-1.5 text-[11.5px] font-medium transition ${
                              active
                                ? 'shadow-sm'
                                : darkMode
                                  ? 'border-white/10 bg-white/[0.04] hover:bg-white/[0.08]'
                                  : 'border-slate-900/10 bg-slate-900/[0.04] hover:bg-slate-900/[0.08]'
                            }`}
                          >
                            {lang === 'en' ? pf.en : pf.zh}
                          </button>
                        )
                      })}
                    </div>
                  </div>

                  {/* 3. Theme Palette + Custom Studio Mode */}
                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between">
                      <span className="text-[13px] font-medium">{t(lang, '主题配色与自定义', 'Theme & Custom Palette')}</span>
                      <button
                        type="button"
                        onClick={() => {
                          const presets: [string, string, string][] = [
                            ['#38bdf8', '#818cf8', '#f472b6'],
                            ['#34d399', '#06b6d4', '#fde047'],
                            ['#fb7185', '#c084fc', '#60a5fa'],
                            ['#f59e0b', '#ef4444', '#fef08a'],
                            ['#a78bfa', '#2dd4bf', '#f9a8d4'],
                          ]
                          const forms: Vinyl3DFormId[] = ['vinyl', 'armillary', 'lotus', 'prism', 'vortex', 'chrono']
                          const pForms: Vinyl3DParticleFormId[] = ['stardust', 'galaxy', 'flow', 'cosmos', 'supernova', 'vortex', 'aurora']
                          const pick = presets[Math.floor(Math.random() * presets.length)]
                          onVinyl3DStyleChange('custom')
                          onVinyl3DCustomPrimaryChange(pick[0])
                          onVinyl3DCustomSecondaryChange(pick[1])
                          onVinyl3DCustomAccentChange(pick[2])
                          onVinyl3DFormChange(forms[Math.floor(Math.random() * forms.length)])
                          onVinyl3DParticleFormChange(pForms[Math.floor(Math.random() * pForms.length)])
                        }}
                        className={`cursor-pointer rounded-full border px-2.5 py-0.5 text-[11px] font-semibold transition ${
                          darkMode
                            ? 'border-white/15 bg-white/[0.06] text-white/85 hover:bg-white/[0.12]'
                            : 'border-slate-900/12 bg-slate-900/[0.05] text-neutral-800 hover:bg-slate-900/[0.10]'
                        }`}
                      >
                        {t(lang, '随机灵感组合', 'Randomize')}
                      </button>
                    </div>
                    <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
                      {([
                        { id: 'arcane', zh: '星穹魔法阵', en: 'Arcane', grad: 'linear-gradient(135deg,#7c3aed,#ec4899,#38bdf8)' },
                        { id: 'cyber', zh: '赛博霓虹', en: 'Cyber', grad: 'linear-gradient(135deg,#06b6d4,#6366f1,#d946ef)' },
                        { id: 'sakura', zh: '樱花幻梦', en: 'Sakura', grad: 'linear-gradient(135deg,#fb7185,#f472b6,#fde68a)' },
                        { id: 'solar', zh: '曜金圣环', en: 'Solar', grad: 'linear-gradient(135deg,#f59e0b,#ef4444,#fef08a)' },
                        { id: 'emerald', zh: '翡翠极境', en: 'Emerald', grad: 'linear-gradient(135deg,#10b981,#0ea5e9,#d9f99d)' },
                        { id: 'classic', zh: '典藏黑胶', en: 'Classic', grad: 'linear-gradient(135deg,#18181b,#52525b,#a855f7)' },
                        {
                          id: 'custom',
                          zh: '自定义配色',
                          en: 'Custom',
                          grad: `linear-gradient(135deg,${vinyl3DCustomPrimary},${vinyl3DCustomSecondary},${vinyl3DCustomAccent})`,
                        },
                      ] as const).map((st) => {
                        const selected = vinyl3DStyle === st.id
                        return (
                          <button
                            key={st.id}
                            type="button"
                            onClick={() => onVinyl3DStyleChange(st.id)}
                            style={selected ? { boxShadow: `0 0 0 2px ${accent.hex}` } : undefined}
                            className={`flex cursor-pointer flex-col overflow-hidden rounded-[12px] border text-left transition-transform hover:scale-[1.03] ${
                              darkMode ? 'border-white/12 bg-white/[0.03]' : 'border-slate-900/10 bg-slate-900/[0.025]'
                            }`}
                          >
                            <div className="h-8 w-full" style={{ background: st.grad }} />
                            <span className="truncate px-2 py-1.5 text-[11px] font-medium">
                              {lang === 'en' ? st.en : st.zh}
                            </span>
                          </button>
                        )
                      })}
                    </div>

                    {/* Inline Custom RGB Studio when 'custom' is selected */}
                    {vinyl3DStyle === 'custom' && (
                      <div
                        className={`mt-3 rounded-[14px] border p-3 ${
                          darkMode
                            ? 'border-white/12 bg-white/[0.04]'
                            : 'border-slate-900/10 bg-slate-900/[0.035]'
                        }`}
                      >
                        <div className="mb-2 flex items-center justify-between text-[11.5px] font-semibold">
                          <span>{t(lang, '自定义三色光场调色台', 'Custom Tri-Color Studio')}</span>
                          <span className="font-mono text-[10.5px] opacity-65">
                            {vinyl3DCustomPrimary} · {vinyl3DCustomSecondary} · {vinyl3DCustomAccent}
                          </span>
                        </div>
                        <div className="grid grid-cols-1 gap-2 sm:grid-cols-3">
                          {([
                            { label: t(lang, '主光色', 'Primary'), value: vinyl3DCustomPrimary, onChange: onVinyl3DCustomPrimaryChange },
                            { label: t(lang, '副光色', 'Secondary'), value: vinyl3DCustomSecondary, onChange: onVinyl3DCustomSecondaryChange },
                            { label: t(lang, '星光点缀', 'Accent'), value: vinyl3DCustomAccent, onChange: onVinyl3DCustomAccentChange },
                          ] as const).map((channel) => (
                            <label
                              key={channel.label}
                              className={`flex cursor-pointer items-center justify-between gap-2 rounded-[10px] border px-2.5 py-1.5 text-[12px] ${
                                darkMode
                                  ? 'border-white/10 bg-black/25'
                                  : 'border-slate-900/10 bg-white'
                              }`}
                            >
                              <span className="font-medium">{channel.label}</span>
                              <span className="flex items-center gap-1.5">
                                <span className="font-mono text-[10.5px] opacity-65">{channel.value.toUpperCase()}</span>
                                <input
                                  type="color"
                                  value={channel.value}
                                  onChange={(e) => channel.onChange(e.target.value)}
                                  className="size-5 cursor-pointer rounded border-0 bg-transparent p-0"
                                />
                              </span>
                            </label>
                          ))}
                        </div>
                      </div>
                    )}
                  </div>

                  {/* 4. Acoustic Spectrum Style */}
                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between text-[13px]">
                      <span className="font-medium">{t(lang, '声波频谱形态', 'Acoustic Spectrum Style')}</span>
                      <span className="text-[11.5px] opacity-65">{t(lang, '实时音频律动', 'Audio Reactive')}</span>
                    </div>
                    <div className="grid grid-cols-2 gap-1.5 sm:grid-cols-4">
                      {([
                        { id: 'bars', zh: '棱柱音柱', en: 'Prism Bars' },
                        { id: 'wave', zh: '液态光波', en: 'Liquid Wave' },
                        { id: 'orbs', zh: '浮空光球', en: 'Energy Orbs' },
                        { id: 'off', zh: '纯净关闭', en: 'Off' },
                      ] as const).map((sp) => {
                        const active = vinyl3DSpectrumStyle === sp.id
                        return (
                          <button
                            key={sp.id}
                            type="button"
                            onClick={() => onVinyl3DSpectrumStyleChange(sp.id)}
                            style={
                              active
                                ? { backgroundColor: accent.hex, borderColor: 'transparent', color: '#ffffff' }
                                : undefined
                            }
                            className={`cursor-pointer rounded-[10px] border px-2.5 py-1.5 text-[11.5px] font-medium transition ${
                              active
                                ? 'shadow-sm'
                                : darkMode
                                  ? 'border-white/10 bg-white/[0.04] hover:bg-white/[0.08]'
                                  : 'border-slate-900/10 bg-slate-900/[0.04] hover:bg-slate-900/[0.08]'
                            }`}
                          >
                            {lang === 'en' ? sp.en : sp.zh}
                          </button>
                        )
                      })}
                    </div>
                  </div>

                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between text-[13px]">
                      <span className="font-medium">{t(lang, '唱片模型尺寸', 'Vinyl Scale')}</span>
                      <span className="text-[12px] font-medium tabular-nums opacity-65">{Math.round(vinyl3DScale * 100)}%</span>
                    </div>
                    <RangeSlider
                      label=""
                      showValue={false}
                      value={Math.round(vinyl3DScale * 100)}
                      onChange={(v) => onVinyl3DScaleChange(v / 100)}
                      min={85}
                      max={125}
                      step={5}
                      size="sm"
                      color={accent.hex}
                    />
                  </div>

                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between text-[13px]">
                      <span className="font-medium">{t(lang, '旋转转速倍率', 'Spin Speed')}</span>
                      <span className="text-[12px] font-medium tabular-nums opacity-65">{vinyl3DSpinSpeed.toFixed(1)}×</span>
                    </div>
                    <RangeSlider
                      label=""
                      showValue={false}
                      value={Math.round(vinyl3DSpinSpeed * 10)}
                      onChange={(v) => onVinyl3DSpinSpeedChange(v / 10)}
                      min={4}
                      max={22}
                      step={1}
                      size="sm"
                      color={accent.hex}
                    />
                  </div>

                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between text-[13px]">
                      <span className="font-medium">{t(lang, '辉光与魔法光晕强度', 'Glow Intensity')}</span>
                      <span className="text-[12px] font-medium tabular-nums opacity-65">{Math.round(vinyl3DGlow * 100)}%</span>
                    </div>
                    <RangeSlider
                      label=""
                      showValue={false}
                      value={Math.round(vinyl3DGlow * 100)}
                      onChange={(v) => onVinyl3DGlowChange(v / 100)}
                      min={40}
                      max={150}
                      step={5}
                      size="sm"
                      color={accent.hex}
                    />
                  </div>

                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between text-[13px]">
                      <span className="font-medium">{t(lang, '立体轨道星环层数', 'Orbital Halo Rings')}</span>
                      <span className="text-[12px] font-medium tabular-nums opacity-65">
                        {vinyl3DRingCount === 0 ? t(lang, '关闭', 'Off') : `${vinyl3DRingCount} ${t(lang, '层', 'rings')}`}
                      </span>
                    </div>
                    <RangeSlider
                      label=""
                      showValue={false}
                      value={vinyl3DRingCount}
                      onChange={(v) => onVinyl3DRingCountChange(Math.round(v))}
                      min={0}
                      max={4}
                      step={1}
                      size="sm"
                      color={accent.hex}
                    />
                  </div>

                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between text-[13px]">
                      <span className="font-medium">{t(lang, '3D 悬浮晶屑数量', '3D Crystal Shard Count')}</span>
                      <span className="text-[12px] font-medium tabular-nums opacity-65">
                        {vinyl3DShardCount} {t(lang, '枚', 'shards')}
                      </span>
                    </div>
                    <RangeSlider
                      label=""
                      showValue={false}
                      value={vinyl3DShardCount}
                      onChange={(v) => onVinyl3DShardCountChange(Math.round(v))}
                      min={0}
                      max={24}
                      step={2}
                      size="sm"
                      color={accent.hex}
                    />
                  </div>

                  <AppleRow
                    title={t(lang, '3D 立体轨道星环', '3D Orbital Halos')}
                    description={t(lang, '在唱片外圈渲染多轴进动旋转的立体星环光晕', 'Render multi-axis gyroscopic orbital rings around the vinyl')}
                  >
                    <Switch
                      label=""
                      size="sm"
                      checked={vinyl3DShowRings}
                      onChange={onVinyl3DShowRingsChange}
                      color={accent.hex}
                    />
                  </AppleRow>

                  <AppleRow
                    title={t(lang, '3D 空间星尘粒子', '3D Floating Crystal Particles')}
                    description={t(lang, '在 3D 场景中环绕唱片飘浮发光晶屑与魔法光点', 'Emit glowing 3D crystal stardust inside the SceneKit stage')}
                  >
                    <Switch
                      label=""
                      size="sm"
                      checked={vinyl3DParticles}
                      onChange={onVinyl3DParticlesChange}
                      color={accent.hex}
                    />
                  </AppleRow>
                </AppleGroup>

                {/* Splash / Ignition Studio */}
                <AppleGroup
                  darkMode={darkMode}
                  title={t(lang, '开屏启动动画自定义', 'Custom Opening Splash')}
                  action={
                    <GlassButton
                      size="sm"
                      material="clear"
                      icon={<HugeiconsIcon icon={PlayIcon} />}
                      iconPosition="start"
                      onClick={onReplayIgnition}
                    >
                      {t(lang, '立即预览', 'Live Preview')}
                    </GlassButton>
                  }
                >
                  <AppleRow
                    title={t(lang, '启用宇宙开屏动画', 'Enable Opening Splash')}
                    description={t(lang, '启动应用时播放定制的星穹日出与品牌光效', 'Play your customized orbital ignition sequence on launch')}
                  >
                    <Switch
                      label=""
                      size="sm"
                      checked={ignitionEnabled}
                      onChange={onIgnitionEnabledChange}
                      color={accent.hex}
                    />
                  </AppleRow>

                  <AppleRow
                    title={t(lang, '动画编排模式', 'Splash Mode')}
                    description={t(lang, '支持 18s+ 史诗长片、完整版、轻盈或仅显示 Logo', 'Choose Grand Odyssey (18s+), Full, Lite, Logo Only, or Direct')}
                  >
                    <GlassTabs<IgnitionModeId>
                      aria-label={t(lang, '动画编排模式', 'Splash Mode')}
                      size="sm"
                      value={ignitionMode}
                      onValueChange={onIgnitionModeChange}
                      options={[
                        { value: 'odyssey', label: t(lang, '史诗长片', 'Odyssey') },
                        { value: 'full', label: t(lang, '完整', 'Full') },
                        { value: 'lite', label: t(lang, '轻盈', 'Lite') },
                        { value: 'logoOnly', label: t(lang, '极简', 'Logo') },
                        { value: 'direct', label: t(lang, '直达', 'Skip') },
                      ]}
                    />
                  </AppleRow>

                  {/* 5 Distinct Opening Film Styles (All ending with official CLAibum Logo) */}
                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between">
                      <p className="text-[13px] font-medium">
                        {t(lang, '开屏影片风格（均由 CLAibum 徽标收尾）', 'Opening Film Style (All End with CLAibum Logo)')}
                      </p>
                      <span className="text-[11px] opacity-48">
                        {t(lang, '随时可按 ESC 跳过', 'Press ESC anytime to skip')}
                      </span>
                    </div>
                    <div className="grid grid-cols-2 gap-2 sm:grid-cols-5">
                      {([
                        {
                          id: 'grandOdyssey',
                          zh: '寒芒·五幕长卷',
                          en: 'First Gleam',
                          subZh: '人未到寒芒先到·长片',
                          subEn: '18s Blade Odyssey',
                          grad: 'radial-gradient(circle at 50% 35%, rgba(226,232,240,0.22), rgba(56,189,248,0.10) 58%, transparent 82%)',
                          icon: (
                            <svg viewBox="0 0 24 24" className="h-[18px] w-[18px]" fill="none" stroke="currentColor" strokeWidth="1.45">
                              <circle cx="12" cy="12" r="8.2" opacity="0.42" />
                              <path d="M3 16.5L21 7.5" strokeLinecap="round" opacity="0.95" />
                              <path d="M12 7.5V16.5" strokeLinecap="round" opacity="0.45" />
                              <circle cx="12" cy="12" r="1.4" fill="currentColor" stroke="none" />
                            </svg>
                          ),
                        },
                        {
                          id: 'orbital',
                          zh: '星穹·破晓日出',
                          en: 'Orbital Dawn',
                          subZh: '深空地球弧缘晨光',
                          subEn: 'IMAX Earth Sunrise',
                          grad: 'radial-gradient(circle at 50% 35%, rgba(56,189,248,0.26), rgba(99,102,241,0.10) 58%, transparent 82%)',
                          icon: (
                            <svg viewBox="0 0 24 24" className="h-[18px] w-[18px]" fill="none" stroke="currentColor" strokeWidth="1.45">
                              <path d="M3.5 16.8C6.6 13.8 9.2 12.6 12 12.6C14.8 12.6 17.4 13.8 20.5 16.8" strokeLinecap="round" />
                              <circle cx="12" cy="9.2" r="2.6" fill="currentColor" fillOpacity="0.22" />
                              <path d="M12 4.2V5.4M7.2 6.8L8.1 7.6M16.8 6.8L15.9 7.6" strokeLinecap="round" opacity="0.72" />
                            </svg>
                          ),
                        },
                        {
                          id: 'liquidGlass',
                          zh: '无限流·维度回廊',
                          en: 'Infinite Flow',
                          subZh: '24 重深空递归方框',
                          subEn: 'Recursive Portal Dive',
                          grad: 'radial-gradient(circle at 50% 35%, rgba(168,85,247,0.26), rgba(56,189,248,0.12) 58%, transparent 82%)',
                          icon: (
                            <svg viewBox="0 0 24 24" className="h-[18px] w-[18px]" fill="none" stroke="currentColor" strokeWidth="1.35">
                              <rect x="3" y="3" width="18" height="18" rx="4.5" opacity="0.45" />
                              <rect x="6" y="6" width="12" height="12" rx="3" transform="rotate(8 12 12)" opacity="0.76" />
                              <rect x="9" y="9" width="6" height="6" rx="1.6" transform="rotate(16 12 12)" opacity="0.96" />
                            </svg>
                          ),
                        },
                        {
                          id: 'acousticWave',
                          zh: '声雕·克拉尼音场',
                          en: 'Chladni Field',
                          subZh: '极坐标声学驻波雕塑',
                          subEn: 'Cymatic Resonance',
                          grad: 'radial-gradient(circle at 50% 35%, rgba(52,211,153,0.24), rgba(56,189,248,0.10) 58%, transparent 82%)',
                          icon: (
                            <svg viewBox="0 0 24 24" className="h-[18px] w-[18px]" fill="none" stroke="currentColor" strokeWidth="1.35">
                              <circle cx="12" cy="12" r="8.2" opacity="0.38" />
                              <path d="M12 4.2C14.8 7.5 16.5 9.2 19.8 12C16.5 14.8 14.8 16.5 12 19.8C9.2 16.5 7.5 14.8 4.2 12C7.5 9.2 9.2 7.5 12 4.2Z" opacity="0.92" />
                              <circle cx="12" cy="12" r="2.2" fill="currentColor" fillOpacity="0.32" />
                            </svg>
                          ),
                        },
                        {
                          id: 'eclipseHalo',
                          zh: '黑曜·蚀日钻戒',
                          en: 'Obsidian Eclipse',
                          subZh: '月影合璧与香槟钻戒',
                          subEn: 'Totality Diamond Ring',
                          grad: 'radial-gradient(circle at 50% 35%, rgba(251,191,36,0.24), rgba(244,114,182,0.10) 58%, transparent 82%)',
                          icon: (
                            <svg viewBox="0 0 24 24" className="h-[18px] w-[18px]" fill="none" stroke="currentColor" strokeWidth="1.45">
                              <circle cx="12" cy="12" r="6.4" fill="currentColor" fillOpacity="0.16" />
                              <path d="M16.4 7.6L19.6 4.4M17.4 6.6L19.4 8.6" strokeLinecap="round" opacity="0.85" />
                              <circle cx="16.4" cy="7.6" r="1.35" fill="currentColor" stroke="none" />
                            </svg>
                          ),
                        },
                      ] as const).map((st) => {
                        const selected = ignitionStyle === st.id
                        return (
                          <button
                            key={st.id}
                            type="button"
                            onClick={() => onIgnitionStyleChange(st.id)}
                            style={{
                              backgroundImage: st.grad,
                              ...(selected
                                ? {
                                    borderColor: accent.hex,
                                    backgroundColor: `${accent.hex}22`,
                                    boxShadow: `0 0 0 1px ${accent.hex}44 inset`,
                                  }
                                : undefined),
                            }}
                            className={`flex cursor-pointer flex-col items-center gap-1 rounded-[12px] border px-2 py-2.5 text-center transition-all hover:scale-[1.02] ${
                              darkMode ? 'border-white/10 bg-white/[0.03]' : 'border-black/10 bg-black/[0.02]'
                            }`}
                          >
                            <span className="flex h-5 w-5 items-center justify-center opacity-90">{st.icon}</span>
                            <span className="text-[11.5px] font-semibold leading-tight">
                              {lang === 'en' ? st.en : st.zh}
                            </span>
                            <span className="text-[10px] leading-tight opacity-52">
                              {lang === 'en' ? st.subEn : st.subZh}
                            </span>
                          </button>
                        )
                      })}
                    </div>
                  </div>

                  <AppleRow
                    title={t(lang, '播放节奏速度', 'Animation Speed')}
                    description={t(lang, '调节开屏镜头推进与光效绽放的时间倍率', 'Adjust playback pacing of the launch sequence')}
                  >
                    <GlassTabs<IgnitionSpeedId>
                      aria-label={t(lang, '播放节奏速度', 'Animation Speed')}
                      size="sm"
                      value={ignitionSpeed}
                      onValueChange={onIgnitionSpeedChange}
                      options={[
                        { value: 'fast', label: t(lang, '疾速', 'Fast') },
                        { value: 'standard', label: t(lang, '标准', 'Standard') },
                        { value: 'cinematic', label: t(lang, '影院', 'Cinema') },
                      ]}
                    />
                  </AppleRow>

                  <div className="py-3">
                    <p className="mb-2 text-[13px] font-medium">{t(lang, '开屏星穹主题色', 'Splash Color Theme')}</p>
                    <div className="grid grid-cols-5 gap-2">
                      {([
                        { id: 'orbital', zh: '星轨蔚蓝', en: 'Orbital', color: '#38bdf8' },
                        { id: 'amethyst', zh: '紫晶星云', en: 'Amethyst', color: '#a855f7' },
                        { id: 'sakura', zh: '樱霞幻梦', en: 'Sakura', color: '#f472b6' },
                        { id: 'solar', zh: '日曜金辉', en: 'Solar', color: '#f59e0b' },
                        { id: 'emerald', zh: '极光翠影', en: 'Emerald', color: '#10b981' },
                      ] as const).map((th) => {
                        const selected = ignitionTheme === th.id
                        return (
                          <button
                            key={th.id}
                            type="button"
                            onClick={() => onIgnitionThemeChange(th.id)}
                            style={selected ? { borderColor: th.color, backgroundColor: `${th.color}24` } : undefined}
                            className={`flex cursor-pointer items-center justify-center gap-1.5 rounded-[10px] border px-2 py-2 text-[11.5px] font-medium transition-transform hover:scale-[1.03] ${
                              darkMode ? 'border-white/10 bg-white/[0.03]' : 'border-black/10 bg-black/[0.02]'
                            }`}
                          >
                            <span className="size-2.5 shrink-0 rounded-full" style={{ backgroundColor: th.color }} />
                            <span className="truncate">{lang === 'en' ? th.en : th.zh}</span>
                          </button>
                        )
                      })}
                    </div>
                  </div>

                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between text-[13px]">
                      <span className="font-medium">{t(lang, '日出辉光强度', 'Spotlight Intensity')}</span>
                      <span className="text-[12px] font-medium tabular-nums opacity-55">{ignitionSpotlight}%</span>
                    </div>
                    <RangeSlider
                      label=""
                      showValue={false}
                      value={ignitionSpotlight}
                      onChange={onIgnitionSpotlightChange}
                      min={0}
                      max={100}
                      step={5}
                      size="sm"
                      color={accent.hex}
                    />
                  </div>

                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between text-[13px]">
                      <span className="font-medium">{t(lang, '星辰粒子密度', 'Cosmic Particle Density')}</span>
                      <span className="text-[12px] font-medium tabular-nums opacity-55">{ignitionParticles}%</span>
                    </div>
                    <RangeSlider
                      label=""
                      showValue={false}
                      value={ignitionParticles}
                      onChange={onIgnitionParticlesChange}
                      min={0}
                      max={100}
                      step={5}
                      size="sm"
                      color={accent.hex}
                    />
                  </div>

                  <AppleRow
                    title={t(lang, '开屏空间合成音效', 'Spatial Intro Audio')}
                    description={t(lang, '深空谐波与 CLAibum 晶振和弦', 'Ambient cosmic pad with CLAibum crystal chime')}
                  >
                    <Switch
                      label=""
                      size="sm"
                      disabled={!ignitionEnabled}
                      checked={ignitionSound}
                      onChange={onIgnitionSoundChange}
                      color={accent.hex}
                    />
                  </AppleRow>

                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between text-[13px]">
                      <span className="font-medium">{t(lang, '开屏音效音量', 'Intro Audio Volume')}</span>
                      <span className="text-[12px] font-medium tabular-nums opacity-55">{ignitionVolume}%</span>
                    </div>
                    <RangeSlider
                      label=""
                      showValue={false}
                      value={ignitionVolume}
                      onChange={onIgnitionVolumeChange}
                      min={0}
                      max={100}
                      step={5}
                      size="sm"
                      color={accent.hex}
                    />
                  </div>
                </AppleGroup>
              </>
            )}

            {/* ==================== 1. APPEARANCE ==================== */}
            {activeCategory === 'appearance' && (
              <>
                <AppleGroup
                  darkMode={darkMode}
                  title={t(lang, '外观模式', 'Appearance')}
                  footer={t(
                    lang,
                    '选择“自动”将随 macOS 系统的日间/夜间模式无缝切换。',
                    'Choosing Auto follows macOS light and dark appearance seamlessly.',
                  )}
                >
                  <div className="flex items-center justify-between gap-4 py-3.5">
                    <div className="min-w-0">
                      <p className="text-[13.5px] font-medium">{t(lang, '外观', 'Theme')}</p>
                      <p className="mt-0.5 text-[11.5px] opacity-52">
                        {t(lang, '切换浅色、深色或跟随 Mac 系统外观', 'Choose Light, Dark, or Auto')}
                      </p>
                    </div>
                    <div className="flex items-center gap-3">
                      <AppearancePreviewCard
                        mode="light"
                        label={t(lang, '浅色', 'Light')}
                        selected={appearanceMode === 'light'}
                        accentHex={accent.hex}
                        darkMode={darkMode}
                        onClick={() => onAppearanceModeChange('light')}
                      />
                      <AppearancePreviewCard
                        mode="dark"
                        label={t(lang, '深色', 'Dark')}
                        selected={appearanceMode === 'dark'}
                        accentHex={accent.hex}
                        darkMode={darkMode}
                        onClick={() => onAppearanceModeChange('dark')}
                      />
                      <AppearancePreviewCard
                        mode="system"
                        label={t(lang, '自动', 'Auto')}
                        selected={appearanceMode === 'system'}
                        accentHex={accent.hex}
                        darkMode={darkMode}
                        onClick={() => onAppearanceModeChange('system')}
                      />
                    </div>
                  </div>

                  {/* Apple-style Circular Accent Color Swatches */}
                  <div className="flex items-center justify-between gap-4 py-3">
                    <div className="min-w-0">
                      <p className="text-[13.5px] font-medium">{t(lang, '强调色', 'Accent Color')}</p>
                      <p className="mt-0.5 text-[11.5px] opacity-52">
                        {lang === 'en' ? accent.labelEn : accent.label} ·{' '}
                        {t(lang, '同步按钮、滑块与液态光晕主色', 'Applied to buttons, sliders & aura')}
                      </p>
                    </div>
                    <div className="flex items-center gap-2.5">
                      {ACCENT_ORDER.map((key) => {
                        const item = THEME_ACCENTS[key]
                        const selected = themeAccentKey === key
                        return (
                          <button
                            key={key}
                            type="button"
                            title={lang === 'en' ? item.labelEn : item.label}
                            aria-label={lang === 'en' ? item.labelEn : item.label}
                            aria-pressed={selected}
                            onClick={() => {
                              onThemeAccentChange(key)
                              toast.success(
                                lang === 'en'
                                  ? `Accent color: ${item.labelEn}`
                                  : `已切换强调色：${item.label}`,
                              )
                            }}
                            style={{
                              backgroundColor: item.hex,
                              boxShadow: selected
                                ? `0 0 0 2px ${darkMode ? '#0c0e1a' : '#ffffff'}, 0 0 0 4px ${item.hex}`
                                : 'inset 0 1px 1px rgba(255,255,255,0.4)',
                            }}
                            className="flex size-5.5 cursor-pointer items-center justify-center rounded-full transition-transform duration-150 hover:scale-110 outline-none"
                          >
                            {selected && <span className="size-1.5 rounded-full bg-white" />}
                          </button>
                        )
                      })}
                    </div>
                  </div>
                </AppleGroup>

                <AppleGroup darkMode={darkMode} title={t(lang, '液态玻璃与光场', 'Liquid Glass & Lighting')}>
                  <AppleRow
                    title={t(lang, '全局毛玻璃质感', 'Global Frosted Glass Preset')}
                    description={t(lang, '统一控制侧边栏、底部状态栏与所有面板的通透与磨砂风格', 'Unifies sidebar, bottom status dock, and panels under one frost style')}
                  >
                    <GlassTabs<GlassStylePresetId>
                      aria-label={t(lang, '全局毛玻璃质感', 'Global Frosted Glass Preset')}
                      size="sm"
                      value={glassConfig.preset}
                      onValueChange={(id) => {
                        const found = GLASS_STYLE_PRESETS.find((p) => p.id === id)
                        onGlassConfigChange(found ? { preset: id, ...found.defaults } : { preset: id })
                      }}
                      options={GLASS_STYLE_PRESETS.map((p) => ({
                        value: p.id,
                        label: lang === 'en' ? p.en : p.zh,
                      }))}
                    />
                  </AppleRow>

                  <AppleRow
                    title={t(lang, '封面光晕联动', 'Dynamic Artwork Aura')}
                    description={t(lang, '随当前播放曲目的专辑主色实时渲染背景氛围光', 'Sync backdrop glow palette with active album art')}
                  >
                    <Switch
                      label=""
                      size="sm"
                      checked={dynamicAura}
                      onChange={onDynamicAuraChange}
                      color={accent.hex}
                    />
                  </AppleRow>

                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between text-[13px]">
                      <span className="font-medium">{t(lang, '背景光晕强度', 'Ambient Aura Intensity')}</span>
                      <span className="text-[12px] font-medium tabular-nums opacity-55">
                        {auraIntensity}%
                      </span>
                    </div>
                    <RangeSlider
                      label=""
                      showValue={false}
                      value={auraIntensity}
                      onChange={onAuraIntensityChange}
                      min={0}
                      max={100}
                      step={5}
                      size="sm"
                      color={accent.hex}
                    />
                  </div>

                  <AppleRow
                    title={t(lang, '光学折射微网格', 'Refraction Micro-Grid')}
                    description={t(lang, '在玻璃控件后方叠加精细坐标线以增强光学折射感', 'Subtle hairline grid behind glass surfaces')}
                  >
                    <Switch
                      label=""
                      size="sm"
                      checked={showGrid}
                      onChange={onShowGridChange}
                      color={accent.hex}
                    />
                  </AppleRow>

                  <AppleRow
                    title={t(lang, '界面字体比例', 'Interface Text Size')}
                    description={t(lang, '自定义全局文字大小，提升大屏或护眼阅读体验', 'Scale typography for density or eye comfort')}
                  >
                    <GlassTabs<UiScaleMode>
                      aria-label={t(lang, '界面字体比例', 'Text Size')}
                      size="sm"
                      value={uiScale}
                      onValueChange={onUiScaleChange}
                      options={[
                        { value: 'compact', label: t(lang, '紧凑', 'Small') },
                        { value: 'standard', label: t(lang, '标准', 'Default') },
                        { value: 'large', label: t(lang, '舒适', 'Large') },
                      ]}
                    />
                  </AppleRow>
                </AppleGroup>
              </>
            )}

            {/* ==================== 2. LAYOUT & COVER FLOW ==================== */}
            {activeCategory === 'layout' && (
              <>
                <AppleGroup
                  darkMode={darkMode}
                  title={t(lang, '主页封面流定制', 'Cover Flow Stage')}
                  footer={t(
                    lang,
                    '间距与景深角度会实时作用于主页 3D Cover Flow，无需重启。',
                    'Spacing and tilt apply live to the Home Cover Flow stage.',
                  )}
                >
                  <AppleRow
                    title={t(lang, '默认主页视图', 'Default Home View')}
                    description={t(lang, '切换封面流画廊或 15 专辑随机网格作为默认视图', 'Choose Cover Flow or randomized 15-album Grid')}
                  >
                    <GlassTabs<DefaultHomeViewMode>
                      aria-label={t(lang, '默认主页视图', 'Default Home View')}
                      size="sm"
                      value={defaultHomeView}
                      onValueChange={onDefaultHomeViewChange}
                      options={[
                        { value: 'coverflow', label: t(lang, '封面流', 'Flow') },
                        { value: 'grid', label: t(lang, '随机网格', 'Grid') },
                      ]}
                    />
                  </AppleRow>

                  <AppleRow
                    title={t(lang, '专辑封面间距', 'Album Cover Spacing')}
                    description={t(lang, '调节相邻专辑封面的横向展开距离', 'Adjust horizontal spread between adjacent covers')}
                  >
                    <GlassTabs<CoverSpacingMode>
                      aria-label={t(lang, '专辑封面间距', 'Cover Spacing')}
                      size="sm"
                      value={coverSpacing}
                      onValueChange={onCoverSpacingChange}
                      options={[
                        { value: 'compact', label: t(lang, '紧凑', 'Tight') },
                        { value: 'medium', label: t(lang, '适中', 'Balanced') },
                        { value: 'wide', label: t(lang, '宽敞', 'Wide') },
                      ]}
                    />
                  </AppleRow>

                  <AppleRow
                    title={t(lang, '封面景深倾斜角', '3D Perspective Tilt')}
                    description={t(lang, '控制两侧封面向中心环抱的立体透视角度', 'Control inward 3D angle of side album covers')}
                  >
                    <GlassTabs<CoverTiltMode>
                      aria-label={t(lang, '封面景深倾斜角', 'Perspective Tilt')}
                      size="sm"
                      value={coverTilt}
                      onValueChange={onCoverTiltChange}
                      options={[
                        { value: 'subtle', label: t(lang, '轻盈 20°', 'Subtle') },
                        { value: 'classic', label: t(lang, '经典 30°', 'Classic') },
                        { value: 'dramatic', label: t(lang, '剧场 38°', 'Dramatic') },
                      ]}
                    />
                  </AppleRow>
                </AppleGroup>

                <AppleGroup
                  darkMode={darkMode}
                  title={t(lang, '窗口与导航栏', 'Window & Sidebar')}
                  action={
                    <span className="rounded-full border border-current/12 bg-current/[0.05] px-2.5 py-0.5 text-[10.5px] font-semibold opacity-65">
                      {adaptive.mode === 'expanded'
                        ? t(lang, '完整模式', 'Expanded')
                        : adaptive.mode === 'compact'
                          ? t(lang, '紧凑模式', 'Compact')
                          : t(lang, '迷你模式', 'Minimum')}
                    </span>
                  }
                >
                  <AppleRow
                    title={t(lang, '侧边栏显示方式', 'Sidebar Style')}
                    description={t(lang, '自动模式会随窗口宽度折叠为极简图标栏', 'Auto folds the sidebar into icons on narrower windows')}
                  >
                    <GlassTabs<SidebarPreference>
                      aria-label={t(lang, '侧边栏显示方式', 'Sidebar Style')}
                      size="sm"
                      value={adaptive.sidebarPreference}
                      onValueChange={(next) => updateAdaptivePreferences({ sidebar: next })}
                      options={[
                        { value: 'automatic', label: t(lang, '自动', 'Auto') },
                        { value: 'expanded', label: t(lang, '完整', 'Full') },
                        { value: 'icons', label: t(lang, '仅图标', 'Icons') },
                      ]}
                    />
                  </AppleRow>

                  <AppleRow
                    title={t(lang, '紧凑控件密度', 'Compact Control Density')}
                    description={t(lang, '收紧侧栏、顶栏与底部播放条的内边距', 'Tighter padding across toolbar, rail & player dock')}
                  >
                    <Switch
                      label=""
                      size="sm"
                      checked={adaptive.compactControls}
                      onChange={(v) => updateAdaptivePreferences({ compactControls: v })}
                      color={accent.hex}
                    />
                  </AppleRow>

                  <AppleRow
                    title={t(lang, '自动简化工具栏', 'Auto-Simplify Toolbar')}
                    description={t(lang, '窗口变窄时自动隐藏次要快捷键提示按钮', 'Hide secondary toolbar icons when window narrows')}
                  >
                    <Switch
                      label=""
                      size="sm"
                      checked={adaptive.autoSimplifyToolbar}
                      onChange={(v) => updateAdaptivePreferences({ autoSimplifyToolbar: v })}
                      color={accent.hex}
                    />
                  </AppleRow>

                  <AppleRow
                    title={t(lang, '弹簧布局过渡动画', 'Spring Layout Transitions')}
                    description={t(lang, '调整窗口大小与侧栏折叠时启用流畅弹性动画', 'Smooth spring motion on resize & sidebar collapse')}
                  >
                    <Switch
                      label=""
                      size="sm"
                      checked={adaptive.animateLayout}
                      onChange={(v) => updateAdaptivePreferences({ animateLayout: v })}
                      color={accent.hex}
                    />
                  </AppleRow>
                </AppleGroup>
              </>
            )}

            {activeCategory === 'island' && (
              <>
                <AppleGroup darkMode={darkMode}>
                  <AppleRow
                    title={t(lang, '屏幕顶部播放器', 'Top-edge player')}
                    description={t(lang, '播放时显示。将指针停在封面上可展开控制。', 'Appears during playback. Hover over the cover to expand.')}
                  >
                    <Switch label="" size="sm" checked={showIsland} onChange={onShowIslandChange} color={accent.hex} />
                  </AppleRow>
                  <div className="flex flex-wrap items-center justify-between gap-2 py-3">
                    <span className="text-[13px] font-medium">{t(lang, '显示位置', 'Placement')}</span>
                    <GlassTabs<IslandMode>
                      aria-label={t(lang, '显示位置', 'Placement')} size="sm" value={islandDisplays.mode}
                      onValueChange={mode => postNative({ type: 'configureIsland', mode })}
                      options={[
                        { value: 'auto', label: t(lang, '自动', 'Auto') },
                        { value: 'primary', label: t(lang, '主显示器', 'Main') },
                        { value: 'all', label: t(lang, '全部', 'All') },
                        { value: 'custom', label: t(lang, '自定义', 'Custom') },
                      ]}
                    />
                  </div>
                </AppleGroup>
                <AppleGroup darkMode={darkMode}>
                  <NotchGlassSettings lang={lang} displays={islandDisplays} accent={accent.hex} />
                </AppleGroup>
                <AppleGroup darkMode={darkMode}
                  title={t(lang, '已连接的显示器', 'Connected displays')}
                  footer={islandDisplays.mode === 'custom' && islandDisplays.offline > 0
                    ? t(lang, '已记住断开的显示器，重新连接后将恢复显示。', 'Disconnected displays will return to your selection when reconnected.')
                    : t(lang, '单独切换屏幕会启用自定义模式。每块屏幕的外观会分别保存。', 'Switch a screen on or off to customize placement. Each screen remembers its style.')}
                >
                  {islandDisplays.screens.length === 0 && (
                    <p className="py-5 text-sm opacity-60">{t(lang, '请在 Mac 客户端中选择显示器。', 'Choose displays in the Mac app.')}</p>
                  )}
                  {islandDisplays.screens.map((screen, i) => {
                    const name = screen.builtin ? t(lang, '内建显示器', 'Built-in display') : screen.name
                    const attached = !screen.native && screen.style === 'notch'
                    const active = screen.native || (screen.selected && showIsland)
                    return (
                      <div key={screen.id} className="flex flex-wrap items-center gap-x-4 gap-y-2 py-4">
                        <div aria-hidden className="flex w-[98px] shrink-0 flex-col items-center gap-0.5">
                          <div className="relative h-[59px] w-full overflow-hidden rounded-[7px] border-[3px] border-zinc-950 shadow-md"
                            style={{ background: active
                              ? 'linear-gradient(145deg, #79bcfb, #7479cd 43%, #5c47a1 45%, #2b2762 72%, #181b35)'
                              : 'linear-gradient(160deg, #898f9c, #464a59)' }}>
                            {(active || screen.notched) && (
                              <span className={`absolute left-1/2 -translate-x-1/2 bg-black ${attached || (!active && screen.notched) ? 'top-0 h-[6px] rounded-b-[3px]' : 'top-1 h-[5px] rounded-full'} ${active ? 'w-8' : 'w-5'}`}>
                                {active && <span className="absolute left-[3px] top-[1px] size-[3px] rounded-sm bg-violet-300" />}
                              </span>
                            )}
                            <span className="absolute inset-x-0 top-5 text-center text-[14px] font-semibold text-white">{i + 1}</span>
                          </div>
                          <span className={screen.builtin ? 'h-[3px] w-[104px] rounded-b-full bg-zinc-400' : 'h-1.5 w-6 rounded-b-sm bg-zinc-400'} />
                        </div>
                        <div className="flex min-w-0 flex-1 basis-[205px] flex-col gap-2">
                          <div className="flex items-center justify-between gap-2">
                            <div className="min-w-0">
                              <p className="truncate text-[14px] font-semibold" title={name}>{name}</p>
                              <p className="mt-0.5 text-[11.5px] tabular-nums opacity-60">
                                {screen.primary && t(lang, '主显示器 · ', 'Main · ')}{screen.width} × {screen.height}
                              </p>
                            </div>
                            {!screen.native && <Switch size="sm" label="" checked={screen.selected}
                              onChange={visible => postNative({ type: 'configureIsland', display: screen.id, visible })}
                              color={accent.hex} />}
                          </div>
                          {screen.native ? (
                            <p className="text-[12px] leading-relaxed opacity-65">{t(lang, '此屏幕使用系统灵动岛，CLAibum 不会叠加播放器。', 'The system Dynamic Island stays clear of CLAibum overlays.')}</p>
                          ) : (
                            <div className="flex flex-wrap items-center justify-between gap-2">
                              <GlassTabs<IslandStyle> size="sm" aria-label={name + t(lang, '外观', ' style')} value={screen.style}
                                options={[
                                  { value: 'notch', label: screen.notched ? t(lang, '贴合刘海', 'Fit notch') : t(lang, '贴顶刘海', 'Notch') },
                                  { value: 'pill', label: t(lang, '悬浮胶囊', 'Pill') },
                                ]}
                                onValueChange={style => postNative({ type: 'configureIsland', display: screen.id, style })}
                              />
                              <GlassButton size="sm" material="clear"
                                onClick={() => postNative({ type: 'configureIsland', display: screen.id, preview: true })}>
                                {t(lang, '预览', 'Preview')}
                              </GlassButton>
                            </div>
                          )}
                        </div>
                      </div>
                    )
                  })}
                </AppleGroup>
              </>
            )}

            {/* ==================== 3. AUDIO & SOUND ==================== */}
            {activeCategory === 'audio' && (
              <>
                <AppleGroup
                  darkMode={darkMode}
                  title={t(lang, 'CoreAudio 硬件输出', 'CoreAudio Output')}
                  action={
                    <GlassButton
                      size="sm"
                      material="clear"
                      icon={<HugeiconsIcon icon={ArrowReloadHorizontalIcon} />}
                      iconPosition="start"
                      onClick={onRefreshAudioDevices}
                    >
                      {t(lang, '刷新设备', 'Refresh')}
                    </GlassButton>
                  }
                >
                  <div className="py-3">
                    <GlassSelect
                      label={t(lang, '输出设备', 'Output Device')}
                      placeholder={t(lang, '选择音频输出设备', 'Select output device')}
                      value={selectedAudioDevice}
                      onValueChange={(next) => {
                        const value = next ?? ''
                        onOutputDeviceChange(value)
                        const found = deviceOptions.find((d) => d.value === value)
                        if (found) toast.info(t(lang, `输出切换至 ${found.label}`, `Output: ${found.label}`))
                      }}
                      options={deviceOptions}
                      className="w-full"
                    />
                  </div>

                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between text-[13px]">
                      <span className="font-medium">{t(lang, '切歌淡入过渡时长', 'Crossfade Duration')}</span>
                      <span className="text-[12px] font-medium tabular-nums opacity-55">
                        {crossfade === 0 ? t(lang, '关闭', 'Off') : `${crossfade}s`}
                      </span>
                    </div>
                    <RangeSlider
                      label=""
                      showValue={false}
                      value={crossfade}
                      onChange={onCrossfadeChange}
                      min={0}
                      max={12}
                      step={1}
                      size="sm"
                      color={accent.hex}
                    />
                  </div>

                  <AppleRow
                    title={t(lang, '独占模式偏好 (Exclusive Mode)', 'Exclusive Mode Preference')}
                    description={t(lang, '请求高解析无损音频硬件直通路由参数', 'Prefer bit-accurate direct hardware routing')}
                  >
                    <Switch
                      label=""
                      size="sm"
                      checked={exclusiveMode}
                      onChange={onExclusiveModeChange}
                      color={accent.hex}
                    />
                  </AppleRow>
                </AppleGroup>

                <AppleGroup
                  darkMode={darkMode}
                  title={t(lang, 'Mac 硬件与系统联动', 'macOS Hardware Integration')}
                  footer={t(
                    lang,
                    '快进步进秒数同步作用于系统“正在播放”控制中心与蓝牙耳机快进指令。',
                    'Skip interval applies to macOS Control Center & Bluetooth skip commands.',
                  )}
                >
                  <AppleRow
                    title={t(lang, '耳机 / 蓝牙断开时自动暂停', 'Auto-Pause on Headphone Disconnect')}
                    description={t(lang, '拔出耳机或 AirPods 断开切回外放时自动暂停，避免公放尴尬', 'Pause automatically when audio drops back to built-in speakers')}
                  >
                    <Switch
                      label=""
                      size="sm"
                      checked={autoPauseOnDisconnect}
                      onChange={onAutoPauseOnDisconnectChange}
                      color={accent.hex}
                    />
                  </AppleRow>

                  <AppleRow
                    title={t(lang, 'Mac 休眠时自动暂停', 'Auto-Pause on Mac Sleep')}
                    description={t(lang, '合盖或进入睡眠前自动暂停当前播放引擎', 'Pause active audio when your Mac goes to sleep')}
                  >
                    <Switch
                      label=""
                      size="sm"
                      checked={autoPauseOnSleep}
                      onChange={onAutoPauseOnSleepChange}
                      color={accent.hex}
                    />
                  </AppleRow>

                  <AppleRow
                    title={t(lang, '刘海播放器', 'Notch player')}
                    description={t(lang, '自定义显示器与顶部播放控件', 'Choose displays and player style')}
                  >
                    <GlassButton size="sm" onClick={() => setActiveCategory('island')}>
                      {t(lang, '显示器设置', 'Display settings')}
                    </GlassButton>
                  </AppleRow>

                  <AppleRow
                    title={t(lang, '顶部菜单栏实时播控图标', 'Menu Bar Live Playback Status')}
                    description={t(lang, '悬停在白色图标上查看曲名和进度，点击打开迷你播放器', 'Hover over the white icon for the track and time. Click to open the mini player.')}
                  >
                    <Switch
                      label=""
                      size="sm"
                      checked={showMenuBarStatus}
                      onChange={onShowMenuBarStatusChange}
                      color={accent.hex}
                    />
                  </AppleRow>

                  <AppleRow
                    title={t(lang, '快进 / 快退步进时长', 'Skip Forward / Back Interval')}
                    description={t(lang, '控制中心与媒体键单次快进/快退的跳转秒数', 'Step size for skip forward/backward commands')}
                  >
                    <GlassTabs<string>
                      aria-label={t(lang, '快进步进时长', 'Skip Interval')}
                      size="sm"
                      value={String(skipInterval)}
                      onValueChange={(v) => onSkipIntervalChange(Number(v))}
                      options={[
                        { value: '5', label: '5s' },
                        { value: '10', label: '10s' },
                        { value: '15', label: '15s' },
                        { value: '30', label: '30s' },
                      ]}
                    />
                  </AppleRow>
                </AppleGroup>
              </>
            )}

            {/* ==================== 4. TRACKPAD & SHORTCUTS ==================== */}
            {activeCategory === 'trackpad' && (
              <>
                <AppleGroup
                  darkMode={darkMode}
                  title={t(lang, 'Mac 触控板手势', 'Mac Trackpad Gestures')}
                >
                  <AppleRow
                    title={t(lang, '双指横向滑动切专辑 / 切歌', 'Two-Finger Horizontal Swipe')}
                    description={t(lang, '在主页横滑切换封面流，在展厅/黑胶页切歌，在其他页翻页', 'Scrub Cover Flow on Home, skip tracks in Theater, flip tabs elsewhere')}
                  >
                    <Switch
                      label=""
                      size="sm"
                      checked={trackpadSwipeEnabled}
                      onChange={onTrackpadSwipeEnabledChange}
                      color={accent.hex}
                    />
                  </AppleRow>

                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between text-[13px]">
                      <span className="font-medium">{t(lang, '双指滑动灵敏度', 'Swipe Sensitivity')}</span>
                      <span className="text-[12px] font-medium tabular-nums opacity-55">
                        {swipeSensitivity.toFixed(1)}×
                      </span>
                    </div>
                    <RangeSlider
                      label=""
                      showValue={false}
                      value={Math.round(swipeSensitivity * 10)}
                      onChange={(v) => onSwipeSensitivityChange(v / 10)}
                      min={5}
                      max={25}
                      step={1}
                      size="sm"
                      color={accent.hex}
                    />
                  </div>

                  <AppleRow
                    title={t(lang, '反转双指横滑方向', 'Invert Horizontal Swipe Direction')}
                    description={t(lang, '在自然滚动与传统翻页方向之间自由切换', 'Switch between natural and classic swipe direction')}
                  >
                    <Switch
                      label=""
                      size="sm"
                      disabled={!trackpadSwipeEnabled}
                      checked={invertSwipeDirection}
                      onChange={onInvertSwipeDirectionChange}
                      color={accent.hex}
                    />
                  </AppleRow>

                  <AppleRow
                    title={t(lang, '双指捏合进出沉浸展厅', 'Pinch to Enter / Exit Theater')}
                    description={t(lang, '双指张开进入全屏沉浸展厅，双指捏合返回主界面', 'Pinch out to enter Immersive Theater, pinch in to exit')}
                  >
                    <Switch
                      label=""
                      size="sm"
                      checked={pinchToTheater}
                      onChange={onPinchToTheaterChange}
                      color={accent.hex}
                    />
                  </AppleRow>
                </AppleGroup>

                <AppleGroup darkMode={darkMode} title={t(lang, 'Mac 键盘快捷键速查', 'Keyboard Shortcuts')}>
                  {shortcutsList.map((sc) => (
                    <AppleRow key={sc.keys} title={sc.label}>
                      <ShortcutKeycap keys={sc.keys} darkMode={darkMode} />
                    </AppleRow>
                  ))}
                </AppleGroup>
              </>
            )}

            {/* ==================== 5. GENERAL & STARTUP ==================== */}
            {activeCategory === 'general' && (
              <>
                <AppleGroup darkMode={darkMode} title={t(lang, '语言与启动偏好', 'Language & Startup')}>
                  <AppleRow
                    title={t(lang, '界面语言 / Language', 'Language / 界面语言')}
                    description={t(lang, '实时切换中文与英文界面文案', 'Switch interface between Chinese and English')}
                  >
                    <GlassTabs<AppLanguage>
                      aria-label={t(lang, '界面语言', 'Interface Language')}
                      size="sm"
                      value={lang}
                      onValueChange={onLanguageChange}
                      options={LANGUAGE_OPTIONS}
                    />
                  </AppleRow>

                  <AppleRow
                    title={t(lang, '默认启动页面', 'Launch Destination')}
                    description={t(lang, '下次打开 CLAibum 时自动进入的页面', 'Page opened automatically on next launch')}
                  >
                    <GlassTabs<StartupPageKey>
                      aria-label={t(lang, '默认启动页面', 'Startup Page')}
                      size="sm"
                      value={startupPage}
                      onValueChange={onStartupPageChange}
                      options={[
                        { value: 'home', label: t(lang, '主页', 'Home') },
                        { value: 'library', label: t(lang, '资料库', 'Library') },
                        { value: 'vinyl', label: t(lang, '黑胶', 'Vinyl') },
                        { value: 'services', label: t(lang, '服务', 'Services') },
                      ]}
                    />
                  </AppleRow>
                </AppleGroup>

                <AppleGroup
                  darkMode={darkMode}
                  title={t(lang, '老机性能与特效简化', 'Legacy Mac Performance')}
                  action={
                    <span
                      className={`inline-flex items-center gap-1.5 rounded-full border px-2.5 py-0.5 text-[11px] font-semibold ${
                        legacyPerfActive
                          ? darkMode
                            ? 'border-amber-400/35 bg-amber-500/15 text-amber-300'
                            : 'border-amber-600/30 bg-amber-500/15 text-amber-800'
                          : darkMode
                            ? 'border-emerald-400/35 bg-emerald-500/15 text-emerald-300'
                            : 'border-emerald-600/30 bg-emerald-500/15 text-emerald-800'
                      }`}
                    >
                      <span
                        className={`size-1.5 rounded-full ${
                          legacyPerfActive ? 'bg-amber-400' : 'bg-emerald-400'
                        }`}
                      />
                      {macOSVersionLabel} ·{' '}
                      {legacyPerfActive
                        ? t(lang, '简化特效中', 'Simplified')
                        : t(lang, '完整特效', 'Full FX')}
                    </span>
                  }
                  footer={t(
                    lang,
                    '自动检测规则：仅当系统为 macOS 13、14、15、16 时自动开启简化（关闭 60fps 粒子与音频律动、降低毛玻璃模糊与背景光晕、精简 3D 黑胶粒子/光环与轻量开屏）；其他系统版本保持完整特效。',
                    'Auto rule: simplifies effects only on macOS 13, 14, 15, and 16 (disables 60fps particles, reduces blur & aura glow, trims 3D vinyl particles/halos, and uses lite splash); newer versions keep full effects.',
                  )}
                >
                  <AppleRow
                    title={t(lang, '特效性能模式', 'Visual Effects Mode')}
                    description={
                      isLegacyMacOS
                        ? t(
                            lang,
                            `当前系统 ${macOSVersionLabel} 位于 13–16 老机优化区间，自动模式将启用简化特效`,
                            `${macOSVersionLabel} is in the macOS 13–16 range; Auto enables simplified effects`,
                          )
                        : t(
                            lang,
                            `当前系统 ${macOSVersionLabel} 不在 13–16 区间，自动模式将保持完整特效`,
                            `${macOSVersionLabel} is outside macOS 13–16; Auto keeps full visual effects`,
                          )
                    }
                  >
                    <GlassTabs<LegacyPerfMode>
                      aria-label={t(lang, '特效性能模式', 'Visual Effects Mode')}
                      size="sm"
                      value={legacyPerfMode}
                      onValueChange={onLegacyPerfModeChange}
                      options={[
                        { value: 'auto', label: t(lang, '自动 (13–16)', 'Auto (13–16)') },
                        { value: 'simplified', label: t(lang, '强制简化', 'Simplified') },
                        { value: 'full', label: t(lang, '完整特效', 'Full FX') },
                      ]}
                    />
                  </AppleRow>

                  <AppleRow
                    title={t(lang, '系统检测与一键优化脚本', 'Auto-Detect & Apply Script')}
                    description={t(
                      lang,
                      '根据当前 macOS 版本自动写入推荐的粒子、模糊、3D 与开屏参数（也可在终端运行 scripts/optimize-legacy-macos.sh）',
                      'Detects your macOS version and applies recommended effect defaults (CLI: scripts/optimize-legacy-macos.sh)',
                    )}
                  >
                    <GlassButton
                      size="sm"
                      material="tinted"
                      className={accent.buttonBgClass}
                      icon={<HugeiconsIcon icon={ArrowReloadHorizontalIcon} />}
                      iconPosition="start"
                      onClick={onRunLegacyPerfScript}
                    >
                      {t(lang, '自动检测并应用', 'Detect & Apply')}
                    </GlassButton>
                  </AppleRow>
                </AppleGroup>

                <AppleGroup
                  darkMode={darkMode}
                  title={t(lang, '开屏启动动画', 'Opening Splash')}
                  action={
                    <GlassButton
                      size="sm"
                      material="clear"
                      icon={<HugeiconsIcon icon={PlayIcon} />}
                      iconPosition="start"
                      onClick={onReplayIgnition}
                    >
                      {t(lang, '立即预览', 'Preview')}
                    </GlassButton>
                  }
                >
                  <AppleRow
                    title={t(lang, '启动时播放宇宙日出开屏', 'Orbital Sunrise Intro on Launch')}
                    description={t(lang, '支持随时按 ESC 或点击右下角按钮跳过', 'Press ESC or click Skip at any moment')}
                  >
                    <Switch
                      label=""
                      size="sm"
                      checked={ignitionEnabled}
                      onChange={onIgnitionEnabledChange}
                      color={accent.hex}
                    />
                  </AppleRow>

                  <AppleRow
                    title={t(lang, '开屏空间合成音效', 'Spatial Intro Audio')}
                    description={t(lang, '深空谐波与 CLAibum 晶振和弦', 'Ambient cosmic pad with CLAibum crystal chime')}
                  >
                    <Switch
                      label=""
                      size="sm"
                      disabled={!ignitionEnabled}
                      checked={ignitionSound}
                      onChange={onIgnitionSoundChange}
                      color={accent.hex}
                    />
                  </AppleRow>
                </AppleGroup>

                <AppleGroup darkMode={darkMode} title={t(lang, '还原设置', 'Reset')}>
                  {onReplayTours && (
                    <AppleRow
                      title={t(lang, '重播新手交互式引导', 'Replay Interactive Tours')}
                      description={t(
                        lang,
                        '重置所有页面的首次引导状态，并立即在主页重新开始高光步骤教程',
                        'Reset first-visit walkthrough flags and replay the interactive spotlight tour',
                      )}
                    >
                      <GlassButton
                        size="sm"
                        material="clear"
                        icon={<HugeiconsIcon icon={SparklesIcon} />}
                        iconPosition="start"
                        onClick={onReplayTours}
                      >
                        {t(lang, '重新引导', 'Replay')}
                      </GlassButton>
                    </AppleRow>
                  )}
                  <AppleRow
                    title={t(lang, '恢复所有默认偏好设置', 'Restore All Default Settings')}
                    description={t(
                      lang,
                      '重置外观、封面流、触控板与音频偏好（保留已登录账号与本地曲库）',
                      'Resets visual, layout, trackpad & audio prefs while keeping accounts',
                    )}
                  >
                    <GlassDialog alert>
                      <GlassDialogTrigger size="sm" material="clear">
                        {t(lang, '恢复默认', 'Reset')}
                      </GlassDialogTrigger>
                      <GlassDialogContent>
                        <GlassDialogTitle>
                          {t(lang, '恢复所有默认偏好设置？', 'Restore default preferences?')}
                        </GlassDialogTitle>
                        <GlassDialogDescription>
                          {t(
                            lang,
                            '外观色系、封面流间距、触控板手势、音频淡入与更新选项将恢复默认值，已连接的音乐账号和本地曲库不受影响。',
                            'Theme, Cover Flow, trackpad, audio, and update preferences will reset. Connected accounts and playlists stay intact.',
                          )}
                        </GlassDialogDescription>
                        <GlassDialogFooter>
                          <GlassDialogClose>{t(lang, '取消', 'Cancel')}</GlassDialogClose>
                          <GlassDialogClose
                            variant="solid"
                            value="confirm"
                            onClick={() => {
                              onResetSettings()
                              toast.success(t(lang, '已恢复全部默认设置', 'Preferences restored'))
                            }}
                          >
                            {t(lang, '确认重置', 'Reset')}
                          </GlassDialogClose>
                        </GlassDialogFooter>
                      </GlassDialogContent>
                    </GlassDialog>
                  </AppleRow>
                </AppleGroup>
              </>
            )}

            {/* ==================== 6. STORAGE & CACHE ==================== */}
            {activeCategory === 'storage' && (
              <>
                <AppleGroup darkMode={darkMode} title={t(lang, '封面磁盘缓存', 'Artwork Disk Cache')}>
                  <div className="py-3">
                    <div className="mb-2 flex items-center justify-between text-[13px]">
                      <span className="font-medium">{t(lang, '已缓存高清封面', 'Cached HD Artwork')}</span>
                      <span className="text-[12px] font-medium tabular-nums opacity-60">
                        {cacheSummary}
                      </span>
                    </div>
                    {/* Apple Storage–style visual bar */}
                    <div
                      className={`h-2.5 w-full overflow-hidden rounded-full ${
                        darkMode ? 'bg-white/10' : 'bg-black/8'
                      }`}
                    >
                      <div
                        className="h-full rounded-full transition-all duration-500"
                        style={{
                          width: `${Math.min(100, Math.max(6, (cacheCount ?? 0) > 0 ? Math.min(100, ((cacheCount ?? 0) / 300) * 100) : 6))}%`,
                          background: `linear-gradient(90deg, ${accent.hex}, #38bdf8)`,
                        }}
                      />
                    </div>
                  </div>

                  <AppleRow
                    title={t(lang, '专辑封面与曲目预加载', 'Preload Artwork & Tracks')}
                    description={t(lang, '后台缓存高清封面以降低切歌与 3D 空间加载延迟', 'Cache album artwork ahead for instant track switching')}
                  >
                    <Switch
                      label=""
                      size="sm"
                      checked={preloadLossless}
                      onChange={onPreloadLosslessChange}
                      color={accent.hex}
                    />
                  </AppleRow>

                  <AppleRow
                    title={t(lang, '清空离线封面缓存', 'Clear Artwork Cache')}
                    description={t(
                      lang,
                      '清理后将在下次浏览时重新拉取封面，不影响歌单与本地原文件',
                      'Safe to clear anytime; playlists and local audio files remain untouched',
                    )}
                  >
                    <GlassDialog alert>
                      <GlassDialogTrigger
                        size="sm"
                        material="tinted"
                        className="bg-rose-600 text-white"
                        icon={<HugeiconsIcon icon={Delete02Icon} />}
                        iconPosition="start"
                      >
                        {t(lang, '清空缓存', 'Clear Cache')}
                      </GlassDialogTrigger>
                      <GlassDialogContent>
                        <GlassDialogTitle>{t(lang, '清空离线封面缓存？', 'Clear artwork cache?')}</GlassDialogTitle>
                        <GlassDialogDescription>
                          {t(
                            lang,
                            `将移除已缓存的 ${cacheSummary}，不影响云端歌单与本地音频原文件。`,
                            `Cached ${cacheSummary} will be removed. Cloud playlists and local audio files remain untouched.`,
                          )}
                        </GlassDialogDescription>
                        <GlassDialogFooter>
                          <GlassDialogClose>{t(lang, '取消', 'Cancel')}</GlassDialogClose>
                          <GlassDialogClose
                            variant="solid"
                            value="confirm"
                            onClick={() => {
                              onClearCache()
                              toast.success(t(lang, '已清空封面缓存', 'Artwork cache cleared'))
                            }}
                          >
                            {t(lang, '清空缓存', 'Clear Cache')}
                          </GlassDialogClose>
                        </GlassDialogFooter>
                      </GlassDialogContent>
                    </GlassDialog>
                  </AppleRow>
                </AppleGroup>
              </>
            )}

            {/* ==================== 7. SOFTWARE UPDATE ==================== */}
            {activeCategory === 'updates' && (
              <>
                <AppleGroup darkMode={darkMode}>
                  <div className="flex flex-wrap items-center justify-between gap-4 py-3">
                    <div className="flex min-w-0 items-center gap-3.5">
                      <img
                        src="./crystal-logo.png"
                        alt="CLAibum"
                        className="size-12 shrink-0 rounded-[12px] border border-white/15 object-cover shadow-xs"
                      />
                      <div className="min-w-0">
                        <div className="flex flex-wrap items-center gap-2">
                          <span className="text-[15px] font-bold">CLAibum</span>
                          <span className="rounded-full border border-current/15 bg-current/[0.06] px-2 py-0.5 text-[11px] font-semibold tabular-nums">
                            v{appVersion} ({appBuild})
                          </span>
                          <span
                            className={`inline-flex items-center rounded-full border border-white/20 px-2 py-0.5 text-[11px] font-semibold ${updateBadgeClass}`}
                          >
                            {updateBadgeText}
                          </span>
                        </div>
                        <p className="mt-1 truncate text-[12px] opacity-60">
                          {updateState.message || t(lang, '准备就绪', 'Ready')} ·{' '}
                          {t(lang, '上次检查：', 'Last checked: ')}
                          {updateState.lastChecked || lastUpdateCheck || t(lang, '尚未检查', 'Never')}
                        </p>
                      </div>
                    </div>

                    <div className="flex shrink-0 flex-wrap items-center gap-2">
                      {updateState.status === 'available' && updateState.downloadUrl && onInstallUpdate && (
                        <GlassButton
                          size="sm"
                          material="tinted"
                          className="bg-emerald-500/80 text-white hover:bg-emerald-500"
                          icon={<HugeiconsIcon icon={SparklesIcon} />}
                          iconPosition="start"
                          onClick={() => onInstallUpdate(updateState.downloadUrl!, updateState.latestVersion)}
                        >
                          {t(lang, '立即更新并重启', 'Update & Relaunch')}
                        </GlassButton>
                      )}
                      {updateState.status === 'available' && updateState.releaseUrl && (
                        <GlassButton
                          size="sm"
                          material="clear"
                          icon={<HugeiconsIcon icon={SparklesIcon} />}
                          iconPosition="start"
                          onClick={() => onOpenExternalURL(updateState.releaseUrl!)}
                        >
                          {t(lang, '前往下载', 'Download')}
                        </GlassButton>
                      )}
                      <GlassButton
                        size="sm"
                        material="tinted"
                        className={accent.buttonBgClass}
                        disabled={
                          updateState.status === 'checking' ||
                          updateState.status === 'downloading' ||
                          updateState.status === 'installing'
                        }
                        icon={<HugeiconsIcon icon={ArrowReloadHorizontalIcon} />}
                        iconPosition="start"
                        onClick={onCheckForUpdates}
                      >
                        {updateState.status === 'checking'
                          ? t(lang, '检查中…', 'Checking…')
                          : updateState.status === 'downloading'
                            ? t(lang, `下载中 ${updateState.progress ?? 0}%`, `Downloading ${updateState.progress ?? 0}%`)
                            : updateState.status === 'installing'
                              ? t(lang, '正在安装…', 'Installing…')
                              : t(lang, '检查更新', 'Check Now')}
                      </GlassButton>
                    </div>
                  </div>
                  {(updateState.status === 'downloading' || updateState.status === 'installing') && (
                    <div className="pb-3">
                      <div className="h-1.5 w-full overflow-hidden rounded-full bg-current/15">
                        <div
                          className="h-full rounded-full transition-all duration-200"
                          style={{
                            width: `${Math.min(100, Math.max(4, updateState.progress ?? (updateState.status === 'installing' ? 100 : 8)))}%`,
                            background: accent.hex,
                          }}
                        />
                      </div>
                    </div>
                  )}
                </AppleGroup>

                <AppleGroup darkMode={darkMode} title={t(lang, '更新策略', 'Update Preferences')}>
                  <AppleRow
                    title={t(lang, '自动检查更新', 'Automatically Check for Updates')}
                    description={t(
                      lang,
                      '启动应用后在后台静默检查新版本发布状态',
                      'Silently check for new releases shortly after launch',
                    )}
                  >
                    <Switch
                      label=""
                      size="sm"
                      checked={autoCheckUpdates}
                      onChange={onAutoCheckUpdatesChange}
                      color={accent.hex}
                    />
                  </AppleRow>

                  <AppleRow
                    title={t(lang, '更新发布通道', 'Release Channel')}
                    description={t(
                      lang,
                      '选择接收正式稳定版或抢先体验版本',
                      'Choose between stable releases or early previews',
                    )}
                  >
                    <GlassTabs<UpdateChannel>
                      aria-label={t(lang, '更新通道', 'Release Channel')}
                      size="sm"
                      value={updateChannel}
                      onValueChange={(ch) => {
                        onUpdateChannelChange(ch)
                        toast.info(
                          ch === 'stable'
                            ? t(lang, '已切换至稳定版通道', 'Switched to Stable channel')
                            : t(lang, '已切换至尝鲜版通道', 'Switched to Beta channel'),
                        )
                      }}
                      options={[
                        { value: 'stable', label: t(lang, '稳定版', 'Stable') },
                        { value: 'beta', label: t(lang, '尝鲜版', 'Beta') },
                      ]}
                    />
                  </AppleRow>
                </AppleGroup>

                <AppleGroup darkMode={darkMode} title={t(lang, '更新日志', 'Release Notes')}>
                  {updateState.status === 'available' && updateState.releaseNotes && (
                    <div className="space-y-1.5 border-b border-current/10 py-2.5 text-[12.5px] leading-relaxed">
                      <p className="font-semibold text-emerald-400">
                        v{updateState.latestVersion} · {t(lang, '新版本更新内容', 'Incoming Release Notes')}
                      </p>
                      <div className="whitespace-pre-wrap text-[12px] opacity-85">
                        {updateState.releaseNotes}
                      </div>
                    </div>
                  )}
                  <div className="space-y-2 py-2.5 text-[12.5px] leading-relaxed opacity-80">
                    <p className="font-semibold opacity-100">
                      v{appVersion} · {t(lang, 'CLAibum 液态声场升级版', 'CLAibum Liquid Audio Edition')}
                    </p>
                    <ul className="space-y-1 text-[12px] opacity-80">
                      <li>• {t(lang, '3D 空间升级为全透明液态玻璃声波共振器 + 36 柱环形可视化', 'Futuristic all-transparent liquid-glass 3D acoustic resonator + 36-bar visualizer')}</li>
                      <li>• {t(lang, '全面适配 Mac 触控板双指横滑、双指捏合、媒体键与 CoreAudio 热插拔', 'Full Mac trackpad gestures, media keys, Now Playing & CoreAudio hot-plug support')}</li>
                      <li>• {t(lang, '全新苹果系统设置风格布局，支持 6 色强调色、封面流间距/景深与手势定制', 'New Apple System Settings layout with 6 accents, Cover Flow & gesture customization')}</li>
                    </ul>
                  </div>
                </AppleGroup>
              </>
            )}

            {/* ==================== 8. PRIVACY & LEGAL ==================== */}
            {activeCategory === 'legal' && (
              <>
                <AppleGroup
                  darkMode={darkMode}
                  title={t(lang, '隐私承诺', 'Privacy Commitment')}
                >
                  <div className="flex flex-wrap items-center justify-between gap-2 py-3 text-[12.5px]">
                    <span className="font-medium">
                      CLAibum v{appVersion} · {t(lang, '本机优先 · 零遥测', 'Local-First · Zero Telemetry')}
                    </span>
                    <span className="rounded-full border border-current/15 bg-current/[0.06] px-2.5 py-0.5 text-[11px] font-semibold">
                      MIT License
                    </span>
                  </div>
                </AppleGroup>

                <AppleGroup
                  darkMode={darkMode}
                  title={t(lang, '法律声明、用户协议与隐私条款', 'Legal Notices, Terms & Privacy')}
                >
                  {legalDocs.map((doc) => (
                    <AppleRow key={doc.id} title={doc.title} description={doc.summary}>
                      <GlassDialog>
                        <GlassDialogTrigger
                          size="sm"
                          material="clear"
                          icon={<HugeiconsIcon icon={InformationCircleIcon} />}
                          iconPosition="start"
                        >
                          {t(lang, '查看全文', 'Read')}
                        </GlassDialogTrigger>
                        <GlassDialogContent>
                          <GlassDialogTitle>{doc.title}</GlassDialogTitle>
                          <GlassDialogDescription>
                            {doc.summary} · {t(lang, '更新日期', 'Updated')} {doc.updatedAt}
                          </GlassDialogDescription>
                          <div
                            className={`mt-2 max-h-[300px] space-y-2.5 overflow-y-auto rounded-2xl border p-4 text-[12.5px] leading-relaxed ${
                              darkMode
                                ? 'border-white/10 bg-black/25 text-white'
                                : 'border-slate-900/10 bg-slate-900/[0.04] text-neutral-900'
                            }`}
                          >
                            {doc.paragraphs.map((p, i) => (
                              <p key={i} className="opacity-85">
                                {p}
                              </p>
                            ))}
                          </div>
                          <GlassDialogFooter>
                            <GlassDialogClose variant="solid">{t(lang, '关闭', 'Close')}</GlassDialogClose>
                          </GlassDialogFooter>
                        </GlassDialogContent>
                      </GlassDialog>
                    </AppleRow>
                  ))}
                </AppleGroup>
              </>
            )}
          </div>
        </div>
      </div>
    </section>
  )
})
