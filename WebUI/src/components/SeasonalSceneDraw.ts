import type { SeasonalSceneDensity, WinterSceneElements } from '@/lib/seasonal'

function seeded(n: number): number {
  const x = Math.sin(n * 127.1 + 311.7) * 43758.5453123
  return x - Math.floor(x)
}

export type ScenePuff = {
  x: number
  y: number
  vx: number
  vy: number
  life: number
  maxLife: number
  size: number
}

export type WinterActor = {
  kind: 'santa' | 'shoveler' | 'pusher' | 'reindeer'
  x: number
  dir: 1 | -1
  speed: number
  phase: number
  scale: number
  pauseTimer: number
  actionCycle: number
  accentColor: string
  hatColor: string
}

export type WinterProp = {
  kind: 'tree' | 'gift'
  u: number // 0..1 normalized within safe bottom stage zone
  scale: number
  seed: number
  colorA: string
  colorB: string
}

export type SpringGrassBlade = {
  u: number // 0..1 across full bottom width (scaled shorter under sidebar)
  height: number
  lean: number
  width: number
  hue: string
  phase: number
}

export type SpringFlower = {
  u: number
  stemH: number
  headR: number
  kind: 'daisy' | 'tulip' | 'blossom' | 'buttercup'
  color: string
  centerColor: string
  phase: number
}

export type SeasonalSceneState = {
  winterActors: WinterActor[]
  winterProps: WinterProp[]
  springGrass: SpringGrassBlade[]
  springFlowers: SpringFlower[]
  puffs: ScenePuff[]
}

const GIFT_PALETTES: readonly [string, string][] = [
  ['#dc2626', '#fbbf24'], // crimson + gold
  ['#15803d', '#fef3c7'], // pine green + cream
  ['#2563eb', '#e2e8f0'], // winter blue + silver
  ['#db2777', '#fde68a'], // berry rose + champagne
  ['#d97706', '#ffffff'], // warm amber + snow white
]

const CREW_HATS = ['#2563eb', '#059669', '#d97706', '#7c3aed', '#0284c7']
const CREW_COATS = ['#1d4ed8', '#0f766e', '#b45309', '#4f46e5', '#0369a1']

/**
 * Returns the horizontal safe zone [minX, maxX] so characters & trees sit cleanly along
 * the bottom edge beneath the player dock and NEVER touch sidebar text (left ~215px on wide screens).
 */
export function getSafeSceneBounds(width: number): { minX: number; maxX: number; isMini: boolean } {
  const isMini = width < 640
  if (isMini) {
    return { minX: 16, maxX: Math.max(48, width - 16), isMini: true }
  }
  const sidebarSafe = width >= 920 ? 228 : 88
  return { minX: sidebarSafe, maxX: Math.max(sidebarSafe + 120, width - 26), isMini: false }
}

