import { useEffect, useRef } from 'react'
import type { AppLanguage } from '@/lib/i18n'
import type { SoundLabFXConfig } from '@/lib/nativeBridge'
import { infinityDefaults, infinityOrbit } from '@/lib/spatialOrbit'
import { sampleLiveSpectrum } from '@/lib/audioSpectrum'
import { Switch } from './liquid-glass/controls/Switch'
import { RangeSlider } from './liquid-glass/controls/RangeSlider'
import { GlassButton, GlassButtonGroupItem } from './liquid-glass'
import './pulse-infinity.css'

type LaunchProps = { active: boolean; onClick: () => void }
type Props = {
  lang: AppLanguage
  fx: SoundLabFXConfig
  playing: boolean
  onChange: (patch: Partial<SoundLabFXConfig>, live?: boolean) => void
  onClose: () => void
}

function Mark() {
  return (
    <svg viewBox="0 0 32 22" width="23" height="18" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
      <path d="M16 11c-2.6-3.9-5.1-6.2-8.2-6.2a6.2 6.2 0 1 0 0 12.4c3.1 0 5.6-2.3 8.2-6.2 2.6-3.9 5.1-6.2 8.2-6.2a6.2 6.2 0 1 1 0 12.4c-3.1 0-5.6-2.3-8.2-6.2Z" />
    </svg>
  )
}

export function InfinityButton({ active, onClick }: LaunchProps) {
  return (
    <GlassButtonGroupItem aria-label="Pulse Infinity" title="Pulse Infinity" aria-haspopup="dialog" aria-pressed={active}
      onClick={onClick} className="pulse-entry !w-9 !px-1" data-active={active}>
      <Mark />
    </GlassButtonGroupItem>
  )
}

export function InfinityLaunch({ lang, active, onClick, fx, playing }: LaunchProps & Pick<Props, 'lang' | 'fx' | 'playing'>) {
  return (
    <GlassButton size="xl" pull={false} className="pulse-launch rounded-[21px] !h-auto !px-4 !justify-start" material="tinted" aria-haspopup="dialog" onClick={onClick}>
      <span className="flex items-center gap-2 text-left">
        <Wave fx={fx} playing={playing}/>
        <span>
          <b className="block text-[17px] tracking-tight">Pulse Infinity</b>
          <span className="text-xs font-medium text-white/80">{lang === 'zh' ? '空间震波' : 'Spatial pulse'}{active && (lang === 'zh' ? ' · 已开启' : ' · On')}</span>
        </span>
        <svg width="16" height="16" fill="none" stroke="currentColor" strokeWidth="1.8" aria-hidden="true"><path d="m6 3 5 5-5 5"/></svg>
      </span>
    </GlassButton>
  )
}

