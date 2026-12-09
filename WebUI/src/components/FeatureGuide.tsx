import { HugeiconsIcon } from '@hugeicons/react'
import { InformationCircleIcon, SparklesIcon } from '@hugeicons/core-free-icons'
import { memo, useState } from 'react'

import { GlassButton } from '@/components/liquid-glass'
import {
  GlassPopover,
  GlassPopoverClose,
  GlassPopoverContent,
  GlassPopoverDescription,
  GlassPopoverTitle,
  GlassPopoverTrigger,
} from '@/components/liquid-glass/glass-popover'
import { t, type AppLanguage } from '@/lib/i18n'

export type FeatureGuideProps = {
  lang: AppLanguage
  title: string
  summary: string
  whatItIs: string
  steps: string[]
  tips?: string[]
  variant?: 'card' | 'popover'
  buttonLabel?: string
  triggerClassName?: string
  onOpenFullGuide?: () => void
}

export const FeatureGuide = memo(function FeatureGuide({
  lang,
  title,
  summary,
  whatItIs,
  steps,
  tips = [],
  variant = 'card',
  buttonLabel,
  triggerClassName = '',
  onOpenFullGuide,
}: FeatureGuideProps) {
  const [expanded, setExpanded] = useState(false)

  if (variant === 'popover') {
    return (
      <GlassPopover from="bottom">
        <GlassPopoverTrigger className={triggerClassName || 'h-10 px-4 text-[13px]'}>
          <HugeiconsIcon icon={InformationCircleIcon} />
          {buttonLabel || t(lang, '功能小教程', 'Quick Guide')}
        </GlassPopoverTrigger>
        <GlassPopoverContent over="center" className="w-[340px]">
          <GlassPopoverTitle className="flex items-center gap-2">
            <span className="rounded-full border border-white/15 bg-white/10 px-2 py-0.5 text-[10px] font-semibold tracking-wider uppercase opacity-80">
              {t(lang, '小教程', 'Guide')}
            </span>
            <span>{title}</span>
          </GlassPopoverTitle>
          <GlassPopoverDescription>{whatItIs}</GlassPopoverDescription>

          <div className="space-y-1.5 rounded-2xl bg-current/6 px-3.5 py-2.5 text-xs leading-relaxed">
            <p className="text-[11px] font-semibold tracking-wide opacity-65">
              {t(lang, '操作步骤', 'How to Use')}
            </p>
            {steps.map((step, idx) => (
              <div key={idx} className="flex items-start gap-2">
                <span className="mt-0.5 flex size-4 shrink-0 items-center justify-center rounded-full bg-current/12 text-[10px] font-bold tabular-nums">
                  {idx + 1}
                </span>
                <span className="opacity-90">{step}</span>
              </div>
            ))}
          </div>

          {tips.length > 0 && (
            <div className="flex flex-wrap gap-1.5">
              {tips.map((tip, idx) => (
                <span
                  key={idx}
                  className="rounded-full border border-current/12 bg-current/6 px-2.5 py-0.5 text-[11px] opacity-80"
                >
                  {tip}
                </span>
              ))}
            </div>
          )}

          <div className="flex items-center justify-end gap-2 pt-0.5">
            <GlassPopoverClose>{t(lang, '收起', 'Close')}</GlassPopoverClose>
            {onOpenFullGuide && (
              <GlassPopoverClose variant="solid" onClick={onOpenFullGuide}>
                {t(lang, '完整教程', 'Full Guide')}
              </GlassPopoverClose>
            )}
          </div>
        </GlassPopoverContent>
      </GlassPopover>
    )
  }

  return (
    <div className="rounded-[22px] border border-white/10 bg-white/[0.035] transition-colors">
      <button
        type="button"
        aria-expanded={expanded}
        onClick={() => setExpanded((v) => !v)}
        className="flex w-full cursor-pointer items-center justify-between gap-4 px-5 py-3.5 text-left outline-none focus-visible:ring-2 focus-visible:ring-violet-400"
      >
        <div className="flex min-w-0 items-center gap-3">
          <span className="flex size-7 shrink-0 items-center justify-center rounded-full border border-white/15 bg-white/8">
            <HugeiconsIcon icon={InformationCircleIcon} className="size-4 opacity-85" />
          </span>
          <div className="min-w-0">
            <div className="flex flex-wrap items-center gap-2">
              <span className="rounded-full border border-white/15 bg-white/8 px-2 py-0.5 text-[10px] font-semibold tracking-wider uppercase opacity-75">
                {t(lang, '小教程', 'Mini Guide')}
              </span>
              <span className="text-[13.5px] font-semibold">{title}</span>
            </div>
            <p className="mt-0.5 truncate text-[12px] opacity-60">{summary}</p>
          </div>
        </div>

        <span className="shrink-0 rounded-full border border-white/12 bg-white/6 px-3 py-1 text-[11.5px] font-medium opacity-75">
          {expanded ? t(lang, '收起 ▴', 'Hide ▴') : t(lang, '展开教程 ▾', 'Read Guide ▾')}
        </span>
      </button>

      {expanded && (
        <div className="border-t border-white/10 px-5 pt-3.5 pb-4">
          <div className="grid grid-cols-1 gap-4 md:grid-cols-2">
            <div>
              <p className="text-[11px] font-semibold tracking-wider uppercase opacity-55">
                {t(lang, '这是什么功能？', 'What is this?')}
              </p>
              <p className="mt-1.5 text-[12.5px] leading-relaxed opacity-85">{whatItIs}</p>

              {tips.length > 0 && (
                <div className="mt-3 flex flex-wrap gap-1.5">
                  {tips.map((tip, idx) => (
                    <span
                      key={idx}
                      className="rounded-full border border-white/12 bg-white/[0.06] px-2.5 py-0.5 text-[11px] opacity-75"
                    >
                      {tip}
                    </span>
                  ))}
                </div>
              )}
            </div>

            <div>
              <p className="text-[11px] font-semibold tracking-wider uppercase opacity-55">
                {t(lang, '快速上手步骤', 'How to Use')}
              </p>
              <ol className="mt-1.5 space-y-1.5 text-[12.5px] leading-relaxed">
                {steps.map((step, idx) => (
                  <li key={idx} className="flex items-start gap-2">
                    <span className="mt-0.5 flex size-4 shrink-0 items-center justify-center rounded-full border border-white/15 bg-white/10 text-[10px] font-bold tabular-nums opacity-85">
                      {idx + 1}
                    </span>
                    <span className="opacity-85">{step}</span>
                  </li>
                ))}
              </ol>
            </div>
          </div>

          {onOpenFullGuide && (
            <div className="mt-3.5 flex justify-end border-t border-white/8 pt-3">
              <GlassButton
                size="sm"
                material="clear"
                icon={<HugeiconsIcon icon={SparklesIcon} />}
                iconPosition="start"
                onClick={onOpenFullGuide}
              >
                {t(lang, '查看 CLAibum 完整使用教程', 'Open Full CLAibum Guide')}
              </GlassButton>
            </div>
          )}
        </div>
      )}
    </div>
  )
})
