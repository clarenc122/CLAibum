import { memo, useEffect, useId, useRef } from 'react'

import {
  createSeasonalSceneState,
  renderSpringFlora,
  renderWinterScene,
} from '@/components/SeasonalSceneDraw'
import {
  DEFAULT_WINTER_ELEMENTS,
  type SeasonalEditionId,
  type SeasonalSceneDensity,
  type WinterSceneElements,
} from '@/lib/seasonal'

type SeasonalOverlayProps = {
  edition: SeasonalEditionId
  density: number // 10 - 100
  speed: number // 0.3 - 2.2
  accumulation: number // 0 - 100
  sceneEnabled?: boolean
  sceneDensity?: SeasonalSceneDensity
  winterElements?: WinterSceneElements
  darkMode: boolean
  previewSecondsLeft?: number | null
  lang?: 'zh' | 'en'
}

type RGB = [number, number, number]

// Deterministic pseudo-random helper so resting petals/sparkles stay rock-steady across frames
function seeded(n: number): number {
  const x = Math.sin(n * 127.1 + 311.7) * 43758.5453123
  return x - Math.floor(x)
}

function createSnowPuffSprite(darkMode: boolean): HTMLCanvasElement {
  const size = 64
  const c = document.createElement('canvas')
  c.width = size
  c.height = size
  const ctx = c.getContext('2d')!
  const half = size / 2

  if (!darkMode) {
    // Crisp glacial sky-blue contrast halo + soft shadow so pure white snow reads unmistakably in Day Mode
    const halo = ctx.createRadialGradient(half, half, 3, half, half, half)
    halo.addColorStop(0, 'rgba(59, 130, 246, 0.52)')
    halo.addColorStop(0.45, 'rgba(37, 99, 235, 0.34)')
    halo.addColorStop(0.76, 'rgba(96, 165, 250, 0.14)')
    halo.addColorStop(1, 'rgba(96, 165, 250, 0)')
    ctx.fillStyle = halo
    ctx.fillRect(0, 0, size, size)
  }

  const g = ctx.createRadialGradient(half, half, 0, half, half, half * (darkMode ? 0.85 : 0.72))
  g.addColorStop(0, 'rgba(255, 255, 255, 1)')
  g.addColorStop(0.42, darkMode ? 'rgba(246, 251, 255, 0.92)' : 'rgba(255, 255, 255, 0.98)')
  g.addColorStop(0.72, darkMode ? 'rgba(219, 234, 254, 0.32)' : 'rgba(191, 219, 254, 0.58)')
  g.addColorStop(1, 'rgba(219, 234, 254, 0)')
  ctx.fillStyle = g
  ctx.fillRect(0, 0, size, size)
  return c
}

function createCrystalFlakeSprite(darkMode: boolean): HTMLCanvasElement {
  const size = 96
  const c = document.createElement('canvas')
  c.width = size
  c.height = size
  const ctx = c.getContext('2d')!
  const half = size / 2

  // Soft ambient frost glow (deeper glacial sapphire halo in Day Mode for crisp crystal silhouette)
  const glow = ctx.createRadialGradient(half, half, 2, half, half, half * 0.90)
  glow.addColorStop(0, darkMode ? 'rgba(232, 244, 255, 0.55)' : 'rgba(59, 130, 246, 0.42)')
  glow.addColorStop(0.55, darkMode ? 'rgba(191, 219, 254, 0.14)' : 'rgba(96, 165, 250, 0.22)')
  glow.addColorStop(1, 'rgba(191, 219, 254, 0)')
  ctx.fillStyle = glow
  ctx.fillRect(0, 0, size, size)

  ctx.save()
  ctx.translate(half, half)
  ctx.strokeStyle = darkMode ? 'rgba(255, 255, 255, 0.95)' : 'rgba(255, 255, 255, 1.0)'
  ctx.shadowColor = darkMode ? 'rgba(186, 230, 253, 0.7)' : 'rgba(29, 78, 216, 0.72)'
  ctx.shadowBlur = darkMode ? 5 : 6
  ctx.lineCap = 'round'

  const armLen = 30
  for (let i = 0; i < 6; i++) {
    ctx.save()
    ctx.rotate((i * Math.PI) / 3)

    // Primary crystal spine
    ctx.lineWidth = 2.4
    ctx.beginPath()
    ctx.moveTo(0, 0)
    ctx.lineTo(0, -armLen)
    ctx.stroke()

    // Two pairs of delicate dendritic side branches
    ctx.lineWidth = 1.7
    for (const [dist, len] of [
      [13, 8.5],
      [22, 6.2],
    ] as const) {
      ctx.beginPath()
      ctx.moveTo(0, -dist)
      ctx.lineTo(-len * 0.72, -dist - len * 0.68)
      ctx.moveTo(0, -dist)
      ctx.lineTo(len * 0.72, -dist - len * 0.68)
      ctx.stroke()
    }
    ctx.restore()
  }

  // Central crystalline hexagon glint
  ctx.fillStyle = '#ffffff'
  ctx.beginPath()
  ctx.arc(0, 0, 3.2, 0, Math.PI * 2)
  ctx.fill()
  ctx.restore()
  return c
}

function createSpringPetalSprite(rgb: RGB, softFocus: boolean, darkMode: boolean): HTMLCanvasElement {
  const size = 96
  const c = document.createElement('canvas')
  c.width = size
  c.height = size
  const ctx = c.getContext('2d')!
  const [r, g, b] = rgb

  ctx.save()
  ctx.translate(size / 2, size / 2)
  if (softFocus) {
    ctx.filter = 'blur(2.6px)'
  }

  const grad = ctx.createLinearGradient(0, -34, 0, 32)
  grad.addColorStop(0, `rgba(${Math.min(255, r + 24)}, ${Math.min(255, g + 18)}, ${Math.min(255, b + 16)}, 0.96)`)
  grad.addColorStop(0.55, `rgba(${r}, ${g}, ${b}, 0.90)`)
  grad.addColorStop(1, `rgba(${Math.max(0, r - 18)}, ${Math.max(0, g - 34)}, ${Math.max(0, b - 18)}, 0.82)`)

  ctx.shadowColor = darkMode ? `rgba(${r}, ${g}, ${b}, 0.35)` : 'rgba(190, 92, 134, 0.24)'
  ctx.shadowBlur = softFocus ? 6 : 4
  ctx.fillStyle = grad

  // Authentic notched Kyoto sakura petal silhouette
  ctx.beginPath()
  ctx.moveTo(0, 31)
  ctx.bezierCurveTo(-24, 17, -28, -14, -12, -31)
  ctx.bezierCurveTo(-6, -34, -2.2, -26, 0, -21)
  ctx.bezierCurveTo(2.2, -26, 6, -34, 12, -31)
  ctx.bezierCurveTo(28, -14, 24, 17, 0, 31)
  ctx.closePath()
  ctx.fill()

  // Delicate center vein & soft backlit edge
  if (!softFocus) {
    ctx.shadowBlur = 0
    ctx.strokeStyle = 'rgba(255, 255, 255, 0.56)'
    ctx.lineWidth = 1.2
    ctx.beginPath()
    ctx.moveTo(0, 25)
    ctx.quadraticCurveTo(1.2, 2, 0, -17)
    ctx.stroke()

    ctx.strokeStyle = darkMode ? 'rgba(255, 240, 246, 0.38)' : 'rgba(255, 255, 255, 0.65)'
    ctx.lineWidth = 1.0
    ctx.stroke()
  }

  ctx.restore()
  return c
}

