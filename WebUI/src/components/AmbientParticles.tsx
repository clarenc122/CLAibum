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

type RGB = [number, number, number]

function hexToRgb(hex: string): RGB {
  const clean = hex.replace('#', '')
  const full = clean.length === 3 ? clean.split('').map((c) => c + c).join('') : clean
  const n = parseInt(full, 16)
  if (Number.isNaN(n)) return [124, 58, 237]
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255]
}

function mixRgb(a: RGB, b: RGB, t: number): RGB {
  return [
    Math.round(a[0] + (b[0] - a[0]) * t),
    Math.round(a[1] + (b[1] - a[1]) * t),
    Math.round(a[2] + (b[2] - a[2]) * t),
  ]
}

// Smooth divergence-free 2D curl-like flow field (fast trigonometric pseudo-simplex)
// Gives organic swirling fluid currents with zero per-frame allocations.
function curlFlow(x: number, y: number, t: number): [number, number] {
  const s = 0.0022
  const nx = x * s
  const ny = y * s
  const a = Math.sin(nx * 1.7 + t * 0.42) * Math.cos(ny * 1.5 - t * 0.31)
  const b = Math.cos(nx * 2.3 - ny * 1.9 + t * 0.27) * 0.55
  const c = Math.sin((nx + ny) * 1.15 - t * 0.22) * 0.45
  const angle = (a + b + c) * Math.PI * 1.45
  return [Math.cos(angle), Math.sin(angle)]
}

type StarParticle = {
  x: number
  y: number
  z: number // 0.22 (far) -> 1.0 (near bokeh)
  size: number
  alpha: number
  phase: number
  twinkleFreq: number
  twinkleFreq2: number
  colorIdx: number
  hasFlare: boolean
  vx: number
  vy: number
}

type ShootingStar = {
  active: boolean
  x: number
  y: number
  vx: number
  vy: number
  life: number
  maxLife: number
  length: number
  colorIdx: number
  cooldown: number
}

type SakuraPetal = {
  x: number
  y: number
  z: number // 0.35 (distant mist) -> 1.0 (near soft-focus foreground)
  size: number
  alpha: number
  vx: number
  vy: number
  yaw: number
  vyaw: number
  pitch: number
  vpitch: number
  roll: number
  vroll: number
  phase: number
  colorIdx: number
  aspect: number
}

type PrismShard = {
  x: number
  y: number
  z: number
  size: number
  alpha: number
  vx: number
  vy: number
  rot: number
  vrot: number
  tilt: number
  vtilt: number
  phase: number
  colorIdx: number
  elongation: number
  asymmetry: number
  glintPhase: number
}

type SparkEmber = {
  x: number
  y: number
  z: number
  vx: number
  vy: number
  size: number
  alpha: number
  phase: number
  life: number
  maxLife: number
  colorIdx: number
  trail: { x: number; y: number }[]
}

type AuroraCurtain = {
  baseY: number
  amp1: number
  amp2: number
  freq1: number
  freq2: number
  speed: number
  phase: number
  height: number
  colorA: RGB
  colorB: RGB
  opacity: number
}

/** Pre-bake soft radial bloom sprite */
function createBloomSprite(r: number, g: number, b: number, size: number, coreHot: boolean): HTMLCanvasElement {
  const off = document.createElement('canvas')
  off.width = size
  off.height = size
  const octx = off.getContext('2d')
  if (!octx) return off
  const half = size / 2
  const grad = octx.createRadialGradient(half, half, 0, half, half, half)
  if (coreHot) {
    grad.addColorStop(0, 'rgba(255,255,255,1)')
    grad.addColorStop(0.14, `rgba(${Math.min(255, r + 90)},${Math.min(255, g + 90)},${Math.min(255, b + 90)},0.92)`)
    grad.addColorStop(0.36, `rgba(${r},${g},${b},0.36)`)
    grad.addColorStop(0.68, `rgba(${r},${g},${b},0.08)`)
    grad.addColorStop(1, `rgba(${r},${g},${b},0)`)
  } else {
    // Creamy camera lens bokeh with gentle optical edge ring
    grad.addColorStop(0, `rgba(${r},${g},${b},0.18)`)
    grad.addColorStop(0.55, `rgba(${r},${g},${b},0.16)`)
    grad.addColorStop(0.76, `rgba(${Math.min(255, r + 45)},${Math.min(255, g + 45)},${Math.min(255, b + 45)},0.28)`)
    grad.addColorStop(0.88, `rgba(${r},${g},${b},0.12)`)
    grad.addColorStop(1, `rgba(${r},${g},${b},0)`)
  }
  octx.fillStyle = grad
  octx.fillRect(0, 0, size, size)
  return off
}

/** Pre-bake delicate 4-point optical diffraction star flare with subtle spectral tint */
function createFlareSprite(r: number, g: number, b: number, size: number): HTMLCanvasElement {
  const off = document.createElement('canvas')
  off.width = size
  off.height = size
  const octx = off.getContext('2d')
  if (!octx) return off
  const half = size / 2

  // Soft outer halo
  const halo = octx.createRadialGradient(half, half, 0, half, half, half * 0.65)
  halo.addColorStop(0, 'rgba(255,255,255,0.95)')
  halo.addColorStop(0.2, `rgba(${r},${g},${b},0.48)`)
  halo.addColorStop(0.55, `rgba(${r},${g},${b},0.1)`)
  halo.addColorStop(1, `rgba(${r},${g},${b},0)`)
  octx.fillStyle = halo
  octx.fillRect(0, 0, size, size)

  // Horizontal anamorphic spike (slightly wider)
  const drawSpike = (rx: number, ry: number, angle: number, alpha: number) => {
    octx.save()
    octx.translate(half, half)
    octx.rotate(angle)
    const gSpike = octx.createLinearGradient(-rx, 0, rx, 0)
    gSpike.addColorStop(0, `rgba(${r},${g},${b},0)`)
    gSpike.addColorStop(0.35, `rgba(${r},${g},${b},${alpha * 0.45})`)
    gSpike.addColorStop(0.5, `rgba(255,255,255,${alpha})`)
    gSpike.addColorStop(0.65, `rgba(${r},${g},${b},${alpha * 0.45})`)
    gSpike.addColorStop(1, `rgba(${r},${g},${b},0)`)
    octx.fillStyle = gSpike
    octx.beginPath()
    octx.ellipse(0, 0, rx, ry, 0, 0, Math.PI * 2)
    octx.fill()
    octx.restore()
  }

  drawSpike(half * 0.96, Math.max(1.1, size * 0.018), 0, 0.95)
  drawSpike(half * 0.72, Math.max(1.0, size * 0.015), Math.PI / 2, 0.8)
  drawSpike(half * 0.36, Math.max(0.8, size * 0.011), Math.PI / 4, 0.32)
  drawSpike(half * 0.36, Math.max(0.8, size * 0.011), -Math.PI / 4, 0.32)
  return off
}

