import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { GlassButton, GlassCard } from '@/components/liquid-glass'
import type { AlbumTrack } from '@/data/albums'
import type { ListeningStatsStore } from '@/components/ListeningInsightsModal'
import { sampleLiveSpectrum } from '@/lib/audioSpectrum'
import { aetherEngine } from '@/lib/aetherEngine'

export interface AetherUniverseProps {
  albums: AlbumTrack[]
  currentTrackId: string
  playing: boolean
  darkMode: boolean
  lang: 'zh' | 'en'
  accentHex: string
  stats: ListeningStatsStore
  onSelectAndPlay: (trackId: string) => void
  onOpenDNA?: (trackId: string) => void
  onOpenVinyl3D: () => void
  onClose: () => void
}

interface UniverseGalaxy {
  id: string
  artist: string
  cx: number
  cy: number
  cz: number
  hue: number
  radius: number
  trackCount: number
  albumCount: number
  tiltX: number
  tiltZ: number
  spinDir: number
}

interface GalaxyStarParticle {
  arm: number
  rNorm: number
  spread: number
  height: number
  size: number
  alpha: number
  phase: number
  spriteIdx: number // 0: warm core, 1: cyan-blue, 2: violet, 3: rose H-II, 4: diamond pinpoint, 5: nebula puff
  isCloud: boolean
}

interface UniverseSystem {
  id: string
  album: string
  artist: string
  galaxyId: string
  cx: number
  cy: number
  cz: number
  orbitRadius: number
  hue: number
}

interface UniversePlanet {
  track: AlbumTrack
  galaxyId: string
  systemId: string
  baseX: number
  baseY: number
  baseZ: number
  orbitR: number
  orbitAngle: number
  orbitSpeed: number
  orbitTilt: number
  radius: number
  hue: number
  plays: number
  luminosity: number // 0..1 driven by play count
  tags: string[]
}

interface StyleLink {
  a: number
  b: number
  strength: number
  hue: number
}

interface ProjectedPlanet {
  idx: number
  sx: number
  sy: number
  sr: number
  depth: number
  x: number
  y: number
  z: number
}

function hashStr(s: string): number {
  let h = 2166136261
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i)
    h = Math.imul(h, 16777619)
  }
  return Math.abs(h)
}

function extractStyleTags(track: AlbumTrack): string[] {
  const hay = `${track.title} ${track.album} ${track.artist} ${track.format}`.toLowerCase()
  const tags: string[] = []
  const patterns: [string, RegExp][] = [
    ['slowed', /slowed|reverb|降速|空灵|浴室/],
    ['phonk', /phonk|drift|brazil|funk/],
    ['electronic', /dj|remix|mix|edm|house|techno|trance|bass|electro/],
    ['ambient', /ambient|sleep|rain|night|dream|chill|lofi|lo-fi|piano|钢琴|轻音乐/],
    ['live', /live|concert|现场|unplugged|acoustic/],
    ['hires', /24-bit|96khz|192khz|flac|lossless|hi-res|alac/],
    ['explicit', /explicit|rap|hip-hop|trap/],
  ]
  for (const [name, re] of patterns) {
    if (re.test(hay)) tags.push(name)
  }
  if (tags.length === 0) {
    tags.push(`era_${Math.floor((Number(track.year) || 2024) / 3)}`)
  }
  return tags
}

function buildUniverseLayout(albums: AlbumTrack[], stats: ListeningStatsStore) {
  const list = albums.slice(0, 260)
  const byArtist = new Map<string, AlbumTrack[]>()
  for (const t of list) {
    const key = (t.artist || 'Unknown Artist').trim()
    const arr = byArtist.get(key)
    if (arr) arr.push(t)
    else byArtist.set(key, [t])
  }

  // Sort galaxies by total plays + track count so favorite artists anchor the central cosmos
  const artistEntries = Array.from(byArtist.entries()).sort((a, b) => {
    const playsA = a[1].reduce((sum, t) => sum + (stats.tracks[t.id]?.plays ?? 0), 0)
    const playsB = b[1].reduce((sum, t) => sum + (stats.tracks[t.id]?.plays ?? 0), 0)
    return playsB * 3 + b[1].length - (playsA * 3 + a[1].length)
  })

  const galaxies: UniverseGalaxy[] = []
  const systems: UniverseSystem[] = []
  const planets: UniversePlanet[] = []

  const maxPlays = Math.max(
    1,
    ...list.map((t) => stats.tracks[t.id]?.plays ?? 0),
  )

  const goldenAngle = 2.399963229728653
  artistEntries.forEach(([artist, tracks], gIdx) => {
    const h = hashStr(artist)
    const hue = (h % 320) + 20
    // Arrange galaxies along a navigable 3D cosmic spiral corridor so scroll wheel flies through galaxies
    const zStep = gIdx === 0 ? 0 : gIdx * 420
    const spiralR = gIdx === 0 ? 0 : 210 + Math.sqrt(gIdx) * 145
    const ang = gIdx * goldenAngle
    const cx = Math.cos(ang) * spiralR
    const cy = Math.sin(ang * 1.17) * (120 + (gIdx % 3) * 55)
    const cz = zStep

    const byAlbum = new Map<string, AlbumTrack[]>()
    for (const tr of tracks) {
      const aKey = (tr.album || tr.title || 'Single').trim()
      const arr = byAlbum.get(aKey)
      if (arr) arr.push(tr)
      else byAlbum.set(aKey, [tr])
    }

    const albumEntries = Array.from(byAlbum.entries())
    const galaxyRadius = Math.max(155, Math.min(340, 120 + albumEntries.length * 26 + tracks.length * 6))
    const galaxyId = `g_${gIdx}`
    const tiltX = 0.42 + ((h % 100) / 100) * 0.72 // natural 3D astronomical inclination (24°..65°)
    const tiltZ = (((h >> 7) % 100) / 100 - 0.5) * 1.15
    const spinDir = gIdx % 2 === 0 ? 1 : -1
    galaxies.push({
      id: galaxyId,
      artist,
      cx,
      cy,
      cz,
      hue,
      radius: galaxyRadius,
      trackCount: tracks.length,
      albumCount: albumEntries.length,
      tiltX,
      tiltZ,
      spinDir,
    })

    albumEntries.forEach(([albumName, albumTracks], sIdx) => {
      const sAngle = (sIdx / Math.max(1, albumEntries.length)) * Math.PI * 2 + (h % 100) * 0.02
      const sDist = albumEntries.length === 1 ? 0 : Math.min(galaxyRadius * 0.62, 72 + sIdx * 28)
      const sx = cx + Math.cos(sAngle) * sDist
      const sy = cy + Math.sin(sAngle) * sDist * 0.56
      const sz = cz + Math.sin(sAngle * 1.7) * Math.min(110, sDist * 0.52)
      const sysOrbit = Math.max(38, Math.min(108, 32 + albumTracks.length * 10))
      const systemId = `s_${gIdx}_${sIdx}`
      const sHue = (hue + sIdx * 24) % 360

      systems.push({
        id: systemId,
        album: albumName,
        artist,
        galaxyId,
        cx: sx,
        cy: sy,
        cz: sz,
        orbitRadius: sysOrbit,
        hue: sHue,
      })

      albumTracks.forEach((tr, pIdx) => {
        const th = hashStr(tr.id)
        const plays = stats.tracks[tr.id]?.plays ?? 0
        const luminosity = Math.min(1, plays > 0 ? 0.25 + Math.sqrt(plays / maxPlays) * 0.75 : 0.14 + (th % 14) * 0.01)
        const orbitR = albumTracks.length === 1 ? 0 : 28 + (pIdx / Math.max(1, albumTracks.length - 1)) * (sysOrbit - 24)
        const orbitAngle = (pIdx / Math.max(1, albumTracks.length)) * Math.PI * 2 + (th % 360) * (Math.PI / 180)
        const orbitSpeed = (0.14 + (th % 10) * 0.016) * (pIdx % 2 === 0 ? 1 : -1)
        const orbitTilt = ((th % 100) / 100 - 0.5) * 0.55
        const radius = 9.5 + luminosity * 9.5

        planets.push({
          track: tr,
          galaxyId,
          systemId,
          baseX: sx,
          baseY: sy,
          baseZ: sz,
          orbitR,
          orbitAngle,
          orbitSpeed,
          orbitTilt,
          radius,
          hue: (sHue + (th % 36) - 18 + 360) % 360,
          plays,
          luminosity,
          tags: extractStyleTags(tr),
        })
      })
    })
  })

  // Compute luminous style-similarity constellation links (capped for crisp readability)
  const links: StyleLink[] = []
  const byTag = new Map<string, number[]>()
  planets.forEach((p, idx) => {
    for (const tag of p.tags) {
      const arr = byTag.get(tag)
      if (arr) arr.push(idx)
      else byTag.set(tag, [idx])
    }
  })

  const linkSet = new Set<string>()
  for (const [, indices] of byTag.entries()) {
    if (indices.length < 2) continue
    // Connect tracks with matching style in chain + subtle cross-galaxy bridges
    const stepLimit = Math.min(indices.length, 38)
    for (let i = 0; i < stepLimit - 1; i++) {
      const a = indices[i]
      const b = indices[i + 1]
      const key = a < b ? `${a}_${b}` : `${b}_${a}`
      if (linkSet.has(key)) continue
      linkSet.add(key)
      links.push({
        a,
        b,
        strength: planets[a].galaxyId === planets[b].galaxyId ? 0.55 : 0.85,
        hue: (planets[a].hue + planets[b].hue) * 0.5,
      })
      if (links.length >= 165) break
    }
    if (links.length >= 165) break
  }

  return { galaxies, systems, planets, links }
}

