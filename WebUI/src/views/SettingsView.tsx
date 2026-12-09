import { HugeiconsIcon } from '@hugeicons/react'
import { Delete02Icon } from '@hugeicons/core-free-icons'
import { memo } from 'react'

import { RefractionGrid } from '@/components/RefractionGrid'
import { GlassTabs } from '@/components/liquid-glass'
import { Checkbox } from '@/components/liquid-glass/controls/Checkbox'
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
import type { NativeAudioDevice } from '@/lib/nativeBridge'

const ACCENT_OPTIONS = [
  { value: 'violet', label: '紫晶靛蓝' },
  { value: 'sapphire', label: '曜石钴蓝' },
  { value: 'aurora', label: '极光青紫' },
] as const

const FALLBACK_DEVICES: NativeAudioDevice[] = [
  { value: '', label: '跟随系统默认输出' },
]

type SettingsViewProps = {
  darkMode: boolean
  onDarkModeChange: (v: boolean) => void
  showGrid: boolean
  onShowGridChange: (v: boolean) => void
  themeAccentKey: ThemeAccentKey
  onThemeAccentChange: (k: ThemeAccentKey) => void
  audioDevices: NativeAudioDevice[]
  selectedAudioDevice: string
  onOutputDeviceChange: (deviceId: string) => void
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
  accent: ThemeAccent
}

