import { HugeiconsIcon } from '@hugeicons/react'
import {
  Album02Icon,
  CdIcon,
  CommandIcon,
  GridViewIcon,
  Home01Icon,
  LibraryIcon,
  MaximizeScreenIcon,
  Settings01Icon,
  SparklesIcon,
} from '@hugeicons/core-free-icons'
import { memo, useMemo, useState } from 'react'

import { RefractionGrid } from '@/components/RefractionGrid'
import type { TourScope } from '@/components/SpotlightTour'
import { GlassButton, GlassCard, GlassTabs } from '@/components/liquid-glass'
import type { ThemeAccent } from '@/data/albums'
import { t, type AppLanguage } from '@/lib/i18n'

type GuideTab = 'all' | 'features' | 'shortcuts' | 'faq'

type GuideViewProps = {
  lang: AppLanguage
  darkMode: boolean
  accent: ThemeAccent
  showGrid: boolean
  onNavigate: (target: 'home' | 'library' | 'vinyl' | 'services' | 'settings') => void
  onOpenVinyl3D: () => void
  onOpenTheater: () => void
  onReplayIgnition: () => void
  onStartTour?: (scope: TourScope) => void
}

export const GuideView = memo(function GuideView({
  lang,
  darkMode,
  accent,
  showGrid,
  onNavigate,
  onOpenVinyl3D,
  onOpenTheater,
  onReplayIgnition,
  onStartTour,
}: GuideViewProps) {
  const [tab, setTab] = useState<GuideTab>('all')

  const tabOptions = useMemo(
    () =>
      [
        { value: 'all', label: t(lang, '全部教程', 'All Guides') },
        { value: 'features', label: t(lang, '功能详解', 'Features') },
        { value: 'shortcuts', label: t(lang, '快捷键', 'Shortcuts') },
        { value: 'faq', label: t(lang, '常见问题', 'FAQ') },
      ] as const,
    [lang],
  )

  const featureModules = useMemo(
    () => [
      {
        id: 'home',
        icon: Home01Icon,
        badge: t(lang, '核心舞台', 'Main Stage'),
        title: t(lang, '主页 · 3D 专辑轮盘 (Cover Flow)', 'Home · 3D Album Cover Flow'),
        what: t(
          lang,
          'CLAibum 的核心专辑浏览台，以立体液态玻璃视觉呈现当前歌单的所有专辑封面，并同步驱动底部播放器与全界面光晕折射。',
          'Your main album stage displaying 3D album covers while driving dynamic WebGL2 liquid-glass aura lighting across the UI.',
        ),
        steps:
          lang === 'en'
            ? [
                'Click the top-left playlist menu to switch between QQ Music, NetEase, Apple Music, or Local tracks.',
                'Click any album card or press ← / → to flip covers; click Play Track (or double-click center) to start audio.',
                'Drag the bottom progress bar directly to seek smoothly, or open Details to inspect bitrate and track info.',
              ]
            : [
                '点击左上角歌单下拉菜单，切换 QQ 音乐、网易云、Apple Music 或本地无损歌单。',
                '点击左右专辑封面或按键盘 ← / → 切歌；点击「播放此曲」或底部播放键即可开始聆听。',
                '直接拖动底部进度条精准跳转到任意秒数；点击「详情」可查看母带格式与序号。',
              ],
        actionLabel: t(lang, '前往主页', 'Go Home'),
        onAction: () => onNavigate('home'),
      },
      {
        id: 'library',
        icon: LibraryIcon,
        badge: t(lang, '曲库管理', 'Catalog'),
        title: t(lang, '资料库 · 分类筛选与本地导入', 'Library · Filter & Local Import'),
        what: t(
          lang,
          '按音质与收藏维度浏览完整曲库，支持网格架视图与紧凑列表切换，并可直接将电脑本地高解析音频文件夹导入 CLAibum。',
          'Browse your full collection by audio quality, toggle between Grid and List layouts, and import local lossless folders.',
        ),
        steps:
          lang === 'en'
            ? [
                'Use the top tabs (All Albums, Lossless, Recent, Hi-Res) to narrow down your tracks.',
                'Click Import in the top-right action bar to choose local FLAC, WAV, ALAC, or MP3 files/folders.',
                'Toggle Asc/Desc sort or switch between Cover Cards and Compact List layout.',
              ]
            : [
                '使用顶部标签（全部专辑 / 母带无损 / 最近收藏 / 高解析）快速筛选曲目。',
                '点击右上角「导入音乐」选择本地文件夹或 FLAC / ALAC / MP3 音频文件。',
                '可随时切换正序/倒序排序，或在封面卡片架与紧凑列表之间一键切换。',
              ],
        actionLabel: t(lang, '前往资料库', 'Open Library'),
        onAction: () => onNavigate('library'),
      },
      {
        id: 'vinyl',
        icon: CdIcon,
        badge: t(lang, '黑胶拟真', 'Analog Optics'),
        title: t(lang, '黑胶晶盘 & 3D 专辑空间', 'Vinyl Studio & 3D Room'),
        what: t(
          lang,
          '模拟经典黑胶唱机转速（33 / 45 / 78 RPM）与声场光学氛围，并可一键进入原生 AppKit + SceneKit 渲染的 3D 专辑展台空间。',
          'Simulates classic 33 / 45 / 78 RPM platter speeds with custom acoustic ambience sliders, plus a native 3D Vinyl Room.',
        ),
        steps:
          lang === 'en'
            ? [
                'Select 33 RPM (Warm), 45 RPM (Master), or 78 RPM (Archive) to apply curated acoustic & glow presets.',
                'Fine-tune Soundstage Width, Amethyst Reverb, and Sub-Bass Depth sliders; click the disc to play/pause.',
                'Click "3D Vinyl Room" in the top-right or sidebar to inspect albums in interactive 3D space.',
              ]
            : [
                '在顶部切换 33 RPM 暖声 / 45 RPM 母带 / 78 RPM 典藏，自动加载对应调音预设。',
                '拖动声场宽度、紫晶光学混响与低频下潜滑块实时调整听感；直接点击转动晶盘即可播放/暂停。',
                '点击右上角或左侧栏「3D 专辑空间」，进入可旋转交互的 3D 立体黑胶展台。',
              ],
        actionLabel: t(lang, '前往黑胶晶盘', 'Open Vinyl'),
        onAction: () => onNavigate('vinyl'),
        secondaryLabel: t(lang, '进入 3D 空间', '3D Room'),
        onSecondaryAction: onOpenVinyl3D,
      },
      {
        id: 'services',
        icon: GridViewIcon,
        badge: t(lang, '多平台接入', 'Cloud Sync'),
        title: t(lang, '音乐服务 · QQ / 网易云 / Apple Music', 'Services · Multi-Platform Sync'),
        what: t(
          lang,
          '统一连接管理本地曲库与主流在线音乐平台。登录后自动拉取您的个人歌单与收藏专辑，并在主页与资料库同步播放。',
          'Unified hub to sign in and sync playlists from QQ Music, NetEase Cloud Music, Apple Music, and local storage.',
        ),
        steps:
          lang === 'en'
            ? [
                'Click "Connect" on QQ Music, NetEase, or Apple Music to sign in safely via the native platform web window.',
                'Turn on the card’s Auto-Sync switch so playlists stay updated in the background.',
                'Click "Sync" anytime to immediately pull newly liked songs or playlists into CLAibum.',
              ]
            : [
                '点击「立即接入」，在弹出的官方授权或网页窗口内登录 QQ 音乐、网易云音乐或关联 Apple Music。',
                '开启卡片右上角的自动同步开关，启动应用时会自动对齐最新歌单。',
                '新增收藏后，点击「同步」按钮即可立即将最新歌单与高清封面拉取到 CLAibum。',
              ],
        actionLabel: t(lang, '前往音乐服务', 'Open Services'),
        onAction: () => onNavigate('services'),
      },
      {
        id: 'theater',
        icon: MaximizeScreenIcon,
        badge: t(lang, '纯享模式', 'Immersive'),
        title: t(lang, '沉浸展厅 · 大屏封面与实时歌词', 'Theater Mode · Fullscreen Lyrics'),
        what: t(
          lang,
          '隐藏侧边栏与工具栏的纯净视觉展厅，聚焦超大专辑艺术封面、实时高亮歌词行与精简播控条，适合桌面展示或专注聆听。',
          'Distraction-free fullscreen listening stage highlighting large album art, live scrolling lyrics, and minimalist transport.',
        ),
        steps:
          lang === 'en'
            ? [
                'Click "Theater" in the bottom-left sidebar or press ⌘⇧F from anywhere in the app.',
                'Lyrics highlight and scroll automatically with playback; use the right-side controls to switch tracks.',
                'Click "Exit Theater" in the top-right or press ESC to return to the main studio.',
              ]
            : [
                '点击左下角「沉浸展厅」或随时按下快捷键 ⌘⇧F 进入全屏展厅。',
                '右侧歌词随播放进度自动滚动高亮，底部可随时切换上一首 / 暂停 / 下一首。',
                '点击右上角「退出展厅」或按 ESC / ⌘⇧F 即可返回主界面。',
              ],
        actionLabel: t(lang, '体验沉浸展厅', 'Enter Theater'),
        onAction: onOpenTheater,
      },
      {
        id: 'settings',
        icon: Settings01Icon,
        badge: t(lang, '搜索与定制', 'Customize'),
        title: t(lang, '语音搜歌、宇宙开屏与系统设置', 'Voice Search, Splash & Settings'),
        what: t(
          lang,
          '顶部搜索框支持关键词过滤与桌面端语音听写点歌；设置中心提供中英文切换、三大光学主题色、宇宙日出开屏控制及版本更新。',
          'Top search supports text and voice dictation filtering; Settings manages language, glass themes, orbital splash, and updates.',
        ),
        steps:
          lang === 'en'
            ? [
                'Press ⌘K to focus Search, or click the Microphone icon inside the search pill to filter songs by voice.',
                'Switch between 中文 / English, Dark/Light glass tone, and Violet / Sapphire / Aurora themes in Settings.',
                'Under Updates & Legal tabs you can check for new releases, read release notes, and view MIT licenses.',
              ]
            : [
                '按 ⌘K 聚焦顶部搜索框，或点击麦克风图标直接说出歌名/歌手进行语音筛选点歌。',
                '在「设置 → 外观与体验」中可实时切换中文/English、深浅玻璃质感与主题光场配色。',
                '「版本与更新」支持自动检查更新与更新日志查看；启动开屏播放宇宙日出动画时可随时按 ESC 跳过。',
              ],
        actionLabel: t(lang, '前往设置', 'Open Settings'),
        onAction: () => onNavigate('settings'),
      },
    ],
    [lang, onNavigate, onOpenTheater, onOpenVinyl3D],
  )

  const shortcuts = useMemo(
    () => [
      { keys: 'Space', desc: t(lang, '播放 / 暂停当前曲目', 'Play or pause current track') },
      { keys: '← / →', desc: t(lang, '顺序切换上一首 / 下一首专辑', 'Previous or next album track') },
      { keys: '⌘ K', desc: t(lang, '聚焦顶部智能搜索框', 'Focus top search bar') },
      { keys: '⌘ ⇧ F', desc: t(lang, '进入 / 退出沉浸展厅模式', 'Toggle Theater Mode') },
      { keys: '⌘ ,', desc: t(lang, '快速打开系统设置页', 'Open Settings') },
      { keys: 'ESC', desc: t(lang, '跳过宇宙日出开屏或退出展厅', 'Skip startup splash or exit Theater') },
    ],
    [lang],
  )

  const faqs = useMemo(
    () => [
      {
        q: t(lang, '为什么部分在线歌曲提示需要登录平台账号？', 'Why do some online tracks ask to sign in?'),
        a: t(
          lang,
          'CLAibum 直接通过官方平台页面播放 QQ 音乐与网易云音乐曲目，不会代存或绕过版权鉴权。前往「音乐服务」登录对应平台账号后即可顺畅播放与同步个人歌单。',
          'CLAibum streams QQ Music and NetEase tracks directly through official web sessions without bypassing DRM or storing passwords. Sign in once under Services to unlock synced playlists.',
        ),
      },
      {
        q: t(lang, '每次打开软件都要看完地球日出开屏动画吗？', 'Can I skip the orbital Earth sunrise splash?'),
        a: t(
          lang,
          '不需要等待播完：动画播放期间随时按下键盘 ESC 键或点击画面上的跳过提示即可立即进入主界面；您也可以在「设置 → 外观与体验」中直接关闭开屏动画。',
          'Yes—press ESC anytime during the splash animation to skip straight to the app, or disable the startup splash completely under Settings → Appearance.',
        ),
      },
      {
        q: t(lang, '如何切换中文或英文界面？', 'How do I switch between Chinese and English?'),
        a: t(
          lang,
          '进入左侧栏「设置 → 外观与体验」，在顶部的「界面语言 / Display Language」分段按钮中点击「中文」或「English」，全界面与原生提示会实时生效。',
          'Open Settings → Appearance and select 中文 or English under Display Language. All UI labels and native notices switch immediately.',
        ),
      },
      {
        q: t(lang, '我的歌单与音频记录会上传到第三方服务器吗？', 'Are my playlists or listening data uploaded anywhere?'),
        a: t(
          lang,
          '不会。CLAibum 采用本机优先架构，零遥测收集，所有偏好设置、本地曲库索引与封面缓存均仅保存在您的 Mac 本机。',
          'Never. CLAibum is local-first with zero telemetry. Preferences, artwork caches, and local library metadata stay strictly on your Mac.',
        ),
      },
    ],
    [lang],
  )

  return (
    <section className="relative flex min-h-0 flex-col gap-5 overflow-auto px-8 pt-2 pb-8">
      {showGrid && <RefractionGrid className="absolute top-0 left-1/2 -z-10 -translate-x-1/2" />}

      <div className="mx-auto flex w-full max-w-[860px] flex-col gap-5">
        {/* Hero Quick-Start Card */}
        <div className="relative isolate rounded-[28px] p-1">
          <div
            aria-hidden
            className="pointer-events-none absolute inset-0 -z-10 rounded-[28px]"
            style={{
              background: `radial-gradient(ellipse at 18% 35%, ${accent.primaryAura}, transparent 60%), radial-gradient(ellipse at 85% 65%, ${accent.secondaryAura}, transparent 62%)`,
            }}
          />
          <GlassCard className="flex flex-col gap-4 p-6">
            <div className="flex flex-wrap items-center justify-between gap-4">
              <div className="flex items-center gap-3.5">
                <img
                  src="./crystal-logo.png"
                  alt="CLAibum"
                  className={`size-12 shrink-0 rounded-[14px] border object-cover ${darkMode ? 'border-white/15' : 'border-slate-900/12'}`}
                />
                <div>
                  <div className="flex items-center gap-2">
                    <h2 className="text-[19px] font-bold tracking-tight">
                      {t(lang, 'CLAibum 使用教程', 'CLAibum User Guide')}
                    </h2>
                    <span
                      className={`inline-flex items-center rounded-full border border-white/20 px-2.5 py-0.5 text-[11px] font-semibold ${accent.badgeBgClass}`}
                    >
                      {t(lang, '新手 1 分钟上手', 'Quick Start')}
                    </span>
                  </div>
                  <p className={`mt-0.5 text-[12.5px] ${darkMode ? 'opacity-65' : 'text-neutral-700'}`}>
                    {t(
                      lang,
                      '从音源接入、3D 专辑轮盘、黑胶晶盘到沉浸展厅与快捷键，一目了然掌握所有功能。',
                      'Everything you need to master Cover Flow, Vinyl Studio, 3D Room, Multi-Platform Sync, and Theater Mode.',
                    )}
                  </p>
                </div>
              </div>

              <div className="flex flex-wrap items-center gap-2">
                {onStartTour && (
                  <GlassButton
                    size="sm"
                    material="tinted"
                    className={accent.buttonBgClass}
                    icon={<HugeiconsIcon icon={SparklesIcon} />}
                    iconPosition="start"
                    onClick={() => onStartTour('home')}
                  >
                    {t(lang, '开始交互式新手引导', 'Start Interactive Tour')}
                  </GlassButton>
                )}
                <GlassButton
                  size="sm"
                  material="clear"
                  icon={<HugeiconsIcon icon={SparklesIcon} />}
                  iconPosition="start"
                  onClick={onReplayIgnition}
                >
                  {t(lang, '重播日出开屏', 'Replay Splash')}
                </GlassButton>
                <GlassButton
                  size="sm"
                  material="clear"
                  icon={<HugeiconsIcon icon={GridViewIcon} />}
                  iconPosition="start"
                  onClick={() => onNavigate('services')}
                >
                  {t(lang, '接入音乐服务', 'Connect Music')}
                </GlassButton>
              </div>
            </div>

            {/* 3-Step Quick Onboarding Strip */}
            <div className="grid grid-cols-1 gap-2.5 pt-1 md:grid-cols-3">
              {[
                {
                  step: '01',
                  title: t(lang, '接入歌单或本地曲库', 'Connect or Import'),
                  desc: t(
                    lang,
                    '在「音乐服务」登录 QQ/网易云/Apple Music，或在「资料库」导入本地无损文件夹。',
                    'Sign in to streaming services or import local FLAC/ALAC folders in Library.',
                  ),
                },
                {
                  step: '02',
                  title: t(lang, '在主页轮盘选曲播放', 'Browse Cover Flow'),
                  desc: t(
                    lang,
                    '滑动 3D 专辑封面并点击「播放此曲」，随时拖动底部进度条精准定位。',
                    'Flip through 3D covers on Home, press Play Track, and drag the seek bar anytime.',
                  ),
                },
                {
                  step: '03',
                  title: t(lang, '体验黑胶与沉浸空间', 'Enjoy Studio Modes'),
                  desc: t(
                    lang,
                    '切换 33/45/78 RPM 黑胶晶盘、打开 3D 专辑空间或按 ⌘⇧F 进入全屏歌词展厅。',
                    'Tune RPM presets in Vinyl, launch the 3D Room, or press ⌘⇧F for Theater Mode.',
                  ),
                },
              ].map((item) => (
                <div
                  key={item.step}
                  className={`rounded-[18px] border px-4 py-3 ${
                    darkMode
                      ? 'border-white/10 bg-white/[0.04]'
                      : 'border-slate-900/10 bg-white/75 text-neutral-900'
                  }`}
                >
                  <div className="flex items-center gap-2">
                    <span className={`text-[11px] font-bold tracking-wider tabular-nums ${darkMode ? 'opacity-50' : 'text-neutral-500'}`}>
                      STEP {item.step}
                    </span>
                    <span className="text-[13px] font-semibold">{item.title}</span>
                  </div>
                  <p className={`mt-1 text-[12px] leading-relaxed ${darkMode ? 'opacity-65' : 'text-neutral-700'}`}>{item.desc}</p>
                </div>
              ))}
            </div>
          </GlassCard>
        </div>

        {/* Category Filter Tabs */}
        <div className="flex items-center justify-between gap-3">
          <GlassTabs<GuideTab>
            aria-label={t(lang, '教程分类', 'Guide Categories')}
            size="md"
            value={tab}
            onValueChange={setTab}
            options={tabOptions}
          />
          <span className={`hidden text-[12px] sm:inline ${darkMode ? 'opacity-50' : 'text-neutral-700'}`}>
            {t(lang, '首次进入各页面会自动弹出高光交互引导，完成后即自动消失', 'Interactive spotlight tours auto-run on first visit, then disappear cleanly')}
          </span>
        </div>

        {/* Feature Tutorials */}
        {(tab === 'all' || tab === 'features') && (
          <div className="space-y-2.5">
            <h3 className={`px-1 text-[12px] font-semibold tracking-wider uppercase ${darkMode ? 'opacity-55' : 'text-neutral-700'}`}>
              {t(lang, '核心功能逐项教程', 'Feature-by-Feature Guides')}
            </h3>
            <div className="grid grid-cols-1 gap-4 md:grid-cols-2">
              {featureModules.map((mod) => (
                <div
                  key={mod.id}
                  className={`flex flex-col justify-between gap-3.5 rounded-[24px] border p-5 backdrop-blur-xl ${
                    darkMode
                      ? 'border-white/10 bg-white/[0.04]'
                      : 'border-slate-900/10 bg-white/82 text-neutral-950 shadow-[0_8px_24px_rgba(15,23,42,0.06)]'
                  }`}
                >
                  <div className="space-y-3">
                    <div className="flex items-start justify-between gap-3">
                      <div className="flex items-center gap-2.5">
                        <span
                          className={`flex size-8 shrink-0 items-center justify-center rounded-xl border ${
                            darkMode ? 'border-white/15 bg-white/8' : 'border-slate-900/10 bg-slate-900/[0.05] text-neutral-900'
                          }`}
                        >
                          <HugeiconsIcon icon={mod.icon} className="size-4 opacity-90" />
                        </span>
                        <div>
                          <span className={`block text-[10.5px] font-semibold tracking-wider uppercase ${darkMode ? 'opacity-50' : 'text-neutral-600'}`}>
                            {mod.badge}
                          </span>
                          <h4 className="text-[14.5px] font-bold">{mod.title}</h4>
                        </div>
                      </div>
                    </div>

                    <p className={`text-[12.5px] leading-relaxed ${darkMode ? 'opacity-75' : 'text-neutral-700'}`}>{mod.what}</p>

                    <ol
                      className={`space-y-1.5 rounded-[16px] border p-3 text-[12px] leading-relaxed ${
                        darkMode
                          ? 'border-white/8 bg-black/20'
                          : 'border-slate-900/8 bg-slate-900/[0.04] text-neutral-900'
                      }`}
                    >
                      {mod.steps.map((s, idx) => (
                        <li key={idx} className="flex items-start gap-2">
                          <span
                            className={`mt-0.5 flex size-4 shrink-0 items-center justify-center rounded-full text-[10px] font-bold tabular-nums ${
                              darkMode ? 'bg-white/10' : 'bg-slate-900/10 text-neutral-800'
                            }`}
                          >
                            {idx + 1}
                          </span>
                          <span className={darkMode ? 'opacity-85' : 'text-neutral-800'}>{s}</span>
                        </li>
                      ))}
                    </ol>
                  </div>

                  <div className="flex flex-wrap items-center justify-end gap-2 pt-1">
                    {onStartTour &&
                      (mod.id === 'home' ||
                        mod.id === 'library' ||
                        mod.id === 'vinyl' ||
                        mod.id === 'services' ||
                        mod.id === 'theater') && (
                        <GlassButton
                          size="sm"
                          material="clear"
                          icon={<HugeiconsIcon icon={SparklesIcon} />}
                          iconPosition="start"
                          onClick={() => onStartTour(mod.id as TourScope)}
                        >
                          {t(lang, '交互式引导', 'Tour')}
                        </GlassButton>
                      )}
                    {mod.secondaryLabel && mod.onSecondaryAction && (
                      <GlassButton
                        size="sm"
                        material="clear"
                        icon={<HugeiconsIcon icon={Album02Icon} />}
                        iconPosition="start"
                        onClick={mod.onSecondaryAction}
                      >
                        {mod.secondaryLabel}
                      </GlassButton>
                    )}
                    <GlassButton size="sm" material="clear" onClick={mod.onAction}>
                      {mod.actionLabel} →
                    </GlassButton>
                  </div>
                </div>
              ))}
            </div>
          </div>
        )}

        {/* Keyboard Shortcuts */}
        {(tab === 'all' || tab === 'shortcuts') && (
          <div className="space-y-2.5">
            <h3 className={`flex items-center gap-2 px-1 text-[12px] font-semibold tracking-wider uppercase ${darkMode ? 'opacity-55' : 'text-neutral-700'}`}>
              <HugeiconsIcon icon={CommandIcon} className="size-3.5" />
              <span>{t(lang, '键盘快捷键一览', 'Keyboard Shortcuts')}</span>
            </h3>
            <div
              className={`grid grid-cols-1 gap-2.5 rounded-[24px] border p-4 backdrop-blur-xl sm:grid-cols-2 ${
                darkMode
                  ? 'border-white/10 bg-white/[0.04]'
                  : 'border-slate-900/10 bg-white/82 text-neutral-950 shadow-[0_8px_24px_rgba(15,23,42,0.06)]'
              }`}
            >
              {shortcuts.map((sc) => (
                <div
                  key={sc.keys}
                  className={`flex items-center justify-between gap-3 rounded-[16px] border px-3.5 py-2.5 ${
                    darkMode
                      ? 'border-white/8 bg-white/[0.03]'
                      : 'border-slate-900/8 bg-slate-900/[0.035]'
                  }`}
                >
                  <span className={`text-[12.5px] ${darkMode ? 'opacity-85' : 'text-neutral-800'}`}>{sc.desc}</span>
                  <kbd
                    className={`shrink-0 rounded-lg border px-2.5 py-1 text-[11px] font-semibold tabular-nums ${
                      darkMode
                        ? 'border-white/15 bg-white/10'
                        : 'border-slate-900/15 bg-white text-neutral-900 shadow-xs'
                    }`}
                  >
                    {sc.keys}
                  </kbd>
                </div>
              ))}
            </div>
          </div>
        )}

        {/* FAQ */}
        {(tab === 'all' || tab === 'faq') && (
          <div className="space-y-2.5">
            <h3 className={`px-1 text-[12px] font-semibold tracking-wider uppercase ${darkMode ? 'opacity-55' : 'text-neutral-700'}`}>
              {t(lang, '常见问题解答', 'Frequently Asked Questions')}
            </h3>
            <div
              className={`space-y-2.5 rounded-[24px] border p-4 backdrop-blur-xl ${
                darkMode
                  ? 'border-white/10 bg-white/[0.04]'
                  : 'border-slate-900/10 bg-white/82 text-neutral-950 shadow-[0_8px_24px_rgba(15,23,42,0.06)]'
              }`}
            >
              {faqs.map((item, idx) => (
                <div
                  key={idx}
                  className={`rounded-[16px] border px-4 py-3 ${
                    darkMode
                      ? 'border-white/8 bg-white/[0.03]'
                      : 'border-slate-900/8 bg-slate-900/[0.035]'
                  }`}
                >
                  <p className="text-[13.5px] font-semibold">{item.q}</p>
                  <p className={`mt-1 text-[12.5px] leading-relaxed ${darkMode ? 'opacity-70' : 'text-neutral-700'}`}>{item.a}</p>
                </div>
              ))}
            </div>
          </div>
        )}
      </div>
    </section>
  )
})
