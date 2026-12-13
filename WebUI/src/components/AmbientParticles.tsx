import { memo, useEffect, useRef } from 'react'

export type ParticleStyle = 'off' | 'starlight' | 'sakura' | 'prism' | 'aurora' | 'sparks'

type AmbientParticlesProps = {
  style: ParticleStyle
  density: number // 10 - 100
  speed: number // 0.3 - 2.2
  playing: boolean
  audioReactive: boolean
  accentHex: string
  darkMode: boolean
}

type Particle = {
  x: number
  y: number
  vx: number
  vy: number
  size: number
  alpha: number
  phase: number
  rot: number
  vrot: number
  colorIdx: number
}

function hexToRgb(hex: string): [number, number, number] {
  const clean = hex.replace('#', '')
  const full = clean.length === 3 ? clean.split('').map((c) => c + c).join('') : clean
  const n = parseInt(full, 16)
  if (Number.isNaN(n)) return [124, 58, 237]
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255]
}

export const AmbientParticles = memo(function AmbientParticles({
  style,
  density,
  speed,
  playing,
  audioReactive,
  accentHex,
  darkMode,
}: AmbientParticlesProps) {
  const canvasRef = useRef<HTMLCanvasElement | null>(null)
  const playingRef = useRef(playing)
  const reactiveRef = useRef(audioReactive)
  const speedRef = useRef(speed)

  playingRef.current = playing
  reactiveRef.current = audioReactive
  speedRef.current = speed

  useEffect(() => {
    if (style === 'off') return
    const canvas = canvasRef.current
    if (!canvas) return
    const ctx = canvas.getContext('2d', { alpha: true })
    if (!ctx) return

    let width = window.innerWidth
    let height = window.innerHeight
    // 1x backing store cuts pixel fill by 4x on Retina displays; soft ambient
    // particles look identical while dramatically reducing backdrop-blur invalidation cost.
    const dpr = 1

    const resize = () => {
      width = window.innerWidth
      height = window.innerHeight
      canvas.width = Math.floor(width * dpr)
      canvas.height = Math.floor(height * dpr)
      canvas.style.width = `${width}px`
      canvas.style.height = `${height}px`
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0)
    }
    resize()
    window.addEventListener('resize', resize)

    const [ar, ag, ab] = hexToRgb(accentHex)
    const palettes: Record<Exclude<ParticleStyle, 'off'>, [number, number, number][]> = {
      starlight: [
        [255, 255, 255],
        [ar, ag, ab],
        [125, 211, 252],
        [196, 181, 253],
      ],
      sakura: [
        [255, 182, 217],
        [251, 113, 133],
        [244, 114, 182],
        [255, 228, 240],
      ],
      prism: [
        [56, 189, 248],
        [167, 139, 250],
        [244, 114, 182],
        [ar, ag, ab],
      ],
      aurora: [
        [ar, ag, ab],
        [56, 189, 248],
        [52, 211, 153],
        [168, 85, 247],
      ],
      sparks: [
        [56, 189, 248],
        [ar, ag, ab],
        [244, 114, 182],
        [250, 204, 21],
      ],
    }

    const palette = palettes[style]
    const baseCount =
      style === 'aurora'
        ? 8
        : style === 'sakura'
          ? 18
          : style === 'prism'
            ? 20
            : style === 'sparks'
              ? 24
              : 26
    const count = Math.max(6, Math.round((density / 100) * baseCount))

    // Pre-render radial glow sprites once per palette color so the draw loop
    // never allocates CanvasGradient objects per frame.
    const glowSprites: HTMLCanvasElement[] =
      style === 'starlight' || style === 'aurora'
        ? palette.map(([r, g, b]) => {
            const sprSize = style === 'aurora' ? 128 : 48
            const off = document.createElement('canvas')
            off.width = sprSize
            off.height = sprSize
            const octx = off.getContext('2d')
            if (octx) {
              const half = sprSize / 2
              const grad = octx.createRadialGradient(half, half, 0, half, half, half)
              if (style === 'starlight') {
                grad.addColorStop(0, `rgba(${r},${g},${b},1)`)
                grad.addColorStop(0.4, `rgba(${r},${g},${b},0.35)`)
                grad.addColorStop(1, `rgba(${r},${g},${b},0)`)
              } else {
                grad.addColorStop(0, `rgba(${r},${g},${b},0.24)`)
                grad.addColorStop(0.55, `rgba(${r},${g},${b},0.08)`)
                grad.addColorStop(1, `rgba(${r},${g},${b},0)`)
              }
              octx.fillStyle = grad
              octx.fillRect(0, 0, sprSize, sprSize)
            }
            return off
          })
        : []

    const spawn = (randomY = true): Particle => {
      const x = Math.random() * width
      const y = randomY ? Math.random() * height : style === 'sakura' ? -20 : height + 20
      let vx = (Math.random() - 0.5) * 0.35
      let vy = -0.25 - Math.random() * 0.45
      let size = 1.4 + Math.random() * 2.4

      if (style === 'sakura') {
        vx = -0.35 - Math.random() * 0.55
        vy = 0.45 + Math.random() * 0.75
        size = 5 + Math.random() * 6
      } else if (style === 'prism') {
        vx = (Math.random() - 0.5) * 0.45
        vy = -0.3 - Math.random() * 0.55
        size = 4 + Math.random() * 6.5
      } else if (style === 'aurora') {
        vx = (Math.random() - 0.5) * 0.25
        vy = (Math.random() - 0.5) * 0.22
        size = 36 + Math.random() * 72
      } else if (style === 'sparks') {
        vx = (Math.random() - 0.5) * 1.15
        vy = -0.7 - Math.random() * 1.2
        size = 1.6 + Math.random() * 2.4
      }

      return {
        x,
        y,
        vx,
        vy,
        size,
        alpha: 0.28 + Math.random() * 0.62,
        phase: Math.random() * Math.PI * 2,
        rot: Math.random() * Math.PI * 2,
        vrot: (Math.random() - 0.5) * 0.03,
        colorIdx: Math.floor(Math.random() * palette.length),
      }
    }

    const particles: Particle[] = Array.from({ length: count }, () => spawn(true))
    let rafId = 0
    let lastDraw = 0
    let lastTs = performance.now()
    let time = 0
    // Cap ambient background animation at ~24fps to avoid re-blurring glass layers 60 times/sec
    const FRAME_INTERVAL_MS = 42

    const draw = (now: number) => {
      rafId = requestAnimationFrame(draw)
      if (document.hidden) {
        lastTs = now
        return
      }
      if (now - lastDraw < FRAME_INTERVAL_MS) return
      lastDraw = now

      const dt = Math.min(0.08, (now - lastTs) / 1000)
      lastTs = now
      const boost = playingRef.current && reactiveRef.current ? 1.35 : 1.0
      const spd = speedRef.current * boost
      time += dt * spd

      ctx.clearRect(0, 0, width, height)
      const alphaScale = darkMode ? 1.0 : 0.68

      for (let i = 0; i < particles.length; i++) {
        const p = particles[i]
        const sway =
          style === 'sakura'
            ? Math.sin(time * 1.6 + p.phase) * 0.55
            : style === 'starlight'
              ? Math.sin(time * 0.8 + p.phase) * 0.16
              : Math.cos(time * 1.2 + p.phase) * 0.22

        p.x += (p.vx + sway) * spd * dt * 60
        p.y += p.vy * spd * dt * 60
        p.rot += p.vrot * spd * dt * 60

        const pad = p.size + 40
        if (p.x < -pad) p.x = width + pad
        if (p.x > width + pad) p.x = -pad
        if (p.y < -pad) p.y = height + pad
        if (p.y > height + pad) p.y = -pad

        const [r, g, b] = palette[p.colorIdx]
        const pulse = 0.55 + 0.45 * Math.sin(time * 2.2 + p.phase)
        const a = Math.min(0.92, p.alpha * pulse * alphaScale * (boost > 1 ? 1.15 : 1.0))

        if (style === 'starlight') {
          const radius = p.size * 3.4
          const sprite = glowSprites[p.colorIdx]
          if (sprite) {
            ctx.globalAlpha = a
            ctx.drawImage(sprite, p.x - radius, p.y - radius, radius * 2, radius * 2)
          }
        } else if (style === 'aurora') {
          const sprite = glowSprites[p.colorIdx]
          if (sprite) {
            ctx.globalAlpha = a
            ctx.drawImage(sprite, p.x - p.size, p.y - p.size, p.size * 2, p.size * 2)
          }
        } else if (style === 'sakura') {
          ctx.save()
          ctx.translate(p.x, p.y)
          ctx.rotate(p.rot)
          ctx.fillStyle = `rgba(${r},${g},${b},${a * 0.78})`
          ctx.beginPath()
          ctx.moveTo(0, -p.size)
          ctx.bezierCurveTo(p.size * 0.85, -p.size * 0.6, p.size * 0.85, p.size * 0.6, 0, p.size)
          ctx.bezierCurveTo(-p.size * 0.85, p.size * 0.6, -p.size * 0.85, -p.size * 0.6, 0, -p.size)
          ctx.fill()
          ctx.restore()
        } else if (style === 'prism') {
          ctx.save()
          ctx.translate(p.x, p.y)
          ctx.rotate(p.rot)
          ctx.fillStyle = `rgba(${r},${g},${b},${a * 0.52})`
          ctx.strokeStyle = `rgba(255,255,255,${a * 0.65})`
          ctx.lineWidth = 0.8
          ctx.beginPath()
          ctx.moveTo(0, -p.size)
          ctx.lineTo(p.size * 0.62, 0)
          ctx.lineTo(0, p.size)
          ctx.lineTo(-p.size * 0.62, 0)
          ctx.closePath()
          ctx.fill()
          ctx.stroke()
          ctx.restore()
        } else if (style === 'sparks') {
          ctx.strokeStyle = `rgba(${r},${g},${b},${a * 0.55})`
          ctx.lineWidth = p.size * 0.7
          ctx.lineCap = 'round'
          ctx.beginPath()
          ctx.moveTo(p.x, p.y)
          ctx.lineTo(p.x - p.vx * 5.5, p.y - p.vy * 5.5)
          ctx.stroke()
          ctx.fillStyle = `rgba(255,255,255,${a * 0.9})`
          ctx.beginPath()
          ctx.arc(p.x, p.y, p.size * 0.8, 0, Math.PI * 2)
          ctx.fill()
        }
      }
      if (style === 'starlight' || style === 'aurora') {
        ctx.globalAlpha = 1
      }
    }

    rafId = requestAnimationFrame(draw)
    return () => {
      cancelAnimationFrame(rafId)
      window.removeEventListener('resize', resize)
    }
  }, [style, density, accentHex, darkMode])

  if (style === 'off') return null

  return (
    <canvas
      ref={canvasRef}
      aria-hidden
      className="pointer-events-none fixed inset-0 z-[1] h-full w-full"
    />
  )
})