export function createSeasonalSceneState(
  width: number,
  density: SeasonalSceneDensity,
  elements: WinterSceneElements,
): SeasonalSceneState {
  const { minX, maxX, isMini } = getSafeSceneBounds(width)
  const span = Math.max(120, maxX - minX)

  const densityIdx = density === 'sparse' ? 0 : density === 'rich' ? 2 : 1

  // --- Winter Props (Mini Christmas Trees & Wrapped Gifts) ---
  const winterProps: WinterProp[] = []
  const treeCount = elements.trees
    ? isMini
      ? [1, 2, 3][densityIdx]
      : [2, 4, 7][densityIdx]
    : 0
  const giftCount = elements.gifts
    ? isMini
      ? [1, 2, 3][densityIdx]
      : [2, 5, 9][densityIdx]
    : 0

  for (let i = 0; i < treeCount; i++) {
    // Spread naturally near left/right clusters and gentle spacing across bottom strip
    const baseU = treeCount === 1 ? 0.16 : (i + 0.35 + seeded(i * 5.3 + 2) * 0.3) / treeCount
    winterProps.push({
      kind: 'tree',
      u: Math.max(0.03, Math.min(0.97, baseU)),
      scale: (isMini ? 0.56 : 0.84) + seeded(i * 7.1 + 9) * (isMini ? 0.16 : 0.28),
      seed: i * 17 + 3,
      colorA: i % 2 === 0 ? '#166534' : '#14532d',
      colorB: '#22c55e',
    })
  }

  for (let i = 0; i < giftCount; i++) {
    const pal = GIFT_PALETTES[i % GIFT_PALETTES.length]
    let u = (i + 0.5) / Math.max(1, giftCount)
    // Cluster near trees when trees are enabled
    if (treeCount > 0) {
      const anchor = winterProps[i % treeCount].u
      const side = i % 2 === 0 ? -1 : 1
      u = anchor + side * (0.025 + seeded(i * 11.7 + 4) * 0.042)
    } else {
      u = 0.06 + seeded(i * 9.3 + 5) * 0.88
    }
    winterProps.push({
      kind: 'gift',
      u: Math.max(0.02, Math.min(0.98, u)),
      scale: (isMini ? 0.58 : 0.82) + seeded(i * 4.7 + 8) * 0.26,
      seed: i * 23 + 7,
      colorA: pal[0],
      colorB: pal[1],
    })
  }

  // --- Winter Animated Characters ---
  const winterActors: WinterActor[] = []
  const charScale = isMini ? 0.58 : 0.94

  if (elements.santa) {
    winterActors.push({
      kind: 'santa',
      x: minX + span * 0.24,
      dir: 1,
      speed: isMini ? 14 : 20,
      phase: 0.4,
      scale: charScale * 1.04,
      pauseTimer: 0,
      actionCycle: 0,
      accentColor: '#dc2626',
      hatColor: '#b91c1c',
    })
  }

  if (elements.reindeer) {
    const deerCount = isMini ? 1 : [1, 1, 2][densityIdx]
    for (let i = 0; i < deerCount; i++) {
      winterActors.push({
        kind: 'reindeer',
        x: minX + span * (i === 0 ? 0.72 : 0.38),
        dir: i % 2 === 0 ? -1 : 1,
        speed: (isMini ? 18 : 26) + i * 4,
        phase: i * 2.1,
        scale: charScale * (0.94 + i * 0.08),
        pauseTimer: 0,
        actionCycle: i * 1.4,
        accentColor: '#dc2626',
        hatColor: '#92400e',
      })
    }
  }

  if (elements.snowCrew) {
    const pusherCount = isMini ? 1 : [1, 1, 2][densityIdx]
    const shovelerCount = isMini ? (densityIdx >= 1 ? 1 : 0) : [0, 1, 2][densityIdx]
    // Always keep at least 1 shoveler in sparse mode if user enabled snowCrew (swap with pusher if needed -> 1 shoveler + 1 pusher in balanced)
    const finalPushers = densityIdx === 0 && !isMini ? 1 : pusherCount
    const finalShovelers = densityIdx === 0 && !isMini ? 1 : shovelerCount

    for (let i = 0; i < finalPushers; i++) {
      winterActors.push({
        kind: 'pusher',
        x: minX + span * (0.48 + i * 0.24),
        dir: i % 2 === 0 ? 1 : -1,
        speed: (isMini ? 12 : 17) + i * 2.5,
        phase: i * 1.7 + 0.8,
        scale: charScale * 0.92,
        pauseTimer: 0,
        actionCycle: i * 1.2,
        accentColor: CREW_COATS[i % CREW_COATS.length],
        hatColor: CREW_HATS[i % CREW_HATS.length],
      })
    }

    for (let i = 0; i < finalShovelers; i++) {
      winterActors.push({
        kind: 'shoveler',
        x: minX + span * (0.61 - i * 0.28),
        dir: i % 2 === 0 ? -1 : 1,
        speed: isMini ? 8 : 11,
        phase: i * 2.6 + 1.1,
        scale: charScale * 0.92,
        pauseTimer: 1.4 + i * 0.8,
        actionCycle: i * 2.1,
        accentColor: CREW_COATS[(i + 2) % CREW_COATS.length],
        hatColor: CREW_HATS[(i + 2) % CREW_HATS.length],
      })
    }
  }

  // --- Spring Flora (Swaying Grass Tufts & Blooming Spring Flowers) ---
  const grassCount = isMini ? [22, 42, 68][densityIdx] : [48, 96, 155][densityIdx]
  const flowerCount = isMini ? [5, 10, 17][densityIdx] : [11, 24, 42][densityIdx]

  const grassHues = ['#4ade80', '#34d399', '#22c55e', '#86efac', '#10b981']
  const springGrass: SpringGrassBlade[] = Array.from({ length: grassCount }, (_, i) => {
    const u = (i + seeded(i * 3.1 + 1) * 0.85) / grassCount
    return {
      u: Math.max(0.005, Math.min(0.995, u)),
      height: (isMini ? 7 : 11) + seeded(i * 7.3 + 2) * (isMini ? 8 : 13),
      lean: (seeded(i * 5.9 + 3) - 0.5) * 8,
      width: (isMini ? 1.1 : 1.5) + seeded(i * 2.7 + 4) * 1.1,
      hue: grassHues[i % grassHues.length],
      phase: seeded(i * 11.1 + 5) * Math.PI * 2,
    }
  })

  const flowerDefs: readonly { kind: SpringFlower['kind']; color: string; center: string }[] = [
    { kind: 'blossom', color: '#fbcfe8', center: '#f472b6' },
    { kind: 'daisy', color: '#ffffff', center: '#facc15' },
    { kind: 'tulip', color: '#f472b6', center: '#fde68a' },
    { kind: 'buttercup', color: '#fde047', center: '#f59e0b' },
    { kind: 'tulip', color: '#c4b5fd', center: '#fef08a' },
    { kind: 'blossom', color: '#ffd6e7', center: '#fb7185' },
  ]

  const springFlowers: SpringFlower[] = Array.from({ length: flowerCount }, (_, i) => {
    const def = flowerDefs[i % flowerDefs.length]
    const u = (i + 0.25 + seeded(i * 8.3 + 11) * 0.5) / flowerCount
    return {
      u: Math.max(0.02, Math.min(0.98, u)),
      stemH: (isMini ? 10 : 15) + seeded(i * 6.7 + 13) * (isMini ? 7 : 12),
      headR: (isMini ? 2.8 : 4.1) + seeded(i * 4.3 + 17) * (isMini ? 1.4 : 2.1),
      kind: def.kind,
      color: def.color,
      centerColor: def.center,
      phase: seeded(i * 9.7 + 19) * Math.PI * 2,
    }
  })

  return { winterActors, winterProps, springGrass, springFlowers, puffs: [] }
}

