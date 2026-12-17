import { memo, useEffect, useMemo, useRef, useState } from 'react'
import type { LyricCue } from '@/lib/nativeBridge'
import { t, type AppLanguage } from '@/lib/i18n'

type Props = {
  cues: LyricCue[]
  position: number
  duration: number
  playing: boolean
  pageIndex: number
  lang: AppLanguage
  darkMode?: boolean
  compact: boolean
  onSeek: (time: number) => void
}

function pieces(cue: LyricCue, until: number) {
  if (cue.time === undefined) return []
  const start = cue.time
  const finish = until > start ? until : start + 4
  if (cue.words?.length) {
    return cue.words.map((word, i) => ({ ...word, end: cue.words?.[i + 1]?.time ?? finish }))
  }
  // Estimate within the real line interval only. Keep Latin words together
  // and allow CJK grapheme clusters to light up one at a time.
  const groups = Array.from(new Intl.Segmenter(undefined, { granularity: 'grapheme' }).segment(cue.text), s => s.segment)
  const total = Math.max(1, groups.length)
  return groups.map((text, i) => ({
    text, time: start + (finish - start) * i / total, end: start + (finish - start) * (i + 1) / total,
  }))
}

function timestamp(seconds: number) {
  return Math.floor(seconds / 60) + ':' + String(Math.floor(seconds % 60)).padStart(2, '0')
}

export const SyncedLyrics = memo(function SyncedLyrics({
  cues, position, duration, playing, pageIndex, lang, darkMode = true, compact, onSeek,
}: Props) {
  const scroller = useRef<HTMLDivElement>(null)
  const line = useRef<HTMLButtonElement>(null)
  const manual = useRef(false)
  const [follow, setFollow] = useState(0)
  const [index, setIndex] = useState(-1)
  const timed = cues[0]?.time !== undefined
  const active = timed ? index : pageIndex
  const cue = cues[active]
  const anchor = useRef({ position, at: performance.now() })
  const words = useMemo(() => {
    if (!cue || cue.time === undefined) return []
    return pieces(cue, cues[active + 1]?.time ?? Math.min(duration, cue.time + 5))
  }, [cue, active, cues, duration])

  useEffect(() => {
    anchor.current = { position, at: performance.now() }
  }, [position, playing, cues])

  useEffect(() => {
    if (!timed) return
    let id = 0
    let last = 0
    const animate = (now: number) => {
      if (playing) id = requestAnimationFrame(animate)
      if (last && now - last < 32) return
      last = now
      const { position: base, at } = anchor.current
      // A buffering player must not keep highlighting an entire verse.
      const time = base + (playing ? Math.max(0, Math.min((now - at) / 1000, 0.55)) : 0)
      let low = 0, high = cues.length
      while (low < high) {
        const mid = (low + high) >> 1
        if ((cues[mid].time ?? Infinity) <= time) low = mid + 1
        else high = mid
      }
      if (low - 1 !== active) {
        setIndex(low - 1)
        return
      }
      const spans = line.current?.querySelectorAll<HTMLElement>('[data-syllable]')
      spans?.forEach((el, i) => {
        const word = words[i]
        if (!word) return
        const amount = Math.min(1, Math.max(0, (time - word.time) / Math.max(.025, word.end - word.time)))
        const fill = (amount * 100).toFixed(1) + '%'
        if (el.style.getPropertyValue('--fill') !== fill) el.style.setProperty('--fill', fill)
      })
    }
    animate(performance.now())
    return () => cancelAnimationFrame(id)
  }, [active, playing, cues, timed, words, position])

  useEffect(() => {
    const box = scroller.current
    if (!box) return
    let timer: number | undefined
    const browse = () => {
      manual.current = true
      box.classList.add('is-user-scrolling')
      window.clearTimeout(timer)
      timer = window.setTimeout(() => {
        manual.current = false
        box.classList.remove('is-user-scrolling')
        setFollow(n => n + 1)
      }, 2200)
    }
    box.addEventListener('wheel', browse, { passive: true })
    return () => { box.removeEventListener('wheel', browse); window.clearTimeout(timer) }
  }, [cues.length > 0])

  useEffect(() => {
    const box = scroller.current
    const row = line.current
    if (!box || manual.current) return
    const center = () => {
      if (manual.current) return
      const half = box.clientHeight / 2
      box.style.paddingBlock = half + 'px'
      const top = row ? row.offsetTop + row.offsetHeight / 2 - half : 0
      box.scrollTo({ top: Math.max(0, top), behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth' })
    }
    const observer = new ResizeObserver(center)
    observer.observe(box)
    center()
    return () => observer.disconnect()
  }, [active, cues, follow])

  if (!cues.length) return (
    <div data-tour="tour-theater-lyrics" className={`flex h-32 items-center text-base font-medium ${darkMode ? 'opacity-55' : 'text-neutral-700'}`}>
      {t(lang, '这首歌暂时没有同步歌词', 'Synced lyrics are unavailable for this track')}
    </div>
  )

  return (
    <div className="min-w-0">
      <div ref={scroller} data-tour="tour-theater-lyrics" data-testid="lyric-scroll"
        style={{ maskImage: 'linear-gradient(transparent, black 19%, black 81%, transparent)' }}
        className={`lyrics-scroll relative overflow-y-auto overscroll-contain ${compact ? 'h-[202px]' : 'h-[clamp(230px,34vh,370px)]'}`}>
        {cues.map((item, i) => {
          const live = i === active
          return (
            <button type="button" key={i} ref={live ? line : undefined}
              aria-current={live || undefined} disabled={item.time === undefined}
              title={item.time !== undefined ? timestamp(item.time) : undefined}
              onClick={() => { if (item.time !== undefined) { manual.current = false; onSeek(item.time) } }}
              className={`block w-full origin-left rounded-xl py-2.5 text-left font-bold leading-[1.35] tracking-tight transition-[opacity,transform] duration-300 focus-visible:outline-current ${compact ? 'text-[20px]' : 'text-[clamp(22px,2.15vw,32px)]'} ${
                live
                  ? darkMode
                    ? 'opacity-100'
                    : 'opacity-100 text-neutral-950 [text-shadow:0_1px_10px_rgba(255,255,255,0.65)]'
                  : darkMode
                    ? 'scale-[.94] opacity-40 hover:opacity-80'
                    : 'scale-[.94] text-neutral-800/60 hover:text-neutral-950'
              } ${timed ? 'cursor-pointer' : 'cursor-default'}`}>
              {live && words.length ? <span className="whitespace-pre-wrap">{words.map((word, k) => (
                <span key={k} data-syllable={k} style={{
                  backgroundImage: 'linear-gradient(to right, currentColor var(--fill, 0%), color-mix(in srgb, currentColor 45%, transparent) var(--fill, 0%))',
                  WebkitBackgroundClip: 'text', backgroundClip: 'text', WebkitTextFillColor: 'transparent',
                }}>{word.text}</span>
              ))}</span> : item.text}
            </button>
          )
        })}
      </div>
      <div className={`mt-2 flex items-center gap-2 text-xs font-medium ${darkMode ? 'opacity-60' : 'text-neutral-700'}`}>
        <span aria-hidden className="inline-block size-1.5 rounded-full bg-current" />
        {!timed ? t(lang, '音源提供的歌词', 'Lyrics from source')
          : (cue ?? cues[0]).words?.length
            ? t(lang, '逐字同步 · 点歌词跳转', 'Word sync · Select a line to seek')
            : t(lang, '逐字时间为估算 · 点歌词跳转', 'Estimated word timing · Select a line to seek')}
      </div>
    </div>
  )
})
