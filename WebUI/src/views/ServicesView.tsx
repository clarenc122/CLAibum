import { HugeiconsIcon } from '@hugeicons/react'
import { ArrowReloadHorizontalIcon, SparklesIcon } from '@hugeicons/core-free-icons'
import { memo } from 'react'

import { RefractionGrid } from '@/components/RefractionGrid'
import { GlassButton, GlassCard } from '@/components/liquid-glass'
import { Switch } from '@/components/liquid-glass/controls/Switch'
import {
  GlassAccordion,
  GlassAccordionContent,
  GlassAccordionItem,
  GlassAccordionTrigger,
} from '@/components/liquid-glass/glass-accordion'
import type { MusicServiceItem, ThemeAccent } from '@/data/albums'
import { t, type AppLanguage } from '@/lib/i18n'

type ServicesViewProps = {
  lang: AppLanguage
  darkMode: boolean
  services: MusicServiceItem[]
  onToggleConnection: (id: string) => void
  onRefreshService: (id: string) => void
  onScanAllServices?: () => void
  onToggleAutoSync: (id: string, checked: boolean) => void
  onOpenGuide?: () => void
  accent: ThemeAccent
  showGrid: boolean
  ultraMode?: boolean
}

export const ServicesView = memo(function ServicesView({
  lang,
  darkMode,
  services,
  onToggleConnection,
  onRefreshService,
  onScanAllServices,
  onToggleAutoSync,
  onOpenGuide: _onOpenGuide,
  accent,
  showGrid,
  ultraMode = false,
}: ServicesViewProps) {
  const anySyncing = services.some((s) => s.syncing)
  return (
    <section className="relative flex min-h-0 flex-col gap-5 overflow-auto px-8 pt-2 pb-6">
      {showGrid && <RefractionGrid className="absolute top-0 left-1/2 -z-10 -translate-x-1/2" />}

      {/* Auto-scan status bar + one-click full rescan */}
      <div className="flex flex-wrap items-center justify-between gap-3 px-1">
        <p className={`text-[12.5px] font-medium ${darkMode ? 'opacity-70' : 'text-neutral-800'}`}>
          {t(
            lang,
            '每次启动与登录都会自动扫描已开启同步的音源，第一时间拉取最新收藏专辑。',
            'Automatically scans enabled services for new favorite albums on every launch & sign-in.',
          )}
        </p>
        {onScanAllServices && (
          <GlassButton
            size="md"
            material="clear"
            disabled={anySyncing}
            icon={
              <HugeiconsIcon
                icon={ArrowReloadHorizontalIcon}
                className={anySyncing ? 'animate-spin' : ''}
              />
            }
            iconPosition="start"
            onClick={onScanAllServices}
          >
            {anySyncing
              ? t(lang, '扫描中…', 'Scanning…')
              : t(lang, '重新扫描新专辑', 'Scan New Albums')}
          </GlassButton>
        )}
      </div>

      {/* Flagship Service Cards */}
      <div data-tour="tour-svc-cards" className="grid grid-cols-1 gap-4 md:grid-cols-2">
        {services.map((svc) => (
          <div key={svc.id} className="group relative isolate rounded-[30px] p-1 transition-transform duration-200 hover:-translate-y-0.5">
            <div
              aria-hidden
              className="pointer-events-none absolute inset-0 -z-10 rounded-[30px] opacity-85 transition-opacity duration-300 group-hover:opacity-100"
              style={{ background: svc.auraGradient }}
            />
            <GlassCard
              className={`flex flex-col justify-between gap-4 border p-5 ${
                ultraMode && svc.connected ? 'ultra-prism-ring' : ''
              } ${
                darkMode
                  ? 'border-white/14 shadow-[0_16px_40px_rgba(0,0,0,0.28)]'
                  : 'border-slate-900/10 shadow-[0_10px_28px_rgba(15,23,42,0.08)]'
              }`}
            >
              <div className="flex items-start justify-between gap-3">
                <div className="min-w-0 flex-1">
                  <div className="flex items-center gap-2.5">
                    <span
                      className={`size-2 shrink-0 rounded-full ${
                        svc.connected
                          ? 'bg-emerald-500 shadow-[0_0_8px_#34d399]'
                          : darkMode
                            ? 'bg-white/25'
                            : 'bg-slate-400'
                      }`}
                    />
                    <h3 className="truncate text-[16px] font-bold tracking-tight">{svc.name}</h3>
                    <span
                      className={`inline-flex shrink-0 items-center whitespace-nowrap rounded-full border border-white/20 px-2.5 py-0.5 text-[11px] font-semibold tracking-wide shadow-sm ${svc.badgeClass}`}
                    >
                      {svc.badge}
                    </span>
                  </div>
                  <p className={`mt-1.5 truncate text-[12.5px] ${darkMode ? 'opacity-70' : 'text-neutral-700'}`}>{svc.subtitle}</p>
                </div>

                <Switch
                  label=""
                  size="sm"
                  color={accent.hex}
                  checked={svc.autoSync}
                  disabled={!svc.connected}
                  onChange={(v) => onToggleAutoSync(svc.id, v)}
                />
              </div>

              <div
                className={`flex items-center justify-between gap-3 border-t pt-3 ${
                  darkMode ? 'border-white/[0.08]' : 'border-slate-900/10'
                }`}
              >
                <span className={`text-[12px] font-medium tabular-nums ${darkMode ? 'opacity-65' : 'text-neutral-700'}`}>{svc.tracksCount}</span>

                <div className="flex items-center gap-2">
                  {svc.connected && (
                    <GlassButton
                      size="md"
                      material="clear"
                      disabled={Boolean(svc.syncing)}
                      icon={
                        <HugeiconsIcon
                          icon={ArrowReloadHorizontalIcon}
                          className={svc.syncing ? 'animate-spin' : ''}
                        />
                      }
                      iconPosition="start"
                      onClick={() => onRefreshService(svc.id)}
                    >
                      {svc.syncing ? t(lang, '扫描中…', 'Scanning…') : t(lang, '同步', 'Sync')}
                    </GlassButton>
                  )}
                  <GlassButton
                    size="md"
                    material={svc.connected ? 'clear' : 'tinted'}
                    className={svc.connected ? '' : accent.buttonBgClass}
                    icon={<HugeiconsIcon icon={SparklesIcon} />}
                    iconPosition="start"
                    onClick={() => onToggleConnection(svc.id)}
                  >
                    {svc.connected ? t(lang, '管理连接', 'Manage') : t(lang, '立即接入', 'Connect')}
                  </GlassButton>
                </div>
              </div>
            </GlassCard>
          </div>
        ))}
      </div>

      {/* Expandable Service & Decoding Strategy GlassAccordion */}
      <div data-tour="tour-svc-accordions" className="relative isolate rounded-[30px] p-2">
        <div
          aria-hidden
          className="pointer-events-none absolute inset-0 -z-10 rounded-[30px]"
          style={{
            background: `radial-gradient(ellipse at 30% 45%, ${accent.primaryAura}, transparent 60%), radial-gradient(ellipse at 78% 60%, ${accent.secondaryAura}, transparent 62%)`,
          }}
        />

        <GlassAccordion variant="tiles" defaultValue={['decode']} className="mx-auto w-full">
          <GlassAccordionItem value="decode">
            <GlassAccordionTrigger>
              {t(lang, '音频解码优先级（FLAC / ALAC / DSD128）', 'Audio Decoding Priority (FLAC / ALAC / DSD128)')}
            </GlassAccordionTrigger>
            <GlassAccordionContent>
              {t(
                lang,
                '优先匹配本地无损曲库与高解析母带流（最高支持 24-bit / 192 kHz 与 DSD128 源码输出），若当前网络切换则平滑衔接平台在线播放。',
                'Matches local lossless master files first (up to 24-bit / 192 kHz & DSD128) and falls back seamlessly to online platform playback.',
              )}
            </GlassAccordionContent>
          </GlassAccordionItem>

          <GlassAccordionItem value="aurora">
            <GlassAccordionTrigger>
              {t(lang, '封面色彩光场与 WebGL2 光学联动', 'Artwork Color Aura & WebGL2 Optics')}
            </GlassAccordionTrigger>
            <GlassAccordionContent>
              {t(
                lang,
                '每次切换 Cover Flow 专辑封面时，底层 DOM 渐变光场会即时提取主色调并传递至顶部搜索栏、悬浮按钮与底部控制条的 WebGL2 折射边缘。',
                'Whenever the active Cover Flow album changes, ambient gradients adapt and refract through the WebGL2 glass controls.',
              )}
            </GlassAccordionContent>
          </GlassAccordionItem>

          <GlassAccordionItem value="cache">
            <GlassAccordionTrigger>
              {t(lang, '离线无损缓存与动态预加载策略', 'Artwork Caching & Dynamic Preload')}
            </GlassAccordionTrigger>
            <GlassAccordionContent>
              {t(
                lang,
                '系统默认预加载当前专辑队列的下一首与上一首高清封面与无损音轨，确保 Cover Flow 切歌与播放控制保持零延迟响应。',
                'Adjacent track artwork is preloaded in background caches so Cover Flow switching stays instant.',
              )}
            </GlassAccordionContent>
          </GlassAccordionItem>
        </GlassAccordion>
      </div>
    </section>
  )
})