function drawMiniChristmasTree(
  ctx: CanvasRenderingContext2D,
  x: number,
  groundY: number,
  scale: number,
  t: number,
  seed: number,
  dark: boolean,
) {
  ctx.save()
  ctx.translate(x, groundY)
  ctx.scale(scale, scale)

  // Soft snow shadow under tree
  ctx.fillStyle = dark ? 'rgba(15, 23, 42, 0.36)' : 'rgba(71, 85, 105, 0.2)'
  ctx.beginPath()
  ctx.ellipse(0, 1, 11, 2.8, 0, 0, Math.PI * 2)
  ctx.fill()

  // Trunk
  ctx.fillStyle = '#78350f'
  ctx.fillRect(-2.2, -5.5, 4.4, 6)

  // 3 layered Nordic pine tiers with snow frosting
  const tiers = [
    { y: -5, w: 12.5, h: 11, c: '#14532d' },
    { y: -12, w: 10.2, h: 10.5, c: '#166534' },
    { y: -18.5, w: 7.4, h: 9.5, c: '#15803d' },
  ]
  for (const tier of tiers) {
    ctx.fillStyle = tier.c
    ctx.beginPath()
    ctx.moveTo(0, tier.y - tier.h)
    ctx.lineTo(tier.w, tier.y)
    ctx.quadraticCurveTo(0, tier.y + 2.2, -tier.w, tier.y)
    ctx.closePath()
    ctx.fill()

    // Crisp snow dusting along the tips
    ctx.fillStyle = 'rgba(248, 252, 255, 0.92)'
    ctx.beginPath()
    ctx.moveTo(0, tier.y - tier.h)
    ctx.lineTo(tier.w * 0.48, tier.y - tier.h * 0.45)
    ctx.quadraticCurveTo(0, tier.y - tier.h * 0.32, -tier.w * 0.48, tier.y - tier.h * 0.45)
    ctx.closePath()
    ctx.fill()
  }

  // Twinkling warm fairy lights
  const bulbs = [
    { bx: -4.8, by: -8.5, c: '#fbbf24' },
    { bx: 4.2, by: -7.8, c: '#f87171' },
    { bx: -3.2, by: -14.8, c: '#7dd3fc' },
    { bx: 3.1, by: -14.2, c: '#fde047' },
    { bx: 0.4, by: -20.5, c: '#fb7185' },
  ]
  for (let i = 0; i < bulbs.length; i++) {
    const b = bulbs[i]
    const pulse = 0.55 + 0.45 * Math.sin(t * 2.8 + seed + i * 1.9)
    ctx.fillStyle = b.c
    ctx.globalAlpha = pulse
    ctx.beginPath()
    ctx.arc(b.bx, b.by, 1.35, 0, Math.PI * 2)
    ctx.fill()
  }
  ctx.globalAlpha = 1

  // Golden star topper with subtle glow
  const starPulse = 0.78 + 0.22 * Math.sin(t * 3.1 + seed)
  ctx.fillStyle = `rgba(253, 224, 71, ${starPulse.toFixed(2)})`
  ctx.shadowColor = 'rgba(251, 191, 36, 0.85)'
  ctx.shadowBlur = 5
  ctx.beginPath()
  for (let i = 0; i < 10; i++) {
    const r = i % 2 === 0 ? 3.2 : 1.4
    const ang = -Math.PI / 2 + (i * Math.PI) / 5
    const sx = Math.cos(ang) * r
    const sy = -29 + Math.sin(ang) * r
    if (i === 0) ctx.moveTo(sx, sy)
    else ctx.lineTo(sx, sy)
  }
  ctx.closePath()
  ctx.fill()

  ctx.restore()
}

function drawGiftBox(
  ctx: CanvasRenderingContext2D,
  x: number,
  groundY: number,
  scale: number,
  boxColor: string,
  ribbonColor: string,
) {
  ctx.save()
  ctx.translate(x, groundY)
  ctx.scale(scale, scale)

  // Shadow
  ctx.fillStyle = 'rgba(15, 23, 42, 0.26)'
  ctx.beginPath()
  ctx.ellipse(0, 0.8, 6.2, 1.8, 0, 0, Math.PI * 2)
  ctx.fill()

  // Box body
  ctx.fillStyle = boxColor
  ctx.beginPath()
  ctx.roundRect(-5.2, -9.2, 10.4, 9.2, 1.8)
  ctx.fill()

  // Vertical & horizontal ribbon
  ctx.fillStyle = ribbonColor
  ctx.fillRect(-1.2, -9.2, 2.4, 9.2)
  ctx.fillRect(-5.2, -5.8, 10.4, 2.0)

  // Little bow loops on top
  ctx.strokeStyle = ribbonColor
  ctx.lineWidth = 1.4
  ctx.beginPath()
  ctx.ellipse(-2.1, -10.3, 2.0, 1.2, -0.35, 0, Math.PI * 2)
  ctx.ellipse(2.1, -10.3, 2.0, 1.2, 0.35, 0, Math.PI * 2)
  ctx.stroke()

  // Tiny snow speck on top corner
  ctx.fillStyle = 'rgba(255, 255, 255, 0.9)'
  ctx.beginPath()
  ctx.ellipse(-2.6, -9.0, 2.2, 0.9, 0, 0, Math.PI * 2)
  ctx.fill()

  ctx.restore()
}

/**
 * Classic cozy Santa Claus WITHOUT any cane — carrying a small red gift sack on his back,
 * walking rhythmically along the snowbank and waving warmly when pausing.
 */