// Plump, rounded Bernoulli-style infinity ribbon with continuous liquid-light flow.
// Keeps all animation in a self-contained Canvas 2D loop outside React renders.
function Wave({ fx, playing }: Pick<Props, 'fx' | 'playing'>) {
  const canvas = useRef<HTMLCanvasElement>(null)
  const phase = useRef(0)
  const energyRef = useRef(0.45)
  const { infinityPeriod, infinityStrength, infinityPulse, surroundMode } = fx
  const active = surroundMode === 'infinity'
  const moving = playing && active
  useEffect(() => {
    const el = canvas.current!
    const ctx = el.getContext('2d')
    if (!ctx) return
    const reduced = matchMedia('(prefers-reduced-motion: reduce)')
    const scale = Math.min(2, window.devicePixelRatio || 1)
    el.width = 440 * scale
    el.height = 192 * scale
    ctx.setTransform(scale, 0, 0, scale, 220 * scale, 96 * scale)
    ctx.lineCap = 'round'
    ctx.lineJoin = 'round'

    const tau = Math.PI * 2
    let frame = 0
    let last = performance.now()

    // Smooth generalized Bernoulli lemniscate: lush circular outer lobes, zero flat sides or corners.
    const sample = (t: number, w: number, h: number): [number, number] => {
      const s = Math.sin(t)
      const c = Math.cos(t)
      const denom = 1 + 0.66 * c * c
      return [(w * s) / denom, (h * s * c) / denom]
    }

    const buildRibbon = (from: number, to: number, steps: number, w: number, h: number) => {
      const path = new Path2D()
      for (let i = 0; i <= steps; i++) {
        const t = from + ((to - from) * i) / steps
        const [x, y] = sample(t, w, h)
        if (i === 0) path.moveTo(x, y)
        else path.lineTo(x, y)
      }
      return path
    }

    function draw(time: number) {
      if (!ctx) return
      const dt = Math.min(time - last, 64)
      last = time
      const animate = !reduced.matches

      // Smoothly ramp visual energy between preview (ambient), active-paused, and active-playing.
      const targetEnergy = moving ? 1.0 : active ? 0.64 : 0.42
      energyRef.current += (targetEnergy - energyRef.current) * Math.min(1, dt * 0.008)
      const energy = energyRef.current

      // Always glide smoothly so the infinity loop feels endlessly alive ("无限").
      const speedScale = moving ? 1.0 : active ? 0.46 : 0.30
      if (animate) {
        phase.current = (phase.current + (dt * tau * speedScale) / (infinityPeriod * 1000)) % tau
      }

      const { theta } = infinityOrbit(phase.current)
      const beat = moving ? sampleLiveSpectrum(true).beatPulse : 0
      const breath = animate ? Math.sin(time * 0.0021) : 0
      const pulse = infinityPulse * (moving ? Math.sin(theta) ** 14 + beat * 0.55 : 0.16 + 0.08 * breath)

      const width = 138 + 15 * infinityStrength + breath * 1.8
      const height = 148 + 12 * pulse + breath * 2.4
      const thickness = 16.5 + 4.5 * pulse

      ctx.clearRect(-220, -96, 440, 192)

      // Flowing aurora gradient that gently breathes and shifts along the ribbon.
      const shift = animate ? Math.sin(phase.current) * 26 : 0
      const tilt = animate ? Math.cos(phase.current * 0.5) * 28 : 0
      const gradient = ctx.createLinearGradient(-165 + shift, -tilt, 165 + shift, tilt)
      gradient.addColorStop(0, '#36e6ff')
      gradient.addColorStop(0.26, '#4c8dff')
      gradient.addColorStop(0.52, '#9e7bff')
      gradient.addColorStop(0.78, '#c66dff')
      gradient.addColorStop(1, '#ff8ee8')

      const loop = buildRibbon(0, tau, 220, width, height)
      loop.closePath()
      const bridge = buildRibbon(-0.34, 0.34, 48, width, height)

      const stroke = (path: Path2D, color: string | CanvasGradient, size: number, alpha: number) => {
        ctx.globalAlpha = alpha
        ctx.lineWidth = size
        ctx.strokeStyle = color
        ctx.stroke(path)
      }

      // Soft ambient outer aura
      stroke(loop, gradient, thickness + 18, 0.09 + 0.05 * energy)
      stroke(loop, gradient, thickness + 8, 0.17 + 0.07 * energy)

      // Render base loop first, then float the upper crossing bridge with a soft 3D shadow (no harsh black bars)
      for (const strand of [loop, bridge]) {
        if (strand === bridge) {
          ctx.save()
          ctx.shadowColor = 'rgba(5, 9, 28, 0.88)'
          ctx.shadowBlur = 14
          stroke(strand, gradient, thickness, 0.98)
          ctx.restore()
        } else {
          stroke(strand, gradient, thickness, 0.96)
        }
        // Soft glossy glass rim & inner translucent depth
        stroke(strand, '#ffffff', thickness - 1.5, 0.32)
        stroke(strand, gradient, thickness - 3.6, 0.96)
        stroke(strand, '#161d56', thickness * 0.50, 0.28)
        stroke(strand, gradient, thickness * 0.36, 0.72)
        stroke(strand, '#ffffff', 1.6, 0.48 + 0.14 * energy)
      }

      // Twin endless luminous energy comets racing smoothly along the ∞ path
      if (animate) {
        ctx.save()
        ctx.globalCompositeOperation = 'lighter'
        const comets: Array<{ head: number; tailLen: number; tint: string; glow: string; boost: number }> = [
          { head: theta, tailLen: 0.95 + 0.35 * energy, tint: '#ffffff', glow: '#6be8ff', boost: 1.0 },
          { head: (theta + Math.PI) % tau, tailLen: 0.78 + 0.28 * energy, tint: '#f6d8ff', glow: '#c87cff', boost: 0.78 },
        ]
        for (const comet of comets) {
          const segments = 20
          for (let i = 0; i < segments; i++) {
            const u0 = i / segments
            const u1 = (i + 1) / segments
            const t0 = comet.head - comet.tailLen * (1 - u0)
            const t1 = comet.head - comet.tailLen * (1 - u1)
            const [x0, y0] = sample(t0, width, height)
            const [x1, y1] = sample(t1, width, height)
            const taper = u1 * u1
            ctx.beginPath()
            ctx.moveTo(x0, y0)
            ctx.lineTo(x1, y1)
            ctx.strokeStyle = comet.glow
            ctx.globalAlpha = taper * (0.30 + 0.28 * energy) * comet.boost
            ctx.lineWidth = (thickness * 0.65) * (0.25 + 0.75 * u1)
            ctx.stroke()

            ctx.strokeStyle = comet.tint
            ctx.globalAlpha = taper * (0.42 + 0.38 * energy) * comet.boost
            ctx.lineWidth = Math.max(1.2, 4.2 * taper)
            ctx.stroke()
          }

          // Glowing orb at comet head
          const [hx, hy] = sample(comet.head, width, height)
          const r = (18 + pulse * 10 + 6 * energy) * comet.boost
          const halo = ctx.createRadialGradient(hx, hy, 0, hx, hy, r)
          halo.addColorStop(0, `rgba(255, 255, 255, ${(0.88 * comet.boost * (0.55 + 0.45 * energy)).toFixed(3)})`)
          halo.addColorStop(0.28, comet.boost > 0.9 ? 'rgba(130, 232, 255, 0.56)' : 'rgba(220, 152, 255, 0.44)')
          halo.addColorStop(1, 'rgba(98, 137, 255, 0)')
          ctx.globalAlpha = 1
          ctx.fillStyle = halo
          ctx.beginPath()
          ctx.arc(hx, hy, r, 0, tau)
          ctx.fill()
        }

        // Beat-reactive harmonic ripple ring around the primary sound-source orb
        if (moving && (beat > 0.08 || pulse > 0.25)) {
          const [px, py] = sample(theta, width, height)
          const ringR = 10 + ((time * 0.045) % 24)
          const ringAlpha = Math.max(0, 1 - (ringR - 10) / 24) * (0.34 + beat * 0.35)
          ctx.beginPath()
          ctx.arc(px, py, ringR, 0, tau)
          ctx.strokeStyle = '#9ceeff'
          ctx.lineWidth = 1.4
          ctx.globalAlpha = ringAlpha
          ctx.stroke()
        }
        ctx.restore()
      }

      ctx.globalAlpha = 1
      if (animate) frame = requestAnimationFrame(draw)
    }

    function restart() {
      cancelAnimationFrame(frame)
      last = performance.now()
      draw(last)
    }
    restart()
    reduced.addEventListener('change', restart)
    return () => { cancelAnimationFrame(frame); reduced.removeEventListener('change', restart) }
  }, [active, moving, infinityPeriod, infinityPulse, infinityStrength, surroundMode])
  return <canvas ref={canvas} aria-hidden="true" />
}