export const AetherUniverse: React.FC<AetherUniverseProps> = ({
  albums,
  currentTrackId,
  playing,
  darkMode,
  lang,
  accentHex,
  stats,
  onSelectAndPlay,
  onOpenDNA,
  onOpenVinyl3D,
  onClose,
}) => {
  const canvasRef = useRef<HTMLCanvasElement | null>(null)
  const [cinematicTour, setCinematicTour] = useState(true)
  const [showLinks, setShowLinks] = useState(true)
  const [focusedTrackId, setFocusedTrackId] = useState<string>(currentTrackId)
  const [searchQuery, setSearchQuery] = useState('')
  const [contextMenu, setContextMenu] = useState<{
    planet: UniversePlanet
    x: number
    y: number
  } | null>(null)
  const [hoveredInfo, setHoveredInfo] = useState<{
    track: AlbumTrack
    plays: number
    x: number
    y: number
  } | null>(null)

  const layout = useMemo(() => buildUniverseLayout(albums, stats), [albums, stats])

  // Keep refs synchronized for 60fps zero-re-render canvas loop
  const playingRef = useRef(playing)
  playingRef.current = playing
  const currentIdRef = useRef(currentTrackId)
  currentIdRef.current = currentTrackId
  const focusedIdRef = useRef(focusedTrackId)
  focusedIdRef.current = focusedTrackId
  const cinematicRef = useRef(cinematicTour)
  cinematicRef.current = cinematicTour
  const showLinksRef = useRef(showLinks)
  showLinksRef.current = showLinks

  // 3D Camera state + smooth warp target
  const camRef = useRef({
    x: 0,
    y: 45,
    z: -480,
    yaw: 0,
    pitch: -0.06,
    vz: 0,
    vx: 0,
    vy: 0,
    dragging: false,
    lastX: 0,
    lastY: 0,
    warp: null as null | {
      startTs: number
      duration: number
      fromX: number
      fromY: number
      fromZ: number
      fromYaw: number
      fromPitch: number
      toX: number
      toY: number
      toZ: number
      toYaw: number
      toPitch: number
    },
  })

  const projectedRef = useRef<ProjectedPlanet[]>([])
  const artworkCacheRef = useRef<Map<string, HTMLImageElement | 'failed'>>(new Map())

  // Preload up to 80 distinct album artworks smoothly into cached Image objects for planet texturing
  useEffect(() => {
    const cache = artworkCacheRef.current
    const seen = new Set<string>()
    for (const p of layout.planets) {
      const url = p.track.artworkUrl
      if (!url || seen.has(url) || cache.has(url)) continue
      seen.add(url)
      if (seen.size > 90) break
      const img = new Image()
      img.crossOrigin = 'anonymous'
      img.onload = () => {
        cache.set(url, img)
      }
      img.onerror = () => {
        cache.set(url, 'failed')
      }
      img.src = url
    }
  }, [layout.planets])

  const getPlanetWorldPos = useCallback((p: UniversePlanet, t: number) => {
    const ang = p.orbitAngle + t * p.orbitSpeed
    const x = p.baseX + Math.cos(ang) * p.orbitR
    const y = p.baseY + Math.sin(ang) * p.orbitR * Math.sin(p.orbitTilt)
    const z = p.baseZ + Math.sin(ang) * p.orbitR * Math.cos(p.orbitTilt)
    return { x, y, z }
  }, [])

  const warpToPoint = useCallback((tx: number, ty: number, tz: number, dist = 210) => {
    const cam = camRef.current
    setCinematicTour(false)
    cam.vz = 0
    cam.vx = 0
    cam.vy = 0
    cam.warp = {
      startTs: performance.now(),
      duration: 1150,
      fromX: cam.x,
      fromY: cam.y,
      fromZ: cam.z,
      fromYaw: cam.yaw,
      fromPitch: cam.pitch,
      toX: tx,
      toY: ty + 18,
      toZ: tz - dist,
      toYaw: 0,
      toPitch: -0.06,
    }
  }, [])

  const warpToTrack = useCallback(
    (trackId: string, alsoPlay = false) => {
      const p = layout.planets.find((item) => item.track.id === trackId)
      if (!p) return
      const pos = getPlanetWorldPos(p, performance.now() * 0.001)
      setFocusedTrackId(trackId)
      warpToPoint(pos.x, pos.y, pos.z, 195)
      if (alsoPlay) onSelectAndPlay(trackId)
    },
    [layout.planets, getPlanetWorldPos, warpToPoint, onSelectAndPlay],
  )

  const warpToGalaxy = useCallback(
    (g: UniverseGalaxy) => {
      warpToPoint(g.cx, g.cy + 24, g.cz, Math.max(320, g.radius * 2.15))
    },
    [warpToPoint],
  )

  // Initial camera position near currently playing track
  useEffect(() => {
    const cur = layout.planets.find((p) => p.track.id === currentTrackId) ?? layout.planets[0]
    if (cur) {
      camRef.current.x = cur.baseX
      camRef.current.y = cur.baseY + 35
      camRef.current.z = cur.baseZ - 420
      camRef.current.yaw = 0
      camRef.current.pitch = -0.06
    }
  }, [layout.planets.length])

  // Escape key returns to Home
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onClose()
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [onClose])

  // Background deep-space stars + sweeping Milky Way galactic river (3D Album Room stardust aesthetic)
  const bgStars = useMemo(() => {
    const arr: {
      x: number
      y: number
      z: number
      size: number
      alpha: number
      spriteIdx: number
      phase: number
      twinkle: number
    }[] = []
    const maxZ = Math.max(1800, layout.galaxies.length * 440 + 600)
    const hash01 = (n: number, salt: number) => {
      const s = Math.sin(n * 12.9898 + salt * 78.233) * 43758.5453
      return s - Math.floor(s)
    }
    // 540 deep-space stars
    for (let i = 0; i < 540; i++) {
      const r1 = hash01(i, 1.1)
      const r2 = hash01(i, 2.3)
      const r3 = hash01(i, 3.7)
      const r4 = hash01(i, 5.1)
      arr.push({
        x: (r1 - 0.5) * 3600,
        y: (r2 - 0.5) * 2200,
        z: r3 * maxZ - 600,
        size: r4 > 0.9 ? 2.4 + r1 * 1.4 : 0.75 + r4 * 1.3,
        alpha: 0.24 + r2 * 0.68,
        spriteIdx: r4 > 0.9 ? 4 : i % 3 === 0 ? 1 : i % 3 === 1 ? 0 : 2,
        phase: r3 * Math.PI * 2,
        twinkle: 0.7 + r1 * 1.8,
      })
    }
    return arr
  }, [layout.galaxies.length])

  // Sweeping Milky Way sky-dome ribbon (inspired by 3D Album Room Metal Stardust + Nebula Pass)
  const milkyWayBand = useMemo(() => {
    const hash01 = (n: number, salt: number) => {
      const s = Math.sin(n * 17.321 + salt * 91.173) * 43758.5453
      return s - Math.floor(s)
    }
    const clouds: { u: number; v: number; r: number; alpha: number; hue: number; sat: number; light: number }[] = []
    for (let i = 0; i < 34; i++) {
      const r1 = hash01(i, 1.7)
      const r2 = hash01(i, 2.9)
      const r3 = hash01(i, 4.3)
      const gaussV = (r2 + hash01(i, 6.1) - 1.0) * 0.16
      const isWarmCore = Math.abs(r1 - 0.52) < 0.22
      clouds.push({
        u: r1 * 1.3 - 0.15,
        v: gaussV,
        r: 0.13 + r3 * 0.22,
        alpha: (isWarmCore ? 0.14 : 0.085) + r3 * 0.06,
        hue: isWarmCore ? 34 + r2 * 22 : r3 > 0.5 ? 215 + r2 * 35 : 265 + r2 * 38,
        sat: isWarmCore ? 72 : 78,
        light: isWarmCore ? 66 : 56,
      })
    }
    const stars: { u: number; v: number; size: number; alpha: number; spriteIdx: number; phase: number }[] = []
    for (let i = 0; i < 920; i++) {
      const r1 = hash01(i, 11.3)
      const r2 = hash01(i, 13.7)
      const r3 = hash01(i, 17.1)
      const r4 = hash01(i, 19.9)
      // Box-Muller-like concentration along the Milky Way band
      const spread = ((r2 + r3 + hash01(i, 23.3)) / 3 - 0.5) * 0.42
      const nearCore = Math.exp(-Math.pow((r1 - 0.52) * 3.1, 2))
      const isBright = r4 > 0.94
      stars.push({
        u: r1 * 1.24 - 0.12,
        v: spread + Math.sin(r1 * 5.2) * 0.035,
        size: isBright ? 4.5 + r3 * 3.5 : 1.1 + r4 * 2.2,
        alpha: (0.22 + nearCore * 0.48) * (0.55 + r4 * 0.65),
        spriteIdx: isBright ? 4 : nearCore > 0.55 && r3 > 0.4 ? 0 : r3 > 0.65 ? 1 : r3 > 0.3 ? 2 : 3,
        phase: r2 * Math.PI * 2,
      })
    }
    return { clouds, stars }
  }, [])

  // Precomputed 3D volumetric 4-arm logarithmic spiral stardust clouds per artist galaxy
  // (Matches 3D Album Room's VinylSpatialBackdrop Form 1: Spiral Galaxy math)
  const galaxyParticles = useMemo(() => {
    const map = new Map<string, GalaxyStarParticle[]>()
    const hash01 = (n: number, salt: number) => {
      const s = Math.sin(n * 12.9898 + salt * 78.233) * 43758.5453
      return s - Math.floor(s)
    }
    layout.galaxies.forEach((g, gIdx) => {
      const count = gIdx < 3 ? 220 : gIdx < 8 ? 160 : 110
      const pts: GalaxyStarParticle[] = []
      const seed = hashStr(g.id) % 997
      for (let i = 0; i < count; i++) {
        const r1 = hash01(i + seed * 13, 1.3)
        const r2 = hash01(i + seed * 13, 2.7)
        const r3 = hash01(i + seed * 13, 4.1)
        const r4 = hash01(i + seed * 13, 5.9)
        const isCloud = i < Math.round(count * 0.12)
        // 4 logarithmic spiral arms with dense core bulge + outer halo scatter
        const arm = (i % 4) * (Math.PI * 0.5)
        const rNorm = isCloud
          ? 0.08 + Math.pow(r1, 0.85) * 0.84
          : 0.03 + Math.pow((r1 * 0.72 + ((i % 97) / 97) * 0.28), 0.78) * 1.12
        // Gaussian-like arm spread that widens organically outward
        const gauss = (r2 + r3 - 1.0)
        const spread = gauss * (isCloud ? 0.34 + rNorm * 0.45 : 0.22 + rNorm * 0.52)
        // 3D galactic bulge thickness: thicker at core, wafer-thin at outer rim
        const bulge = Math.exp(-rNorm * 3.2) * 0.26 + 0.045
        const height = (r4 - 0.5) * 2.0 * bulge
        const spriteIdx = isCloud
          ? 5
          : rNorm < 0.26
            ? 0 // incandescent warm white-gold galactic core
            : r4 > 0.93
              ? 4 // bright diamond star
              : r3 > 0.62
                ? 1 // sapphire-cyan young arm stars
                : r3 > 0.28
                  ? 2 // violet-indigo stardust
                  : 3 // rose-magenta H-II star-forming knots
        pts.push({
          arm,
          rNorm,
          spread,
          height,
          size: isCloud ? 18 + r2 * 22 : rNorm < 0.24 ? 1.8 + r4 * 2.4 : 1.0 + r4 * 2.3,
          alpha: isCloud
            ? 0.075 + (1 - rNorm) * 0.07
            : (0.34 + (1 - Math.min(1, rNorm)) * 0.55) * (0.65 + r4 * 0.5),
          phase: r2 * Math.PI * 2,
          spriteIdx,
          isCloud,
        })
      }
      map.set(g.id, pts)
    })
    return map
  }, [layout.galaxies])

  // Main 60fps 3D Universe Render Loop via unified AETHER ENGINE 2.0 scheduler
  useEffect(() => {
    const canvas = canvasRef.current
    if (!canvas) return
    const ctx = canvas.getContext('2d')
    if (!ctx) return

    // Pre-bake 64×64 optical glow stardust sprites for ultra-fast additive GPU compositing
    const makeSprite = (stops: [number, string][], crossStar = false): HTMLCanvasElement => {
      const c = document.createElement('canvas')
      c.width = 64
      c.height = 64
      const sctx = c.getContext('2d')!
      const g = sctx.createRadialGradient(32, 32, 0, 32, 32, 32)
      for (const [offset, color] of stops) g.addColorStop(offset, color)
      sctx.fillStyle = g
      sctx.fillRect(0, 0, 64, 64)
      if (crossStar) {
        sctx.save()
        sctx.translate(32, 32)
        const drawSpike = (angle: number, len: number, width: number) => {
          sctx.save()
          sctx.rotate(angle)
          const lg = sctx.createLinearGradient(-len, 0, len, 0)
          lg.addColorStop(0, 'rgba(255,255,255,0)')
          lg.addColorStop(0.5, 'rgba(255,255,255,0.85)')
          lg.addColorStop(1, 'rgba(255,255,255,0)')
          sctx.fillStyle = lg
          sctx.fillRect(-len, -width * 0.5, len * 2, width)
          sctx.restore()
        }
        drawSpike(0, 28, 1.8)
        drawSpike(Math.PI * 0.5, 28, 1.8)
        sctx.restore()
      }
      return c
    }
    const sprites: HTMLCanvasElement[] = [
      // 0: Warm incandescent white-gold galactic core stardust
      makeSprite([
        [0, 'rgba(255, 252, 240, 1)'],
        [0.18, 'rgba(255, 232, 185, 0.88)'],
        [0.48, 'rgba(245, 180, 110, 0.28)'],
        [1, 'rgba(0, 0, 0, 0)'],
      ]),
      // 1: Sapphire-cyan luminous arm stardust
      makeSprite([
        [0, 'rgba(242, 252, 255, 1)'],
        [0.2, 'rgba(125, 211, 252, 0.85)'],
        [0.52, 'rgba(56, 130, 246, 0.24)'],
        [1, 'rgba(0, 0, 0, 0)'],
      ]),
      // 2: Violet-indigo stardust
      makeSprite([
        [0, 'rgba(248, 244, 255, 1)'],
        [0.22, 'rgba(192, 132, 252, 0.82)'],
        [0.54, 'rgba(124, 58, 237, 0.24)'],
        [1, 'rgba(0, 0, 0, 0)'],
      ]),
      // 3: Rose-magenta H-II star-forming dust
      makeSprite([
        [0, 'rgba(255, 242, 250, 1)'],
        [0.22, 'rgba(244, 114, 182, 0.78)'],
        [0.55, 'rgba(190, 24, 93, 0.22)'],
        [1, 'rgba(0, 0, 0, 0)'],
      ]),
      // 4: Bright diamond pinpoint star with optical diffraction spikes
      makeSprite(
        [
          [0, 'rgba(255, 255, 255, 1)'],
          [0.16, 'rgba(215, 238, 255, 0.92)'],
          [0.45, 'rgba(147, 197, 253, 0.24)'],
          [1, 'rgba(0, 0, 0, 0)'],
        ],
        true,
      ),
      // 5: Soft volumetric nebula cloud puff
      makeSprite([
        [0, 'rgba(186, 218, 255, 0.45)'],
        [0.35, 'rgba(139, 92, 246, 0.22)'],
        [0.7, 'rgba(56, 189, 248, 0.07)'],
        [1, 'rgba(0, 0, 0, 0)'],
      ]),
    ]

    const gravWaves: { born: number; maxR: number; strength: number }[] = []
    let lastWaveTs = 0

    return aetherEngine.subscribe(
      'AETHER.UNIVERSE',
      (now, _dt, profile) => {
        const w = canvas.clientWidth || window.innerWidth
        const h = canvas.clientHeight || window.innerHeight
        const dpr = Math.min(window.devicePixelRatio || 1, profile.maxDpr)
        const pw = Math.round(w * dpr)
        const ph = Math.round(h * dpr)
        if (canvas.width !== pw || canvas.height !== ph) {
          canvas.width = pw
          canvas.height = ph
        }

      const t = now * 0.001
      const spec = sampleLiveSpectrum(playingRef.current)
      const bass = spec.isLive ? spec.bass : 0
      const beat = spec.isLive ? spec.beatPulse : 0
      const cam = camRef.current

      // Update camera: Warp > Auto Cinematic Tour > Inertial Scroll/Drag
      if (cam.warp) {
        const u = Math.min(1, (now - cam.warp.startTs) / cam.warp.duration)
        // Quintic smooth ease-in-out
        const e = u < 0.5 ? 16 * u * u * u * u * u : 1 - Math.pow(-2 * u + 2, 5) / 2
        cam.x = cam.warp.fromX + (cam.warp.toX - cam.warp.fromX) * e
        cam.y = cam.warp.fromY + (cam.warp.toY - cam.warp.fromY) * e
        cam.z = cam.warp.fromZ + (cam.warp.toZ - cam.warp.fromZ) * e
        cam.yaw = cam.warp.fromYaw + (cam.warp.toYaw - cam.warp.fromYaw) * e
        cam.pitch = cam.warp.fromPitch + (cam.warp.toPitch - cam.warp.fromPitch) * e
        if (u >= 1) cam.warp = null
      } else if (cinematicRef.current && !cam.dragging && layout.galaxies.length > 0) {
        // Silky Auto Cinematic Camera Tour gliding across galaxies
        const gCount = layout.galaxies.length
        const tourPos = (t * 0.065) % Math.max(1, gCount)
        const g0 = layout.galaxies[Math.floor(tourPos) % gCount]
        const g1 = layout.galaxies[(Math.floor(tourPos) + 1) % gCount]
        const frac = tourPos - Math.floor(tourPos)
        const smoothF = frac * frac * (3 - 2 * frac)
        const targetX = g0.cx + (g1.cx - g0.cx) * smoothF + Math.sin(t * 0.28) * 145
        const targetY = g0.cy + (g1.cy - g0.cy) * smoothF + Math.cos(t * 0.22) * 58 + 26
        const targetZ = g0.cz + (g1.cz - g0.cz) * smoothF - 365 + Math.sin(t * 0.19) * 55
        cam.x += (targetX - cam.x) * 0.018
        cam.y += (targetY - cam.y) * 0.018
        cam.z += (targetZ - cam.z) * 0.018
        const desiredYaw = Math.sin(t * 0.21) * 0.16
        const desiredPitch = -0.05 + Math.cos(t * 0.17) * 0.04
        cam.yaw += (desiredYaw - cam.yaw) * 0.025
        cam.pitch += (desiredPitch - cam.pitch) * 0.025
      } else {
        cam.z += cam.vz
        cam.x += cam.vx
        cam.y += cam.vy
        cam.vz *= 0.89
        cam.vx *= 0.89
        cam.vy *= 0.89
        // Clamp Z inside cosmic bounds
        const maxZ = Math.max(700, layout.galaxies.length * 420 + 250)
        if (cam.z < -720) {
          cam.z = -720
          cam.vz = Math.max(0, cam.vz)
        } else if (cam.z > maxZ) {
          cam.z = maxZ
          cam.vz = Math.min(0, cam.vz)
        }
      }

      const cosY = Math.cos(cam.yaw)
      const sinY = Math.sin(cam.yaw)
      const cosP = Math.cos(cam.pitch)
      const sinP = Math.sin(cam.pitch)
      const fov = Math.min(w, h) * 0.88

      const project = (wx: number, wy: number, wz: number) => {
        const dx = wx - cam.x
        const dy = wy - cam.y
        const dz = wz - cam.z
        // Yaw around Y
        const rx = dx * cosY - dz * sinY
        const rz1 = dx * sinY + dz * cosY
        // Pitch around X
        const ry = dy * cosP - rz1 * sinP
        const rz = dy * sinP + rz1 * cosP
        if (rz < 22) return null
        const scale = fov / rz
        return {
          sx: w * 0.5 + rx * scale,
          sy: h * 0.5 - ry * scale,
          scale,
          depth: rz,
        }
      }

      ctx.save()
      ctx.scale(dpr, dpr)

      // 1. Deep Cosmic Canvas Backdrop (rich obsidian-indigo celestial sky)
      const bgGrad = ctx.createRadialGradient(w * 0.5, h * 0.46, 20, w * 0.5, h * 0.5, Math.max(w, h) * 0.86)
      if (darkMode) {
        bgGrad.addColorStop(0, `rgba(11, 16, 36, 1)`)
        bgGrad.addColorStop(0.48, `rgba(5, 8, 20, 1)`)
        bgGrad.addColorStop(1, `rgba(2, 3, 9, 1)`)
      } else {
        bgGrad.addColorStop(0, `rgba(18, 26, 52, 1)`)
        bgGrad.addColorStop(0.5, `rgba(10, 15, 32, 1)`)
        bgGrad.addColorStop(1, `rgba(5, 8, 19, 1)`)
      }
      ctx.fillStyle = bgGrad
      ctx.fillRect(0, 0, w, h)

      // 1B. Sweeping Volumetric Milky Way River (3D Album Room Pass-0 Nebula + Ultra-Fine Stardust Band)
      ctx.save()
      ctx.globalCompositeOperation = 'lighter'
      const mwAng = -0.34 + cam.yaw * 0.14
      const mwCos = Math.cos(mwAng)
      const mwSin = Math.sin(mwAng)
      const mwShiftX = -cam.yaw * w * 0.22
      const mwShiftY = cam.pitch * h * 0.22
      const diag = Math.hypot(w, h)
      for (const cl of milkyWayBand.clouds) {
        const lx = (cl.u - 0.5) * diag * 1.05
        const ly = cl.v * diag
        const sx = w * 0.5 + mwShiftX + lx * mwCos - ly * mwSin
        const sy = h * 0.5 + mwShiftY + lx * mwSin + ly * mwCos
        const cr = cl.r * diag * (0.96 + bass * 0.08)
        if (sx < -cr || sx > w + cr || sy < -cr || sy > h + cr) continue
        const cg = ctx.createRadialGradient(sx, sy, 0, sx, sy, cr)
        const a = cl.alpha * (0.9 + bass * 0.3)
        cg.addColorStop(0, `hsla(${cl.hue}, ${cl.sat}%, ${cl.light}%, ${a.toFixed(3)})`)
        cg.addColorStop(0.48, `hsla(${(cl.hue + 18) % 360}, ${cl.sat - 8}%, ${cl.light - 14}%, ${(a * 0.42).toFixed(3)})`)
        cg.addColorStop(1, 'rgba(0,0,0,0)')
        ctx.fillStyle = cg
        ctx.beginPath()
        ctx.arc(sx, sy, cr, 0, Math.PI * 2)
        ctx.fill()
      }
      // Milky Way ultra-fine stardust micro-particles
      for (const ms of milkyWayBand.stars) {
        const lx = (ms.u - 0.5) * diag * 1.08
        const ly = ms.v * diag
        const sx = w * 0.5 + mwShiftX + lx * mwCos - ly * mwSin
        const sy = h * 0.5 + mwShiftY + lx * mwSin + ly * mwCos
        if (sx < -12 || sx > w + 12 || sy < -12 || sy > h + 12) continue
        const tw = 0.72 + 0.28 * Math.sin(t * 1.1 + ms.phase)
        const sz = ms.size * (1 + bass * 0.16)
        ctx.globalAlpha = Math.min(0.95, ms.alpha * tw)
        ctx.drawImage(sprites[ms.spriteIdx], sx - sz, sy - sz, sz * 2, sz * 2)
      }

      // 2. Deep-Space 3D Perspective Starfield (optical glow sprites)
      for (const st of bgStars) {
        const p = project(st.x, st.y, st.z)
        if (!p || p.sx < -14 || p.sx > w + 14 || p.sy < -14 || p.sy > h + 14) continue
        const r = Math.max(0.9, Math.min(6.5, st.size * p.scale * 2.4))
        const tw = 0.78 + 0.22 * Math.sin(t * st.twinkle + st.phase)
        const alpha = st.alpha * tw * Math.min(1, 1450 / (p.depth + 200)) * (0.85 + bass * 0.3)
        ctx.globalAlpha = Math.min(0.95, alpha)
        ctx.drawImage(sprites[st.spriteIdx], p.sx - r, p.sy - r, r * 2, r * 2)
      }

      // 3. True 3D Volumetric Particle Spiral Galaxies (3D Album Room 4-Arm Stardust Engine!)
      const bassExpand = 1 + bass * 0.22 + beat * 0.12
      const spinRate = playingRef.current ? 0.14 : 0.055
      for (const g of layout.galaxies) {
        const gp = project(g.cx, g.cy, g.cz)
        if (!gp || gp.depth > 2650) continue
        const nebR = g.radius * gp.scale * 1.45 * bassExpand
        if (nebR < 10 || gp.sx < -nebR * 1.4 || gp.sx > w + nebR * 1.4 || gp.sy < -nebR * 1.4 || gp.sy > h + nebR * 1.4) continue

        const depthFade = Math.max(0.08, Math.min(1, 1 - (gp.depth - 850) / 1800))

        // 3A. Soft tilted outer galactic halo + warm incandescent galactic bulge core
        ctx.save()
        ctx.globalAlpha = 1
        ctx.translate(gp.sx, gp.sy)
        ctx.rotate(g.tiltZ * 0.45)
        ctx.scale(1, Math.max(0.36, Math.cos(g.tiltX * 0.75)))
        const halo = ctx.createRadialGradient(0, 0, 1, 0, 0, nebR * 1.05)
        halo.addColorStop(0, `rgba(255, 248, 232, ${(0.32 * depthFade * (1 + bass * 0.35)).toFixed(3)})`)
        halo.addColorStop(0.18, `hsla(${g.hue}, 82%, 72%, ${(0.22 * depthFade * (1 + bass * 0.35)).toFixed(3)})`)
        halo.addColorStop(0.48, `hsla(${(g.hue + 28) % 360}, 74%, 50%, ${(0.095 * depthFade * (1 + bass * 0.25)).toFixed(3)})`)
        halo.addColorStop(1, 'rgba(0,0,0,0)')
        ctx.fillStyle = halo
        ctx.beginPath()
        ctx.arc(0, 0, nebR * 1.05, 0, Math.PI * 2)
        ctx.fill()
        ctx.restore()

        // 3B. 3D Projected 4-Arm Logarithmic Spiral Stardust Cloud
        const pts = galaxyParticles.get(g.id)
        if (!pts) continue
        const cTx = Math.cos(g.tiltX)
        const sTx = Math.sin(g.tiltX)
        const cTz = Math.cos(g.tiltZ)
        const sTz = Math.sin(g.tiltZ)
        const radScale = g.radius * 1.28 * bassExpand
        // LOD step: full density for nearby galaxies, smoothly thinned for distant ones
        const stride = gp.depth > 1650 ? 2 : 1

        for (let i = 0; i < pts.length; i += stride) {
          const pt = pts[i]
          const spin = t * spinRate * g.spinDir * (1.35 - pt.rNorm * 0.55)
          const theta = pt.arm + pt.rNorm * 4.35 * g.spinDir - spin + pt.spread
          const rr = pt.rNorm * radScale
          // Local 3D spiral disc coordinates
          const lx = Math.cos(theta) * rr
          const lz = Math.sin(theta) * rr
          const ly = pt.height * radScale
          // Rotate by galaxy's 3D inclination (tiltX then tiltZ)
          const y1 = ly * cTx - lz * sTx
          const z1 = ly * sTx + lz * cTx
          const x2 = lx * cTz - y1 * sTz
          const y2 = lx * sTz + y1 * cTz
          const pp = project(g.cx + x2, g.cy + y2, g.cz + z1)
          if (!pp || pp.sx < -40 || pp.sx > w + 40 || pp.sy < -40 || pp.sy > h + 40) continue

          const shimmer = 0.8 + 0.2 * Math.sin(t * 1.4 + pt.phase)
          const drawR = pt.isCloud
            ? Math.max(6, Math.min(54, pt.size * pp.scale * 1.35))
            : Math.max(0.85, Math.min(7.5, pt.size * pp.scale * 1.65 * (1 + bass * 0.18)))
          ctx.globalAlpha = Math.min(0.95, pt.alpha * depthFade * shimmer * (1 + bass * 0.28))
          ctx.drawImage(sprites[pt.spriteIdx], pp.sx - drawR, pp.sy - drawR, drawR * 2, drawR * 2)
        }
      }
      ctx.restore()

      // 4. Album Planetary System Orbital Rings
      for (const sys of layout.systems) {
        const sp = project(sys.cx, sys.cy, sys.cz)
        if (!sp || sp.depth > 1750) continue
        const rx = sys.orbitRadius * sp.scale
        if (rx < 6 || sp.sx < -rx || sp.sx > w + rx || sp.sy < -rx || sp.sy > h + rx) continue
        const fade = Math.max(0.05, Math.min(0.45, 1 - (sp.depth - 500) / 1300))
        ctx.strokeStyle = `hsla(${sys.hue}, 65%, 78%, ${(fade * 0.35).toFixed(3)})`
        ctx.lineWidth = 0.85
        ctx.beginPath()
        ctx.ellipse(sp.sx, sp.sy, rx, rx * 0.38, 0, 0, Math.PI * 2)
        ctx.stroke()

        // Tiny system star core
        ctx.fillStyle = `hsla(${sys.hue}, 90%, 88%, ${(fade * 0.7).toFixed(3)})`
        ctx.beginPath()
        ctx.arc(sp.sx, sp.sy, Math.max(1.2, Math.min(3.5, 2.8 * sp.scale)), 0, Math.PI * 2)
        ctx.fill()
      }

      // 5. Compute live 3D positions & projections for all track planets
      const projected: ProjectedPlanet[] = []
      const projectedByIdx = new Map<number, ProjectedPlanet>()

      for (let i = 0; i < layout.planets.length; i++) {
        const p = layout.planets[i]
        const pos = getPlanetWorldPos(p, t)
        const pr = project(pos.x, pos.y, pos.z)
        if (!pr || pr.depth > 2500) continue
        const sr = Math.max(2.2, Math.min(68, p.radius * pr.scale))
        if (pr.sx < -sr * 3 || pr.sx > w + sr * 3 || pr.sy < -sr * 3 || pr.sy > h + sr * 3) continue
        const item: ProjectedPlanet = {
          idx: i,
          sx: pr.sx,
          sy: pr.sy,
          sr,
          depth: pr.depth,
          x: pos.x,
          y: pos.y,
          z: pos.z,
        }
        projected.push(item)
        projectedByIdx.set(i, item)
      }

      // 6. Luminous Style-Similarity Constellations (Curved Glowing Orbits)
      if (showLinksRef.current) {
        ctx.save()
        for (const link of layout.links) {
          const pa = projectedByIdx.get(link.a)
          const pb = projectedByIdx.get(link.b)
          if (!pa || !pb) continue
          const avgDepth = (pa.depth + pb.depth) * 0.5
          if (avgDepth > 1900) continue
          const dist2d = Math.hypot(pa.sx - pb.sx, pa.sy - pb.sy)
          if (dist2d < 12 || dist2d > w * 0.95) continue
          const alpha = Math.max(0.04, Math.min(0.32, (1 - avgDepth / 1900) * 0.28 * link.strength * (1 + bass * 0.45)))
          const mx = (pa.sx + pb.sx) * 0.5
          const my = (pa.sy + pb.sy) * 0.5 - Math.min(48, dist2d * 0.14)
          const lg = ctx.createLinearGradient(pa.sx, pa.sy, pb.sx, pb.sy)
          lg.addColorStop(0, `hsla(${link.hue}, 88%, 74%, ${alpha.toFixed(3)})`)
          lg.addColorStop(0.5, `hsla(${(link.hue + 40) % 360}, 92%, 82%, ${(alpha * 1.45).toFixed(3)})`)
          lg.addColorStop(1, `hsla(${link.hue}, 88%, 74%, ${alpha.toFixed(3)})`)
          ctx.strokeStyle = lg
          ctx.lineWidth = 1.0 + bass * 0.55
          ctx.beginPath()
          ctx.moveTo(pa.sx, pa.sy)
          ctx.quadraticCurveTo(mx, my, pb.sx, pb.sy)
          ctx.stroke()
        }
        ctx.restore()
      }

      // Sort back-to-front (painter's algorithm) so closer planets cleanly occlude distant ones
      projected.sort((a, b) => b.depth - a.depth)
      projectedRef.current = projected

      // Spawn gravitational waves for the currently playing planet
      if (playingRef.current && (now - lastWaveTs > 920 || (beat > 0.58 && now - lastWaveTs > 360))) {
        lastWaveTs = now
        gravWaves.push({ born: now, maxR: 4.8 + bass * 2.8, strength: 0.65 + beat * 0.35 })
        if (gravWaves.length > 6) gravWaves.shift()
      }

      // 7. Render Track Planets (Artwork Sphere + Play-Count Corona + Live Gravitational Waves)
      const cache = artworkCacheRef.current
      for (const pr of projected) {
        const p = layout.planets[pr.idx]
        const isCurrent = p.track.id === currentIdRef.current
        const isFocused = p.track.id === focusedIdRef.current
        const r = pr.sr * (isCurrent ? 1.24 + beat * 0.12 : isFocused ? 1.12 : 1.0)

        // Play-count luminosity corona (more plays = noticeably brighter stellar aura!)
        const glowMul = (isCurrent ? 4.4 : 2.1 + p.luminosity * 2.3) * (1 + (isCurrent ? bass * 0.45 : bass * 0.12))
        const coronaR = r * glowMul
        const corona = ctx.createRadialGradient(pr.sx, pr.sy, r * 0.45, pr.sx, pr.sy, coronaR)
        const baseLumAlpha = isCurrent ? 0.62 : 0.14 + p.luminosity * 0.34
        corona.addColorStop(0, `hsla(${p.hue}, 92%, 78%, ${baseLumAlpha.toFixed(3)})`)
        corona.addColorStop(0.42, `hsla(${(p.hue + 22) % 360}, 85%, 60%, ${(baseLumAlpha * 0.38).toFixed(3)})`)
        corona.addColorStop(1, 'rgba(0,0,0,0)')
        ctx.fillStyle = corona
        ctx.beginPath()
        ctx.arc(pr.sx, pr.sy, coronaR, 0, Math.PI * 2)
        ctx.fill()

        // Currently playing planet: Real-time expanding 3D Gravitational Waves!
        if (isCurrent) {
          for (let wi = gravWaves.length - 1; wi >= 0; wi--) {
            const gw = gravWaves[wi]
            const age = (now - gw.born) / 2400
            if (age >= 1) {
              gravWaves.splice(wi, 1)
              continue
            }
            const wr = r * (1.15 + age * gw.maxR)
            const wa = (1 - age) * (1 - age) * 0.65 * gw.strength
            ctx.strokeStyle = `hsla(${p.hue}, 96%, 84%, ${wa.toFixed(3)})`
            ctx.lineWidth = Math.max(0.8, 2.2 * (1 - age))
            ctx.beginPath()
            ctx.ellipse(pr.sx, pr.sy, wr, wr * 0.46, Math.sin(t * 0.4) * 0.25, 0, Math.PI * 2)
            ctx.stroke()

            ctx.strokeStyle = `rgba(255, 255, 255, ${(wa * 0.55).toFixed(3)})`
            ctx.lineWidth = Math.max(0.6, 1.3 * (1 - age))
            ctx.beginPath()
            ctx.arc(pr.sx, pr.sy, wr * 0.78, 0, Math.PI * 2)
            ctx.stroke()
          }
        }

        // High-playcount planets earn an aristocratic Saturn-like optical ring
        if ((p.luminosity > 0.65 || isCurrent) && r > 6) {
          ctx.strokeStyle = isCurrent
            ? `rgba(255,255,255,0.52)`
            : `hsla(${p.hue}, 82%, 82%, ${(0.22 + p.luminosity * 0.24).toFixed(3)})`
          ctx.lineWidth = isCurrent ? 1.4 : 1.0
          ctx.beginPath()
          ctx.ellipse(pr.sx, pr.sy, r * 1.72, r * 0.48, -0.32, 0, Math.PI * 2)
          ctx.stroke()
        }

        // Planet Sphere Body: real album artwork clipped into an illuminated orb
        const cachedImg = p.track.artworkUrl ? cache.get(p.track.artworkUrl) : undefined
        ctx.save()
        ctx.beginPath()
        ctx.arc(pr.sx, pr.sy, r, 0, Math.PI * 2)
        ctx.clip()

        if (cachedImg && cachedImg !== 'failed' && cachedImg.complete && r > 4.5) {
          ctx.drawImage(cachedImg, pr.sx - r, pr.sy - r, r * 2, r * 2)
          // 3D spherical lighting & limb-darkening shader over cover art
          const sphereShade = ctx.createRadialGradient(
            pr.sx - r * 0.34,
            pr.sy - r * 0.34,
            r * 0.1,
            pr.sx,
            pr.sy,
            r * 1.06,
          )
          sphereShade.addColorStop(0, 'rgba(255,255,255,0.34)')
          sphereShade.addColorStop(0.45, 'rgba(255,255,255,0.0)')
          sphereShade.addColorStop(0.84, 'rgba(0,0,0,0.34)')
          sphereShade.addColorStop(1, 'rgba(0,0,0,0.68)')
          ctx.fillStyle = sphereShade
          ctx.fillRect(pr.sx - r, pr.sy - r, r * 2, r * 2)
        } else {
          const orb = ctx.createRadialGradient(pr.sx - r * 0.3, pr.sy - r * 0.3, r * 0.08, pr.sx, pr.sy, r)
          orb.addColorStop(0, `hsla(${p.hue}, 85%, 86%, 1)`)
          orb.addColorStop(0.55, `hsla(${p.hue}, 78%, 54%, 1)`)
          orb.addColorStop(1, `hsla(${p.hue}, 72%, 22%, 1)`)
          ctx.fillStyle = orb
          ctx.fillRect(pr.sx - r, pr.sy - r, r * 2, r * 2)
        }
        ctx.restore()

        // Crisp atmospheric rim
        ctx.strokeStyle = isCurrent
          ? 'rgba(255, 255, 255, 0.92)'
          : isFocused
            ? 'rgba(103, 232, 249, 0.85)'
            : `hsla(${p.hue}, 85%, 82%, ${(0.28 + p.luminosity * 0.36).toFixed(3)})`
        ctx.lineWidth = isCurrent ? 1.8 : isFocused ? 1.4 : 0.9
        ctx.beginPath()
        ctx.arc(pr.sx, pr.sy, r, 0, Math.PI * 2)
        ctx.stroke()

        // Label for close, current, or focused planets
        if ((isCurrent || isFocused || (r > 21 && pr.depth < 420)) && r > 7) {
          ctx.font = `${isCurrent ? '600 12px' : '500 10.5px'} -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif`
          ctx.textAlign = 'center'
          ctx.fillStyle = isCurrent ? 'rgba(255,255,255,0.96)' : 'rgba(226,232,240,0.82)'
          const label = p.track.title.length > 20 ? `${p.track.title.slice(0, 19)}…` : p.track.title
          ctx.fillText(label, pr.sx, pr.sy + r + 15)
        }
      }

      // 8. Artist Galaxy Telemetry Labels (subtle, crisp, non-overlapping)
      ctx.textAlign = 'center'
      for (const g of layout.galaxies) {
        const gp = project(g.cx, g.cy + g.radius * 0.52, g.cz)
        if (!gp || gp.depth < 140 || gp.depth > 1450) continue
        if (gp.sx < 40 || gp.sx > w - 40 || gp.sy < 55 || gp.sy > h - 65) continue
        const alpha = Math.max(0.18, Math.min(0.78, 1 - (gp.depth - 280) / 1180))
        ctx.font = '600 11px -apple-system, BlinkMacSystemFont, "SF Pro Display", sans-serif'
        ctx.fillStyle = `hsla(${g.hue}, 78%, 88%, ${alpha.toFixed(3)})`
        const gTitle = g.artist.length > 22 ? `${g.artist.slice(0, 21)}…` : g.artist
        ctx.fillText(`${gTitle} · ${g.trackCount}`, gp.sx, gp.sy)
      }

      ctx.restore()
      },
      15,
    )
  }, [layout, bgStars, milkyWayBand, galaxyParticles, darkMode, getPlanetWorldPos])

  // Hit-testing helper (front-to-back)
  const hitTestPlanet = useCallback((clientX: number, clientY: number) => {
    const canvas = canvasRef.current
    if (!canvas) return null
    const rect = canvas.getBoundingClientRect()
    const mx = clientX - rect.left
    const my = clientY - rect.top
    const list = projectedRef.current
    for (let i = list.length - 1; i >= 0; i--) {
      const pr = list[i]
      const hitR = Math.max(14, pr.sr + 6)
      if (Math.hypot(mx - pr.sx, my - pr.sy) <= hitR) {
        return { pr, planet: layout.planets[pr.idx] }
      }
    }
    return null
  }, [layout.planets])

  const focusedPlanet = useMemo(
    () =>
      layout.planets.find((p) => p.track.id === focusedTrackId) ??
      layout.planets.find((p) => p.track.id === currentTrackId) ??
      layout.planets[0],
    [layout.planets, focusedTrackId, currentTrackId],
  )

  return (
    <div className="fixed inset-0 z-[75] overflow-hidden bg-[#03050e] text-white select-none">
      {/* Interactive 3D Canvas */}
      <canvas
        ref={canvasRef}
        className="h-full w-full cursor-grab active:cursor-grabbing"
        onWheel={(e) => {
          e.preventDefault()
          setCinematicTour(false)
          camRef.current.warp = null
          // Scroll wheel flies smoothly forward/backward through galaxies!
          camRef.current.vz += e.deltaY * 0.42
        }}
        onPointerDown={(e) => {
          setCinematicTour(false)
          camRef.current.warp = null
          camRef.current.dragging = true
          camRef.current.lastX = e.clientX
          camRef.current.lastY = e.clientY
        }}
        onPointerMove={(e) => {
          const cam = camRef.current
          if (cam.dragging) {
            const dx = e.clientX - cam.lastX
            const dy = e.clientY - cam.lastY
            cam.lastX = e.clientX
            cam.lastY = e.clientY
            cam.yaw -= dx * 0.0036
            cam.pitch = Math.max(-0.75, Math.min(0.75, cam.pitch - dy * 0.0032))
            setHoveredInfo(null)
            return
          }
          const hit = hitTestPlanet(e.clientX, e.clientY)
          if (hit) {
            setHoveredInfo({
              track: hit.planet.track,
              plays: hit.planet.plays,
              x: e.clientX,
              y: e.clientY,
            })
          } else {
            setHoveredInfo(null)
          }
        }}
        onPointerUp={() => {
          camRef.current.dragging = false
        }}
        onPointerLeave={() => {
          camRef.current.dragging = false
          setHoveredInfo(null)
        }}
        onClick={(e) => {
          setContextMenu(null)
          const hit = hitTestPlanet(e.clientX, e.clientY)
          if (hit) {
            setFocusedTrackId(hit.planet.track.id)
          }
        }}
        onContextMenu={(e) => {
          e.preventDefault()
          const hit = hitTestPlanet(e.clientX, e.clientY)
          if (hit) {
            setFocusedTrackId(hit.planet.track.id)
            setContextMenu({ planet: hit.planet, x: e.clientX, y: e.clientY })
          } else {
            setContextMenu(null)
          }
        }}
        onDoubleClick={(e) => {
          setContextMenu(null)
          const hit = hitTestPlanet(e.clientX, e.clientY)
          if (hit) {
            warpToTrack(hit.planet.track.id, true)
          }
        }}
      />

      {/* Right-click Planet Context Menu */}
      {contextMenu && (
        <div
          className="fixed z-30 w-48 rounded-2xl border border-white/20 bg-[#080d1e]/92 p-1.5 text-[12px] text-white shadow-[0_18px_48px_rgba(0,0,0,0.72)] backdrop-blur-xl"
          style={{
            left: Math.min(window.innerWidth - 208, contextMenu.x),
            top: Math.min(window.innerHeight - 160, contextMenu.y),
          }}
        >
          <div className="truncate border-b border-white/10 px-2.5 py-1.5 text-[11px] font-bold text-cyan-300">
            {contextMenu.planet.track.title}
          </div>
          <button
            type="button"
            onClick={() => {
              warpToTrack(contextMenu.planet.track.id, true)
              setContextMenu(null)
            }}
            className="mt-1 flex w-full cursor-pointer items-center rounded-xl px-2.5 py-1.5 text-left hover:bg-white/12"
          >
            {lang === 'en' ? 'Warp & Play Track' : '跃迁并立即播放'}
          </button>
          {onOpenDNA && (
            <button
              type="button"
              onClick={() => {
                onOpenDNA(contextMenu.planet.track.id)
                setContextMenu(null)
              }}
              className="flex w-full cursor-pointer items-center rounded-xl px-2.5 py-1.5 text-left hover:bg-white/12"
            >
              {lang === 'en' ? 'Inspect Music DNA' : '查看音乐基因 DNA'}
            </button>
          )}
          <button
            type="button"
            onClick={() => {
              const g = layout.galaxies.find((item) => item.id === contextMenu.planet.galaxyId)
              if (g) warpToGalaxy(g)
              setContextMenu(null)
            }}
            className="flex w-full cursor-pointer items-center rounded-xl px-2.5 py-1.5 text-left hover:bg-white/12"
          >
            {lang === 'en' ? 'Explore Artist Galaxy' : '巡游该歌手星系'}
          </button>
        </div>
      )}

      {/* Top Floating Liquid-Glass Telemetry & Galaxy Navigator HUD */}
      <div className="pointer-events-none absolute inset-x-0 top-0 z-10 flex flex-col gap-3 px-6 pt-5">
        <div className="flex items-center justify-between gap-4">
          <div className="pointer-events-auto flex items-center gap-3">
            <GlassCard
              blur={18}
              tint={0.52}
              className="flex items-center gap-3 !rounded-full px-4 py-2 text-white"
            >
              <span
                className="size-2 rounded-full"
                style={{ backgroundColor: accentHex, boxShadow: `0 0 12px ${accentHex}` }}
              />
              <span className="text-[12px] font-bold tracking-[0.18em]">AETHER UNIVERSE</span>
              <span className="h-3 w-px bg-white/20" />
              <span className="text-[11px] font-medium text-white/70 tabular-nums">
                {layout.galaxies.length} {lang === 'en' ? 'Galaxies' : '星系'} · {layout.systems.length}{' '}
                {lang === 'en' ? 'Systems' : '行星系'} · {layout.planets.length}{' '}
                {lang === 'en' ? 'Planets' : '星球'}
              </span>
            </GlassCard>
            <input
              type="text"
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === 'Enter' && searchQuery.trim()) {
                  const q = searchQuery.trim().toLowerCase()
                  const match = layout.planets.find((p) =>
                    `${p.track.title} ${p.track.artist} ${p.track.album}`.toLowerCase().includes(q),
                  )
                  if (match) {
                    warpToTrack(match.track.id, false)
                  }
                }
              }}
              placeholder={lang === 'en' ? 'Search star & Enter to warp…' : '搜索歌曲/歌手按回车飞向目标星球…'}
              className="w-[220px] rounded-full border border-white/18 bg-black/45 px-3.5 py-1.5 text-[11.5px] text-white placeholder:text-white/45 backdrop-blur-xl outline-none focus:border-cyan-400/70"
            />
          </div>

          <div className="pointer-events-auto flex items-center gap-2">
            <GlassButton
              size="sm"
              material={cinematicTour ? 'tinted' : 'clear'}
              className="!text-white"
              style={cinematicTour ? { backgroundColor: accentHex } : undefined}
              onClick={() => setCinematicTour((v) => !v)}
            >
              {cinematicTour
                ? lang === 'en'
                  ? 'Cinematic Tour: ON'
                  : '自动电影运镜 · 开'
                : lang === 'en'
                  ? 'Cinematic Tour: OFF'
                  : '自动电影运镜 · 关'}
            </GlassButton>
            <GlassButton
              size="sm"
              material="clear"
              className="!text-white"
              onClick={() => setShowLinks((v) => !v)}
            >
              {showLinks
                ? lang === 'en'
                  ? 'Style Orbits: ON'
                  : '风格光轨 · 开'
                : lang === 'en'
                  ? 'Style Orbits: OFF'
                  : '风格光轨 · 关'}
            </GlassButton>
            <GlassButton
              size="sm"
              material="clear"
              className="!text-white"
              onClick={() => warpToTrack(currentTrackId, false)}
            >
              {lang === 'en' ? 'Locate Playing' : '定位当前星球'}
            </GlassButton>
            <GlassButton
              size="sm"
              material="clear"
              className="!text-white"
              onClick={() => {
                onClose()
                onOpenVinyl3D()
              }}
            >
              {lang === 'en' ? '3D Vinyl Room' : '切换 3D 黑胶空间'}
            </GlassButton>
            <GlassButton size="sm" material="clear" className="!text-white" onClick={onClose}>
              {lang === 'en' ? 'Exit (Esc)' : '返回主页'}
            </GlassButton>
          </div>
        </div>

        {/* Quick Galaxy Warp Pills */}
        {layout.galaxies.length > 0 && (
          <div
            data-hscroll="true"
            className="pointer-events-auto flex max-w-full items-center gap-1.5 overflow-x-auto pb-1 [scrollbar-width:none] [&::-webkit-scrollbar]:hidden"
          >
            {layout.galaxies.slice(0, 12).map((g) => (
              <button
                key={g.id}
                type="button"
                onClick={() => warpToGalaxy(g)}
                className="shrink-0 cursor-pointer rounded-full border border-white/15 bg-black/35 px-3 py-1 text-[11px] font-medium text-white/80 backdrop-blur-md transition hover:border-white/35 hover:bg-white/15 hover:text-white"
              >
                <span
                  className="mr-1.5 inline-block size-1.5 rounded-full align-middle"
                  style={{ backgroundColor: `hsl(${g.hue}, 82%, 68%)` }}
                />
                {g.artist.length > 16 ? `${g.artist.slice(0, 15)}…` : g.artist}
              </button>
            ))}
          </div>
        )}
      </div>

      {/* Hover Tooltip */}
      {hoveredInfo && (
        <div
          className="pointer-events-none fixed z-20 rounded-2xl border border-white/20 bg-[#080d1e]/88 px-3.5 py-2 text-left shadow-[0_14px_38px_rgba(0,0,0,0.65)] backdrop-blur-xl"
          style={{
            left: Math.min(window.innerWidth - 260, hoveredInfo.x + 16),
            top: Math.max(70, hoveredInfo.y - 54),
          }}
        >
          <div className="max-w-[220px] truncate text-[12.5px] font-bold text-white">
            {hoveredInfo.track.title}
          </div>
          <div className="max-w-[220px] truncate text-[11px] text-white/65">
            {hoveredInfo.track.artist} · {hoveredInfo.track.album}
          </div>
          <div className="mt-1 flex items-center gap-2 text-[10px] font-semibold tracking-wider text-cyan-300/90 uppercase">
            <span>{hoveredInfo.plays > 0 ? `${hoveredInfo.plays} ${lang === 'en' ? 'PLAYS' : '次播放'}` : lang === 'en' ? 'NEW STAR' : '未探索星球'}</span>
            <span>·</span>
            <span>{lang === 'en' ? 'Double-click to warp' : '双击飞向并播放'}</span>
          </div>
        </div>
      )}

      {/* Bottom Floating Focused Planet Card + Interaction Legend */}
      <div className="pointer-events-none absolute inset-x-0 bottom-5 z-10 flex items-end justify-between gap-4 px-6">
        {focusedPlanet ? (
          <GlassCard
            blur={20}
            tint={0.56}
            className="pointer-events-auto flex max-w-[420px] items-center gap-3.5 !rounded-[24px] p-3 text-white"
          >
            <div className="relative size-14 shrink-0 overflow-hidden rounded-[14px] border border-white/20 bg-white/5">
              {focusedPlanet.track.artworkUrl ? (
                <img
                  src={focusedPlanet.track.artworkUrl}
                  alt={focusedPlanet.track.title}
                  className="h-full w-full object-cover"
                />
              ) : (
                <div
                  className="h-full w-full"
                  style={{ background: `radial-gradient(circle, hsl(${focusedPlanet.hue},80%,65%), #0a1026)` }}
                />
              )}
            </div>
            <div className="min-w-0 flex-1">
              <div className="flex items-center gap-1.5">
                <span className="truncate text-[13.5px] font-bold">{focusedPlanet.track.title}</span>
                {focusedPlanet.track.id === currentTrackId && (
                  <span className="shrink-0 rounded-full bg-emerald-400/20 px-1.5 py-0.5 text-[9.5px] font-bold text-emerald-300">
                    {lang === 'en' ? 'PLAYING' : '引力源'}
                  </span>
                )}
              </div>
              <div className="mt-0.5 truncate text-[11.5px] text-white/65">
                {focusedPlanet.track.artist} · {focusedPlanet.track.album}
              </div>
              <div className="mt-1 flex items-center gap-2 text-[10px] font-semibold tracking-wider text-white/50 uppercase tabular-nums">
                <span>{focusedPlanet.track.format}</span>
                <span>·</span>
                <span>
                  {focusedPlanet.plays} {lang === 'en' ? 'PLAYS' : '次播放'}
                </span>
              </div>
            </div>
            <GlassButton
              size="sm"
              material="tinted"
              className="shrink-0 !text-white"
              style={{ backgroundColor: accentHex }}
              onClick={() => warpToTrack(focusedPlanet.track.id, true)}
            >
              {lang === 'en' ? 'Warp & Play' : '跃迁播放'}
            </GlassButton>
          </GlassCard>
        ) : (
          <div />
        )}

        <div className="pointer-events-none hidden rounded-full border border-white/12 bg-black/40 px-4 py-1.5 text-[11px] font-medium text-white/65 backdrop-blur-md md:block">
          {lang === 'en'
            ? 'Scroll: Warp through galaxies · Drag: Orbit 3D · Double-click planet: Fly & Play'
            : '滚轮：穿越星系 · 拖拽：3D 环视 · 双击星球：平滑跃迁并播放'}
        </div>
      </div>
    </div>
  )
}