function drawSanta(
  ctx: CanvasRenderingContext2D,
  actor: WinterActor,
  groundY: number,
  t: number,
) {
  const walking = actor.pauseTimer <= 0
  const stride = walking ? Math.sin(t * 7.2 + actor.phase) : 0
  const bob = walking ? Math.abs(Math.sin(t * 7.2 + actor.phase)) * 1.4 : Math.sin(t * 2.5) * 0.4

  ctx.save()
  ctx.translate(actor.x, groundY)
  ctx.scale(actor.dir * actor.scale, actor.scale)

  // Soft snow shadow
  ctx.fillStyle = 'rgba(15, 23, 42, 0.28)'
  ctx.beginPath()
  ctx.ellipse(0, 1, 8.5, 2.2, 0, 0, Math.PI * 2)
  ctx.fill()

  ctx.translate(0, -bob)

  // Cozy plump gift sack slung behind his shoulder
  ctx.fillStyle = '#991b1b'
  ctx.beginPath()
  ctx.ellipse(-6.2, -13.5, 5.4, 6.2, -0.25, 0, Math.PI * 2)
  ctx.fill()
  // Sack tie & peek of a tiny gold ribbon
  ctx.strokeStyle = '#fbbf24'
  ctx.lineWidth = 1.3
  ctx.beginPath()
  ctx.moveTo(-4.8, -18.5)
  ctx.lineTo(-2.5, -17.2)
  ctx.stroke()

  // Little black boots stepping
  ctx.fillStyle = '#1e293b'
  ctx.beginPath()
  ctx.ellipse(-2.6 - stride * 2.4, -1.6, 2.6, 1.7, 0, 0, Math.PI * 2)
  ctx.ellipse(2.8 + stride * 2.4, -1.6, 2.6, 1.7, 0, 0, Math.PI * 2)
  ctx.fill()

  // Crimson coat body
  ctx.fillStyle = '#dc2626'
  ctx.beginPath()
  ctx.moveTo(-6.4, -4.2)
  ctx.quadraticCurveTo(-5.8, -17.5, 0, -18.2)
  ctx.quadraticCurveTo(6.2, -17.5, 6.6, -4.2)
  ctx.closePath()
  ctx.fill()

  // White fur coat hem & center trim
  ctx.fillStyle = '#ffffff'
  ctx.beginPath()
  ctx.roundRect(-6.8, -5.6, 13.6, 2.6, 1.3)
  ctx.fill()
  ctx.fillRect(-1.1, -16.5, 2.2, 11.2)

  // Black belt & gold buckle
  ctx.fillStyle = '#0f172a'
  ctx.fillRect(-5.9, -10.8, 11.8, 2.1)
  ctx.fillStyle = '#fbbf24'
  ctx.fillRect(0.2, -11.0, 2.8, 2.5)

  // Front arm (swinging gently while walking, waving warmly while paused — NO cane!)
  const waveAngle = walking ? stride * 0.35 : -0.85 + Math.sin(t * 7.5) * 0.28
  ctx.save()
  ctx.translate(3.2, -14.8)
  ctx.rotate(waveAngle)
  ctx.strokeStyle = '#dc2626'
  ctx.lineWidth = 3.2
  ctx.lineCap = 'round'
  ctx.beginPath()
  ctx.moveTo(0, 0)
  ctx.lineTo(3.8, 4.2)
  ctx.stroke()
  // White cuff & mitten
  ctx.fillStyle = '#ffffff'
  ctx.beginPath()
  ctx.arc(3.8, 4.2, 1.7, 0, Math.PI * 2)
  ctx.fill()
  ctx.restore()

  // Warm rosy face
  ctx.fillStyle = '#fed7aa'
  ctx.beginPath()
  ctx.arc(0.4, -20.6, 4.2, 0, Math.PI * 2)
  ctx.fill()

  // Fluffy white beard & rosy nose
  ctx.fillStyle = '#ffffff'
  ctx.beginPath()
  ctx.arc(1.2, -18.3, 4.2, 0, Math.PI)
  ctx.fill()
  ctx.beginPath()
  ctx.arc(-0.8, -18.5, 2.6, 0, Math.PI * 2)
  ctx.arc(2.6, -18.5, 2.5, 0, Math.PI * 2)
  ctx.fill()
  ctx.fillStyle = '#fb7185'
  ctx.beginPath()
  ctx.arc(3.4, -20.5, 1.0, 0, Math.PI * 2)
  ctx.fill()
  // Bright eye
  ctx.fillStyle = '#0f172a'
  ctx.beginPath()
  ctx.arc(2.2, -21.4, 0.75, 0, Math.PI * 2)
  ctx.fill()

  // Santa hat + drooping pom-pom
  ctx.fillStyle = '#dc2626'
  ctx.beginPath()
  ctx.moveTo(-4.4, -22.8)
  ctx.quadraticCurveTo(0, -30.5, 4.4, -22.8)
  ctx.closePath()
  ctx.fill()
  ctx.beginPath()
  ctx.moveTo(-1.2, -27.2)
  ctx.quadraticCurveTo(-5.8, -28.2, -6.4, -24.5)
  ctx.lineWidth = 2.6
  ctx.strokeStyle = '#dc2626'
  ctx.lineCap = 'round'
  ctx.stroke()
  // Hat white trim + pom-pom
  ctx.fillStyle = '#ffffff'
  ctx.beginPath()
  ctx.roundRect(-4.8, -24.2, 9.6, 2.4, 1.2)
  ctx.fill()
  ctx.beginPath()
  ctx.arc(-6.6, -24.2, 1.9, 0, Math.PI * 2)
  ctx.fill()

  ctx.restore()
}