type SnowFlake = {
  x: number
  y: number
  z: number // 0.25 far -> 1.0 near bokeh
  size: number
  vy: number
  vx: number
  swayFreq: number
  swayAmp: number
  phase: number
  rot: number
  rotSpeed: number
  crystal: boolean
  alpha: number
}

type SpringPetal = {
  x: number
  y: number
  z: number
  size: number
  vy: number
  vx: number
  roll: number
  rollSpeed: number
  pitch: number
  pitchSpeed: number
  yaw: number
  yawSpeed: number
  swayPhase: number
  variant: number
  alpha: number
}

type LandingSpark = {
  x: number
  y: number
  vx: number
  vy: number
  life: number
  maxLife: number
  size: number
}

type RestingPetal = {
  u: number // 0..1 along width
  yOffset: number
  size: number
  rot: number
  variant: number
  alpha: number
  squash: number
}

/**
 * Full-app foreground holiday overlay (pointer-events-none).
 * Renders Retina 2x 60fps falling snow / cherry blossoms ABOVE the UI and organically
 * accumulates a contoured snowbank or fallen blossom bed along the bottom edge of the window.
 */
export const SeasonalOverlay = memo(function SeasonalOverlay({
  edition,
  density,
  speed,
  accumulation,
  sceneEnabled = true,
  sceneDensity = 'balanced',
  winterElements = DEFAULT_WINTER_ELEMENTS,
  darkMode,
  previewSecondsLeft = null,
  lang = 'zh',
}: SeasonalOverlayProps) {
  const canvasRef = useRef<HTMLCanvasElement | null>(null)
  const cfgRef = useRef({ edition, density, speed, accumulation, sceneEnabled, sceneDensity, winterElements, darkMode })
  cfgRef.current = { edition, density, speed, accumulation, sceneEnabled, sceneDensity, winterElements, darkMode }

  const pointerRef = useRef({ x: -9999, y: -9999, vx: 0, vy: 0, active: false })
  const winterKey = `${winterElements.santa ? 1 : 0}${winterElements.snowCrew ? 1 : 0}${winterElements.reindeer ? 1 : 0}${winterElements.trees ? 1 : 0}${winterElements.gifts ? 1 : 0}`

  useEffect(() => {
    if (edition === 'off') return
    const canvas = canvasRef.current
    if (!canvas) return
    const ctx = canvas.getContext('2d')
    if (!ctx) return

    let width = window.innerWidth
    let height = window.innerHeight
    let dpr = Math.min(window.devicePixelRatio || 1, 2)
    let sceneState = createSeasonalSceneState(width, sceneDensity, winterElements)

    const resize = () => {
      width = window.innerWidth
      height = window.innerHeight
      dpr = Math.min(window.devicePixelRatio || 1, 2)
      canvas.width = Math.max(1, Math.floor(width * dpr))
      canvas.height = Math.max(1, Math.floor(height * dpr))
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0)
      sceneState = createSeasonalSceneState(width, cfgRef.current.sceneDensity, cfgRef.current.winterElements)
    }
    resize()
    window.addEventListener('resize', resize)

    const onMouseMove = (e: MouseEvent) => {
      const p = pointerRef.current
      if (p.active) {
        p.vx = p.vx * 0.72 + (e.clientX - p.x) * 0.28
        p.vy = p.vy * 0.72 + (e.clientY - p.y) * 0.28
      }
      p.x = e.clientX
      p.y = e.clientY
      p.active = true
    }
    const onMouseLeave = () => {
      pointerRef.current.active = false
    }
    window.addEventListener('mousemove', onMouseMove, { passive: true })
    window.addEventListener('mouseleave', onMouseLeave, { passive: true })

    // Pre-baked optical sprites (richer rose sakura tints in Day Mode so petals pop vividly)
    const snowPuff = createSnowPuffSprite(darkMode)
    const crystalFlake = createCrystalFlakeSprite(darkMode)
    const springPalettes: RGB[] = darkMode
      ? [
          [255, 224, 237],
          [255, 189, 217],
          [255, 241, 247],
          [249, 168, 212],
        ]
      : [
          [244, 114, 182],
          [236, 72, 153],
          [251, 113, 133],
          [249, 146, 192],
        ]
    const sharpPetals = springPalettes.map((rgb) => createSpringPetalSprite(rgb, false, darkMode))
    const softPetals = springPalettes.map((rgb) => createSpringPetalSprite(rgb, true, darkMode))

    const factor = Math.max(0.18, Math.min(1.0, density / 100))

    // Spawn Snowflakes
    const snowCount = Math.round(42 + factor * 108)
    const flakes: SnowFlake[] = Array.from({ length: snowCount }, (_, i) => {
      const z = 0.24 + Math.pow(Math.random(), 1.35) * 0.76
      const crystal = z > 0.54 && i % 5 === 0
      return {
        x: Math.random() * width,
        y: Math.random() * height,
        z,
        size: crystal ? 7 + z * 11 : 2.2 + z * 8.2,
        vy: 16 + z * 42,
        vx: (Math.random() - 0.35) * 14 * z,
        swayFreq: 0.45 + Math.random() * 0.85,
        swayAmp: 8 + z * 18,
        phase: Math.random() * Math.PI * 2,
        rot: Math.random() * Math.PI * 2,
        rotSpeed: (Math.random() - 0.5) * 0.55,
        crystal,
        alpha: 0.36 + z * 0.58,
      }
    })

    // Spawn Spring Cherry Petals
    const petalCount = Math.round(22 + factor * 56)
    const petals: SpringPetal[] = Array.from({ length: petalCount }, () => {
      const z = 0.28 + Math.pow(Math.random(), 1.2) * 0.72
      return {
        x: Math.random() * width,
        y: Math.random() * height,
        z,
        size: 6.5 + z * 12.5,
        vy: 14 + z * 28,
        vx: 10 + z * 24,
        roll: Math.random() * Math.PI * 2,
        rollSpeed: (Math.random() - 0.5) * 1.4,
        pitch: Math.random() * Math.PI * 2,
        pitchSpeed: 0.8 + Math.random() * 1.35,
        yaw: Math.random() * Math.PI * 2,
        yawSpeed: 0.5 + Math.random() * 1.1,
        swayPhase: Math.random() * Math.PI * 2,
        variant: Math.floor(Math.random() * springPalettes.length),
        alpha: 0.48 + z * 0.48,
      }
    })

    // Pre-computed resting fallen petals along the bottom edge for Spring accumulation
    const restingPetals: RestingPetal[] = Array.from({ length: 135 }, (_, i) => ({
      u: seeded(i * 3.1 + 1),
      yOffset: seeded(i * 7.3 + 2),
      size: 6.5 + seeded(i * 5.7 + 3) * 8.5,
      rot: (seeded(i * 11.3 + 4) - 0.5) * Math.PI,
      variant: i % springPalettes.length,
      alpha: 0.52 + seeded(i * 13.7 + 5) * 0.42,
      squash: 0.36 + seeded(i * 17.1 + 6) * 0.34,
    }))

    const sparks: LandingSpark[] = []

    // Smoothly grow snow/petal accumulation from 45% -> 100% over first ~7s so it feels alive
    let buildProgress = 0.48
    let raf = 0
    let lastTs = performance.now()
    let time = 0

    // Helper: height of the sculpted bottom snowdrift / blossom bed at screen X
    const driftHeightAt = (x: number, maxH: number): number => {
      if (maxH <= 0.5) return 0
      const u = x / Math.max(1, width)
      const wave =
        0.54 +
        0.22 * Math.sin(u * Math.PI * 2.0 + 0.4) +
        0.14 * Math.cos(u * Math.PI * 4.5 - 0.7) +
        0.10 * Math.sin(u * Math.PI * 7.2 + 1.3)
      // Slightly deeper pillows near the left & right bottom corners like real wind-blown drifts
      const cornerBoost = 0.24 * Math.pow(Math.abs(u - 0.5) * 2, 2.2)
      return maxH * Math.max(0.18, Math.min(1.18, wave + cornerBoost))
    }

    const drawSnowBank = (maxH: number, t: number, dark: boolean) => {
      if (maxH <= 0.8) return
      const steps = Math.max(48, Math.ceil(width / 22))

      // Back translucent frosty ridge
      ctx.save()
      ctx.beginPath()
      ctx.moveTo(0, height)
      for (let i = 0; i <= steps; i++) {
        const x = (i / steps) * width
        const u = i / steps
        const backH =
          maxH *
          (0.76 +
            0.26 * Math.sin(u * Math.PI * 2.7 + 1.6) +
            0.14 * Math.cos(u * Math.PI * 5.8))
        ctx.lineTo(x, height - backH)
      }
      ctx.lineTo(width, height)
      ctx.closePath()
      const backGrad = ctx.createLinearGradient(0, height - maxH * 1.25, 0, height)
      backGrad.addColorStop(0, dark ? 'rgba(219, 234, 254, 0.36)' : 'rgba(147, 197, 253, 0.56)')
      backGrad.addColorStop(1, dark ? 'rgba(186, 214, 248, 0.22)' : 'rgba(191, 219, 254, 0.42)')
      ctx.fillStyle = backGrad
      ctx.fill()

      // Main foreground sculpted snowdrift
      ctx.beginPath()
      ctx.moveTo(0, height)
      for (let i = 0; i <= steps; i++) {
        const x = (i / steps) * width
        const h = driftHeightAt(x, maxH)
        ctx.lineTo(x, height - h)
      }
      ctx.lineTo(width, height)
      ctx.closePath()

      const snowGrad = ctx.createLinearGradient(0, height - maxH * 1.15, 0, height)
      snowGrad.addColorStop(0, 'rgba(255, 255, 255, 0.98)')
      snowGrad.addColorStop(0.55, dark ? 'rgba(239, 246, 255, 0.94)' : 'rgba(235, 244, 255, 0.97)')
      snowGrad.addColorStop(1, dark ? 'rgba(214, 230, 252, 0.92)' : 'rgba(191, 219, 254, 0.96)')
      ctx.shadowColor = dark ? 'rgba(147, 197, 253, 0.38)' : 'rgba(30, 64, 175, 0.34)'
      ctx.shadowBlur = dark ? 12 : 14
      ctx.shadowOffsetY = dark ? -2 : -3
      ctx.fillStyle = snowGrad
      ctx.fill()

      // Crisp specular moonlight ice rim along crest (glacial sky-blue rim in Day Mode)
      ctx.shadowBlur = 0
      ctx.shadowOffsetY = 0
      ctx.beginPath()
      for (let i = 0; i <= steps; i++) {
        const x = (i / steps) * width
        const h = driftHeightAt(x, maxH)
        if (i === 0) ctx.moveTo(x, height - h)
        else ctx.lineTo(x, height - h)
      }
      ctx.strokeStyle = dark ? 'rgba(255, 255, 255, 0.95)' : 'rgba(59, 130, 246, 0.42)'
      ctx.lineWidth = dark ? 1.5 : 1.8
      ctx.stroke()

      // Subtle diamond ice-crystal glints embedded in the snowbank
      const glintCount = Math.min(26, Math.max(8, Math.floor(width / 55)))
      for (let i = 0; i < glintCount; i++) {
        const u = seeded(i * 9.7 + 11)
        const gx = u * width
        const surfaceH = driftHeightAt(gx, maxH)
        const gy = height - surfaceH * (0.25 + seeded(i * 4.3 + 22) * 0.65)
        const tw = 0.5 + 0.5 * Math.sin(t * (1.8 + seeded(i * 6.1) * 2.2) + i * 2.1)
        const a = Math.pow(tw, 4) * 0.85
        if (a > 0.08) {
          ctx.fillStyle = `rgba(255, 255, 255, ${a.toFixed(3)})`
          ctx.beginPath()
          ctx.arc(gx, gy, 1.3 + a * 1.1, 0, Math.PI * 2)
          ctx.fill()
        }
      }
      ctx.restore()
    }

    const drawSpringPetalBed = (maxH: number, t: number, dark: boolean) => {
      if (maxH <= 0.8) return
      const steps = Math.max(40, Math.ceil(width / 26))

      ctx.save()
      // Soft translucent sakura mist cushion underneath the resting petals
      ctx.beginPath()
      ctx.moveTo(0, height)
      for (let i = 0; i <= steps; i++) {
        const x = (i / steps) * width
        const h = driftHeightAt(x, maxH * 0.82)
        ctx.lineTo(x, height - h)
      }
      ctx.lineTo(width, height)
      ctx.closePath()
      const bedGrad = ctx.createLinearGradient(0, height - maxH, 0, height)
      bedGrad.addColorStop(0, dark ? 'rgba(255, 214, 231, 0.22)' : 'rgba(244, 114, 182, 0.28)')
      bedGrad.addColorStop(0.6, dark ? 'rgba(249, 168, 212, 0.34)' : 'rgba(244, 114, 182, 0.44)')
      bedGrad.addColorStop(1, dark ? 'rgba(244, 114, 182, 0.28)' : 'rgba(236, 72, 153, 0.50)')
      ctx.fillStyle = bedGrad
      ctx.fill()

      // Individual layered fallen sakura petals resting along the contour
      const activeCount = Math.max(12, Math.floor(restingPetals.length * Math.min(1, maxH / 22)))
      for (let i = 0; i < activeCount; i++) {
        const rp = restingPetals[i]
        const px = rp.u * width
        const bankH = driftHeightAt(px, maxH)
        const py = height - 2 - rp.yOffset * Math.max(4, bankH * 0.88)
        const flutter = Math.sin(t * 0.9 + i * 1.3) * 0.045
        const sprite = sharpPetals[rp.variant]
        const drawSize = rp.size * (0.78 + Math.min(0.45, maxH / 38))

        ctx.save()
        ctx.translate(px, py)
        ctx.rotate(rp.rot + flutter)
        ctx.scale(1.12, rp.squash)
        ctx.globalAlpha = rp.alpha * Math.min(1, maxH / 12)
        ctx.drawImage(sprite, -drawSize, -drawSize, drawSize * 2, drawSize * 2)
        ctx.restore()
      }
      ctx.restore()
    }

    const render = (ts: number) => {
      raf = requestAnimationFrame(render)
      if (document.hidden) {
        lastTs = ts
        return
      }
      const dt = Math.min(0.05, Math.max(0.001, (ts - lastTs) / 1000))
      lastTs = ts

      const cfg = cfgRef.current
      time += dt * cfg.speed
      buildProgress = Math.min(1, buildProgress + dt * 0.075)

      ctx.clearRect(0, 0, width, height)

      const ptr = pointerRef.current
      ptr.vx *= 0.9
      ptr.vy *= 0.9

      const accNorm = Math.max(0, Math.min(1, cfg.accumulation / 100)) * buildProgress
      const maxBankH = cfg.edition === 'christmas' ? accNorm * 28 : accNorm * 22

      if (cfg.edition === 'christmas') {
        const wind = Math.sin(time * 0.38) * 18 + Math.cos(time * 0.17) * 9

        // Draw snowbank first so festive miniatures stand cleanly on top of it
        drawSnowBank(maxBankH, time, cfg.darkMode)
        if (cfg.sceneEnabled) {
          renderWinterScene(
            ctx,
            sceneState,
            width,
            height,
            (x) => driftHeightAt(x, maxBankH),
            dt,
            time,
            Math.max(0.5, Math.min(1.8, cfg.speed)),
            cfg.darkMode,
          )
        }

        for (let i = 0; i < flakes.length; i++) {
          const f = flakes[i]
          const sway = Math.sin(time * f.swayFreq + f.phase) * f.swayAmp
          let dx = (f.vx + wind * f.z + sway * 0.45) * dt * cfg.speed
          let dy = f.vy * dt * cfg.speed

          // Gentle cursor air wake
          if (ptr.active) {
            const mx = f.x - ptr.x
            const my = f.y - ptr.y
            const distSq = mx * mx + my * my
            if (distSq < 15000 && distSq > 4) {
              const dist = Math.sqrt(distSq)
              const push = (1 - dist / 122) * 1.45 * f.z
              dx += ((mx / dist) * 28 + ptr.vx * 1.35) * push * dt
              dy += ((my / dist) * 18 + ptr.vy * 0.75) * push * dt
            }
          }

          f.x += dx
          f.y += dy
          f.rot += f.rotSpeed * dt * cfg.speed

          // Landing check against snowbank
          const floorY = height - driftHeightAt(f.x, maxBankH) + 3
          if (f.y >= floorY) {
            if (maxBankH > 3 && sparks.length < 28 && f.z > 0.52) {
              sparks.push({
                x: f.x,
                y: floorY,
                vx: (Math.random() - 0.5) * 18,
                vy: -8 - Math.random() * 14,
                life: 0,
                maxLife: 0.42 + Math.random() * 0.28,
                size: 1.4 + Math.random() * 1.6,
              })
            }
            f.y = -f.size * 2 - Math.random() * 24
            f.x = Math.random() * width
          }
          if (f.x < -30) f.x = width + 24
          if (f.x > width + 30) f.x = -24

          const sprite = f.crystal ? crystalFlake : snowPuff
          const drawR = f.size
          ctx.save()
          ctx.translate(f.x, f.y)
          if (f.crystal) ctx.rotate(f.rot)
          ctx.globalAlpha = f.alpha * (cfg.darkMode ? 1 : 0.94)
          ctx.drawImage(sprite, -drawR, -drawR, drawR * 2, drawR * 2)
          ctx.restore()
        }

        // Micro snow-puff landing sparks
        for (let i = sparks.length - 1; i >= 0; i--) {
          const sp = sparks[i]
          sp.life += dt
          if (sp.life >= sp.maxLife) {
            sparks.splice(i, 1)
            continue
          }
          sp.x += sp.vx * dt
          sp.y += sp.vy * dt
          sp.vy += 32 * dt
          const a = (1 - sp.life / sp.maxLife) * 0.75
          ctx.fillStyle = `rgba(255, 255, 255, ${a.toFixed(3)})`
          ctx.beginPath()
          ctx.arc(sp.x, sp.y, sp.size, 0, Math.PI * 2)
          ctx.fill()
        }
      } else if (cfg.edition === 'spring') {
        const breeze = 16 + Math.sin(time * 0.42) * 14 + Math.cos(time * 0.21) * 7

        if (cfg.sceneEnabled) {
          renderSpringFlora(ctx, sceneState, width, height, time, cfg.darkMode)
        }
        drawSpringPetalBed(maxBankH, time, cfg.darkMode)

        for (let i = 0; i < petals.length; i++) {
          const p = petals[i]
          p.roll += p.rollSpeed * dt * cfg.speed
          p.pitch += p.pitchSpeed * dt * cfg.speed
          p.yaw += p.yawSpeed * dt * cfg.speed

          const glide = Math.sin(time * 1.15 + p.swayPhase)
          const lift = Math.cos(p.pitch) * 0.28
          let dx = (p.vx + breeze * p.z + glide * 24 * p.z) * dt * cfg.speed
          let dy = Math.max(5, p.vy * (1 - lift)) * dt * cfg.speed

          if (ptr.active) {
            const mx = p.x - ptr.x
            const my = p.y - ptr.y
            const distSq = mx * mx + my * my
            if (distSq < 18000 && distSq > 4) {
              const dist = Math.sqrt(distSq)
              const push = (1 - dist / 135) * 1.9 * p.z
              dx += ((mx / dist) * 34 + ptr.vx * 1.7) * push * dt
              dy += ((my / dist) * 26 + ptr.vy * 1.2 - 14) * push * dt
              p.rollSpeed += (ptr.vx > 0 ? 0.08 : -0.08) * push
            }
          }

          p.x += dx
          p.y += dy

          if (p.y > height + 24 || p.x > width + 36) {
            if (Math.random() < 0.65) {
              p.x = Math.random() * width
              p.y = -20 - Math.random() * 28
            } else {
              p.x = -24
              p.y = Math.random() * height * 0.72
            }
          }
          if (p.x < -36) p.x = width + 24

          const scaleX = 0.34 + 0.66 * Math.abs(Math.cos(p.yaw))
          const scaleY = 0.44 + 0.56 * Math.abs(Math.cos(p.pitch))
          const sprite = p.z > 0.84 ? softPetals[p.variant] : sharpPetals[p.variant]
          const r = p.size

          ctx.save()
          ctx.translate(p.x, p.y)
          ctx.rotate(p.roll)
          ctx.scale(scaleX, scaleY)
          ctx.globalAlpha = p.alpha * (p.z > 0.84 ? 0.72 : 0.94)
          ctx.drawImage(sprite, -r, -r, r * 2, r * 2)
          ctx.restore()
        }
      }
    }

    raf = requestAnimationFrame(render)
    return () => {
      cancelAnimationFrame(raf)
      window.removeEventListener('resize', resize)
      window.removeEventListener('mousemove', onMouseMove)
      window.removeEventListener('mouseleave', onMouseLeave)
    }
  }, [edition, density, darkMode, sceneEnabled, sceneDensity, winterKey]) // eslint-disable-line react-hooks/exhaustive-deps

  if (edition === 'off') return null

  return (
    <>
      <canvas
        ref={canvasRef}
        aria-hidden
        className="pointer-events-none fixed inset-0 z-[45] h-full w-full"
      />
      {previewSecondsLeft !== null && previewSecondsLeft > 0 && (
        <div className="pointer-events-none fixed top-4 left-1/2 z-[60] -translate-x-1/2">
          <div
            className={`flex items-center gap-2 rounded-full border px-3.5 py-1.5 text-[12px] font-medium shadow-lg backdrop-blur-xl ${
              darkMode
                ? 'border-pink-300/30 bg-[#1a1324]/82 text-pink-100'
                : 'border-pink-400/35 bg-white/86 text-pink-950'
            }`}
          >
            <span className="h-2 w-2 animate-pulse rounded-full bg-pink-400" />
            <span>
              {lang === 'en'
                ? `${edition === 'spring' ? 'Spring Edition' : 'Christmas Edition'} Preview · ${previewSecondsLeft}s · Log in during event window to unlock`
                : `${edition === 'spring' ? '春日樱雪限定预览中' : '圣诞初雪限定预览中'} · ${previewSecondsLeft}s 后自动关闭（限定期间登录永久解锁）`}
            </span>
          </div>
        </div>
      )}
    </>
  )
})