/** Pre-bake botanical notched sakura petal sprite (sharp or depth-of-field blurred) */
function createSakuraSprite(baseRgb: RGB, tipRgb: RGB, size: number, blurPx: number): HTMLCanvasElement {
  const off = document.createElement('canvas')
  off.width = size
  off.height = size
  const octx = off.getContext('2d')
  if (!octx) return off
  const cx = size / 2
  const cy = size / 2
  const s = size * 0.34

  octx.save()
  octx.translate(cx, cy)
  if (blurPx > 0) {
    octx.filter = `blur(${blurPx}px)`
  }

  // Authentic Kyoto cherry-blossom petal with top heart cleft notch & tapered base
  const petalPath = new Path2D()
  petalPath.moveTo(0, s * 0.95) // delicate stem base
  petalPath.bezierCurveTo(s * 0.62, s * 0.68, s * 0.98, -s * 0.08, s * 0.56, -s * 0.84)
  petalPath.bezierCurveTo(s * 0.34, -s * 1.06, s * 0.14, -s * 0.96, 0, -s * 0.68) // right lobe into cleft notch
  petalPath.bezierCurveTo(-s * 0.14, -s * 0.96, -s * 0.34, -s * 1.06, -s * 0.56, -s * 0.84) // left lobe
  petalPath.bezierCurveTo(-s * 0.98, -s * 0.08, -s * 0.62, s * 0.68, 0, s * 0.95)
  petalPath.closePath()

  // Translucent subsurface pigment gradient (rosy base -> translucent ivory-pink tip)
  const grad = octx.createLinearGradient(0, s, 0, -s)
  grad.addColorStop(0, `rgba(${baseRgb[0]},${baseRgb[1]},${baseRgb[2]},0.92)`)
  grad.addColorStop(0.52, `rgba(${tipRgb[0]},${tipRgb[1]},${tipRgb[2]},0.84)`)
  grad.addColorStop(1, 'rgba(255,248,252,0.78)')
  octx.fillStyle = grad
  octx.fill(petalPath)

  // Subtle botanical central vein & luminous edge rim
  if (blurPx < 1) {
    octx.strokeStyle = 'rgba(255,255,255,0.45)'
    octx.lineWidth = Math.max(0.8, size * 0.012)
    octx.stroke(petalPath)

    octx.beginPath()
    octx.moveTo(0, s * 0.72)
    octx.quadraticCurveTo(s * 0.04, 0, 0, -s * 0.52)
    octx.strokeStyle = `rgba(${baseRgb[0]},${baseRgb[1]},${baseRgb[2]},0.28)`
    octx.lineWidth = Math.max(0.7, size * 0.01)
    octx.stroke()
  }

  octx.restore()
  return off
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
    // Crisp Retina rendering (capped at 2x for Studio Display / MacBook Pro performance)
    const dpr = Math.min(window.devicePixelRatio || 1, 2)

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

    // Smooth-damped pointer parallax & gentle air wake
    let pointerX = width * 0.5
    let pointerY = height * 0.5
    let smoothPtrX = pointerX
    let smoothPtrY = pointerY
    let ptrVx = 0
    let ptrVy = 0
    let pointerActive = false

    const onPointerMove = (e: PointerEvent) => {
      ptrVx = (e.clientX - pointerX) * 0.35
      ptrVy = (e.clientY - pointerY) * 0.35
      pointerX = e.clientX
      pointerY = e.clientY
      pointerActive = true
    }
    window.addEventListener('pointermove', onPointerMove, { passive: true })

    const accentRgb = hexToRgb(accentHex)
    const densityFactor = Math.max(0.15, Math.min(1, density / 100))

    // Curated studio optical palettes (balanced luminance & subtle tint harmony)
    const starPalette: RGB[] = darkMode
      ? [
          [255, 248, 236], // champagne starlight
          [196, 226, 255], // optical ice blue
          mixRgb(accentRgb, [235, 224, 255], 0.45), // soft accent lavender
          [253, 224, 198], // warm pearl gold
          [165, 243, 252], // faint nebula cyan
        ]
      : [
          mixRgb(accentRgb, [90, 70, 210], 0.3),
          [79, 134, 247],
          [139, 92, 246],
          [217, 119, 170],
          [56, 165, 212],
        ]

    const sakuraPairs: [RGB, RGB][] = darkMode
      ? [
          [[244, 114, 168], [255, 212, 232]],
          [[236, 136, 178], [255, 232, 243]],
          [[251, 146, 176], [255, 224, 236]],
          [[219, 128, 198], [250, 220, 244]],
        ]
      : [
          [[236, 98, 152], [253, 186, 214]],
          [[244, 114, 162], [254, 205, 226]],
          [[225, 92, 138], [252, 192, 212]],
          [[212, 110, 176], [248, 198, 232]],
        ]

    const prismPalette: RGB[] = darkMode
      ? [
          [125, 211, 252],
          mixRgb(accentRgb, [216, 180, 254], 0.45),
          [249, 168, 212],
          [167, 243, 208],
          [224, 231, 255],
        ]
      : [
          [56, 152, 228],
          mixRgb(accentRgb, [120, 90, 230], 0.35),
          [219, 108, 172],
          [45, 176, 158],
          [99, 124, 235],
        ]

    const sparkPalette: RGB[] = darkMode
      ? [
          [255, 206, 122], // warm amber ember
          [251, 146, 188], // rose plasma
          [125, 211, 252], // electric ice
          mixRgb(accentRgb, [224, 195, 255], 0.35),
        ]
      : [
          [234, 138, 46],
          [225, 86, 146],
          [38, 152, 224],
          accentRgb,
        ]

    // Pre-baked optical sprite atlases (zero per-frame gradient allocation!)
    const starCoreSprites =
      style === 'starlight'
        ? starPalette.map(([r, g, b]) => createBloomSprite(r, g, b, 64, true))
        : []
    const starBokehSprites =
      style === 'starlight'
        ? starPalette.map(([r, g, b]) => createBloomSprite(r, g, b, 96, false))
        : []
    const starFlareSprites =
      style === 'starlight'
        ? starPalette.map(([r, g, b]) => createFlareSprite(r, g, b, 112))
        : []

    const sakuraSharpSprites =
      style === 'sakura'
        ? sakuraPairs.map(([b, t]) => createSakuraSprite(b, t, 72, 0))
        : []
    const sakuraSoftSprites =
      style === 'sakura'
        ? sakuraPairs.map(([b, t]) => createSakuraSprite(b, t, 84, 2.2))
        : []

    const prismHaloSprites =
      style === 'prism'
        ? prismPalette.map(([r, g, b]) => createBloomSprite(r, g, b, 72, true))
        : []
    const prismGlintSprites =
      style === 'prism'
        ? prismPalette.map(([r, g, b]) => createFlareSprite(r, g, b, 80))
        : []

    const sparkCoreSprites =
      style === 'sparks'
        ? sparkPalette.map(([r, g, b]) => createBloomSprite(r, g, b, 56, true))
        : []

    // --- Mode-specific particle pools ---
    const stars: StarParticle[] = []
    let shootingStar: ShootingStar = {
      active: false,
      x: 0,
      y: 0,
      vx: 0,
      vy: 0,
      life: 0,
      maxLife: 1.1,
      length: 140,
      colorIdx: 0,
      cooldown: 3.5 + Math.random() * 5,
    }

    const petals: SakuraPetal[] = []
    const shards: PrismShard[] = []
    const embers: SparkEmber[] = []
    const auroraCurtains: AuroraCurtain[] = []
    const auroraDust: StarParticle[] = []

    const spawnStar = (randomPos = true): StarParticle => {
      // Weighted Z distribution: more distant pinpoints, fewer dreamy foreground bokeh orbs
      const roll = Math.random()
      const z = roll < 0.56 ? 0.22 + Math.random() * 0.28 : roll < 0.88 ? 0.52 + Math.random() * 0.28 : 0.84 + Math.random() * 0.16
      const isBokeh = z > 0.83
      const size = isBokeh ? 7 + Math.random() * 11 : 1.0 + z * 2.5 + Math.random() * 1.1
      return {
        x: randomPos ? Math.random() * width : Math.random() * width,
        y: randomPos ? Math.random() * height : height + 24,
        z,
        size,
        alpha: isBokeh ? 0.22 + Math.random() * 0.26 : 0.35 + z * 0.55,
        phase: Math.random() * Math.PI * 2,
        twinkleFreq: 0.9 + Math.random() * 2.1,
        twinkleFreq2: 1.7 + Math.random() * 3.1,
        colorIdx: Math.floor(Math.random() * starPalette.length),
        hasFlare: !isBokeh && z > 0.62 && Math.random() < 0.26,
        vx: (Math.random() - 0.5) * 6,
        vy: -5 - z * 10 - Math.random() * 6,
      }
    }

    const spawnPetal = (randomPos = true): SakuraPetal => {
      const z = 0.32 + Math.random() * 0.68
      const fromTop = Math.random() < 0.72
      return {
        x: randomPos ? Math.random() * width : fromTop ? Math.random() * (width * 1.25) : width + 36,
        y: randomPos ? Math.random() * height : fromTop ? -36 - Math.random() * 60 : Math.random() * height * 0.7,
        z,
        size: (7 + Math.random() * 8) * (0.55 + z * 0.75),
        alpha: 0.42 + z * 0.5,
        vx: -(16 + z * 26 + Math.random() * 14),
        vy: 18 + z * 28 + Math.random() * 16,
        yaw: Math.random() * Math.PI * 2,
        vyaw: (Math.random() - 0.5) * 1.1,
        pitch: Math.random() * Math.PI * 2,
        vpitch: 0.9 + Math.random() * 1.5,
        roll: Math.random() * Math.PI * 2,
        vroll: (Math.random() - 0.5) * 1.3,
        phase: Math.random() * Math.PI * 2,
        colorIdx: Math.floor(Math.random() * sakuraPairs.length),
        aspect: 0.86 + Math.random() * 0.28,
      }
    }

    const spawnShard = (randomPos = true): PrismShard => {
      const z = 0.3 + Math.random() * 0.7
      return {
        x: randomPos ? Math.random() * width : Math.random() * width,
        y: randomPos ? Math.random() * height : height + 40,
        z,
        size: (8 + Math.random() * 11) * (0.5 + z * 0.7),
        alpha: 0.34 + z * 0.48,
        vx: (Math.random() - 0.5) * 10,
        vy: -(8 + z * 14 + Math.random() * 8),
        rot: Math.random() * Math.PI * 2,
        vrot: (Math.random() - 0.5) * 0.55,
        tilt: Math.random() * Math.PI * 2,
        vtilt: 0.4 + Math.random() * 0.7,
        phase: Math.random() * Math.PI * 2,
        colorIdx: Math.floor(Math.random() * prismPalette.length),
        elongation: 1.25 + Math.random() * 0.65,
        asymmetry: -0.18 + Math.random() * 0.36,
        glintPhase: Math.random() * Math.PI * 2,
      }
    }

    const spawnEmber = (randomPos = true): SparkEmber => {
      const z = 0.35 + Math.random() * 0.65
      const x = Math.random() * width
      const y = randomPos ? Math.random() * height : height + 18 + Math.random() * 40
      const maxLife = 3.2 + Math.random() * 4.2
      return {
        x,
        y,
        z,
        vx: (Math.random() - 0.5) * 26,
        vy: -(36 + z * 54 + Math.random() * 34),
        size: 1.5 + z * 2.2,
        alpha: 0.55 + z * 0.4,
        phase: Math.random() * Math.PI * 2,
        life: randomPos ? Math.random() * maxLife : 0,
        maxLife,
        colorIdx: Math.floor(Math.random() * sparkPalette.length),
        trail: [{ x, y }],
      }
    }

    if (style === 'starlight') {
      const n = Math.max(18, Math.round(78 * densityFactor))
      for (let i = 0; i < n; i++) stars.push(spawnStar(true))
    } else if (style === 'sakura') {
      const n = Math.max(10, Math.round(36 * densityFactor))
      for (let i = 0; i < n; i++) petals.push(spawnPetal(true))
      petals.sort((a, b) => a.z - b.z)
    } else if (style === 'prism') {
      const n = Math.max(8, Math.round(28 * densityFactor))
      for (let i = 0; i < n; i++) shards.push(spawnShard(true))
      shards.sort((a, b) => a.z - b.z)
    } else if (style === 'sparks') {
      const n = Math.max(14, Math.round(48 * densityFactor))
      for (let i = 0; i < n; i++) embers.push(spawnEmber(true))
    } else if (style === 'aurora') {
      const curtainDefs: { baseY: number; amp1: number; amp2: number; freq1: number; freq2: number; speed: number; h: number; cA: RGB; cB: RGB; op: number }[] =
        darkMode
          ? [
              { baseY: 0.28, amp1: 52, amp2: 24, freq1: 1.15, freq2: 2.4, speed: 0.22, h: 250, cA: [45, 212, 191], cB: [56, 189, 248], op: 0.24 },
              { baseY: 0.36, amp1: 64, amp2: 28, freq1: 0.9, freq2: 1.95, speed: -0.17, h: 290, cA: accentRgb, cB: [168, 85, 247], op: 0.22 },
              { baseY: 0.22, amp1: 42, amp2: 19, freq1: 1.4, freq2: 3.1, speed: 0.28, h: 200, cA: [52, 211, 153], cB: [125, 211, 252], op: 0.19 },
              { baseY: 0.44, amp1: 48, amp2: 22, freq1: 0.78, freq2: 1.65, speed: 0.14, h: 240, cA: [192, 132, 252], cB: [244, 114, 182], op: 0.16 },
            ]
          : [
              { baseY: 0.26, amp1: 48, amp2: 22, freq1: 1.1, freq2: 2.3, speed: 0.2, h: 240, cA: [56, 189, 248], cB: [129, 140, 248], op: 0.16 },
              { baseY: 0.35, amp1: 58, amp2: 26, freq1: 0.88, freq2: 1.9, speed: -0.16, h: 260, cA: accentRgb, cB: [192, 132, 252], op: 0.14 },
              { baseY: 0.21, amp1: 38, amp2: 18, freq1: 1.35, freq2: 2.9, speed: 0.25, h: 190, cA: [45, 212, 191], cB: [96, 165, 250], op: 0.13 },
            ]
      const count = Math.max(2, Math.round(curtainDefs.length * (0.55 + 0.45 * densityFactor)))
      for (let i = 0; i < count; i++) {
        const d = curtainDefs[i]
        auroraCurtains.push({
          baseY: d.baseY,
          amp1: d.amp1,
          amp2: d.amp2,
          freq1: d.freq1,
          freq2: d.freq2,
          speed: d.speed,
          phase: i * 1.7 + Math.random() * 2,
          height: d.h,
          colorA: d.cA,
          colorB: d.cB,
          opacity: d.op,
        })
      }
      // Subtle floating ethereal mist motes beneath aurora curtains
      const dustN = Math.max(10, Math.round(28 * densityFactor))
      for (let i = 0; i < dustN; i++) auroraDust.push(spawnStar(true))
    }

    let rafId = 0
    let lastTs = performance.now()
    let time = 0
    let energySmooth = 0

    const draw = (now: number) => {
      rafId = requestAnimationFrame(draw)
      if (document.hidden) {
        lastTs = now
        return
      }

      const rawDt = (now - lastTs) / 1000
      lastTs = now
      const dt = Math.min(0.05, Math.max(0.001, rawDt))

      // Smooth audio-reactive harmonic breath (no abrupt speed jumps when toggling play/pause)
      const targetEnergy = playingRef.current && reactiveRef.current ? 1.0 : 0.0
      energySmooth += (targetEnergy - energySmooth) * Math.min(1, dt * 3.5)

      // Organic musical groove pulse when playing
      const beatWave = energySmooth > 0.02
        ? (0.5 + 0.35 * Math.sin(time * 4.4) + 0.15 * Math.sin(time * 8.8 + 1.1)) * energySmooth
        : 0

      const spd = speedRef.current * (1 + 0.38 * energySmooth)
      time += dt * spd

      // Damped pointer parallax & wake decay
      smoothPtrX += (pointerX - smoothPtrX) * Math.min(1, dt * 4.5)
      smoothPtrY += (pointerY - smoothPtrY) * Math.min(1, dt * 4.5)
      ptrVx *= Math.pow(0.04, dt)
      ptrVy *= Math.pow(0.04, dt)
      const parX = pointerActive ? ((smoothPtrX / Math.max(1, width)) - 0.5) * 26 : 0
      const parY = pointerActive ? ((smoothPtrY / Math.max(1, height)) - 0.5) * 18 : 0

      ctx.clearRect(0, 0, width, height)

      // =========================================================================
      // 1. STARLIGHT — 3-Layer Optical Bokeh, Curl-Flow Dust & Anamorphic Flares
      // =========================================================================
      if (style === 'starlight') {
        ctx.save()
        ctx.globalCompositeOperation = darkMode ? 'lighter' : 'source-over'
        const modeAlpha = darkMode ? 1.0 : 0.58

        for (let i = 0; i < stars.length; i++) {
          const p = stars[i]
          const [fx, fy] = curlFlow(p.x, p.y, time * 0.55)
          const flowScale = (8 + p.z * 14) * spd
          p.x += (p.vx * 0.35 + fx * flowScale) * dt
          p.y += (p.vy * 0.55 + fy * flowScale * 0.55) * dt

          // Gentle pointer air wake
          if (pointerActive) {
            const dx = p.x - smoothPtrX
            const dy = p.y - smoothPtrY
            const d2 = dx * dx + dy * dy
            if (d2 < 22000 && d2 > 1) {
              const push = (1 - Math.sqrt(d2) / 148) * 18 * p.z * dt
              p.x += (dx / Math.sqrt(d2)) * push + ptrVx * 0.04 * p.z
              p.y += (dy / Math.sqrt(d2)) * push + ptrVy * 0.04 * p.z
            }
          }

          const pad = p.size * 4 + 32
          if (p.x < -pad) p.x = width + pad
          if (p.x > width + pad) p.x = -pad
          if (p.y < -pad) p.y = height + pad
          if (p.y > height + pad) p.y = -pad

          // Multi-harmonic natural scintillation (never robotic sine blink)
          const tw =
            0.58 +
            0.26 * Math.sin(time * p.twinkleFreq + p.phase) +
            0.16 * Math.sin(time * p.twinkleFreq2 + p.phase * 1.9)
          const a = Math.min(0.95, p.alpha * tw * modeAlpha * (1 + 0.24 * beatWave))
          const rx = p.x - parX * p.z
          const ry = p.y - parY * p.z

          if (p.z > 0.83) {
            // Creamy camera bokeh orb
            const rad = p.size * (2.6 + 0.22 * beatWave)
            ctx.globalAlpha = a * 0.85
            ctx.drawImage(starBokehSprites[p.colorIdx], rx - rad, ry - rad, rad * 2, rad * 2)
          } else if (p.hasFlare) {
            // Hero star with 4-point anamorphic optical diffraction flare
            const rad = p.size * (6.2 + 1.2 * beatWave)
            ctx.globalAlpha = a * 0.92
            ctx.drawImage(starFlareSprites[p.colorIdx], rx - rad, ry - rad, rad * 2, rad * 2)
          } else {
            // Luminous stardust mote
            const rad = p.size * (2.9 + 0.35 * beatWave)
            ctx.globalAlpha = a
            ctx.drawImage(starCoreSprites[p.colorIdx], rx - rad, ry - rad, rad * 2, rad * 2)
          }
        }

        // Occasional graceful shooting star filament across the upper cosmos
        if (darkMode) {
          if (!shootingStar.active) {
            shootingStar.cooldown -= dt * (1 + energySmooth * 0.8)
            if (shootingStar.cooldown <= 0) {
              shootingStar = {
                active: true,
                x: width * (0.15 + Math.random() * 0.65),
                y: height * (0.04 + Math.random() * 0.28),
                vx: (Math.random() < 0.5 ? 1 : -1) * (320 + Math.random() * 220),
                vy: 110 + Math.random() * 95,
                life: 0,
                maxLife: 0.75 + Math.random() * 0.45,
                length: 110 + Math.random() * 90,
                colorIdx: Math.floor(Math.random() * starPalette.length),
                cooldown: 5.5 + Math.random() * 8.5,
              }
            }
          } else {
            shootingStar.life += dt
            shootingStar.x += shootingStar.vx * dt
            shootingStar.y += shootingStar.vy * dt
            const p = shootingStar.life / shootingStar.maxLife
            if (p >= 1) {
              shootingStar.active = false
            } else {
              const fade = Math.sin(p * Math.PI)
              const mag = Math.hypot(shootingStar.vx, shootingStar.vy) || 1
              const tx = shootingStar.x - (shootingStar.vx / mag) * shootingStar.length * fade
              const ty = shootingStar.y - (shootingStar.vy / mag) * shootingStar.length * fade
              const [r, g, b] = starPalette[shootingStar.colorIdx]
              const grad = ctx.createLinearGradient(shootingStar.x, shootingStar.y, tx, ty)
              grad.addColorStop(0, `rgba(255,255,255,${0.92 * fade})`)
              grad.addColorStop(0.28, `rgba(${r},${g},${b},${0.55 * fade})`)
              grad.addColorStop(1, `rgba(${r},${g},${b},0)`)
              ctx.globalAlpha = 1
              ctx.strokeStyle = grad
              ctx.lineWidth = 1.6
              ctx.lineCap = 'round'
              ctx.beginPath()
              ctx.moveTo(shootingStar.x, shootingStar.y)
              ctx.lineTo(tx, ty)
              ctx.stroke()
              const flareR = 16 * fade
              ctx.globalAlpha = 0.85 * fade
              ctx.drawImage(starFlareSprites[shootingStar.colorIdx], shootingStar.x - flareR, shootingStar.y - flareR, flareR * 2, flareR * 2)
            }
          }
        }
        ctx.restore()
        return
      }

      // =========================================================================
      // 2. SAKURA — 3D Aerodynamic Tumbling Botanical Petals with Depth-of-Field
      // =========================================================================
      if (style === 'sakura') {
        ctx.save()
        const modeAlpha = darkMode ? 0.92 : 0.78

        for (let i = 0; i < petals.length; i++) {
          const p = petals[i]
          const [fx, fy] = curlFlow(p.x * 0.7, p.y * 0.7, time * 0.45)

          // Aerodynamic flutter: petals glide horizontally when pitched flat, dive when tilted
          const flutter = Math.sin(p.pitch)
          const windX = fx * 24 - 12 * Math.sin(time * 0.55 + p.phase)
          const glideY = Math.max(6, p.vy * (0.55 + 0.45 * Math.abs(flutter)) + fy * 14)

          p.x += (p.vx * 0.7 + windX + flutter * 18) * spd * dt
          p.y += glideY * spd * dt
          p.yaw += (p.vyaw + fx * 0.4) * spd * dt
          p.pitch += p.vpitch * spd * dt
          p.roll += p.vroll * spd * dt

          // Gentle cursor breeze swirls nearby petals
          if (pointerActive) {
            const dx = p.x - smoothPtrX
            const dy = p.y - smoothPtrY
            const d2 = dx * dx + dy * dy
            if (d2 < 32000 && d2 > 1) {
              const f = (1 - Math.sqrt(d2) / 178) * p.z
              p.x += ptrVx * 0.14 * f
              p.y += ptrVy * 0.12 * f
              p.vyaw += (ptrVx * 0.002) * f
            }
          }

          if (p.y > height + 48 || p.x < -64) {
            const fresh = spawnPetal(false)
            petals[i] = fresh
            continue
          }

          const rx = p.x - parX * p.z * 1.25
          const ry = p.y - parY * p.z * 1.1
          // 3D foreshortening via pitch + roll
          const sx = (0.38 + 0.62 * Math.abs(Math.cos(p.roll))) * p.aspect
          const sy = 0.28 + 0.72 * Math.abs(Math.cos(p.pitch))
          // Subtle specular luminance lift when face aligns with top light
          const sheen = 0.82 + 0.18 * Math.abs(Math.cos(p.pitch))
          const isNearBokeh = p.z > 0.84
          const sprite = isNearBokeh ? sakuraSoftSprites[p.colorIdx] : sakuraSharpSprites[p.colorIdx]
          const drawSize = p.size * (isNearBokeh ? 3.2 : 2.65)

          ctx.save()
          ctx.translate(rx, ry)
          ctx.rotate(p.yaw)
          ctx.scale(sx, sy)
          ctx.globalAlpha = Math.min(0.92, p.alpha * sheen * modeAlpha * (1 + 0.12 * beatWave))
          ctx.drawImage(sprite, -drawSize / 2, -drawSize / 2, drawSize, drawSize)
          ctx.restore()
        }
        ctx.restore()
        return
      }

      // =========================================================================
      // 3. PRISM — Faceted Dichroic Glass Shards with Specular Glint & Dispersion
      // =========================================================================
      if (style === 'prism') {
        ctx.save()
        const modeAlpha = darkMode ? 0.92 : 0.72

        for (let i = 0; i < shards.length; i++) {
          const p = shards[i]
          const [fx, fy] = curlFlow(p.x * 0.65, p.y * 0.65, time * 0.35)
          p.x += (p.vx * 0.5 + fx * 12) * spd * dt
          p.y += (p.vy * 0.65 + fy * 8) * spd * dt
          p.rot += p.vrot * spd * dt
          p.tilt += p.vtilt * spd * dt

          const pad = p.size * 3 + 30
          if (p.x < -pad) p.x = width + pad
          if (p.x > width + pad) p.x = -pad
          if (p.y < -pad) p.y = height + pad
          if (p.y > height + pad) p.y = -pad

          const rx = p.x - parX * p.z * 1.15
          const ry = p.y - parY * p.z
          const [r, g, b] = prismPalette[p.colorIdx]
          const tiltCos = Math.cos(p.tilt)
          const tiltSin = Math.sin(p.tilt)

          // Soft ambient caustic glow behind hero crystals
          if (darkMode && p.z > 0.55) {
            ctx.save()
            ctx.globalCompositeOperation = 'lighter'
            ctx.globalAlpha = p.alpha * (0.22 + 0.16 * beatWave)
            const hRad = p.size * 2.8
            ctx.drawImage(prismHaloSprites[p.colorIdx], rx - hRad, ry - hRad, hRad * 2, hRad * 2)
            ctx.restore()
          }

          // 3D faceted crystal geometry: apex, base, left wing, right wing, internal ridge vertex
          const h = p.size * p.elongation
          const w = p.size * (0.52 + 0.22 * Math.abs(tiltCos))
          const ridgeX = w * (0.26 * tiltSin + p.asymmetry)
          const ridgeY = -h * 0.12

          ctx.save()
          ctx.translate(rx, ry)
          ctx.rotate(p.rot)

          // Facet 1 (Upper-left lit facet — catches top-left key light)
          const lit1 = 0.42 + 0.45 * Math.max(0, Math.cos(p.tilt - 0.6))
          ctx.beginPath()
          ctx.moveTo(0, -h)
          ctx.lineTo(-w, 0)
          ctx.lineTo(ridgeX, ridgeY)
          ctx.closePath()
          ctx.fillStyle = darkMode
            ? `rgba(${Math.min(255, r + 60)},${Math.min(255, g + 60)},${Math.min(255, b + 60)},${p.alpha * lit1 * 0.52 * modeAlpha})`
            : `rgba(${r},${g},${b},${p.alpha * lit1 * 0.42 * modeAlpha})`
          ctx.fill()

          // Facet 2 (Upper-right dichroic chromatic-shifted facet)
          const lit2 = 0.25 + 0.45 * Math.max(0, Math.sin(p.tilt + 0.4))
          ctx.beginPath()
          ctx.moveTo(0, -h)
          ctx.lineTo(w, 0)
          ctx.lineTo(ridgeX, ridgeY)
          ctx.closePath()
          ctx.fillStyle = `rgba(${Math.min(255, r + 40)},${Math.max(0, g - 20)},${Math.min(255, b + 55)},${p.alpha * lit2 * 0.46 * modeAlpha})`
          ctx.fill()

          // Facet 3 (Lower-left shadow glass body)
          ctx.beginPath()
          ctx.moveTo(0, h)
          ctx.lineTo(-w, 0)
          ctx.lineTo(ridgeX, ridgeY)
          ctx.closePath()
          ctx.fillStyle = `rgba(${Math.max(0, r - 35)},${Math.max(0, g - 25)},${Math.min(255, b + 20)},${p.alpha * 0.26 * modeAlpha})`
          ctx.fill()

          // Facet 4 (Lower-right reflected bounce facet)
          ctx.beginPath()
          ctx.moveTo(0, h)
          ctx.lineTo(w, 0)
          ctx.lineTo(ridgeX, ridgeY)
          ctx.closePath()
          ctx.fillStyle = `rgba(${r},${Math.min(255, g + 35)},${Math.min(255, b + 35)},${p.alpha * 0.34 * modeAlpha})`
          ctx.fill()

          // Subtle chromatic dispersion bevel edges (cyan + rose offset micro-rims)
          ctx.lineWidth = 0.75
          ctx.beginPath()
          ctx.moveTo(0, -h)
          ctx.lineTo(w, 0)
          ctx.lineTo(0, h)
          ctx.lineTo(-w, 0)
          ctx.closePath()
          ctx.strokeStyle = darkMode
            ? `rgba(255,255,255,${p.alpha * (0.48 + 0.24 * lit1)})`
            : `rgba(${r},${g},${b},${p.alpha * 0.55})`
          ctx.stroke()

          // Internal facet ridge hairline
          ctx.beginPath()
          ctx.moveTo(0, -h)
          ctx.lineTo(ridgeX, ridgeY)
          ctx.lineTo(0, h)
          ctx.moveTo(-w, 0)
          ctx.lineTo(ridgeX, ridgeY)
          ctx.lineTo(w, 0)
          ctx.strokeStyle = darkMode
            ? `rgba(220,242,255,${p.alpha * 0.34})`
            : `rgba(255,255,255,${p.alpha * 0.48})`
          ctx.lineWidth = 0.55
          ctx.stroke()

          // Periodic sharp specular diamond glint when facet hits light angle
          const glint = Math.pow(Math.max(0, Math.sin(time * 1.4 + p.glintPhase)), 12)
          if (glint > 0.08) {
            ctx.globalCompositeOperation = darkMode ? 'lighter' : 'source-over'
            ctx.globalAlpha = Math.min(0.95, glint * (0.85 + 0.3 * beatWave))
            const gSize = p.size * (2.6 + glint * 2.2)
            ctx.drawImage(prismGlintSprites[p.colorIdx], ridgeX - gSize / 2, ridgeY - gSize / 2, gSize, gSize)
          }
          ctx.restore()
        }
        ctx.restore()
        return
      }

      // =========================================================================
      // 4. AURORA — Volumetric Flowing Silk Northern-Lights Curtains + Shimmer Rays
      // =========================================================================
      if (style === 'aurora') {
        ctx.save()
        ctx.globalCompositeOperation = darkMode ? 'screen' : 'source-over'

        const segments = Math.max(28, Math.min(64, Math.round(width / 28)))
        const stepX = width / segments

        for (let c = 0; c < auroraCurtains.length; c++) {
          const cur = auroraCurtains[c]
          const baseY = cur.baseY * height - parY * (0.45 + c * 0.18)
          const tPhase = time * cur.speed + cur.phase
          const breath = 1 + 0.18 * Math.sin(time * 0.65 + c * 1.3) + 0.25 * beatWave
          const curOpacity = cur.opacity * breath

          // Compute upper & lower organic undulating silk ridge curves
          const ptsX: number[] = []
          const ptsY: number[] = []
          const ptsH: number[] = []

          for (let s = 0; s <= segments; s++) {
            const u = s / segments
            const x = s * stepX
            const wave =
              Math.sin(u * Math.PI * 2 * cur.freq1 + tPhase) * cur.amp1 +
              Math.sin(u * Math.PI * 2 * cur.freq2 - tPhase * 1.35 + c) * cur.amp2 +
              Math.cos(u * Math.PI * 3.2 + tPhase * 0.6) * 14
            const localHeight =
              cur.height * (0.68 + 0.38 * Math.sin(u * Math.PI * 2.1 - tPhase * 0.8 + c * 2)) * (0.85 + 0.25 * densityFactor)
            ptsX.push(x)
            ptsY.push(baseY + wave)
            ptsH.push(localHeight)
          }

          // Fill translucent volumetric vertical curtain gradient
          const [rA, gA, bA] = cur.colorA
          const [rB, gB, bB] = cur.colorB
          const topY = Math.min(...ptsY) - cur.height
          const botY = Math.max(...ptsY) + 40
          const grad = ctx.createLinearGradient(0, botY, 0, topY)
          grad.addColorStop(0, `rgba(${rA},${gA},${bA},0)`)
          grad.addColorStop(0.14, `rgba(${rA},${gA},${bA},${curOpacity * 0.95})`)
          grad.addColorStop(0.45, `rgba(${rB},${gB},${bB},${curOpacity * 0.52})`)
          grad.addColorStop(0.82, `rgba(${rB},${gB},${bB},${curOpacity * 0.12})`)
          grad.addColorStop(1, `rgba(${rB},${gB},${bB},0)`)

          ctx.beginPath()
          ctx.moveTo(ptsX[0], ptsY[0])
          for (let s = 1; s <= segments; s++) {
            ctx.lineTo(ptsX[s], ptsY[s])
          }
          for (let s = segments; s >= 0; s--) {
            ctx.lineTo(ptsX[s], ptsY[s] - ptsH[s])
          }
          ctx.closePath()
          ctx.fillStyle = grad
          ctx.fill()

          // Luminous ionized lower curtain ridge filament + subtle vertical shimmer striations
          ctx.beginPath()
          ctx.moveTo(ptsX[0], ptsY[0])
          for (let s = 1; s <= segments; s++) {
            ctx.lineTo(ptsX[s], ptsY[s])
          }
          ctx.strokeStyle = `rgba(${Math.min(255, rA + 70)},${Math.min(255, gA + 70)},${Math.min(255, bA + 70)},${curOpacity * 0.85})`
          ctx.lineWidth = 2.2
          ctx.stroke()

          // Dancing vertical ionized aurora rays along the curtain fold
          for (let s = 2; s < segments - 1; s += 2) {
            const rayPulse = 0.5 + 0.5 * Math.sin(time * 1.8 + s * 0.75 + c * 2.1)
            if (rayPulse < 0.32) continue
            const rx = ptsX[s]
            const ry = ptsY[s]
            const rh = ptsH[s] * (0.45 + 0.45 * rayPulse)
            const rayGrad = ctx.createLinearGradient(rx, ry, rx, ry - rh)
            rayGrad.addColorStop(0, `rgba(${rA},${gA},${bA},${curOpacity * rayPulse * 0.55})`)
            rayGrad.addColorStop(0.55, `rgba(${rB},${gB},${bB},${curOpacity * rayPulse * 0.2})`)
            rayGrad.addColorStop(1, `rgba(${rB},${gB},${bB},0)`)
            ctx.strokeStyle = rayGrad
            ctx.lineWidth = Math.max(4, stepX * 0.45)
            ctx.beginPath()
            ctx.moveTo(rx, ry)
            ctx.lineTo(rx + Math.sin(tPhase + s * 0.2) * 8, ry - rh)
            ctx.stroke()
          }
        }

        // Subtle ethereal floating mist motes
        ctx.globalCompositeOperation = darkMode ? 'lighter' : 'source-over'
        for (let i = 0; i < auroraDust.length; i++) {
          const p = auroraDust[i]
          const [fx, fy] = curlFlow(p.x, p.y, time * 0.35)
          p.x += fx * 10 * spd * dt
          p.y += (fy * 8 - 5) * spd * dt
          if (p.x < -20) p.x = width + 20
          if (p.x > width + 20) p.x = -20
          if (p.y < -20) p.y = height + 20
          if (p.y > height + 20) p.y = -20
          const tw = 0.4 + 0.6 * Math.sin(time * 1.4 + p.phase)
          const [r, g, b] = starPalette[p.colorIdx % starPalette.length]
          ctx.fillStyle = `rgba(${r},${g},${b},${(darkMode ? 0.34 : 0.2) * tw * (1 + 0.3 * beatWave)})`
          ctx.beginPath()
          ctx.arc(p.x - parX * p.z, p.y - parY * p.z, 1.0 + p.z * 1.4, 0, Math.PI * 2)
          ctx.fill()
        }
        ctx.restore()
        return
      }

      // =========================================================================
      // 5. SPARKS — Filmic Rising Thermal Embers with Curved Luminous Filaments
      // =========================================================================
      if (style === 'sparks') {
        ctx.save()
        ctx.globalCompositeOperation = darkMode ? 'lighter' : 'source-over'
        const modeAlpha = darkMode ? 1.0 : 0.72
        const maxTrail = 8

        for (let i = 0; i < embers.length; i++) {
          const e = embers[i]
          e.life += dt * (0.75 + 0.35 * spd)
          if (e.life >= e.maxLife || e.y < -40) {
            embers[i] = spawnEmber(false)
            continue
          }

          // Rising thermal buoyancy + turbulent curl eddies
          const [fx, fy] = curlFlow(e.x * 1.15, e.y * 1.15, time * 0.95)
          const turb = 68 * e.z
          e.vx += (fx * turb - e.vx * 1.8) * dt
          e.vy += (fy * turb * 0.55 - (22 + 38 * e.z) * (1 + 0.35 * beatWave) - e.vy * 0.65) * dt

          // Pointer thermal draft
          if (pointerActive) {
            const dx = e.x - smoothPtrX
            const dy = e.y - smoothPtrY
            const d2 = dx * dx + dy * dy
            if (d2 < 24000 && d2 > 1) {
              const f = 1 - Math.sqrt(d2) / 155
              e.vx += ptrVx * 0.55 * f
              e.vy += ptrVy * 0.45 * f
            }
          }

          e.x += e.vx * spd * dt
          e.y += e.vy * spd * dt

          if (e.x < -30) e.x = width + 30
          if (e.x > width + 30) e.x = -30

          e.trail.push({ x: e.x, y: e.y })
          if (e.trail.length > maxTrail) e.trail.shift()

          const lifeRatio = e.life / e.maxLife
          const env = lifeRatio < 0.14 ? lifeRatio / 0.14 : Math.pow(1 - (lifeRatio - 0.14) / 0.86, 1.35)
          const flicker = 0.72 + 0.28 * Math.sin(time * 9.5 + e.phase)
          const a = Math.min(0.96, e.alpha * env * flicker * modeAlpha * (1 + 0.28 * beatWave))
          if (a <= 0.02) continue

          const [r, g, b] = sparkPalette[e.colorIdx]

          // Draw smooth tapered curved filament trail
          if (e.trail.length >= 2) {
            for (let t = 1; t < e.trail.length; t++) {
              const p0 = e.trail[t - 1]
              const p1 = e.trail[t]
              // Skip wrap-around jump
              if (Math.abs(p1.x - p0.x) > 120 || Math.abs(p1.y - p0.y) > 120) continue
              const frac = t / (e.trail.length - 1)
              ctx.strokeStyle = `rgba(${r},${g},${b},${a * frac * frac * 0.72})`
              ctx.lineWidth = Math.max(0.6, e.size * frac * 0.95)
              ctx.lineCap = 'round'
              ctx.beginPath()
              ctx.moveTo(p0.x - parX * e.z, p0.y - parY * e.z)
              ctx.lineTo(p1.x - parX * e.z, p1.y - parY * e.z)
              ctx.stroke()
            }
          }

          // Incandescent ember core + soft optical bloom halo
          const rx = e.x - parX * e.z
          const ry = e.y - parY * e.z
          const rad = e.size * (3.4 + 0.9 * beatWave)
          ctx.globalAlpha = a
          ctx.drawImage(sparkCoreSprites[e.colorIdx], rx - rad, ry - rad, rad * 2, rad * 2)
        }
        ctx.restore()
      }
    }

    rafId = requestAnimationFrame(draw)
    return () => {
      cancelAnimationFrame(rafId)
      window.removeEventListener('resize', resize)
      window.removeEventListener('pointermove', onPointerMove)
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