/**
 * Cute bundled snow-pusher figure leaning forward pushing a mini snow-pusher board + snow mound!
 */
function drawSnowPusher(
  ctx: CanvasRenderingContext2D,
  actor: WinterActor,
  groundY: number,
  t: number,
) {
  const step = Math.sin(t * 7.8 + actor.phase)
  const bob = Math.abs(step) * 1.1

  ctx.save()
  ctx.translate(actor.x, groundY)
  ctx.scale(actor.dir * actor.scale, actor.scale)

  // Shadow
  ctx.fillStyle = 'rgba(15, 23, 42, 0.25)'
  ctx.beginPath()
  ctx.ellipse(2, 1, 10, 2.1, 0, 0, Math.PI * 2)
  ctx.fill()

  // Rolling snow mound being pushed ahead!
  const moundR = 4.6 + Math.sin(t * 3.5 + actor.phase) * 0.45
  ctx.fillStyle = '#ffffff'
  ctx.beginPath()
  ctx.arc(13.5, -moundR + 1.2, moundR, 0, Math.PI * 2)
  ctx.fill()
  ctx.fillStyle = '#dbeafe'
  ctx.beginPath()
  ctx.arc(13.2, -moundR + 2.4, moundR * 0.65, 0.2, Math.PI - 0.2)
  ctx.fill()

  // Mini wooden/orange snow-pusher blade & handle
  ctx.strokeStyle = '#d97706'
  ctx.lineWidth = 1.6
  ctx.lineCap = 'round'
  ctx.beginPath()
  ctx.moveTo(2.4, -10.5 - bob * 0.5)
  ctx.lineTo(10.2, -3.5)
  ctx.stroke()
  ctx.fillStyle = '#f97316'
  ctx.beginPath()
  ctx.roundRect(9.2, -6.5, 2.4, 6.2, 1.0)
  ctx.fill()

  ctx.translate(0, -bob)

  // Boots stepping forward
  ctx.fillStyle = '#1e293b'
  ctx.beginPath()
  ctx.ellipse(-2.8 - step * 2.2, -1.5, 2.3, 1.5, 0, 0, Math.PI * 2)
  ctx.ellipse(2.2 + step * 2.2, -1.5, 2.3, 1.5, 0, 0, Math.PI * 2)
  ctx.fill()

  // Leaning winter parka
  ctx.save()
  ctx.rotate(0.16)
  ctx.fillStyle = actor.accentColor
  ctx.beginPath()
  ctx.roundRect(-4.6, -15.5, 9.2, 12.2, 4.2)
  ctx.fill()

  // Cozy fluttering scarf tail
  const scarfWave = Math.sin(t * 6 + actor.phase) * 1.4
  ctx.strokeStyle = '#f43f5e'
  ctx.lineWidth = 2.2
  ctx.beginPath()
  ctx.moveTo(-3.2, -14.2)
  ctx.quadraticCurveTo(-7.2, -13.5 + scarfWave, -9.2, -11.2 + scarfWave)
  ctx.stroke()

  // Arms pushing handle
  ctx.strokeStyle = actor.accentColor
  ctx.lineWidth = 2.6
  ctx.beginPath()
  ctx.moveTo(1.5, -12.2)
  ctx.lineTo(5.8, -9.8)
  ctx.stroke()

  // Head + knit beanie
  ctx.fillStyle = '#fed7aa'
  ctx.beginPath()
  ctx.arc(0.4, -18.5, 3.6, 0, Math.PI * 2)
  ctx.fill()
  ctx.fillStyle = actor.hatColor
  ctx.beginPath()
  ctx.arc(0.2, -19.6, 3.8, Math.PI, Math.PI * 2)
  ctx.fill()
  ctx.fillStyle = '#ffffff'
  ctx.beginPath()
  ctx.arc(-0.3, -23.6, 1.5, 0, Math.PI * 2)
  ctx.fill()
  ctx.restore()

  ctx.restore()
}

/**
 * Cute bundled snow-shoveling little helper scooping snow & tossing glittering snow puffs!
 */