/**
 * Seasonal Cover Cap rendered directly over album covers ("覆盖在软件上面，就是封面的").
 * Hugs the top rounded border of the album artwork with natural contoured snow or resting cherry petals.
 */
export const SeasonalCoverCap = memo(function SeasonalCoverCap({
  edition,
  accumulation,
  compact = false,
}: {
  edition: SeasonalEditionId
  accumulation: number
  compact?: boolean
}) {
  const snowGradId = useId()
  if (edition === 'off' || accumulation <= 2) return null
  const strength = Math.max(0.15, Math.min(1, accumulation / 100))

  if (edition === 'christmas') {
    const capHeightPct = (compact ? 12 : 16) * (0.48 + 0.52 * strength)
    const bottomRimPct = (compact ? 7 : 10) * Math.max(0, (strength - 0.25) / 0.75)

    return (
      <div aria-hidden className="pointer-events-none absolute inset-0 overflow-hidden" style={{ borderRadius: 'inherit' }}>
        {/* Soft frosty winter rim glaze */}
        <div
          className="absolute inset-0"
          style={{
            borderRadius: 'inherit',
            boxShadow: `inset 0 2px 12px rgba(224, 242, 254, ${(0.28 * strength).toFixed(2)}), inset 0 -1px 6px rgba(191, 219, 254, ${(0.22 * strength).toFixed(2)})`,
          }}
        />
        {/* Sculpted snowdrift cap hugging the upper album sleeve edge */}
        <svg
          viewBox="0 0 320 68"
          preserveAspectRatio="none"
          className="absolute inset-x-0 top-0 w-full"
          style={{
            height: `${capHeightPct.toFixed(1)}%`,
            filter: 'drop-shadow(0 4px 7px rgba(15, 34, 68, 0.32))',
          }}
        >
          <defs>
            <linearGradient id={snowGradId} x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stopColor="#ffffff" stopOpacity="0.98" />
              <stop offset="68%" stopColor="#eef6ff" stopOpacity="0.94" />
              <stop offset="100%" stopColor="#cfe3fc" stopOpacity="0.88" />
            </linearGradient>
          </defs>
          {/* Secondary translucent snow swell */}
          <path
            d="M-4,-2 L324,-2 L324,22 C292,38 258,18 222,34 C184,51 142,24 102,42 C64,58 30,28 -4,26 Z"
            fill="rgba(219, 234, 254, 0.52)"
          />
          {/* Primary sculpted snow crest */}
          <path
            d="M-4,-2 L324,-2 L324,15 C296,29 266,13 230,26 C194,39 162,16 120,30 C80,43 40,17 -4,21 Z"
            fill={`url(#${snowGradId})`}
          />
          {/* Subtle sparkling frost specks */}
          <circle cx="54" cy="13" r="1.8" fill="#ffffff" opacity="0.95" />
          <circle cx="132" cy="18" r="1.4" fill="#ffffff" opacity="0.9" />
          <circle cx="244" cy="14" r="1.9" fill="#ffffff" opacity="0.95" />
          <circle cx="288" cy="11" r="1.3" fill="#ffffff" opacity="0.85" />
        </svg>

        {/* Bottom tucked snowbank inside lower album sleeve edge (echoes NotchBar reference) */}
        {bottomRimPct > 1.2 && (
          <svg
            viewBox="0 0 320 44"
            preserveAspectRatio="none"
            className="absolute inset-x-0 bottom-0 w-full"
            style={{
              height: `${bottomRimPct.toFixed(1)}%`,
              opacity: Math.min(0.95, strength * 1.05),
              filter: 'drop-shadow(0 -2px 5px rgba(147, 197, 253, 0.28))',
            }}
          >
            <path
              d="M-4,46 L-4,26 C34,14 78,30 124,22 C172,13 218,30 266,18 C292,12 308,18 324,24 L324,46 Z"
              fill="rgba(248, 252, 255, 0.94)"
            />
          </svg>
        )}
      </div>
    )
  }

  // Spring Edition: delicate fallen sakura petals resting along the album cover rim
  const petalSet = compact
    ? [
        { x: 14, y: 7, r: -28, s: 0.72, c: '#ffd1e3' },
        { x: 38, y: 5, r: 22, s: 0.65, c: '#ffe8f1' },
        { x: 68, y: 6, r: -16, s: 0.76, c: '#ffb8d6' },
        { x: 87, y: 9, r: 36, s: 0.68, c: '#ffd9e8' },
      ]
    : [
        { x: 10, y: 6, r: -34, s: 0.92, c: '#ffd1e3' },
        { x: 22, y: 4, r: 18, s: 0.76, c: '#fff0f6' },
        { x: 37, y: 5.5, r: -14, s: 0.85, c: '#ffb7d5' },
        { x: 52, y: 4, r: 28, s: 0.72, c: '#ffe1ee' },
        { x: 67, y: 6, r: -24, s: 0.96, c: '#fbcfe8' },
        { x: 81, y: 4.5, r: 42, s: 0.8, c: '#fff2f7' },
        { x: 91, y: 8.5, r: 16, s: 0.86, c: '#f9a8d4' },
        { x: 14, y: 94.5, r: 145, s: 0.78, c: '#ffd6e7' },
        { x: 26, y: 96, r: -158, s: 0.68, c: '#fff0f6' },
        { x: 78, y: 95.5, r: 162, s: 0.82, c: '#ffb8d6' },
        { x: 89, y: 93.8, r: -136, s: 0.74, c: '#ffe4ef' },
      ]
  const visibleCount = Math.max(3, Math.round(petalSet.length * (0.4 + 0.6 * strength)))

  return (
    <div aria-hidden className="pointer-events-none absolute inset-0 overflow-hidden" style={{ borderRadius: 'inherit' }}>
      {/* Soft warm spring sunlight blush along top edge */}
      <div
        className="absolute inset-x-0 top-0 h-[16%]"
        style={{
          background: `linear-gradient(180deg, rgba(255, 224, 238, ${(0.28 * strength).toFixed(2)}) 0%, transparent 100%)`,
        }}
      />
      <svg viewBox="0 0 100 100" preserveAspectRatio="none" className="absolute inset-0 h-full w-full">
        {petalSet.slice(0, visibleCount).map((p, idx) => (
          <g
            key={idx}
            transform={`translate(${p.x}, ${p.y}) rotate(${p.r}) scale(${p.s * (0.78 + 0.25 * strength)})`}
            style={{ filter: 'drop-shadow(0 1px 1.8px rgba(131, 24, 67, 0.24))' }}
          >
            <path
              d="M0,4.2 C-3.2,2.2 -3.8,-1.8 -1.6,-4.2 C-0.8,-4.6 -0.3,-3.5 0,-2.8 C0.3,-3.5 0.8,-4.6 1.6,-4.2 C3.8,-1.8 3.2,2.2 0,4.2 Z"
              fill={p.c}
              fillOpacity={0.93}
            />
          </g>
        ))}
      </svg>
    </div>
  )
})