const controls = [
  ['infinityStrength', '空间强度', 'Spatial depth', 0, 100, 1],
  ['infinityPulse', '低频震波', 'Bass pulse', 0, 100, 1],
  ['infinityPeriod', '环绕周期', 'Orbit time', 4, 16, 0.1],
] as const

export function PulseInfinity({ lang, fx, onClose, onChange, playing }: Props) {
  const dialog = useRef<HTMLDialogElement>(null)
  const zh = lang === 'zh'
  const active = fx.surroundMode === 'infinity'
  const previous = active ? fx.infinityReturnMode : fx.surroundMode
  const restore = previous === 'off' ? (zh ? '原有调音' : 'Original mix')
    : previous === 'manual' ? '3D' : previous === '360' ? '360°' : previous.toUpperCase()
  useEffect(() => {
    const el = dialog.current!
    el.showModal()
    el.querySelector<HTMLElement>('#pulse-title')?.focus({ preventScroll: true })
    return () => el.close()
  }, [])
  return (
    <dialog className="pulse-infinity" ref={dialog} aria-labelledby="pulse-title" data-active={active}
      onCancel={onClose} onClick={e => { if (e.target === e.currentTarget) onClose() }}
      onKeyDown={e => e.stopPropagation()}>
      <div className="pulse-body dark">
        <header>
          <h2 id="pulse-title" tabIndex={-1}>Pulse Infinity</h2><span>ULTRA</span>
          <button className="pulse-close" aria-label={zh ? '关闭面板' : 'Close panel'} type="button" onClick={onClose}>
            <svg width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" aria-hidden="true"><path d="M3 3l10 10M13 3 3 13"/></svg>
          </button>
        </header>
        <Wave fx={fx} playing={playing} />
        <div className="pulse-power">
          <Switch theme="dark" size="lg" color="#648aff" labelSide="left" checked={active}
            label={zh ? '空间震波' : 'Spatial pulse'}
            description={active ? (zh ? '关闭后恢复 ' + restore : 'Switch off to restore ' + restore)
              : (zh ? '双耳环绕，低频随声场靠近而增强' : 'Binaural motion with a rising bass pulse')}
            onChange={enabled => onChange(enabled && fx.surroundMode !== 'infinity'
              ? { surroundMode: 'infinity', infinityReturnMode: fx.surroundMode }
              : { surroundMode: fx.infinityReturnMode })} />
        </div>
        {controls.map(([key, cn, en, min, max, step]) => {
          const period = key === 'infinityPeriod'
          const value = period ? fx[key] : Math.round(fx[key] * 100)
          const label = zh ? cn : en
          const display = period ? value.toFixed(1) + (zh ? ' 秒' : ' s') : value + '%'
          return (
            <div key={key} className="pulse-slider" onPointerUp={() => onChange({})} onPointerCancel={() => onChange({})}>
              <RangeSlider theme="dark" label={label} startIcon="none" endIcon="none" size="md"
                color={period ? '#ae89ff' : key === 'infinityPulse' ? '#788fff' : '#53cdff'}
                restFrost={0.64} min={min} max={max} step={step} value={value} showValue={false}
                onChange={v => onChange({ [key]: v / (period ? 1 : 100) })} />
              <output>{display}</output>
            </div>
          )
        })}
        <footer>
          <svg width="16" height="16" viewBox="0 0 20 20" strokeWidth="1.6" stroke="currentColor" fill="none" aria-hidden="true">
            <path d="M2 14v-4a8 8 0 1 1 16 0v4M2 12h4v5H4a2 2 0 0 1-2-2Zm16 0h-4v5h2a2 2 0 0 0 2-2Z" />
          </svg>
          {zh ? '戴上耳机，感受环绕和远近变化' : 'Use headphones for the full effect'}
          <GlassButton size="sm" onClick={() => onChange(infinityDefaults)}>{zh ? '恢复默认' : 'Reset'}</GlassButton>
        </footer>
      </div>
    </dialog>
  )
}