function drawSnowShoveler(
  ctx: CanvasRenderingContext2D,
  actor: WinterActor,
  groundY: number,
  t: number,
) {
  const digging = actor.pauseTimer > 0
  const digPhase = (t * 2.4 + actor.phase) % (Math.PI * 2)
  const scoop = digging ? Math.sin(digPhase) : 0
  const walkStep = digging ? 0 : Math.sin(t * 6.8 + actor.phase)

  ctx.save()
  ctx.translate(actor.x, groundY)
  ctx.scale(actor.dir * actor.scale, actor.scale)

  // Shadow
  ctx.fillStyle = 'rgba(15, 23, 42, 0.25)'
  ctx.beginPath()
  ctx.ellipse(0, 1, 7.5, 2.0, 0, 0, Math.PI * 2)
  ctx.fill()

  // Boots
  ctx.fillStyle = '#1e293b'
  ctx.beginPath()
  ctx.ellipse(-2.2 - walkStep * 2, -1.4, 2.2, 1.4, 0, 0, Math.PI * 2)
  ctx.ellipse(2.4 + walkStep * 2, -1.4, 2.2, 1.4, 0, 0, Math.PI * 2)
  ctx.fill()

  // Body leans slightly into scoop
  ctx.save()
  ctx.rotate(digging ? 0.14 - scoop * 0.14 : 0.05)
  ctx.fillStyle = actor.accentColor
  ctx.beginPath()
  ctx.roundRect(-4.5, -15.2, 9.0, 12.2, 4.0)
  ctx.fill()

  // Scarf
  ctx.fillStyle = '#fbbf24'
  ctx.fillRect(-4.2, -15.2, 8.4, 2.1)

  // Head & beanie
  ctx.fillStyle = '#fed7aa'
  ctx.beginPath()
  ctx.arc(0.4, -18.4, 3.6, 0, Math.PI * 2)
  ctx.fill()
  ctx.fillStyle = actor.hatColor
  ctx.beginPath()
  ctx.arc(0.2, -19.4, 3.8, Math.PI, Math.PI * 2)
  ctx.fill()
  ctx.fillStyle = '#ffffff'
  ctx.beginPath()
  ctx.arc(0.2, -23.4, 1.5, 0, Math.PI * 2)
  ctx.fill()

  // Shovel pivoting up & down as they scoop and toss snow
  ctx.save()
  ctx.translate(3.0, -10.5)
  ctx.rotate(digging ? 0.45 - scoop * 0.72 : -0.35)
  ctx.strokeStyle = '#92400e'
  ctx.lineWidth = 1.6
  ctx.beginPath()
  ctx.moveTo(-2, 0)
  ctx.lineTo(8.5, 5.2)
  ctx.stroke()
  // Shovel scoop blade
  ctx.fillStyle = '#38bdf8'
  ctx.beginPath()
  ctx.roundRect(7.4, 3.4, 4.6, 3.4, 1.0)
  ctx.fill()
  // Little snow lump on shovel when lifting
  if (digging && scoop > 0.15) {
    ctx.fillStyle = '#ffffff'
    ctx.beginPath()
    ctx.arc(9.8, 3.2, 2.0, 0, Math.PI * 2)
    ctx.fill()
  }
  ctx.restore()

  ctx.restore()
  ctx.restore()
}

/**
 * Graceful little reindeer with warm chestnut coat, branching antlers, glowing red nose & cozy red scarf.
 */
function drawReindeer(
  ctx: CanvasRenderingContext2D,
  actor: WinterActor,
  groundY: number,
  t: number,
) {
  const trotting = actor.pauseTimer <= 0
  const gait = trotting ? Math.sin(t * 8.4 + actor.phase) : 0
  const hop = trotting ? Math.abs(Math.sin(t * 8.4 + actor.phase)) * 1.4 : 0
  const headDip = trotting ? 0 : 0.26 + Math.sin(t * 3.0 + actor.phase) * 0.08

  ctx.save()
  ctx.translate(actor.x, groundY)
  ctx.scale(actor.dir * actor.scale, actor.scale)

  // Snow shadow
  ctx.fillStyle = 'rgba(15, 23, 42, 0.26)'
  ctx.beginPath()
  ctx.ellipse(0, 1, 10.5, 2.2, 0, 0, Math.PI * 2)
  ctx.fill()

  ctx.translate(0, -hop)

  // 4 slender legs trotting
  ctx.strokeStyle = '#78350f'
  ctx.lineWidth = 2.0
  ctx.lineCap = 'round'
  const legs = [
    { x: -5.2, swing: gait * 3.2 },
    { x: -2.8, swing: -gait * 2.6 },
    { x: 3.4, swing: -gait * 3.2 },
    { x: 5.4, swing: gait * 2.6 },
  ]
  for (const leg of legs) {
    ctx.beginPath()
    ctx.moveTo(leg.x, -8.5)
    ctx.lineTo(leg.x + leg.swing, -1.2)
    ctx.stroke()
  }

  // Little fluffy white tail
  ctx.fillStyle = '#fef3c7'
  ctx.beginPath()
  ctx.ellipse(-8.6, -11.8 + Math.sin(t * 9) * 0.4, 2.2, 1.5, -0.4, 0, Math.PI * 2)
  ctx.fill()

  // Warm chestnut body
  ctx.fillStyle = '#92400e'
  ctx.beginPath()
  ctx.ellipse(0, -10.5, 8.4, 4.6, 0, 0, Math.PI * 2)
  ctx.fill()
  // Soft cream belly highlight
  ctx.fillStyle = '#d6b28c'
  ctx.beginPath()
  ctx.ellipse(0.4, -8.2, 5.4, 2.0, 0, 0, Math.PI)
  ctx.fill()

  // Neck + Head pivoting (dips gently to sniff snow when paused)
  ctx.save()
  ctx.translate(6.2, -12.6)
  ctx.rotate(headDip)

  // Cozy crimson scarf around neck
  ctx.strokeStyle = '#dc2626'
  ctx.lineWidth = 2.4
  ctx.beginPath()
  ctx.moveTo(-2.5, 1.5)
  ctx.lineTo(2.4, 0.2)
  ctx.stroke()

  // Neck & head
  ctx.fillStyle = '#92400e'
  ctx.beginPath()
  ctx.roundRect(-2.0, -5.8, 4.2, 7.2, 2.0)
  ctx.fill()
  ctx.beginPath()
  ctx.ellipse(2.6, -6.2, 4.4, 2.8, 0.15, 0, Math.PI * 2)
  ctx.fill()

  // Ear
  ctx.beginPath()
  ctx.ellipse(-1.2, -7.8, 2.2, 1.1, -0.5, 0, Math.PI * 2)
  ctx.fill()

  // Branching antlers
  ctx.strokeStyle = '#5c2d0c'
  ctx.lineWidth = 1.35
  ctx.beginPath()
  ctx.moveTo(0.2, -8.2)
  ctx.lineTo(-1.2, -14.2)
  ctx.moveTo(-0.5, -11.2)
  ctx.lineTo(-3.0, -12.8)
  ctx.moveTo(1.2, -8.2)
  ctx.lineTo(2.2, -14.6)
  ctx.moveTo(1.7, -11.4)
  ctx.lineTo(4.2, -13.0)
  ctx.stroke()

  // Cute eye
  ctx.fillStyle = '#0f172a'
  ctx.beginPath()
  ctx.arc(3.2, -6.9, 0.75, 0, Math.PI * 2)
  ctx.fill()

  // Glowing Rudolph red nose!
  const noseGlow = 0.75 + 0.25 * Math.sin(t * 4.2 + actor.phase)
  ctx.fillStyle = `rgba(239, 68, 68, ${noseGlow.toFixed(2)})`
  ctx.shadowColor = 'rgba(239, 68, 68, 0.9)'
  ctx.shadowBlur = 5
  ctx.beginPath()
  ctx.arc(6.8, -5.8, 1.35, 0, Math.PI * 2)
  ctx.fill()

  ctx.restore()
  ctx.restore()
}