/**
 * Seasonal Dock Cap for the bottom floating Liquid Glass Player Dock.
 * Echoes the NotchBar reference screenshot's contoured snow shelf nestled along the dock edge.
 */
export const SeasonalDockCap = memo(function SeasonalDockCap({
  edition,
  accumulation,
}: {
  edition: SeasonalEditionId
  accumulation: number
}) {
  const dockGradId = useId()
  if (edition === 'off' || accumulation <= 3) return null
  const strength = Math.max(0.15, Math.min(1, accumulation / 100))

  if (edition === 'christmas') {
    const bottomH = 6 + strength * 11
    return (
      <div aria-hidden className="pointer-events-none absolute inset-0 overflow-hidden" style={{ borderRadius: 'inherit' }}>
        {/* Delicate snow ridge perched along upper-left & upper-right shoulders */}
        <svg
          viewBox="0 0 1000 22"
          preserveAspectRatio="none"
          className="absolute inset-x-0 top-0 h-[10px] w-full"
          style={{ opacity: 0.72 * strength }}
        >
          <path
            d="M32,0 L240,0 C208,9 162,12 122,7 C86,3 56,9 32,0 Z M720,0 L968,0 C936,10 890,11 845,6 C800,2 760,9 720,0 Z"
            fill="rgba(255, 255, 255, 0.9)"
          />
        </svg>
        {/* Clean contoured snow shelf tucked inside the bottom edge of the dock */}
        <svg
          viewBox="0 0 1000 32"
          preserveAspectRatio="none"
          className="absolute inset-x-0 bottom-0 w-full"
          style={{
            height: `${bottomH.toFixed(1)}px`,
            opacity: 0.88 + 0.12 * strength,
            filter: 'drop-shadow(0 -2px 4px rgba(37, 99, 235, 0.24))',
          }}
        >
          <defs>
            <linearGradient id={dockGradId} x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stopColor="#ffffff" stopOpacity="0.98" />
              <stop offset="100%" stopColor="#bfdbfe" stopOpacity="0.92" />
            </linearGradient>
          </defs>
          <path
            d="M0,32 L0,21 C85,10 175,24 280,15 C385,6 475,22 595,13 C715,5 815,22 910,12 C950,8 978,13 1000,19 L1000,32 Z"
            fill={`url(#${dockGradId})`}
          />
        </svg>
      </div>
    )
  }

  // Spring Edition: delicate fallen sakura petals along the glass dock rim
  return (
    <div aria-hidden className="pointer-events-none absolute inset-0 overflow-hidden" style={{ borderRadius: 'inherit' }}>
      <div
        className="absolute inset-x-0 bottom-0 h-[10px]"
        style={{
          background: `linear-gradient(0deg, rgba(255, 214, 232, ${(0.34 * strength).toFixed(2)}) 0%, transparent 100%)`,
        }}
      />
      <svg viewBox="0 0 1000 60" preserveAspectRatio="none" className="absolute inset-0 h-full w-full">
        {[
          { x: 52, y: 54, r: -22, s: 1.0, c: '#ffd1e3' },
          { x: 118, y: 56, r: 34, s: 0.85, c: '#fff0f6' },
          { x: 215, y: 55, r: -14, s: 0.92, c: '#ffb7d5' },
          { x: 356, y: 56, r: 28, s: 0.8, c: '#ffe4ef' },
          { x: 512, y: 55, r: -30, s: 0.95, c: '#fbcfe8' },
          { x: 648, y: 56, r: 19, s: 0.88, c: '#ffd6e7' },
          { x: 785, y: 54, r: -18, s: 1.0, c: '#fff0f6' },
          { x: 896, y: 55, r: 38, s: 0.9, c: '#f9a8d4' },
          { x: 948, y: 53, r: -26, s: 0.84, c: '#ffd1e3' },
          { x: 155, y: 5, r: 162, s: 0.78, c: '#ffe4ef' },
          { x: 830, y: 5, r: -148, s: 0.82, c: '#ffd1e3' },
        ]
          .slice(0, Math.max(4, Math.round(11 * strength)))
          .map((p, idx) => (
            <g key={idx} transform={`translate(${p.x}, ${p.y}) rotate(${p.r}) scale(${p.s * 1.45})`}>
              <path
                d="M0,4.2 C-3.2,2.2 -3.8,-1.8 -1.6,-4.2 C-0.8,-4.6 -0.3,-3.5 0,-2.8 C0.3,-3.5 0.8,-4.6 1.6,-4.2 C3.8,-1.8 3.2,2.2 0,4.2 Z"
                fill={p.c}
                fillOpacity={0.9}
              />
            </g>
          ))}
      </svg>
    </div>
  )
})

