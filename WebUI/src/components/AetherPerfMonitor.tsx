import React, { useEffect, useState } from 'react'
import { GlassCard } from '@/components/liquid-glass'
import {
  AETHER_TIER_PROFILES,
  aetherEngine,
  type AetherQualityTier,
  type AetherTelemetry,
} from '@/lib/aetherEngine'

export interface AetherPerfMonitorProps {
  open: boolean
  onClose: () => void
  darkMode: boolean
  lang: 'zh' | 'en'
}

export const AetherPerfMonitor: React.FC<AetherPerfMonitorProps> = ({
  open,
  onClose,
  darkMode,
  lang,
}) => {
  const [tel, setTel] = useState<AetherTelemetry>(() => aetherEngine.snapshotTelemetry())

  useEffect(() => {
    if (!open) return
    return aetherEngine.subscribeTelemetry(setTel)
  }, [open])

  if (!open) return null

  const tierProfile = AETHER_TIER_PROFILES[tel.tier]
  const tiers: AetherQualityTier[] = [0, 1, 2, 3, 4]

  return (
    <div className="fixed right-5 bottom-24 z-[85] w-[312px]">
      <GlassCard
        blur={20}
        tint={darkMode ? 0.62 : 0.88}
        className={`!rounded-[22px] p-3.5 text-[11.5px] shadow-[0_18px_48px_rgba(0,0,0,0.45)] ${
          darkMode ? 'text-white' : 'text-neutral-950'
        }`}
      >
        <div className="flex items-center justify-between gap-2">
          <div className="flex items-center gap-2">
            <span
              className={`size-2 rounded-full ${
                tel.fps >= 52
                  ? 'bg-emerald-400 shadow-[0_0_8px_rgba(52,211,153,0.9)]'
                  : tel.fps >= 35
                    ? 'bg-amber-400'
                    : 'bg-rose-400'
              }`}
            />
            <span className="font-bold tracking-[0.12em] uppercase">AETHER ENGINE 2.0</span>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="cursor-pointer rounded-full px-2 py-0.5 text-[11px] opacity-65 transition hover:bg-current/10 hover:opacity-100"
          >
            {lang === 'en' ? 'Hide' : '关闭'}
          </button>
        </div>

        {/* Real Measured Telemetry Grid */}
        <div className="mt-2.5 grid grid-cols-3 gap-1.5 tabular-nums">
          <div className="rounded-xl border border-current/10 bg-current/[0.04] px-2 py-1.5">
            <div className="text-[9.5px] opacity-55">FPS</div>
            <div className="text-[14px] font-bold">{tel.pausedHidden ? 'IDLE' : tel.fps}</div>
          </div>
          <div className="rounded-xl border border-current/10 bg-current/[0.04] px-2 py-1.5">
            <div className="text-[9.5px] opacity-55">{lang === 'en' ? 'Frame' : '帧耗时'}</div>
            <div className="text-[14px] font-bold">{tel.frameTimeMs}ms</div>
          </div>
          <div className="rounded-xl border border-current/10 bg-current/[0.04] px-2 py-1.5">
            <div className="text-[9.5px] opacity-55">{lang === 'en' ? 'Layers' : '渲染层'}</div>
            <div className="text-[14px] font-bold">{tel.activeLayers}</div>
          </div>
        </div>

        {/* 5-Tier Adaptive Quality Selector */}
        <div className="mt-2.5 rounded-xl border border-current/10 bg-current/[0.03] p-2">
          <div className="mb-1.5 flex items-center justify-between">
            <span className="font-semibold opacity-85">
              {lang === 'en' ? `Quality: Tier ${tel.tier} ${tierProfile.name}` : `画质档位：Tier ${tel.tier} · ${tierProfile.zhName}`}
            </span>
            <button
              type="button"
              onClick={() => aetherEngine.setAutoTier(!tel.autoTier)}
              className={`cursor-pointer rounded-full border px-2 py-0.5 text-[10px] font-semibold transition ${
                tel.autoTier
                  ? 'border-cyan-400/60 bg-cyan-500/20 text-cyan-600 dark:text-cyan-300'
                  : 'border-current/15 opacity-65 hover:opacity-100'
              }`}
            >
              {tel.autoTier ? (lang === 'en' ? 'Auto' : '自适应') : lang === 'en' ? 'Manual' : '手动'}
            </button>
          </div>
          <div className="grid grid-cols-5 gap-1">
            {tiers.map((tierId) => (
              <button
                key={tierId}
                type="button"
                onClick={() => aetherEngine.setTier(tierId, true)}
                className={`cursor-pointer rounded-lg border py-1 text-[10.5px] font-bold transition ${
                  tel.tier === tierId
                    ? 'border-cyan-400/70 bg-cyan-500/22 text-cyan-700 dark:text-cyan-200'
                    : 'border-current/10 opacity-65 hover:opacity-100'
                }`}
              >
                T{tierId}
              </button>
            ))}
          </div>
        </div>

        {/* Honest Hardware & System Telemetry */}
        <div className="mt-2 space-y-1 rounded-xl border border-current/10 bg-current/[0.03] px-2.5 py-2 text-[10.5px]">
          <div className="flex items-center justify-between gap-2">
            <span className="opacity-55">GPU</span>
            <span className="max-w-[180px] truncate font-medium opacity-85">{tel.capabilities.gpuRenderer}</span>
          </div>
          <div className="flex items-center justify-between gap-2">
            <span className="opacity-55">{lang === 'en' ? 'Render DPR / Max Tex' : '有效 DPR / 最大纹理'}</span>
            <span className="font-mono opacity-85">
              {tel.effectiveDpr.toFixed(2)}× · {tel.capabilities.maxTextureSize || 'N/A'}px
            </span>
          </div>
          <div className="flex items-center justify-between gap-2">
            <span className="opacity-55">{lang === 'en' ? 'Capabilities' : '图形与音频能力'}</span>
            <span className="font-mono opacity-85">
              GL2:{tel.capabilities.webgl2 ? '✓' : '×'} GPU:{tel.capabilities.webgpu ? '✓' : '×'} AW:{tel.capabilities.audioWorklet ? '✓' : '×'}
            </span>
          </div>
          <div className="flex items-center justify-between gap-2">
            <span className="opacity-55">{lang === 'en' ? 'JS Heap / CPU / Audio Lat' : 'JS 堆 / CPU / 硬件延迟'}</span>
            <span className="font-mono opacity-75">
              {tel.memoryUsedMB !== null ? `${tel.memoryUsedMB}MB` : lang === 'en' ? 'N/A' : '暂不可用'} · {lang === 'en' ? 'N/A' : '暂不可用'}
            </span>
          </div>
          {tel.layerNames.length > 0 && (
            <div className="truncate pt-0.5 text-[9.5px] opacity-50">
              {lang === 'en' ? 'Active:' : '调度层:'} {tel.layerNames.join(', ')}
            </div>
          )}
        </div>
      </GlassCard>
    </div>
  )
}
