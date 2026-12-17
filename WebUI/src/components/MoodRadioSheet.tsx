import React from 'react'
import { GlassButton, GlassCard } from '@/components/liquid-glass'

export type MoodRadioId = 'midnight' | 'rainy' | 'aurora' | 'pulse'

export interface MoodRadioPreset {
  id: MoodRadioId
  zh: string
  en: string
  subtitleZh: string
  subtitleEn: string
  accent: 'sapphire' | 'amber' | 'aurora' | 'rose'
  auraIntensity: number
  particleStyle: 'starlight' | 'sparks' | 'aurora' | 'prism'
  eqPreset: string
  gradient: string
  lightGradient: string
  keywords: string[]
}

export const MOOD_PRESETS: MoodRadioPreset[] = [
  {
    id: 'midnight',
    zh: '深夜专注',
    en: 'Midnight Focus',
    subtitleZh: '静谧星光 · 低干扰沉浸连播',
    subtitleEn: 'Quiet starlight · Deep focus mix',
    accent: 'sapphire',
    auraIntensity: 70,
    particleStyle: 'starlight',
    eqPreset: 'flat',
    gradient: 'linear-gradient(135deg, rgba(37,99,235,0.45), rgba(30,27,75,0.75))',
    lightGradient: 'linear-gradient(135deg, rgba(219,234,254,0.92), rgba(224,231,255,0.94))',
    keywords: ['night', 'moon', 'midnight', 'sleep', 'piano', 'chill', 'lofi', '夜', '梦', '星', '静'],
  },
  {
    id: 'rainy',
    zh: '雨天黑胶',
    en: 'Rainy Vinyl',
    subtitleZh: '琥珀暖光 · 黑胶暖声 EQ 联动',
    subtitleEn: 'Amber glow · Vinyl warmth EQ',
    accent: 'amber',
    auraIntensity: 82,
    particleStyle: 'sparks',
    eqPreset: 'vinyl',
    gradient: 'linear-gradient(135deg, rgba(217,119,6,0.45), rgba(69,26,3,0.72))',
    lightGradient: 'linear-gradient(135deg, rgba(254,243,199,0.94), rgba(254,215,170,0.90))',
    keywords: ['rain', 'jazz', 'vinyl', 'warm', 'coffee', 'autumn', 'slow', '雨', '秋', '风', '回忆', '慢'],
  },
  {
    id: 'aurora',
    zh: '极光放空',
    en: 'Aurora Drift',
    subtitleZh: '流动极光 · 宽阔影院声场',
    subtitleEn: 'Flowing aurora · Concert hall stage',
    accent: 'aurora',
    auraIntensity: 90,
    particleStyle: 'aurora',
    eqPreset: 'hall',
    gradient: 'linear-gradient(135deg, rgba(6,182,212,0.42), rgba(76,29,149,0.72))',
    lightGradient: 'linear-gradient(135deg, rgba(207,250,254,0.94), rgba(237,233,254,0.92))',
    keywords: ['sky', 'ocean', 'dream', 'drift', 'ambient', 'space', 'star', '海', '空', '云', '光', '宇'],
  },
  {
    id: 'pulse',
    zh: '高燃节拍',
    en: 'Hyper Pulse',
    subtitleZh: '绯红流光 · 深夜低音节拍加速',
    subtitleEn: 'Crimson glow · Punchy bass energy',
    accent: 'rose',
    auraIntensity: 100,
    particleStyle: 'prism',
    eqPreset: 'midnight',
    gradient: 'linear-gradient(135deg, rgba(225,29,72,0.48), rgba(88,28,135,0.74))',
    lightGradient: 'linear-gradient(135deg, rgba(255,228,230,0.94), rgba(243,232,255,0.92))',
    keywords: ['burn', 'fire', 'fast', 'beat', 'dance', 'club', 'phonk', 'rock', '燃', '快', '电', '狂'],
  },
]

export interface MoodRadioSheetProps {
  open: boolean
  onClose: () => void
  darkMode: boolean
  lang: 'zh' | 'en'
  activeMood: MoodRadioId | null
  onSelectMood: (preset: MoodRadioPreset) => void
  onClearMood: () => void
}