/**
 * Steps and renders all animated Winter scene props & characters strictly on the bottom snowbank
 * so they NEVER obscure text or UI controls.
 */
export function renderWinterScene(
  ctx: CanvasRenderingContext2D,
  state: SeasonalSceneState,
  width: number,
  height: number,
  driftHeightAt: (x: number) => number,
  dt: number,
  t: number,
  speedMult: number,
  dark: boolean,
) {
  const { minX, maxX } = getSafeSceneBounds(width)
  const span = Math.max(80, maxX - minX)

  // 1. Background static festive props (Mini Christmas Trees & Wrapped Gifts)
  for (const prop of state.winterProps) {
    const px = minX + prop.u * span
    const py = height - Math.max(4, driftHeightAt(px) * 0.72)
    if (prop.kind === 'tree') {
      drawMiniChristmasTree(ctx, px, py, prop.scale, t, prop.seed, dark)
    }
  }
  for (const prop of state.winterProps) {
    const px = minX + prop.u * span
    const py = height - Math.max(3, driftHeightAt(px) * 0.62)
    if (prop.kind === 'gift') {
      drawGiftBox(ctx, px, py, prop.scale, prop.colorA, prop.colorB)
    }
  }

  // 2. Step & render lively Winter characters (Santa without cane, Snow Crew, Reindeer)
  for (const actor of state.winterActors) {
    actor.actionCycle += dt * speedMult

    if (actor.pauseTimer > 0) {
      actor.pauseTimer -= dt * speedMult
      // Shoveler tosses sparkling snow puffs into the air while digging!
      if (actor.kind === 'shoveler') {
        const digCycle = Math.sin(t * 2.4 + actor.phase)
        if (digCycle > 0.92 && state.puffs.length < 36 && Math.random() < 0.35) {
          const gy = height - Math.max(4, driftHeightAt(actor.x) * 0.7)
          for (let k = 0; k < 3; k++) {
            state.puffs.push({
              x: actor.x + actor.dir * 10 * actor.scale,
              y: gy - 12 * actor.scale,
              vx: actor.dir * (18 + Math.random() * 24),
              vy: -24 - Math.random() * 22,
              life: 0,
              maxLife: 0.55 + Math.random() * 0.3,
              size: 1.4 + Math.random() * 1.5,
            })
          }
        }
      }
    } else {
      actor.x += actor.dir * actor.speed * dt * speedMult

      // Snow-pusher kicks up subtle powdery snow dust ahead of the blade
      if (actor.kind === 'pusher' && state.puffs.length < 36 && Math.random() < dt * 4.5) {
        const gy = height - Math.max(4, driftHeightAt(actor.x) * 0.7)
        state.puffs.push({
          x: actor.x + actor.dir * 14 * actor.scale,
          y: gy - 3 * actor.scale,
          vx: actor.dir * (6 + Math.random() * 12),
          vy: -10 - Math.random() * 12,
          life: 0,
          maxLife: 0.42 + Math.random() * 0.25,
          size: 1.3 + Math.random() * 1.3,
        })
      }

      // Turn cleanly at safe horizontal bounds
      if (actor.x > maxX - 18) {
        actor.x = maxX - 18
        actor.dir = -1
      } else if (actor.x < minX + 18) {
        actor.x = minX + 18
        actor.dir = 1
      }

      // Natural periodic pauses (Santa waves, Reindeer sniffs snow, Shoveler stops to scoop snow!)
      const pauseInterval = actor.kind === 'shoveler' ? 4.2 : actor.kind === 'santa' ? 7.5 : actor.kind === 'reindeer' ? 6.2 : 99
      if (actor.actionCycle >= pauseInterval) {
        actor.actionCycle = 0
        actor.pauseTimer = actor.kind === 'shoveler' ? 3.2 : 2.1
      }
    }

    const groundY = height - Math.max(4, driftHeightAt(actor.x) * 0.68)
    if (actor.kind === 'santa') drawSanta(ctx, actor, groundY, t)
    else if (actor.kind === 'pusher') drawSnowPusher(ctx, actor, groundY, t)
    else if (actor.kind === 'shoveler') drawSnowShoveler(ctx, actor, groundY, t)
    else drawReindeer(ctx, actor, groundY, t)
  }

  // 3. Render tossed snow puffs from shovelers & snow-pushers
  for (let i = state.puffs.length - 1; i >= 0; i--) {
    const p = state.puffs[i]
    p.life += dt
    if (p.life >= p.maxLife) {
      state.puffs.splice(i, 1)
      continue
    }
    p.x += p.vx * dt
    p.y += p.vy * dt
    p.vy += 68 * dt
    const alpha = (1 - p.life / p.maxLife) * 0.88
    ctx.fillStyle = `rgba(255, 255, 255, ${alpha.toFixed(3)})`
    ctx.beginPath()
    ctx.arc(p.x, p.y, p.size, 0, Math.PI * 2)
    ctx.fill()
  }
}

