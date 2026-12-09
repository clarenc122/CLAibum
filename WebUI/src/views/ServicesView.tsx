import { HugeiconsIcon } from '@hugeicons/react'
import { ArrowReloadHorizontalIcon, SparklesIcon } from '@hugeicons/core-free-icons'
import { memo } from 'react'

import { FeatureGuide } from '@/components/FeatureGuide'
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
  services: MusicServiceItem[]
  onToggleConnection: (id: string) => void
  onRefreshService: (id: string) => void
  onToggleAutoSync: (id: string, checked: boolean) => void
  onOpenGuide?: () => void
  accent: ThemeAccent
  showGrid: boolean
}

export const ServicesView = memo(function ServicesView({
  lang,
  services,
  onToggleConnection,
  onRefreshService,
  onToggleAutoSync,
  onOpenGuide,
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
                <div className="min-w-0 flex-1">
                  <div className="flex items-center gap-2.5">
                    <h3 className="truncate text-[16px] font-bold">{svc.name}</h3>
                    <span
                      className={`inline-flex shrink-0 items-center whitespace-nowrap rounded-full border border-white/20 px-2.5 py-0.5 text-[11px] font-semibold tracking-wide shadow-sm ${svc.badgeClass}`}
                    >
                      {svc.badge}
                    </span>
                  </div>
                  <p className="mt-1 truncate text-[13px] opacity-70">{svc.subtitle}</p>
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
                      {t(lang, '同步', 'Sync')}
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

      <FeatureGuide
        lang={lang}
        title={t(lang, '什么是「音乐服务与多平台同步」？', 'What is Music Services Sync?')}
        summary={t(
          lang,
          '统一连接 QQ 音乐、网易云音乐、Apple Music 与本地曲库，一键拉取个人歌单。',
          'Connect QQ Music, NetEase Cloud Music, Apple Music, and local folders in one unified sync center.',
        )}
        whatItIs={t(
          lang,
          '音乐服务页负责管理各大平台账号授权状态，并在本机安全同步您的个人歌单、红心收藏与高清专辑封面。',
          'Music Services manages platform sign-in sessions and syncs your personal playlists, tracks, and high-res covers locally.',
        )}
        steps={
          lang === 'en'
            ? [
                'Click "Connect" on a service card to sign in via its official web window or authorize local access.',
                'Enable the top-right switch on connected cards to auto-refresh playlists on launch.',
                'Click "Sync" anytime after adding new favorites online to pull updates into Home & Library.',
              ]
            : [
                '在对应平台卡片点击「立即接入」，于弹出的官方登录窗口完成账号授权或选择本地文件夹。',
                '打开卡片右上角的开关，可在每次启动应用时自动对齐最新云端歌单。',
                '新增喜欢歌曲后，点击「同步」即可立即刷新主页轮盘与资料库曲目列表。',
              ]
        }
        tips={[
          t(lang, '仅本机保存会话，绝不上传密码', 'Local Session Only'),
          t(lang, '支持多平台歌单秒切', 'Multi-Platform Switching'),
        ]}
        onOpenFullGuide={onOpenGuide}
      />
    </section>
  )
})