export const MoodRadioSheet: React.FC<MoodRadioSheetProps> = ({
  open,
  onClose,
  darkMode,
  lang,
  activeMood,
  onSelectMood,
  onClearMood,
}) => {
  if (!open) return null

  return (
    <div
      className={`fixed inset-0 z-[115] flex items-center justify-center p-4 backdrop-blur-md ${darkMode ? 'bg-black/45' : 'bg-slate-900/20'}`}
      onClick={onClose}
    >
      <GlassCard
        blur={18}
        tint={darkMode ? 0.74 : 0.88}
        optics={{
          dispersion: 0.2,
          refraction: 1.1,
          rim: 1.3,
          saturation: 1.4,
        }}
        className={`relative w-full max-w-[560px] !rounded-[30px] p-6 shadow-2xl ${
          darkMode ? 'text-white' : 'text-neutral-950'
        }`}
        onClick={(e) => e.stopPropagation()}
      >
        <div className="relative z-[1]">
          <div className="flex items-center justify-between">
            <div>
              <h3 className="text-[17px] font-bold tracking-tight">
                {lang === 'zh' ? '一键情绪电台 · 氛围联动' : 'Mood Radio · Vibe Sync'}
              </h3>
              <p className={`mt-0.5 text-[12px] ${darkMode ? 'opacity-65' : 'text-neutral-700'}`}>
                {lang === 'zh'
                  ? 'WebGL2 液态面板 · 自动挑选契合曲目，并同步切换主题色、粒子与声场'
                  : 'WebGL2 liquid deck · Picks matching tracks while syncing accent, particles & EQ'}
              </p>
            </div>
            <GlassButton size="sm" material="clear" onClick={onClose}>
              {lang === 'zh' ? '关闭' : 'Close'}
            </GlassButton>
          </div>

          <div className="mt-4 grid grid-cols-1 gap-3 sm:grid-cols-2">
            {MOOD_PRESETS.map((preset) => {
              const selected = activeMood === preset.id
              return (
                <button
                  key={preset.id}
                  type="button"
                  onClick={() => {
                    onSelectMood(preset)
                    onClose()
                  }}
                  className={`group relative cursor-pointer overflow-hidden rounded-[20px] border p-4 text-left transition-all hover:scale-[1.015] ${
                    darkMode
                      ? selected
                        ? 'border-white/70 text-white ring-2 ring-white/40'
                        : 'border-white/15 text-white'
                      : selected
                        ? 'border-violet-600/60 text-neutral-950 ring-2 ring-violet-500/30 shadow-md'
                        : 'border-slate-900/10 text-neutral-950 shadow-sm hover:border-slate-900/20'
                  }`}
                  style={{ background: darkMode ? preset.gradient : preset.lightGradient }}
                >
                  <div className="flex items-center justify-between">
                    <span className="text-[15px] font-bold tracking-tight">
                      {lang === 'zh' ? preset.zh : preset.en}
                    </span>
                    {selected && (
                      <span
                        className={`rounded-full px-2 py-0.5 text-[10px] font-bold ${
                          darkMode ? 'bg-white/25 text-white' : 'bg-slate-900/12 text-neutral-900'
                        }`}
                      >
                        {lang === 'zh' ? '运行中' : 'ACTIVE'}
                      </span>
                    )}
                  </div>
                  <p className={`mt-1.5 text-[12px] ${darkMode ? 'text-white/80' : 'text-neutral-700'}`}>
                    {lang === 'zh' ? preset.subtitleZh : preset.subtitleEn}
                  </p>
                </button>
              )
            })}
          </div>

          {activeMood && (
            <div className="mt-4 flex justify-end">
              <GlassButton
                size="sm"
                material="clear"
                onClick={() => {
                  onClearMood()
                  onClose()
                }}
              >
                {lang === 'zh' ? '退出情绪电台' : 'Exit Mood Radio'}
              </GlassButton>
            </div>
          )}
        </div>
      </GlassCard>
    </div>
  )
}
