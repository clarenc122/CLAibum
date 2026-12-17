import React, { useEffect, useRef } from 'react'
import type { CinematicSceneId } from '@/lib/aiConductor'
import { sampleLiveSpectrum } from '@/lib/audioSpectrum'
import { aetherEngine } from '@/lib/aetherEngine'

export interface CinematicSceneMeta {
  id: CinematicSceneId
  num: string
  zh: string
  en: string
  ambience: 'off' | 'rain' | 'ocean' | 'fireplace' | 'brown'
}

export const CINEMATIC_SCENES: CinematicSceneMeta[] = [
  { id: 'deepSpace', num: '01', zh: '深空星云', en: 'Deep Space', ambience: 'brown' },
  { id: 'aurora', num: '02', zh: '极光冰晶', en: 'Aurora', ambience: 'brown' },
  { id: 'infiniteOcean', num: '03', zh: '无尽海洋', en: 'Infinite Ocean', ambience: 'ocean' },
  { id: 'rainyWindow', num: '04', zh: '雨滴玻璃窗', en: 'Rainy Window', ambience: 'rain' },
  { id: 'cloudSea', num: '05', zh: '日落云海', en: 'Cloud Sea', ambience: 'brown' },
  { id: 'blackHole', num: '06', zh: '黑洞引力透镜', en: 'Black Hole', ambience: 'brown' },
  { id: 'crystalWorld', num: '07', zh: '水晶焦散世界', en: 'Crystal World', ambience: 'off' },
  { id: 'dreamForest', num: '08', zh: '梦境萤火森林', en: 'Dream Forest', ambience: 'rain' },
  { id: 'liquidMetal', num: '09', zh: '液态金属', en: 'Liquid Metal', ambience: 'off' },
  { id: 'bioluminescence', num: '10', zh: '深海荧光水母', en: 'Bioluminescence', ambience: 'ocean' },
  { id: 'emptyAirport', num: '11', zh: '无人国际机场', en: 'Empty Airport', ambience: 'rain' },
  { id: 'melbourneNight', num: '12', zh: '墨尔本雨夜', en: 'Melbourne Night', ambience: 'rain' },
]

export interface CinematicScenesCanvasProps {
  scene: CinematicSceneId
  playing: boolean
  brightness: number // 0.3..1.4
  motionSpeed: number // 0.2..2.0
  musicReactivity: number // 0..1.5
  cameraMode: 'auto' | 'free' | 'fixed'
}

function rnd(seed: number) {
  const x = Math.sin(seed * 127.1 + 311.7) * 43758.5453123
  return x - Math.floor(x)
}

