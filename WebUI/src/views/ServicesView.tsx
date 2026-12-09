import { HugeiconsIcon } from '@hugeicons/react'
import { ArrowReloadHorizontalIcon, SparklesIcon } from '@hugeicons/core-free-icons'
import { memo } from 'react'

import { RefractionGrid } from '@/components/RefractionGrid'
import { GlassBadge, GlassButton, GlassCard } from '@/components/liquid-glass'
import { Switch } from '@/components/liquid-glass/controls/Switch'
import {
  GlassAccordion,
  GlassAccordionContent,
  GlassAccordionItem,
  GlassAccordionTrigger,
} from '@/components/liquid-glass/glass-accordion'
import type { MusicServiceItem, ThemeAccent } from '@/data/albums'

type ServicesViewProps = {
  services: MusicServiceItem[]
  onToggleConnection: (id: string) => void
  onRefreshService: (id: string) => void
  onToggleAutoSync: (id: string, checked: boolean) => void
  accent: ThemeAccent
  showGrid: boolean
}

export const ServicesView = memo(function ServicesView({
  services,
  onToggleConnection,
  onRefreshService,
  onToggleAutoSync,
  accent,
  showGrid,
}: ServicesViewProps) {
  return (
    <section className="relative flex min-h-0 flex-col gap-6 overflow-auto px-8 pt-2 pb-6">
      {showGrid && <RefractionGrid className="absolute top-0 left-1/2 -z-10 -translate-x-1/2" />}

      {/* Concentric outer wrapper (32px = 28px GlassCard + 4px padding) */}
      <div className="grid grid-cols-1 gap-4 md:grid-cols-2">
        {services.map((svc) => (
          <div key={svc.id} className="relative isolate rounded-[32px] p-1">
            <div
              aria-hidden
              className="pointer-events-none absolute inset-0 -z-10 rounded-[32px]"
              style={{ background: svc.auraGradient }}
            />
            <GlassCard className="flex flex-col justify-between gap-4 p-5">
              <div className="flex items-start justify-between gap-3">
                <div>
                  <div className="flex items-center gap-2.5">
                    <h3 className="text-[16px] font-bold">{svc.name}</h3>
                    <GlassBadge className={svc.badgeClass}>{svc.badge}</GlassBadge>
                  </div>
                  <p className="mt-1 text-[13px] opacity-70">{svc.subtitle}</p>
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

              <div className="flex items-center justify-between gap-3 pt-1">
                <span className="text-[12px] font-medium opacity-65">{svc.tracksCount}</span>

                <div className="flex items-center gap-2">
                  {svc.connected && (
                    <GlassButton
                      size="md"
                      material="clear"
                      icon={<HugeiconsIcon icon={ArrowReloadHorizontalIcon} />}
                      iconPosition="start"
                      onClick={() => onRefreshService(svc.id)}
                    >
                      同步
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
                    {svc.connected ? '管理连接' : '立即接入'}
                  </GlassButton>
                </div>
              </div>
            </GlassCard>
          </div>
        ))}
      </div>

      {/* Expandable Service & Decoding Strategy GlassAccordion (variant="tiles") */}
      <div className="relative isolate rounded-[32px] p-2">
        <div
          aria-hidden
          className="pointer-events-none absolute inset-0 -z-10 rounded-[32px]"
          style={{
            background: `radial-gradient(ellipse at 30% 45%, ${accent.primaryAura}, transparent 60%), radial-gradient(ellipse at 78% 60%, ${accent.secondaryAura}, transparent 62%)`,
          }}
        />

        <GlassAccordion variant="tiles" defaultValue={['decode']} className="mx-auto w-full">
          <GlassAccordionItem value="decode">
            <GlassAccordionTrigger>音频解码优先级（FLAC / ALAC / DSD128）</GlassAccordionTrigger>
            <GlassAccordionContent>
              优先匹配本地无损曲库与高解析母带流（最高支持 24-bit / 192 kHz 与 DSD128 源码输出），若当前网络切换则平滑衔接平台在线播放。
            </GlassAccordionContent>
          </GlassAccordionItem>

          <GlassAccordionItem value="aurora">
            <GlassAccordionTrigger>封面色彩光场与 WebGL2 光学联动</GlassAccordionTrigger>
            <GlassAccordionContent>
              每次切换 Cover Flow 专辑封面时，底层 DOM 渐变光场会即时提取主色调并传递至顶部搜索栏、悬浮按钮与底部控制条的 WebGL2 折射边缘。
            </GlassAccordionContent>
          </GlassAccordionItem>

          <GlassAccordionItem value="cache">
            <GlassAccordionTrigger>离线无损缓存与动态预加载策略</GlassAccordionTrigger>
            <GlassAccordionContent>
              系统默认预加载当前专辑队列的下一首与上一首高清封面与无损音轨，确保 Cover Flow 切歌与「播放此曲」动作保持零延迟响应。
            </GlassAccordionContent>
          </GlassAccordionItem>
        </GlassAccordion>
      </div>
    </section>
  )
})
