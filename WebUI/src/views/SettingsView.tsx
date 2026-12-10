import { HugeiconsIcon } from '@hugeicons/react'
import {
  ArrowReloadHorizontalIcon,
  Delete02Icon,
  InformationCircleIcon,
  PlayIcon,
  SparklesIcon,
} from '@hugeicons/core-free-icons'
import { memo, useMemo, useState, type ReactNode } from 'react'

import { FeatureGuide } from '@/components/FeatureGuide'
import { RefractionGrid } from '@/components/RefractionGrid'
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
import { updateAdaptivePreferences, useAdaptiveLayout, type SidebarPreference } from '@/lib/adaptive-layout'
import type { NativeAudioDevice, NativeUpdateState } from '@/lib/nativeBridge'

type SettingsSectionTab = 'appearance' | 'audio' | 'updates' | 'legal'
type UpdateChannel = 'stable' | 'beta'

const LANGUAGE_OPTIONS = [
  { value: 'zh', label: '中文' },
  { value: 'en', label: 'English' },
] as const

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
      paragraphs: lang === 'en'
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
      paragraphs: lang === 'en'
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
      paragraphs: lang === 'en'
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
      paragraphs: lang === 'en'
        ? [
            `Current Version: CLAibum v${appVersion} (macOS Apple Silicon / Universal)`,
            'Release Highlights: Cosmic orbital sunrise splash with ESC skip, multi-platform playlist sync (QQ Music / NetEase / Apple Music), interactive 3D Vinyl Room, WebGL2 liquid glass refraction UI, and responsive audio seek bar.',
            'Open Source Licenses: Core project released under the MIT License; liquid glass refraction shaders adapted from bilalgursen/liquid-glass (MIT); icons by Hugeicons Free.',
          ]
        : [
            `当前版本：CLAibum v${appVersion}（macOS Apple Silicon / Universal）`,
            '更新亮点：新增宇宙地球日出开屏动画与 ESC 快捷跳过、多平台歌单实时同步（QQ 音乐 / 网易云 / Apple Music）、可交互 3D 黑胶展台、WebGL2 液态玻璃折射界面与防误触音频进度条控制。',
            '开源许可：本项目主体基于 MIT License 开源发布；UI 液态玻璃折射层参考 bilalgursen/liquid-glass（MIT），图标采用 Hugeicons 免费图标集。完整版权声明请参阅仓库根目录 README.md 与 NOTICE.md。',
          ],
    },
  ]
}

function SettingsGroup({
  title,
  action,
  children,
}: {
  title: string
  action?: ReactNode
  children: ReactNode
}) {
  return (
    <div className="rounded-[24px] border border-white/10 bg-white/[0.035] px-5 py-4">
      <div className="mb-2 flex items-center justify-between gap-3">
        <h3 className="text-[12px] font-semibold tracking-wider uppercase opacity-55">{title}</h3>
        {action}
      </div>
      <div className="divide-y divide-white/[0.06]">{children}</div>
    </div>
  )
}

function SettingsRow({
  title,
  description,
  children,
}: {
  title: string
  description?: string
  children: ReactNode
}) {
  return (
    <div className="flex items-center justify-between gap-4 py-3 first:pt-1 last:pb-1">
      <div className="min-w-0 flex-1">
        <p className="text-[14px] font-medium">{title}</p>
        {description && <p className="mt-0.5 text-[12px] opacity-55">{description}</p>}
      </div>
      <div className="shrink-0">{children}</div>
    </div>
  )
}

type SettingsViewProps = {
  lang: AppLanguage
  onLanguageChange: (lang: AppLanguage) => void
  darkMode: boolean
  onDarkModeChange: (v: boolean) => void
  appearanceMode: 'system' | 'light' | 'dark'
  onAppearanceModeChange: (mode: 'system' | 'light' | 'dark') => void
  showGrid: boolean
  onShowGridChange: (v: boolean) => void
  themeAccentKey: ThemeAccentKey
  onThemeAccentChange: (k: ThemeAccentKey) => void
  audioDevices: NativeAudioDevice[]
  selectedAudioDevice: string
  onOutputDeviceChange: (deviceId: string) => void
  onRefreshAudioDevices: () => void
  crossfade: number
  onCrossfadeChange: (sec: number) => void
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
  onResetSettings: () => void
  onOpenGuide?: () => void
  accent: ThemeAccent
}