/**
 * Live interactive miniature stage preview inside Settings -> Seasonal Limited Editions.
 * Directly inspired by the NotchBar preview viewport so users see live snow / spring petals
 * & cover/bottom accumulation respond instantly to sliders.
 */
export const SeasonalMiniPreview = memo(function SeasonalMiniPreview({
  edition,
  density,
  speed,
  accumulation,
  sceneEnabled = true,
  sceneDensity = 'balanced',
  winterElements = DEFAULT_WINTER_ELEMENTS,
  darkMode,
  lang,
}: {
  edition: SeasonalEditionId
  density: number
  speed: number
  accumulation: number
  sceneEnabled?: boolean
  sceneDensity?: SeasonalSceneDensity
  winterElements?: WinterSceneElements
  darkMode: boolean
  lang: 'zh' | 'en'
}) {
  const canvasRef = useRef<HTMLCanvasElement | null>(null)
  const cfgRef = useRef({ edition, density, speed, accumulation, sceneEnabled, sceneDensity, winterElements })
  cfgRef.current = { edition, density, speed, accumulation, sceneEnabled, sceneDensity, winterElements }
  const winterKey = `${winterElements.santa ? 1 : 0}${winterElements.snowCrew ? 1 : 0}${winterElements.reindeer ? 1 : 0}${winterElements.trees ? 1 : 0}${winterElements.gifts ? 1 : 0}`

  useEffect(() => {
    const canvas = canvasRef.current
    if (!canvas) return
    const ctx = canvas.getContext('2d')
    if (!ctx) return

    const w = 520
    const h = 152
    const dpr = Math.min(window.devicePixelRatio || 1, 2)
    canvas.width = w * dpr
    canvas.height = h * dpr
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0)

    const miniScene = createSeasonalSceneState(w, sceneDensity, winterElements)

    const count = 44
    const pts = Array.from({ length: count }, (_, i) => ({
      x: seeded(i * 3.7 + 1) * w,
      y: seeded(i * 5.9 + 2) * h,
      z: 0.35 + seeded(i * 7.1 + 3) * 0.65,
      phase: seeded(i * 9.3 + 4) * Math.PI * 2,
      rot: seeded(i * 11.1 + 5) * Math.PI * 2,
    }))

    let raf = 0
    let last = performance.now()
    let time = 0

    const miniDriftAt = (x: number, bankH: number) => {
      if (bankH <= 0.2) return 0
      const u = x / w
      return bankH * (0.58 + 0.28 * Math.sin(u * Math.PI * 2.4 + 0.5) + 0.16 * Math.cos(u * Math.PI * 5.2))
    }

    const loop = (ts: number) => {
      raf = requestAnimationFrame(loop)
      if (document.hidden) {
        last = ts
        return
      }
      const dt = Math.min(0.05, Math.max(0.001, (ts - last) / 1000))
      last = ts
      const cfg = cfgRef.current
      time += dt * cfg.speed

      ctx.clearRect(0, 0, w, h)
      if (cfg.edition === 'off') return

      const acc = Math.max(0, Math.min(1, cfg.accumulation / 100))
      const activeCount = Math.max(8, Math.round((cfg.density / 100) * count))
      const bankH = (cfg.edition === 'christmas' ? 15 : 11) * acc

      // Spring flora sprouts behind petal bed; winter snowbank sits beneath winter miniatures
      if (cfg.edition === 'spring' && cfg.sceneEnabled) {
        renderSpringFlora(ctx, miniScene, w, h, time, true)
      }

      // Bottom miniature snowbank or petal drift
      if (acc > 0.02) {
        ctx.save()
        ctx.beginPath()
        ctx.moveTo(0, h)
        for (let i = 0; i <= 40; i++) {
          const x = (i / 40) * w
          ctx.lineTo(x, h - miniDriftAt(x, bankH))
        }
        ctx.lineTo(w, h)
        ctx.closePath()
        ctx.fillStyle = cfg.edition === 'christmas' ? 'rgba(248, 252, 255, 0.94)' : 'rgba(255, 208, 229, 0.55)'
        ctx.fill()
        ctx.restore()
      }

      if (cfg.edition === 'christmas' && cfg.sceneEnabled) {
        renderWinterScene(
          ctx,
          miniScene,
          w,
          h,
          (x) => miniDriftAt(x, bankH),
          dt,
          time,
          Math.max(0.5, Math.min(1.6, cfg.speed)),
          true,
        )
      }

      // Falling preview particles
      for (let i = 0; i < activeCount; i++) {
        const p = pts[i]
        const sway = Math.sin(time * (1.1 + p.z * 0.6) + p.phase)
        p.x += ((cfg.edition === 'spring' ? 18 : 6) + sway * 16) * p.z * dt * cfg.speed
        p.y += (18 + p.z * 28) * dt * cfg.speed
        p.rot += (cfg.edition === 'spring' ? 1.4 : 0.4) * dt * cfg.speed

        if (p.y > h + 6) {
          p.y = -6
          p.x = Math.random() * w
        }
        if (p.x > w + 8) p.x = -8
        if (p.x < -8) p.x = w + 8

        ctx.save()
        ctx.translate(p.x, p.y)
        if (cfg.edition === 'christmas') {
          const r = 1.4 + p.z * 2.4
          const g = ctx.createRadialGradient(0, 0, 0, 0, 0, r * 1.6)
          g.addColorStop(0, 'rgba(255,255,255,0.98)')
          g.addColorStop(0.55, 'rgba(219,234,254,0.55)')
          g.addColorStop(1, 'rgba(219,234,254,0)')
          ctx.fillStyle = g
          ctx.beginPath()
          ctx.arc(0, 0, r * 1.6, 0, Math.PI * 2)
          ctx.fill()
        } else {
          ctx.rotate(p.rot)
          ctx.scale(0.5 + 0.5 * Math.abs(Math.cos(time + p.phase)), 1)
          const r = 2.6 + p.z * 3.1
          ctx.fillStyle = i % 2 === 0 ? 'rgba(255, 206, 227, 0.95)' : 'rgba(255, 236, 244, 0.92)'
          ctx.beginPath()
          ctx.ellipse(0, 0, r * 0.72, r, 0, 0, Math.PI * 2)
          ctx.fill()
        }
        ctx.restore()
      }
    }

    raf = requestAnimationFrame(loop)
    return () => cancelAnimationFrame(raf)
  }, [sceneDensity, winterKey]) // eslint-disable-line react-hooks/exhaustive-deps

  const wallpaperBg =
    edition === 'christmas'
      ? 'linear-gradient(135deg, #1d4ed8 0%, #3b82f6 42%, #93c5fd 100%)'
      : edition === 'spring'
        ? 'linear-gradient(135deg, #f9a8d4 0%, #fbcfe8 48%, #fef3c7 100%)'
        : darkMode
          ? 'linear-gradient(135deg, #1e1b4b 0%, #312e81 55%, #0f172a 100%)'
          : 'linear-gradient(135deg, #cbd5e1 0%, #e2e8f0 55%, #f1f5f9 100%)'

  return (
    <div
      className="relative h-[160px] w-full overflow-hidden rounded-[16px] p-3"
      style={{ background: wallpaperBg }}
    >
      {/* Miniature CLAibum App Window */}
      <div
        className={`relative mx-auto flex h-full max-w-[440px] flex-col justify-between overflow-hidden rounded-[14px] border px-4 pt-2.5 pb-2.5 ${
          darkMode
            ? 'border-white/18 bg-[#0b0d17]/92 shadow-[0_14px_34px_rgba(0,0,0,0.42)]'
            : 'border-slate-900/12 bg-white/88 shadow-[0_12px_28px_rgba(15,23,42,0.16)]'
        }`}
      >
        {/* Mini Window Top Bar */}
        <div className={`flex items-center justify-between text-[10px] ${darkMode ? 'text-white/70' : 'text-neutral-700'}`}>
          <div className="flex items-center gap-1.5">
            <span className="h-2 w-2 rounded-full bg-[#ff5f57]" />
            <span className="h-2 w-2 rounded-full bg-[#febc2e]" />
            <span className="h-2 w-2 rounded-full bg-[#28c840]" />
            <span className={`ml-1.5 font-semibold tracking-wide ${darkMode ? 'text-white/85' : 'text-neutral-900'}`}>CLAibum</span>
          </div>
          <span
            className={`rounded-full px-2 py-0.5 text-[9.5px] font-medium ${
              darkMode ? 'bg-white/10 text-white/80' : 'bg-slate-900/8 text-neutral-800'
            }`}
          >
            {edition === 'christmas'
              ? lang === 'en' ? 'Christmas Snow' : '圣诞初雪 · 实时预览'
              : edition === 'spring'
                ? lang === 'en' ? 'Spring Sakura' : '春日樱雪 · 实时预览'
                : lang === 'en' ? 'Seasonal Off' : '未开启节日模式'}
          </span>
        </div>

        {/* Mini CoverFlow Trio with real SeasonalCoverCap */}
        <div className="relative flex items-center justify-center gap-2 py-1">
          <div className="relative h-[54px] w-[54px] -rotate-3 overflow-hidden rounded-[9px] border border-white/25 bg-gradient-to-br from-indigo-500/85 to-slate-800 opacity-75 shadow-md">
            <SeasonalCoverCap edition={edition} accumulation={accumulation * 0.7} compact />
          </div>
          <div className="relative z-10 h-[72px] w-[72px] overflow-hidden rounded-[12px] border border-white/40 bg-gradient-to-br from-sky-400 via-indigo-600 to-purple-900 shadow-[0_10px_22px_rgba(15,23,42,0.28)]">
            <div className="flex h-full w-full flex-col justify-end p-2">
              <div className="h-1.5 w-9 rounded-full bg-white/85" />
              <div className="mt-1 h-1 w-6 rounded-full bg-white/55" />
            </div>
            <SeasonalCoverCap edition={edition} accumulation={accumulation} compact />
          </div>
          <div className="relative h-[54px] w-[54px] rotate-3 overflow-hidden rounded-[9px] border border-white/25 bg-gradient-to-br from-pink-400/85 to-indigo-900 opacity-75 shadow-md">
            <SeasonalCoverCap edition={edition} accumulation={accumulation * 0.7} compact />
          </div>
        </div>

        {/* Mini Floating Dock */}
        <div
          className={`relative mx-auto flex h-[18px] w-[78%] items-center justify-between overflow-hidden rounded-full border px-3 ${
            darkMode ? 'border-white/15 bg-white/10' : 'border-slate-900/12 bg-slate-900/[0.06]'
          }`}
        >
          <div className={`h-1.5 w-10 rounded-full ${darkMode ? 'bg-white/55' : 'bg-slate-900/35'}`} />
          <div className="flex items-center gap-1.5">
            <span className={`h-1.5 w-1.5 rounded-full ${darkMode ? 'bg-white/60' : 'bg-slate-900/45'}`} />
            <span className={`h-2.5 w-2.5 rounded-full ${darkMode ? 'bg-white/90' : 'bg-slate-900/80'}`} />
            <span className={`h-1.5 w-1.5 rounded-full ${darkMode ? 'bg-white/60' : 'bg-slate-900/45'}`} />
          </div>
          <div className={`h-1 w-10 rounded-full ${darkMode ? 'bg-violet-400/80' : 'bg-violet-600/85'}`} />
        </div>

        {/* Live mini snowfall / petal overlay canvas */}
        <canvas
          ref={canvasRef}
          aria-hidden
          className="pointer-events-none absolute inset-0 z-20 h-full w-full"
        />
      </div>
    </div>
  )
})