export const CinematicScenesCanvas: React.FC<CinematicScenesCanvasProps> = ({
  scene,
  playing,
  brightness,
  motionSpeed,
  musicReactivity,
  cameraMode,
}) => {
  const canvasRef = useRef<HTMLCanvasElement | null>(null)
  const pointerRef = useRef({ x: 0, y: 0 })
  const smoothAudioRef = useRef({ bass: 0, mid: 0, treble: 0 })

  useEffect(() => {
    const onMove = (e: PointerEvent) => {
      pointerRef.current.x = (e.clientX / Math.max(1, window.innerWidth)) * 2 - 1
      pointerRef.current.y = (e.clientY / Math.max(1, window.innerHeight)) * 2 - 1
    }
    window.addEventListener('pointermove', onMove, { passive: true })
    return () => window.removeEventListener('pointermove', onMove)
  }, [])

  useEffect(() => {
    const canvas = canvasRef.current
    if (!canvas) return
    const ctx = canvas.getContext('2d')
    if (!ctx) return

    let camX = 0
    let camY = 0
    let phase = 0

    // Persistent raindrop trails for Rainy Window
    const drops = Array.from({ length: 75 }, (_, i) => ({
      x: rnd(i + 1),
      y: rnd(i + 101),
      r: 1.8 + rnd(i + 201) * 4.2,
      vy: 0.04 + rnd(i + 301) * 0.14,
      wobble: rnd(i + 401) * Math.PI * 2,
    }))

    return aetherEngine.subscribe(
      'AETHER.CINEMATIC',
      (_now, dt, profile) => {
        const w = canvas.clientWidth || window.innerWidth
        const h = canvas.clientHeight || window.innerHeight
        const dpr = Math.min(window.devicePixelRatio || 1, profile.maxDpr)
        const pw = Math.max(2, Math.round(w * dpr))
        const ph = Math.max(2, Math.round(h * dpr))
        if (canvas.width !== pw || canvas.height !== ph) {
          canvas.width = pw
          canvas.height = ph
        }

        // Smoothly damped audio reactivity (prevents rapid strobing)
        const spec = sampleLiveSpectrum(playing)
        const sa = smoothAudioRef.current
        const targetB = spec.isLive ? spec.bass * musicReactivity : 0
        const targetM = spec.isLive ? spec.mid * musicReactivity : 0
        const targetT = spec.isLive ? spec.treble * musicReactivity : 0
        sa.bass += (targetB - sa.bass) * 0.08
        sa.mid += (targetM - sa.mid) * 0.08
        sa.treble += (targetT - sa.treble) * 0.08

        phase += (dt * 0.001) * motionSpeed * (1 + sa.bass * 0.25)
        const t = phase

        // Camera drift
        const targetCamX =
          cameraMode === 'fixed'
            ? 0
            : cameraMode === 'free'
              ? pointerRef.current.x * 48
              : Math.sin(t * 0.22) * 34
        const targetCamY =
          cameraMode === 'fixed'
            ? 0
            : cameraMode === 'free'
              ? pointerRef.current.y * 28
              : Math.cos(t * 0.18) * 18
        camX += (targetCamX - camX) * 0.045
        camY += (targetCamY - camY) * 0.045

        ctx.save()
        ctx.scale(dpr, dpr)

        const pScale = Math.max(0.35, profile.particleScale || 0.5)

        if (scene === 'deepSpace') {
          const g = ctx.createRadialGradient(w * 0.5 + camX, h * 0.45 + camY, 20, w * 0.5, h * 0.5, Math.max(w, h) * 0.85)
          g.addColorStop(0, '#101936')
          g.addColorStop(0.55, '#050817')
          g.addColorStop(1, '#020309')
          ctx.fillStyle = g
          ctx.fillRect(0, 0, w, h)

          // Volumetric nebulae
          for (let i = 0; i < 3; i++) {
            const nx = w * (0.25 + i * 0.26) + Math.sin(t * 0.18 + i * 2.1) * 70 + camX * (0.6 + i * 0.2)
            const ny = h * (0.34 + (i % 2) * 0.28) + Math.cos(t * 0.15 + i) * 50 + camY * 0.6
            const nr = Math.min(w, h) * (0.34 + sa.bass * 0.12)
            const hue = i === 0 ? 205 : i === 1 ? 268 : 318
            const ng = ctx.createRadialGradient(nx, ny, 10, nx, ny, nr)
            ng.addColorStop(0, `hsla(${hue}, 78%, 58%, ${(0.22 + sa.bass * 0.16).toFixed(3)})`)
            ng.addColorStop(0.55, `hsla(${hue + 20}, 65%, 42%, 0.08)`)
            ng.addColorStop(1, 'rgba(0,0,0,0)')
            ctx.fillStyle = ng
            ctx.beginPath()
            ctx.arc(nx, ny, nr, 0, Math.PI * 2)
            ctx.fill()
          }
          // Starfield
          const count = Math.round(180 * pScale)
          for (let i = 0; i < count; i++) {
            const sx = ((rnd(i + 1) * w + t * (4 + (i % 5) * 3) + camX * (0.4 + rnd(i + 9))) % (w + 40)) - 20
            const sy = ((rnd(i + 51) * h + camY * (0.4 + rnd(i + 9))) % (h + 40)) - 20
            const r = 0.6 + rnd(i + 81) * 1.8
            const a = 0.25 + 0.65 * (0.5 + 0.5 * Math.sin(t * 1.8 + i))
            ctx.fillStyle = `rgba(235, 244, 255, ${a.toFixed(3)})`
            ctx.beginPath()
            ctx.arc(sx < 0 ? sx + w : sx, sy < 0 ? sy + h : sy, r, 0, Math.PI * 2)
            ctx.fill()
          }
        } else if (scene === 'aurora') {
          const sky = ctx.createLinearGradient(0, 0, 0, h)
          sky.addColorStop(0, '#020814')
          sky.addColorStop(0.65, '#071b2e')
          sky.addColorStop(1, '#091523')
          ctx.fillStyle = sky
          ctx.fillRect(0, 0, w, h)

          // Swaying Aurora Curtains
          for (let band = 0; band < 4; band++) {
            const baseY = h * (0.24 + band * 0.11) + camY * 0.5
            const grad = ctx.createLinearGradient(0, baseY - 110, 0, baseY + 130)
            const h1 = band % 2 === 0 ? 158 : 192
            const h2 = band % 2 === 0 ? 278 : 148
            grad.addColorStop(0, 'rgba(0,0,0,0)')
            grad.addColorStop(0.45, `hsla(${h1}, 92%, 62%, ${(0.24 + sa.bass * 0.22).toFixed(3)})`)
            grad.addColorStop(0.75, `hsla(${h2}, 84%, 56%, ${(0.14 + sa.mid * 0.16).toFixed(3)})`)
            grad.addColorStop(1, 'rgba(0,0,0,0)')
            ctx.fillStyle = grad
            ctx.beginPath()
            ctx.moveTo(0, h)
            for (let x = 0; x <= w; x += 24) {
              const u = x / w
              const wave =
                Math.sin(u * 4.5 + t * (0.45 + band * 0.12) + band) * (42 + sa.bass * 32) +
                Math.cos(u * 9.0 - t * 0.32 + band * 2) * 18
              ctx.lineTo(x, baseY + wave)
            }
            ctx.lineTo(w, h)
            ctx.closePath()
            ctx.fill()
          }
          // Drifting Ice Crystals
          const count = Math.round(90 * pScale)
          for (let i = 0; i < count; i++) {
            const x = ((rnd(i + 7) * w + Math.sin(t * 0.6 + i) * 28 + camX) % w + w) % w
            const y = ((rnd(i + 31) * h + t * (12 + (i % 4) * 5)) % h + h) % h
            ctx.fillStyle = `rgba(210, 250, 255, ${(0.22 + rnd(i + 9) * 0.45).toFixed(2)})`
            ctx.beginPath()
            ctx.arc(x, y, 0.9 + rnd(i + 13) * 1.6, 0, Math.PI * 2)
            ctx.fill()
          }
        } else if (scene === 'infiniteOcean') {
          const horizon = h * 0.46 + camY * 0.4
          const sky = ctx.createLinearGradient(0, 0, 0, horizon)
          sky.addColorStop(0, '#040a18')
          sky.addColorStop(1, '#122646')
          ctx.fillStyle = sky
          ctx.fillRect(0, 0, w, horizon)

          // Moon & halo
          const mx = w * 0.52 + camX * 0.4
          const my = horizon * 0.48
          const moonGlow = ctx.createRadialGradient(mx, my, 12, mx, my, 175 * (1 + sa.bass * 0.2))
          moonGlow.addColorStop(0, 'rgba(241, 248, 255, 0.92)')
          moonGlow.addColorStop(0.2, 'rgba(186, 224, 255, 0.34)')
          moonGlow.addColorStop(1, 'rgba(0,0,0,0)')
          ctx.fillStyle = moonGlow
          ctx.beginPath()
          ctx.arc(mx, my, 180, 0, Math.PI * 2)
          ctx.fill()

          // Deep Ocean Surface
          const sea = ctx.createLinearGradient(0, horizon, 0, h)
          sea.addColorStop(0, '#0b1b34')
          sea.addColorStop(1, '#030914')
          ctx.fillStyle = sea
          ctx.fillRect(0, horizon, w, h - horizon)

          // Perspective wave ribbons + shimmering moonlight reflection column
          const rows = 36
          for (let r = 0; r < rows; r++) {
            const u = r / rows
            const p = u * u
            const y = horizon + p * (h - horizon)
            const amp = (2.5 + p * 12) * (1 + sa.bass * 0.45)
            ctx.strokeStyle = `rgba(148, 206, 255, ${(0.08 + p * 0.22).toFixed(3)})`
            ctx.lineWidth = 1 + p * 1.4
            ctx.beginPath()
            for (let x = 0; x <= w; x += 22) {
              const wy = y + Math.sin(x * (0.015 - p * 0.008) + t * (1.2 + p * 1.8) + r) * amp
              if (x === 0) ctx.moveTo(x, wy)
              else ctx.lineTo(x, wy)
            }
            ctx.stroke()

            // Specular moon reflection ribbon
            const colW = 24 + p * 150
            const shimmer = Math.sin(t * 2.4 + r * 1.7) * (8 + p * 22)
            ctx.fillStyle = `rgba(218, 240, 255, ${(0.28 * (1 - p * 0.45) * (1 + sa.mid * 0.4)).toFixed(3)})`
            ctx.fillRect(mx - colW * 0.5 + shimmer, y, colW, 1.5 + p * 2.5)
          }
        } else if (scene === 'rainyWindow') {
          const bg = ctx.createLinearGradient(0, 0, 0, h)
          bg.addColorStop(0, '#0a101d')
          bg.addColorStop(0.55, '#131b2e')
          bg.addColorStop(1, '#090c16')
          ctx.fillStyle = bg
          ctx.fillRect(0, 0, w, h)

          // Warm/cool out-of-focus city bokeh lights outside the glass
          for (let i = 0; i < 24; i++) {
            const bx = rnd(i + 3) * w + camX * 0.45
            const by = h * (0.28 + rnd(i + 43) * 0.62) + camY * 0.35
            const br = 22 + rnd(i + 83) * 58
            const hue = i % 3 === 0 ? 32 : i % 3 === 1 ? 202 : 342
            const bgBokeh = ctx.createRadialGradient(bx, by, 2, bx, by, br)
            bgBokeh.addColorStop(0, `hsla(${hue}, 88%, 68%, ${(0.22 + sa.bass * 0.14).toFixed(3)})`)
            bgBokeh.addColorStop(0.7, `hsla(${hue}, 80%, 54%, 0.06)`)
            bgBokeh.addColorStop(1, 'rgba(0,0,0,0)')
            ctx.fillStyle = bgBokeh
            ctx.beginPath()
            ctx.arc(bx, by, br, 0, Math.PI * 2)
            ctx.fill()
          }

          // Sliding glass raindrops + condensation streaks
          for (const d of drops) {
            d.y += d.vy * (dt * 0.001) * motionSpeed * (1 + sa.bass * 0.3)
            if (d.y > 1.06) {
              d.y = -0.05
              d.x = rnd(d.x * 91.7 + t)
            }
            const dx = d.x * w + Math.sin(d.y * 14 + d.wobble) * 3.2
            const dy = d.y * h
            // Wet streak tail
            const tail = ctx.createLinearGradient(dx, dy - d.r * 16, dx, dy)
            tail.addColorStop(0, 'rgba(200,225,255,0)')
            tail.addColorStop(1, 'rgba(200,225,255,0.16)')
            ctx.strokeStyle = tail
            ctx.lineWidth = d.r * 0.55
            ctx.beginPath()
            ctx.moveTo(dx, dy - d.r * 16)
            ctx.lineTo(dx, dy)
            ctx.stroke()
            // Specular raindrop bead
            ctx.fillStyle = 'rgba(225, 240, 255, 0.42)'
            ctx.beginPath()
            ctx.ellipse(dx, dy, d.r * 0.85, d.r * 1.15, 0, 0, Math.PI * 2)
            ctx.fill()
            ctx.fillStyle = 'rgba(255,255,255,0.75)'
            ctx.beginPath()
            ctx.arc(dx - d.r * 0.25, dy - d.r * 0.3, d.r * 0.28, 0, Math.PI * 2)
            ctx.fill()
          }
        } else if (scene === 'cloudSea') {
          const sky = ctx.createLinearGradient(0, 0, 0, h)
          sky.addColorStop(0, '#161b3a')
          sky.addColorStop(0.45, '#5b2c5c')
          sky.addColorStop(0.72, '#d96b52')
          sky.addColorStop(1, '#26142c')
          ctx.fillStyle = sky
          ctx.fillRect(0, 0, w, h)

          // Sunset Sun Scattering
          const sx = w * 0.5 + camX * 0.35
          const sy = h * 0.48 + camY * 0.3
          const sun = ctx.createRadialGradient(sx, sy, 14, sx, sy, Math.min(w, h) * 0.52)
          sun.addColorStop(0, 'rgba(255, 244, 214, 0.95)')
          sun.addColorStop(0.24, 'rgba(255, 168, 96, 0.55)')
          sun.addColorStop(0.6, 'rgba(217, 90, 114, 0.18)')
          sun.addColorStop(1, 'rgba(0,0,0,0)')
          ctx.fillStyle = sun
          ctx.beginPath()
          ctx.arc(sx, sy, Math.min(w, h) * 0.55, 0, Math.PI * 2)
          ctx.fill()

          // Layered drifting cloud sea banks
          for (let layer = 0; layer < 5; layer++) {
            const baseY = h * (0.56 + layer * 0.1) + camY * (0.25 + layer * 0.12)
            const speed = (10 + layer * 8) * (layer % 2 === 0 ? 1 : -0.7)
            for (let i = 0; i < 9; i++) {
              const cx = ((i * (w / 6) + t * speed + layer * 140) % (w + 360)) - 180
              const cr = 110 + layer * 30 + sa.bass * 24
              const cg = ctx.createRadialGradient(cx, baseY - cr * 0.18, 12, cx, baseY, cr)
              cg.addColorStop(0, `rgba(255, ${185 - layer * 22}, ${160 - layer * 18}, ${(0.28 + layer * 0.06).toFixed(2)})`)
              cg.addColorStop(0.65, `rgba(${72 - layer * 8}, ${34 - layer * 4}, ${68 - layer * 6}, 0.24)`)
              cg.addColorStop(1, 'rgba(0,0,0,0)')
              ctx.fillStyle = cg
              ctx.beginPath()
              ctx.ellipse(cx, baseY, cr * 1.45, cr * 0.58, 0, 0, Math.PI * 2)
              ctx.fill()
            }
          }
        } else if (scene === 'blackHole') {
          ctx.fillStyle = '#020308'
          ctx.fillRect(0, 0, w, h)
          const cx = w * 0.5 + camX * 0.45
          const cy = h * 0.5 + camY * 0.45
          const bhR = Math.min(w, h) * 0.135

          // Distant stars bent softly around event horizon
          const count = Math.round(140 * pScale)
          for (let i = 0; i < count; i++) {
            const sx = rnd(i + 5) * w
            const sy = rnd(i + 55) * h
            const d = Math.hypot(sx - cx, sy - cy)
            if (d < bhR * 1.15) continue
            ctx.fillStyle = `rgba(230,240,255,${(0.25 + rnd(i + 9) * 0.55).toFixed(2)})`
            ctx.beginPath()
            ctx.arc(sx, sy, 0.7 + rnd(i + 19) * 1.2, 0, Math.PI * 2)
            ctx.fill()
          }

          // Gravitational Lensing Upper & Lower Photon Halo
          const lens = ctx.createRadialGradient(cx, cy, bhR * 0.92, cx, cy, bhR * (3.1 + sa.bass * 0.65))
          lens.addColorStop(0, 'rgba(255, 245, 224, 0.92)')
          lens.addColorStop(0.16, 'rgba(255, 165, 68, 0.65)')
          lens.addColorStop(0.45, 'rgba(139, 92, 246, 0.22)')
          lens.addColorStop(1, 'rgba(0,0,0,0)')
          ctx.fillStyle = lens
          ctx.beginPath()
          ctx.arc(cx, cy, bhR * 3.4, 0, Math.PI * 2)
          ctx.fill()

          // Relativistic Accretion Disk Rings
          ctx.save()
          ctx.translate(cx, cy)
          ctx.rotate(-0.18 + Math.sin(t * 0.25) * 0.05)
          for (let k = 0; k < 14; k++) {
            const f = k / 14
            const rx = bhR * (1.45 + f * 2.45 + sa.bass * 0.3)
            const ry = bhR * (0.28 + f * 0.32)
            ctx.strokeStyle = `hsla(${34 - f * 18 + sa.treble * 20}, 95%, ${78 - f * 28}%, ${(0.55 - f * 0.34).toFixed(3)})`
            ctx.lineWidth = 2.6 - f * 1.5
            ctx.beginPath()
            ctx.ellipse(0, 0, rx, ry, 0, 0, Math.PI * 2)
            ctx.stroke()
          }
          ctx.restore()

          // Event Horizon Void + Crisp Photon Ring
          ctx.fillStyle = '#000000'
          ctx.beginPath()
          ctx.arc(cx, cy, bhR, 0, Math.PI * 2)
          ctx.fill()
          ctx.strokeStyle = `rgba(255, 232, 196, ${(0.82 + sa.bass * 0.18).toFixed(2)})`
          ctx.lineWidth = 2
          ctx.beginPath()
          ctx.arc(cx, cy, bhR + 1, 0, Math.PI * 2)
          ctx.stroke()
        } else if (scene === 'crystalWorld') {
          const bg = ctx.createLinearGradient(0, 0, w, h)
          bg.addColorStop(0, '#071126')
          bg.addColorStop(0.5, '#131d3d')
          bg.addColorStop(1, '#090e20')
          ctx.fillStyle = bg
          ctx.fillRect(0, 0, w, h)

          // Refractive Caustic Prism Shards
          for (let i = 0; i < 16; i++) {
            const x = w * (0.1 + rnd(i + 2) * 0.8) + Math.sin(t * 0.4 + i) * 32 + camX * (0.5 + rnd(i + 7))
            const y = h * (0.12 + rnd(i + 22) * 0.76) + Math.cos(t * 0.35 + i * 1.3) * 26 + camY * 0.5
            const s = 38 + rnd(i + 42) * 78 * (1 + sa.bass * 0.25)
            const hue = (185 + i * 18 + t * 12) % 360
            ctx.save()
            ctx.translate(x, y)
            ctx.rotate(t * (0.12 + (i % 3) * 0.05) + i)
            ctx.fillStyle = `hsla(${hue}, 82%, 74%, 0.10)`
            ctx.strokeStyle = `hsla(${(hue + 25) % 360}, 92%, 82%, ${(0.28 + sa.treble * 0.3).toFixed(2)})`
            ctx.lineWidth = 1.2
            ctx.beginPath()
            ctx.moveTo(0, -s)
            ctx.lineTo(s * 0.52, -s * 0.1)
            ctx.lineTo(0, s)
            ctx.lineTo(-s * 0.52, s * 0.1)
            ctx.closePath()
            ctx.fill()
            ctx.stroke()
            ctx.restore()
          }
        } else if (scene === 'dreamForest') {
          const sky = ctx.createLinearGradient(0, 0, 0, h)
          sky.addColorStop(0, '#07121c')
          sky.addColorStop(0.6, '#122b36')
          sky.addColorStop(1, '#081715')
          ctx.fillStyle = sky
          ctx.fillRect(0, 0, w, h)

          // Misty forest silhouettes
          for (let layer = 0; layer < 3; layer++) {
            const base = h * (0.72 + layer * 0.11)
            ctx.fillStyle = layer === 0 ? '#0c2128' : layer === 1 ? '#091a1e' : '#051011'
            const trees = 14 + layer * 5
            for (let i = 0; i < trees; i++) {
              const tx = ((i / trees) * w + rnd(i + layer * 30) * 60 + camX * (0.3 + layer * 0.3)) % (w + 80) - 40
              const th = 140 + rnd(i + 99 + layer * 10) * 190
              ctx.beginPath()
              ctx.moveTo(tx, base - th)
              ctx.lineTo(tx + 34 + layer * 8, base + 120)
              ctx.lineTo(tx - 34 - layer * 8, base + 120)
              ctx.closePath()
              ctx.fill()
            }
          }
          // Glowing Fireflies
          const ff = Math.round(58 * pScale)
          for (let i = 0; i < ff; i++) {
            const fx = (rnd(i + 11) * w + Math.sin(t * 0.7 + i * 2.1) * 44 + camX) % w
            const fy = h * (0.28 + rnd(i + 61) * 0.64) + Math.cos(t * 0.6 + i) * 28
            const pulse = 0.3 + 0.7 * (0.5 + 0.5 * Math.sin(t * 2.8 + i * 3.1))
            const r = (2.2 + rnd(i + 21) * 3.2) * (1 + sa.bass * 0.35)
            const fg = ctx.createRadialGradient(fx, fy, 0.5, fx, fy, r * 4.5)
            fg.addColorStop(0, `rgba(218, 255, 148, ${(pulse * 0.9).toFixed(2)})`)
            fg.addColorStop(1, 'rgba(0,0,0,0)')
            ctx.fillStyle = fg
            ctx.beginPath()
            ctx.arc(fx, fy, r * 4.5, 0, Math.PI * 2)
            ctx.fill()
          }
        } else if (scene === 'liquidMetal') {
          ctx.fillStyle = '#090b10'
          ctx.fillRect(0, 0, w, h)
          const bands = 22
          for (let b = 0; b < bands; b++) {
            const u = b / bands
            const yBase = h * (0.08 + u * 0.86)
            const grad = ctx.createLinearGradient(0, yBase - 32, w, yBase + 32)
            grad.addColorStop(0, 'rgba(148, 163, 184, 0.08)')
            grad.addColorStop(0.35, `rgba(241, 245, 249, ${(0.22 + sa.mid * 0.25).toFixed(2)})`)
            grad.addColorStop(0.65, `rgba(125, 211, 252, ${(0.16 + sa.bass * 0.22).toFixed(2)})`)
            grad.addColorStop(1, 'rgba(148, 163, 184, 0.06)')
            ctx.strokeStyle = grad
            ctx.lineWidth = 3.2 + sa.bass * 2.2
            ctx.beginPath()
            for (let x = 0; x <= w; x += 20) {
              const wy =
                yBase +
                Math.sin(x * 0.008 + t * 1.15 + b * 0.45) * (24 + sa.bass * 24) +
                Math.cos(x * 0.014 - t * 0.8 + b) * 12 +
                camY * 0.4
              if (x === 0) ctx.moveTo(x, wy)
              else ctx.lineTo(x, wy)
            }
            ctx.stroke()
          }
        } else if (scene === 'bioluminescence') {
          const abyss = ctx.createLinearGradient(0, 0, 0, h)
          abyss.addColorStop(0, '#021728')
          abyss.addColorStop(0.5, '#020f20')
          abyss.addColorStop(1, '#010712')
          ctx.fillStyle = abyss
          ctx.fillRect(0, 0, w, h)

          // Glowing Drifting Jellyfish
          for (let j = 0; j < 6; j++) {
            const jx = w * (0.14 + j * 0.15) + Math.sin(t * 0.42 + j * 1.7) * 40 + camX * 0.6
            const jy = ((h * (0.2 + rnd(j + 14) * 0.7) - t * (12 + j * 3)) % (h + 140) + h + 140) % (h + 140) - 70
            const pulse = 1 + Math.sin(t * 2.1 + j) * 0.12 + sa.bass * 0.16
            const jr = (24 + (j % 3) * 11) * pulse
            const hue = j % 2 === 0 ? 186 : 275
            const jg = ctx.createRadialGradient(jx, jy, 4, jx, jy, jr * 2.6)
            jg.addColorStop(0, `hsla(${hue}, 95%, 74%, 0.42)`)
            jg.addColorStop(0.5, `hsla(${hue}, 88%, 55%, 0.12)`)
            jg.addColorStop(1, 'rgba(0,0,0,0)')
            ctx.fillStyle = jg
            ctx.beginPath()
            ctx.arc(jx, jy, jr * 2.6, 0, Math.PI * 2)
            ctx.fill()

            // Bell dome
            ctx.fillStyle = `hsla(${hue}, 90%, 78%, 0.34)`
            ctx.beginPath()
            ctx.arc(jx, jy, jr, Math.PI, 0)
            ctx.closePath()
            ctx.fill()

            // Trailing luminous tentacles
            ctx.strokeStyle = `hsla(${hue}, 92%, 75%, 0.34)`
            ctx.lineWidth = 1.2
            for (let tr = -2; tr <= 2; tr++) {
              ctx.beginPath()
              ctx.moveTo(jx + tr * (jr * 0.28), jy)
              for (let s = 1; s <= 5; s++) {
                ctx.lineTo(
                  jx + tr * (jr * 0.28) + Math.sin(t * 2.5 + s * 0.9 + j) * (5 + s * 2),
                  jy + s * (jr * 0.55),
                )
              }
              ctx.stroke()
            }
          }
        } else if (scene === 'emptyAirport') {
          // 11. EMPTY AIRPORT: Stormy exterior sky + Glass curtain wall + Takeoff aircraft + People-mover train + Wild indoor grass & flowers!
          const horizon = h * 0.64
          const sky = ctx.createLinearGradient(0, 0, 0, horizon)
          sky.addColorStop(0, '#0a121f')
          sky.addColorStop(0.6, '#1a273b')
          sky.addColorStop(1, '#26364d')
          ctx.fillStyle = sky
          ctx.fillRect(0, 0, w, horizon)

          // Distant Runway & Taking-Off Aircraft Light Trail
          const planeCycle = (t * 0.14) % 1
          const px = w * (0.12 + planeCycle * 0.82)
          const py = horizon - 18 - Math.pow(planeCycle, 1.85) * (h * 0.34)
          ctx.strokeStyle = 'rgba(226, 242, 255, 0.25)'
          ctx.lineWidth = 1.5
          ctx.beginPath()
          ctx.moveTo(w * 0.12, horizon - 18)
          ctx.quadraticCurveTo(w * 0.45, horizon - 26, px, py)
          ctx.stroke()
          ctx.fillStyle = '#ffffff'
          ctx.beginPath()
          ctx.arc(px, py, 2.8, 0, Math.PI * 2)
          ctx.fill()
          ctx.fillStyle = 'rgba(244, 63, 94, 0.85)'
          ctx.beginPath()
          ctx.arc(px - 6, py + 2, 1.6, 0, Math.PI * 2)
          ctx.fill()

          // Automated Airport People-Mover Train gliding across tarmac
          const trainX = ((t * 58) % (w + 280)) - 140
          ctx.fillStyle = 'rgba(210, 232, 255, 0.28)'
          ctx.fillRect(trainX, horizon - 14, 118, 9)
          ctx.fillStyle = 'rgba(255, 226, 154, 0.72)'
          for (let win = 0; win < 6; win++) {
            ctx.fillRect(trainX + 8 + win * 17, horizon - 12, 11, 4)
          }

          // Exterior Torrential Rain Streaks
          ctx.strokeStyle = 'rgba(186, 218, 255, 0.22)'
          ctx.lineWidth = 1
          const rainN = Math.round(130 * pScale)
          for (let i = 0; i < rainN; i++) {
            const rx = ((rnd(i + 7) * w + t * 85) % (w + 60)) - 30
            const ry = ((rnd(i + 77) * horizon + t * 440) % horizon)
            ctx.beginPath()
            ctx.moveTo(rx, ry)
            ctx.lineTo(rx - 7, ry + 26)
            ctx.stroke()
          }

          // Airport Terminal Steel Mullions (Glass Curtain Wall)
          ctx.strokeStyle = 'rgba(15, 23, 36, 0.65)'
          ctx.lineWidth = 4
          const cols = 7
          for (let c = 1; c < cols; c++) {
            const mx = (c / cols) * w + camX * 0.35
            ctx.beginPath()
            ctx.moveTo(mx, 0)
            ctx.lineTo(mx, horizon)
            ctx.stroke()
          }
          ctx.lineWidth = 3
          ctx.beginPath()
          ctx.moveTo(0, horizon * 0.45)
          ctx.lineTo(w, horizon * 0.45)
          ctx.stroke()

          // Quiet Polished Terminal Floor
          const floor = ctx.createLinearGradient(0, horizon, 0, h)
          floor.addColorStop(0, '#131d2a')
          floor.addColorStop(1, '#080e16')
          ctx.fillStyle = floor
          ctx.fillRect(0, horizon, w, h - horizon)

          // Wild Green Grass & Tiny Blooming Wildflowers growing peacefully inside!
          const grassCount = Math.round(95 * pScale)
          for (let i = 0; i < grassCount; i++) {
            const gx = rnd(i + 23) * w + camX * 0.7
            const gy = horizon + 24 + rnd(i + 83) * (h - horizon - 20)
            const gh = 16 + rnd(i + 123) * 34
            const sway = Math.sin(t * 1.4 + i) * (5 + sa.bass * 6)
            ctx.strokeStyle = i % 3 === 0 ? 'rgba(74, 222, 128, 0.55)' : 'rgba(34, 197, 94, 0.42)'
            ctx.lineWidth = 1.4
            ctx.beginPath()
            ctx.moveTo(gx, gy)
            ctx.quadraticCurveTo(gx + sway * 0.5, gy - gh * 0.5, gx + sway, gy - gh)
            ctx.stroke()
            if (i % 7 === 0) {
              ctx.fillStyle = i % 14 === 0 ? 'rgba(253, 224, 71, 0.82)' : 'rgba(244, 114, 182, 0.78)'
              ctx.beginPath()
              ctx.arc(gx + sway, gy - gh, 2.5, 0, Math.PI * 2)
              ctx.fill()
            }
          }
        } else if (scene === 'melbourneNight') {
          // 12. MELBOURNE NIGHT: Rainy city skyline + iconic tram light trails + wet asphalt reflections
          const horizon = h * 0.56
          const sky = ctx.createLinearGradient(0, 0, 0, horizon)
          sky.addColorStop(0, '#070b18')
          sky.addColorStop(1, '#162038')
          ctx.fillStyle = sky
          ctx.fillRect(0, 0, w, horizon)

          // Melbourne CBD Skyline + Lit Windows
          const bCount = 20
          for (let i = 0; i < bCount; i++) {
            const bw = w / bCount + 12
            const bx = (i / bCount) * w - 6 + camX * 0.3
            const bh = 70 + rnd(i + 15) * 195
            ctx.fillStyle = '#0d1527'
            ctx.fillRect(bx, horizon - bh, bw - 4, bh)
            // Warm & cool tower windows
            for (let wy = horizon - bh + 12; wy < horizon - 12; wy += 16) {
              if (rnd(i * 19 + wy) > 0.52) {
                ctx.fillStyle = rnd(i + wy) > 0.4 ? 'rgba(254, 215, 130, 0.48)' : 'rgba(125, 211, 252, 0.42)'
                ctx.fillRect(bx + 6, wy, bw - 18, 4)
              }
            }
          }

          // Wet Road + Shimmering Vertical Reflections
          const road = ctx.createLinearGradient(0, horizon, 0, h)
          road.addColorStop(0, '#10182a')
          road.addColorStop(1, '#050811')
          ctx.fillStyle = road
          ctx.fillRect(0, horizon, w, h - horizon)

          // Iconic Melbourne Tram gliding along rails with emerald/gold warm light trails
          const tramX = ((t * 72) % (w + 340)) - 170
          const tramY = horizon + 26
          const tramGlow = ctx.createRadialGradient(tramX + 85, tramY + 12, 8, tramX + 85, tramY + 12, 145)
          tramGlow.addColorStop(0, `rgba(251, 191, 36, ${(0.34 + sa.bass * 0.22).toFixed(2)})`)
          tramGlow.addColorStop(0.5, 'rgba(16, 185, 129, 0.14)')
          tramGlow.addColorStop(1, 'rgba(0,0,0,0)')
          ctx.fillStyle = tramGlow
          ctx.beginPath()
          ctx.arc(tramX + 85, tramY + 12, 145, 0, Math.PI * 2)
          ctx.fill()

          ctx.fillStyle = '#0f3d2e'
          ctx.fillRect(tramX, tramY - 20, 145, 30)
          ctx.fillStyle = 'rgba(254, 240, 138, 0.85)'
          for (let k = 0; k < 6; k++) {
            ctx.fillRect(tramX + 10 + k * 21, tramY - 14, 15, 11)
          }
          // Wet Reflection beneath the tram
          ctx.fillStyle = 'rgba(251, 191, 36, 0.16)'
          ctx.fillRect(tramX - 8, tramY + 16, 160, 48)

          // Fine city drizzle
          ctx.strokeStyle = 'rgba(186, 224, 255, 0.18)'
          ctx.lineWidth = 1
          const drizzle = Math.round(95 * pScale)
          for (let i = 0; i < drizzle; i++) {
            const rx = ((rnd(i + 12) * w + t * 50) % w)
            const ry = ((rnd(i + 52) * h + t * 380) % h)
            ctx.beginPath()
            ctx.moveTo(rx, ry)
            ctx.lineTo(rx - 4, ry + 18)
            ctx.stroke()
          }
        }

        // Brightness / vignette balance so foreground lyrics & album stay ultra-legible
        if (brightness !== 1) {
          if (brightness < 1) {
            ctx.fillStyle = `rgba(0,0,0,${Math.min(0.75, 1 - brightness).toFixed(2)})`
            ctx.fillRect(0, 0, w, h)
          } else {
            ctx.fillStyle = `rgba(255,255,255,${Math.min(0.22, (brightness - 1) * 0.4).toFixed(2)})`
            ctx.fillRect(0, 0, w, h)
          }
        }

        ctx.restore()
      },
      12,
    )
  }, [scene, playing, brightness, motionSpeed, musicReactivity, cameraMode])

  return (
    <canvas
      ref={canvasRef}
      aria-hidden
      className="pointer-events-none absolute inset-0 z-0 h-full w-full"
    />
  )
}