export const SettingsView = memo(function SettingsView({
  lang,
  onLanguageChange,
  darkMode,
  onDarkModeChange,
  appearanceMode,
  onAppearanceModeChange,
  showGrid,
  onShowGridChange,
  themeAccentKey,
  onThemeAccentChange,
  audioDevices,
  selectedAudioDevice,
  onOutputDeviceChange,
  onRefreshAudioDevices,
  crossfade,
  onCrossfadeChange,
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
  appVersion,
  appBuild: _appBuild,
  autoCheckUpdates,
  onAutoCheckUpdatesChange,
  updateChannel,
  onUpdateChannelChange,
  lastUpdateCheck,
  updateState,
  onCheckForUpdates,
  onOpenExternalURL,
  onResetSettings,
  onOpenGuide,
  accent,
}: SettingsViewProps) {
  const [section, setSection] = useState<SettingsSectionTab>('appearance')
  const adaptive = useAdaptiveLayout()

  const sectionTabs = useMemo(
    () =>
      [
        { value: 'appearance', label: t(lang, '外观与体验', 'Appearance') },
        { value: 'audio', label: t(lang, '音频与缓存', 'Audio & Cache') },
        { value: 'updates', label: t(lang, '版本与更新', 'Updates') },
        { value: 'legal', label: t(lang, '协议与免责', 'Legal') },
      ] as const,
    [lang],
  )

  const accentOptions = useMemo(
    () =>
      [
        { value: 'violet', label: t(lang, '紫晶靛蓝', 'Violet') },
        { value: 'sapphire', label: t(lang, '曜石钴蓝', 'Sapphire') },
        { value: 'aurora', label: t(lang, '极光青紫', 'Aurora') },
      ] as const,
    [lang],
  )

  const updateChannelOptions = useMemo(
    () =>
      [
        { value: 'stable', label: t(lang, '稳定版', 'Stable') },
        { value: 'beta', label: t(lang, '尝鲜版', 'Beta') },
      ] as const,
    [lang],
  )

  const fallbackDevices: NativeAudioDevice[] = useMemo(
    () => [{ value: '', label: t(lang, '跟随系统默认输出', 'System Default Output') }],
    [lang],
  )

  const deviceOptions = audioDevices.length > 0 ? audioDevices : fallbackDevices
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
      : updateState.status === 'available'
        ? t(lang, `新版本 v${updateState.latestVersion ?? ''}`, `New v${updateState.latestVersion ?? ''}`)
        : updateState.status === 'error'
          ? t(lang, '检查失败', 'Check Failed')
          : t(lang, '已是最新', 'Up to Date')

  const updateBadgeClass =
    updateState.status === 'available'
      ? 'bg-emerald-500/20 text-emerald-300 border-emerald-400/35'
      : updateState.status === 'error'
        ? 'bg-amber-500/20 text-amber-300 border-amber-400/35'
        : accent.badgeBgClass

  return (
    <section className="relative flex min-h-0 flex-col gap-5 overflow-auto px-8 pt-2 pb-6">
      {showGrid && <RefractionGrid className="absolute top-2 left-1/2 -z-10 -translate-x-1/2" />}

      {/* Clean category switcher */}
      <div className="mx-auto flex w-full max-w-[820px] shrink-0 items-center justify-between gap-4">
        <GlassTabs<SettingsSectionTab>
          aria-label={t(lang, '设置分类', 'Settings Sections')}
          size="md"
          value={section}
          onValueChange={setSection}
          options={sectionTabs}
        />
        <span className="hidden text-[12px] font-medium tabular-nums opacity-45 sm:inline">
          CLAibum v{appVersion}
        </span>
      </div>

      {/* Tab Content */}
      <div className="mx-auto flex w-full max-w-[820px] flex-col gap-4">
        {section === 'appearance' && (
          <>
            <SettingsGroup title={t(lang, '界面与光学质感', 'Interface & Optics')}>
              <SettingsRow
                title={t(lang, '界面语言 / Language', 'Language / 界面语言')}
                description={t(lang, '切换中文与英文界面显示', 'Switch interface between Chinese and English')}
              >
                <GlassTabs<AppLanguage>
                  aria-label={t(lang, '界面语言', 'Interface Language')}
                  size="sm"
                  value={lang}
                  onValueChange={onLanguageChange}
                  options={LANGUAGE_OPTIONS}
                />
              </SettingsRow>
              <SettingsRow
                title={t(lang, '深色工作台模式', 'Dark Mode')}
                description={t(lang, '高对比暗色空间与紫晶光学玻璃折射', 'High-contrast dark studio with liquid glass optics')}
              >
                <Switch
                  label=""
                  size="sm"
                  checked={darkMode}
                  onChange={onDarkModeChange}
                  color={accent.hex}
                />
              </SettingsRow>
              <SettingsRow
                title={t(lang, '跟随 Mac 外观', 'Follow Mac Appearance')}
                description={t(lang, '随系统深色/浅色模式实时自动切换', 'Switch automatically with macOS light and dark mode')}
              >
                <Switch
                  label=""
                  size="sm"
                  checked={appearanceMode === 'system'}
                  onChange={(v) => onAppearanceModeChange(v ? 'system' : darkMode ? 'dark' : 'light')}
                  color={accent.hex}
                />
              </SettingsRow>
              <SettingsRow
                title={t(lang, '光学折射微网格', 'Refraction Grid')}
                description={t(lang, '增强玻璃边缘弯曲与空间纵深参考', 'Subtle hairline coordinates behind glass controls')}
              >
                <Switch
                  label=""
                  size="sm"
                  checked={showGrid}
                  onChange={onShowGridChange}
                  color={accent.hex}
                />
              </SettingsRow>
              <SettingsRow
                title={t(lang, '封面光晕联动', 'Dynamic Artwork Aura')}
                description={t(lang, '随当前曲目主色实时切换背景光场', 'Sync backdrop aura palette with active album artwork')}
              >
                <Switch
                  label=""
                  size="sm"
                  checked={dynamicAura}
                  onChange={onDynamicAuraChange}
                  color={accent.hex}
                />
              </SettingsRow>
              <SettingsRow
                title={t(lang, '主题光场色系', 'Accent Palette')}
                description={t(lang, '调整主色徽章与玻璃焦点光效', 'Choose primary highlight & glass glow color')}
              >
                <GlassTabs<ThemeAccentKey>
                  aria-label={t(lang, '主题光场色系', 'Accent Palette')}
                  size="sm"
                  value={themeAccentKey}
                  onValueChange={(next) => {
                    onThemeAccentChange(next)
                    toast.success(
                      lang === 'en'
                        ? `Switched accent to ${THEME_ACCENTS[next].label}`
                        : `已切换至「${THEME_ACCENTS[next].label}」`,
                    )
                  }}
                  options={accentOptions}
                />
              </SettingsRow>
            </SettingsGroup>

            <SettingsGroup
              title={t(lang, '界面布局', 'Layout')}
              action={
                <span className="rounded-full border border-white/12 bg-current/6 px-2.5 py-1 text-[10px] font-semibold tracking-wider uppercase opacity-65">
                  {adaptive.mode === 'expanded'
                    ? t(lang, '完整', 'Expanded')
                    : adaptive.mode === 'compact'
                      ? t(lang, '紧凑', 'Compact')
                      : t(lang, '最小', 'Minimum')}
                </span>
              }
            >
              <SettingsRow
                title={t(lang, '侧边栏显示方式', 'Sidebar')}
                description={t(lang, '自动适配会随窗口宽度折叠为精密图标导航', 'Automatic folds the rail into an icon dock as the window narrows')}
              >
                <GlassTabs<SidebarPreference>
                  aria-label={t(lang, '侧边栏显示方式', 'Sidebar mode')}
                  size="sm"
                  value={adaptive.sidebarPreference}
                  onValueChange={(next) => updateAdaptivePreferences({ sidebar: next })}
                  options={[
                    { value: 'automatic', label: t(lang, '自动', 'Auto') },
                    { value: 'expanded', label: t(lang, '完整', 'Full') },
                    { value: 'icons', label: t(lang, '仅图标', 'Icons') },
                  ]}
                />
              </SettingsRow>
              <SettingsRow
                title={t(lang, '紧凑控件密度', 'Compact Controls')}
                description={t(lang, '减少工具栏、侧栏与播放栏的内部留白', 'Tighter insets across toolbar, rail and transport')}
              >
                <Switch
                  label=""
                  size="sm"
                  checked={adaptive.compactControls}
                  onChange={(v) => updateAdaptivePreferences({ compactControls: v })}
                  color={accent.hex}
                />
              </SettingsRow>
              <SettingsRow
                title={t(lang, '自动简化工具栏', 'Auto-Simplify Toolbar')}
                description={t(lang, '窗口变窄时把次要按钮收进 More 菜单', 'Move secondary actions into More as the window narrows')}
              >
                <Switch
                  label=""
                  size="sm"
                  checked={adaptive.autoSimplifyToolbar}
                  onChange={(v) => updateAdaptivePreferences({ autoSimplifyToolbar: v })}
                  color={accent.hex}
                />
              </SettingsRow>
              <SettingsRow
                title={t(lang, '布局过渡动画', 'Layout Transitions')}
                description={t(lang, '折叠与重新居中时使用连续弹簧过渡；遵循减少动态效果', 'Spring rail resizing & recentering; respects Reduce Motion')}
              >
                <Switch
                  label=""
                  size="sm"
                  checked={adaptive.animateLayout}
                  onChange={(v) => updateAdaptivePreferences({ animateLayout: v })}
                  color={accent.hex}
                />
              </SettingsRow>
              {adaptive.preferenceCapped && (
                <p className="pb-2 text-[11px] leading-relaxed text-amber-300/80">
                  {t(lang, '当前窗口宽度不足，已临时使用紧凑布局以保证所有控件可用。', 'This window is too narrow for the full rail, so compact layout is applied temporarily.')}
                </p>
              )}
            </SettingsGroup>

            <SettingsGroup
              title={t(lang, '开屏启动动画', 'Opening Splash')}
              action={
                <GlassButton
                  size="sm"
                  material="clear"
                  icon={<HugeiconsIcon icon={PlayIcon} />}
                  iconPosition="start"
                  onClick={onReplayIgnition}
                >
                  {t(lang, '预览开屏', 'Preview')}
                </GlassButton>
              }
            >
              <SettingsRow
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
              </SettingsRow>
              <SettingsRow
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
              </SettingsRow>
            </SettingsGroup>
          </>
        )}

        {section === 'audio' && (
          <>
            <SettingsGroup
              title={t(lang, '输出与播放引擎', 'Audio Output & Playback')}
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
              <div className="flex flex-col gap-4 py-2">
                <GlassSelect
                  label={t(lang, 'CoreAudio 输出设备', 'CoreAudio Output Device')}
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

                <RangeSlider
                  label={t(lang, '切歌淡入过渡 (秒)', 'Crossfade Duration (s)')}
                  value={crossfade}
                  onChange={onCrossfadeChange}
                  min={0}
                  max={12}
                  step={1}
                  size="sm"
                  color={accent.hex}
                />
              </div>

              <SettingsRow
                title={t(lang, '独占模式偏好 (Exclusive Mode)', 'Exclusive Mode Preference')}
                description={t(lang, '请求高解析音频直通参数偏好', 'Prefer bit-accurate direct audio hardware routing')}
              >
                <Switch
                  label=""
                  size="sm"
                  checked={exclusiveMode}
                  onChange={onExclusiveModeChange}
                  color={accent.hex}
                />
              </SettingsRow>

              <SettingsRow
                title={t(lang, '专辑封面与曲目预加载', 'Preload Artwork & Tracks')}
                description={t(lang, '后台缓存高清封面以降低切歌加载延迟', 'Cache album artwork ahead for instant track switching')}
              >
                <Switch
                  label=""
                  size="sm"
                  checked={preloadLossless}
                  onChange={onPreloadLosslessChange}
                  color={accent.hex}
                />
              </SettingsRow>
            </SettingsGroup>

            <SettingsGroup title={t(lang, '离线缓存空间', 'Storage & Cache')}>
              <SettingsRow
                title={t(lang, '封面图像缓存', 'Artwork Disk Cache')}
                description={t(
                  lang,
                  `当前占用 ${cacheSummary} · 清理不影响歌单与本地音频原文件`,
                  `Using ${cacheSummary} · Clearing keeps your playlists & local audio safe`,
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
              </SettingsRow>
            </SettingsGroup>
          </>
        )}

        {section === 'updates' && (
          <>
            {/* Version & Update Check Hero Card */}
            <div className="flex flex-wrap items-center justify-between gap-4 rounded-[24px] border border-white/10 bg-white/[0.04] p-5">
              <div className="flex min-w-0 items-center gap-4">
                <img
                  src="./crystal-logo.png"
                  alt="CLAibum"
                  className="size-13 shrink-0 rounded-[14px] border border-white/15 object-cover"
                />
                <div className="min-w-0">
                  <div className="flex flex-wrap items-center gap-2.5">
                    <span className="text-[17px] font-bold tracking-wide">CLAibum</span>
                    <span className="rounded-full border border-white/15 bg-white/8 px-2.5 py-0.5 text-[11px] font-semibold tabular-nums">
                      v{appVersion}
                    </span>
                    <span
                      className={`inline-flex items-center rounded-full border border-white/20 px-2.5 py-0.5 text-[11px] font-semibold ${updateBadgeClass}`}
                    >
                      {updateBadgeText}
                    </span>
                  </div>
                  <p className="mt-1 truncate text-[12px] opacity-65">
                    {updateState.message || t(lang, '准备就绪', 'Ready')} ·{' '}
                    {t(lang, '上次检查：', 'Last checked: ')}
                    {updateState.lastChecked || lastUpdateCheck || t(lang, '尚未检查', 'Never')}
                  </p>
                </div>
              </div>

              <div className="flex shrink-0 items-center gap-2">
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
                  size="md"
                  material="tinted"
                  className={accent.buttonBgClass}
                  disabled={updateState.status === 'checking'}
                  icon={<HugeiconsIcon icon={ArrowReloadHorizontalIcon} />}
                  iconPosition="start"
                  onClick={onCheckForUpdates}
                >
                  {updateState.status === 'checking'
                    ? t(lang, '检查中…', 'Checking…')
                    : t(lang, '检查更新', 'Check for Updates')}
                </GlassButton>
              </div>
            </div>

            <SettingsGroup title={t(lang, '自动更新与通道', 'Automatic Updates')}>
              <SettingsRow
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
              </SettingsRow>
              <SettingsRow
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
                  options={updateChannelOptions}
                />
              </SettingsRow>
            </SettingsGroup>

            <SettingsGroup title={t(lang, '更新日志', 'Release Notes')}>
              <div className="space-y-3 py-1">
                <div className="rounded-[18px] border border-white/10 bg-white/[0.03] p-4">
                  <div className="flex flex-wrap items-center justify-between gap-2">
                    <div className="flex items-center gap-2">
                      <span className="rounded-full border border-white/15 bg-white/10 px-2.5 py-0.5 text-[11px] font-semibold tabular-nums">
                        v{appVersion}
                      </span>
                      <span className="text-[13px] font-semibold">
                        {t(lang, 'CLAibum 开源纪念版', 'CLAibum Open Source Edition')}
                      </span>
                    </div>
                    <span className="text-[11px] tabular-nums opacity-50">2026-12-09</span>
                  </div>
                  <ul className="mt-2.5 space-y-1.5 text-[12px] leading-relaxed opacity-75">
                    <li>
                      •{' '}
                      {t(
                        lang,
                        '全新 CLAibum 品牌标识与全界面中英文实时切换支持',
                        'New CLAibum brand identity with live Chinese & English switching',
                      )}
                    </li>
                    <li>
                      •{' '}
                      {t(
                        lang,
                        '宇宙视角地球日出开屏动画与同期声场，支持 ESC 键一键跳过',
                        'Orbital Earth sunrise splash animation with spatial audio and ESC skip',
                      )}
                    </li>
                    <li>
                      •{' '}
                      {t(
                        lang,
                        '修复顺序列切歌、封面同步刷新、音频进度条精准拖动与 3D 专辑层级遮挡',
                        'Fixed sequential playback, live cover refresh, accurate seek bar dragging, and 3D room z-order',
                      )}
                    </li>
                    <li>
                      •{' '}
                      {t(
                        lang,
                        '新增版本自动检查更新、更新日志与完备的用户协议 / 隐私 / 免责条款',
                        'Added automatic update check, release notes, and built-in Terms, Privacy & Disclaimers',
                      )}
                    </li>
                  </ul>
                </div>
              </div>
            </SettingsGroup>

            <SettingsGroup title={t(lang, '配置重置', 'Reset Preferences')}>
              <SettingsRow
                title={t(lang, '恢复默认偏好设置', 'Restore Default Settings')}
                description={t(
                  lang,
                  '重置外观、音效、更新策略与开屏设置（保留已登录账号与歌单）',
                  'Resets theme, audio & update prefs while keeping signed-in accounts',
                )}
              >
                <GlassDialog alert>
                  <GlassDialogTrigger size="sm" material="clear">
                    {t(lang, '恢复默认', 'Reset')}
                  </GlassDialogTrigger>
                  <GlassDialogContent>
                    <GlassDialogTitle>
                      {t(lang, '恢复默认偏好设置？', 'Restore default preferences?')}
                    </GlassDialogTitle>
                    <GlassDialogDescription>
                      {t(
                        lang,
                        '外观色系、淡入时长与更新选项将恢复默认值，已连接的音乐账号和本地曲库不受影响。',
                        'Visual theme, crossfade, and update preferences will reset. Connected accounts and playlists stay intact.',
                      )}
                    </GlassDialogDescription>
                    <GlassDialogFooter>
                      <GlassDialogClose>{t(lang, '取消', 'Cancel')}</GlassDialogClose>
                      <GlassDialogClose
                        variant="solid"
                        value="confirm"
                        onClick={() => {
                          onResetSettings()
                          toast.success(t(lang, '已恢复默认设置', 'Preferences restored'))
                        }}
                      >
                        {t(lang, '确认重置', 'Reset')}
                      </GlassDialogClose>
                    </GlassDialogFooter>
                  </GlassDialogContent>
                </GlassDialog>
              </SettingsRow>
            </SettingsGroup>
          </>
        )}

        {section === 'legal' && (
          <>
            <div className="flex flex-wrap items-center justify-between gap-3 rounded-[22px] border border-white/10 bg-white/[0.04] px-5 py-3.5 text-[12px] opacity-75">
              <span>
                CLAibum v{appVersion} ·{' '}
                {t(lang, '本机优先 · 零遥测', 'Local-First · Zero Telemetry')}
              </span>
              <span className="font-medium">MIT Open-Source License</span>
            </div>

            <SettingsGroup
              title={t(lang, '法律声明、用户协议与隐私条款', 'Legal Notices, Terms & Privacy')}
            >
              {legalDocs.map((doc) => (
                <SettingsRow key={doc.id} title={doc.title} description={doc.summary}>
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
                      <div className="mt-2 max-h-[300px] space-y-2.5 overflow-y-auto rounded-2xl border border-white/10 bg-black/25 p-4 text-[12.5px] leading-relaxed">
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
                </SettingsRow>
              ))}
            </SettingsGroup>
          </>
        )}

        <FeatureGuide
          lang={lang}
          title={t(lang, '什么是「设置中心」？', 'What is Settings?')}
          summary={t(
            lang,
            '集中管理中英文语言、液态玻璃光场、音频输出设备、自动更新与开源协议。',
            'Configure language, liquid-glass themes, CoreAudio routing, automatic updates, and legal notices.',
          )}
          whatItIs={t(
            lang,
            '设置中心分为四大分类：外观与体验（中英文切换、主题色与宇宙开屏）、音频与缓存、版本与更新（含更新日志）以及协议与免责声明。',
            'Settings organizes your studio across 4 tabs: Appearance (Language, Theme & Splash), Audio & Cache, Updates & Release Notes, and Legal Notices.',
          )}
          steps={
            lang === 'en'
              ? [
                  'Under Appearance, switch 中文 / English, pick Violet / Sapphire / Aurora glass accents, or toggle the orbital splash.',
                  'Under Audio & Cache, select CoreAudio hardware output, adjust crossfade seconds, or clear cached artwork.',
                  'Under Updates, inspect release notes or click Check for Updates anytime.',
                ]
              : [
                  '在「外观与体验」实时切换中文/English、选择紫晶/钴蓝/极光主题色或重播宇宙日出开屏。',
                  '在「音频与缓存」指定输出声卡、设定切歌淡入秒数，或一键清理本地封面缓存。',
                  '在「版本与更新」可检查最新版本并阅读更新日志；「协议与免责」收录了隐私条款与 MIT 许可。',
                ]
          }
          tips={['⌘,', t(lang, '所有设置实时生效', 'Live Sync'), t(lang, '零遥测本地保存', 'Local-First')]}
          onOpenFullGuide={onOpenGuide}
        />
      </div>
    </section>
  )
})