export const SettingsView = memo(function SettingsView({
  darkMode,
  onDarkModeChange,
  showGrid,
  onShowGridChange,
  themeAccentKey,
  onThemeAccentChange,
  audioDevices,
  selectedAudioDevice,
  onOutputDeviceChange,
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
  accent,
}: SettingsViewProps) {
  const deviceOptions = audioDevices.length > 0 ? audioDevices : FALLBACK_DEVICES
  const cacheSummary =
    cacheLabel ??
    (cacheCount !== undefined ? `${cacheCount} 张高清封面` : '0 KB · 0 张高清封面')

  return (
    <section className="relative flex min-h-0 flex-col gap-6 overflow-auto px-8 pt-2 pb-6">
      {showGrid && <RefractionGrid className="absolute top-2 left-1/2 -z-10 -translate-x-1/2" />}

      <div className="grid grid-cols-1 gap-6 lg:grid-cols-2">
        {/* Column 1: Appearance & Liquid Glass Engine */}
        <div className="relative isolate flex flex-col gap-5 rounded-[28px] border border-white/10 bg-white/[0.04] p-6">
          <div
            aria-hidden
            className="pointer-events-none absolute -top-10 -right-10 -z-10 size-64 rounded-full"
            style={{
              background: `radial-gradient(circle, ${accent.primaryAura} 0%, transparent 70%)`,
            }}
          />

          <div>
            <h2 className="text-[17px] font-bold">外观与液态玻璃引擎</h2>
            <p className="mt-0.5 text-[12px] opacity-60">
              实时控制 CRYSTAL 全界面 WebGL2 光学折射色系与微网格质感
            </p>
          </div>

          <div className="flex flex-col gap-4">
            <Switch
              label="深色工作台模式"
              description="开启后突显高对比紫晶光学轮廓与暗色玻璃反光"
              checked={darkMode}
              onChange={onDarkModeChange}
              color={accent.hex}
            />
            <Switch
              label="光学折射微网格"
              description="在玻璃控件背后铺设极细坐标线以强化边缘弯曲折射"
              checked={showGrid}
              onChange={onShowGridChange}
              color={accent.hex}
            />
          </div>

          <div className="flex flex-col gap-2 pt-1">
            <span className="text-[13px] font-medium">主题光场色系</span>
            <GlassTabs<ThemeAccentKey>
              aria-label="主题光场色系"
              size="md"
              value={themeAccentKey}
              onValueChange={(next) => {
                onThemeAccentChange(next)
                toast.success(`已切换至「${THEME_ACCENTS[next].label}」光场`)
              }}
              options={ACCENT_OPTIONS}
            />
          </div>
        </div>

        {/* Column 2: Audio Output & Engine */}
        <div className="relative isolate flex flex-col gap-5 rounded-[28px] border border-white/10 bg-white/[0.04] p-6">
          <div
            aria-hidden
            className="pointer-events-none absolute -top-10 -left-10 -z-10 size-64 rounded-full"
            style={{
              background: `radial-gradient(circle, ${accent.secondaryAura} 0%, transparent 70%)`,
            }}
          />

          <div>
            <h2 className="text-[17px] font-bold">音频输出与解码引擎</h2>
            <p className="mt-0.5 text-[12px] opacity-60">
              配置 CoreAudio 输出设备、切歌过渡时长与离线缓存清理
            </p>
          </div>

          <GlassSelect
            label="输出设备"
            placeholder="选择音频输出设备"
            value={selectedAudioDevice}
            onValueChange={(next) => {
              const value = next ?? ''
              onOutputDeviceChange(value)
              const found = deviceOptions.find((d) => d.value === value)
              if (found) toast.info(`输出切换至 ${found.label}`)
            }}
            options={deviceOptions}
            className="w-full"
          />

          <RangeSlider
            label="切歌淡入 (秒)"
            value={crossfade}
            onChange={onCrossfadeChange}
            min={0}
            max={12}
            step={1}
            size="sm"
            color={accent.hex}
          />

          <div className="flex flex-col gap-3.5 pt-1">
            <Checkbox
              label="独占模式偏好 (Exclusive Mode)"
              description="向系统请求高精度音频输出直通参数偏好"
              checked={exclusiveMode}
              onChange={onExclusiveModeChange}
              color={accent.hex}
              size="md"
            />
            <Checkbox
              label="封面光晕实时联动"
              description="切歌时同步刷新界面主色与玻璃边缘镜面高光"
              checked={dynamicAura}
              onChange={onDynamicAuraChange}
              color={accent.hex}
              size="md"
            />
            <Checkbox
              label="无损曲目与封面预加载"
              description="后台预缓存在线专辑封面以减少切歌卡顿"
              checked={preloadLossless}
              onChange={onPreloadLosslessChange}
              color={accent.hex}
              size="md"
            />
          </div>
        </div>
      </div>

      {/* Bottom Bar: Storage & Alert GlassDialog */}
      <div className="flex flex-wrap items-center justify-between gap-4 rounded-[26px] border border-white/10 bg-white/[0.04] px-6 py-4">
        <div>
          <h3 className="text-[15px] font-semibold">离线无损与封面缓存空间</h3>
          <p className="mt-0.5 text-[12px] opacity-60">
            当前已占用 {cacheSummary} · 清理后将在浏览封面时按需重新缓存，不影响云端歌单与本地音频原文件
          </p>
        </div>

        <GlassDialog alert>
          <GlassDialogTrigger
            size="md"
            material="tinted"
            className="bg-rose-600 text-white"
            icon={<HugeiconsIcon icon={Delete02Icon} />}
            iconPosition="start"
          >
            清空离线缓存
          </GlassDialogTrigger>
          <GlassDialogContent>
            <GlassDialogTitle>清空离线封面缓存？</GlassDialogTitle>
            <GlassDialogDescription>
              已缓存的 {cacheSummary} 将被移除，但不会影响云端歌单与本地音频原文件。
            </GlassDialogDescription>
            <GlassDialogFooter>
              <GlassDialogClose>取消</GlassDialogClose>
              <GlassDialogClose
                variant="solid"
                value="confirm"
                onClick={() => {
                  onClearCache()
                  toast.success('已清空封面缓存')
                }}
              >
                清空缓存
              </GlassDialogClose>
            </GlassDialogFooter>
          </GlassDialogContent>
        </GlassDialog>
      </div>
    </section>
  )
})