/**
 * Renders swaying spring grass tufts & delicate blooming spring flowers along the very bottom edge
 * (strictly low-profile so it never blocks text, and even lower beneath the left sidebar).
 */
export function renderSpringFlora(
  ctx: CanvasRenderingContext2D,
  state: SeasonalSceneState,
  width: number,
  height: number,
  t: number,
  dark: boolean,
) {
  const { minX, isMini } = getSafeSceneBounds(width)

  // Soft spring meadow moss glow hugging the bottom 8px edge
  const mossGrad = ctx.createLinearGradient(0, height - 12, 0, height)
  mossGrad.addColorStop(0, 'rgba(74, 222, 128, 0)')
  mossGrad.addColorStop(1, dark ? 'rgba(34, 197, 94, 0.24)' : 'rgba(34, 197, 94, 0.20)')
  ctx.fillStyle = mossGrad
  ctx.fillRect(0, height - 12, width, 12)

  // 1. Swaying grass blades across bottom edge (kept extra delicate under sidebar)
  ctx.save()
  ctx.lineCap = 'round'
  for (const g of state.springGrass) {
    const x = g.u * width
    const underSidebar = !isMini && x < minX
    const h = underSidebar ? g.height * 0.45 : g.height
    const sway = Math.sin(t * 1.65 + g.phase + g.u * 6.0) * (underSidebar ? 1.8 : 4.2)

    ctx.strokeStyle = g.hue
    ctx.globalAlpha = dark ? 0.72 : 0.78
    ctx.lineWidth = g.width
    ctx.beginPath()
    ctx.moveTo(x, height + 1)
    ctx.quadraticCurveTo(x + g.lean * 0.35 + sway * 0.45, height - h * 0.55, x + g.lean + sway, height - h)
    ctx.stroke()
  }
  ctx.restore()

  // 2. Blooming spring flowers gently nodding in the breeze (skip sidebar zone so zero text overlap)
  for (const f of state.springFlowers) {
    const x = f.u * width
    if (!isMini && x < minX) continue
    const sway = Math.sin(t * 1.5 + f.phase + f.u * 5.0) * 4.5
    const topX = x + sway
    const topY = height - f.stemH

    ctx.save()
    // Slender stem
    ctx.strokeStyle = dark ? '#4ade80' : '#16a34a'
    ctx.lineWidth = isMini ? 1.1 : 1.4
    ctx.lineCap = 'round'
    ctx.beginPath()
    ctx.moveTo(x, height + 1)
    ctx.quadraticCurveTo(x + sway * 0.45, height - f.stemH * 0.52, topX, topY)
    ctx.stroke()

    // Tiny leaf halfway up stem
    ctx.fillStyle = dark ? '#34d399' : '#22c55e'
    ctx.beginPath()
    ctx.ellipse(x + sway * 0.42 + 2.8, height - f.stemH * 0.42, 2.8, 1.2, -0.5, 0, Math.PI * 2)
    ctx.fill()

    // Flower head
    ctx.translate(topX, topY)
    ctx.rotate(sway * 0.04)

    if (f.kind === 'tulip') {
      const r = f.headR
      ctx.fillStyle = f.color
      ctx.beginPath()
      ctx.moveTo(0, r * 0.55)
      ctx.bezierCurveTo(-r * 1.15, r * 0.25, -r * 1.1, -r * 0.95, -r * 0.45, -r * 1.05)
      ctx.lineTo(0, -r * 0.42)
      ctx.lineTo(r * 0.45, -r * 1.05)
      ctx.bezierCurveTo(r * 1.1, -r * 0.95, r * 1.15, r * 0.25, 0, r * 0.55)
      ctx.closePath()
      ctx.fill()
    } else {
      const petals = f.kind === 'daisy' ? 6 : 5
      const r = f.headR
      ctx.fillStyle = f.color
      for (let p = 0; p < petals; p++) {
        ctx.save()
        ctx.rotate((p * Math.PI * 2) / petals)
        ctx.beginPath()
        ctx.ellipse(0, -r * 0.58, r * 0.36, r * 0.58, 0, 0, Math.PI * 2)
        ctx.fill()
        ctx.restore()
      }
      ctx.fillStyle = f.centerColor
      ctx.beginPath()
      ctx.arc(0, 0, r * 0.34, 0, Math.PI * 2)
      ctx.fill()
    }
    ctx.restore()
  }
}
