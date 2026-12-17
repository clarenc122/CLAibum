import React, { useEffect, useRef } from 'react'
import type { ProConfig, UltraVisualizerId } from '@/lib/nativeBridge'
import { sampleLiveSpectrum } from '@/lib/audioSpectrum'
import { aetherEngine } from '@/lib/aetherEngine'

export const DEFAULT_PRO_CONFIG: ProConfig = {
  enabled: true,
  finish: 'iridescent',
  discMaterial: 'holoPrism',
  islandGlow: true,
  timeKey: true,
  customColors: ['#64748b', '#cbd5e1', '#d6b896'],
  edgeAura: 0.32,
  stageVisualizer: 'off',
}

export function resolveChromaticPalette(
  finish: ProConfig['finish'],
  _customColors: [string, string, string],
  accentHex: string,
): [string, string, string] {
  switch (finish) {
    case 'cyberHolo': // 绯夜琥珀 Crimson Ember
      return ['#e11d48', '#f97316', '#fda4af']
    case 'auroraMint': // 翡翠极光 Nordic Jade
      return ['#059669', '#14b8a6', '#38bdf8']
    case 'chameleon': // 专辑随色 Adaptive Album
      return [accentHex, '#94a3b8', '#e2e8f0']
    case 'custom': // 曜金钛银 Obsidian Champagne
      return ['#64748b', '#d6b896', '#e2e8f0']
    default: // iridescent: 冰曜星钻 Glacier Opal
      return ['#2563eb', '#60a5fa', '#a5b4fc']
  }
}

export function drawUltraVisualizerFrame(
  ctx: CanvasRenderingContext2D,
  w: number,
  h: number,
  ts: number,
  mode: UltraVisualizerId,
  colors: [string, string, string],
  playing: boolean,
  darkMode: boolean,
  _bassEnergy: number,
  isStageBackdrop: boolean,
  stageCx?: number,
  stageCy?: number,
  stageRadius?: number,
  waveSensitivity = 1.0,
  waveScale = 1.0,
) {
  ctx.clearRect(0, 0, w, h)
  if (mode === 'off') return

  const spec = sampleLiveSpectrum(playing)
  const bins = spec.bins
  const live = spec.isLive
  const t = ts * 0.001
  const [c1, c2, c3] = colors
  const alphaBase = isStageBackdrop ? (darkMode ? 0.56 : 0.44) : 0.92
  const sens = Math.max(0.2, Math.min(2.0, waveSensitivity))
  const scl = Math.max(0.65, Math.min(1.45, waveScale))

  if (mode === 'holoRing') {
    // Clean, subtle ambient halo only — no wobbly wireframe rings!
    const cx = stageCx ?? w * 0.5
    const cy = stageCy ?? h * (isStageBackdrop ? 0.43 : 0.5)
    const baseR =
      (stageRadius ?? Math.min(w, h) * (isStageBackdrop ? 0.255 : 0.285)) *
      scl *
      (1 + spec.beatPulse * 0.06 * sens + spec.bass * 0.04 * sens)

    const haloRadius = baseR * (1.45 + spec.bass * 0.45 * sens)
    const halo = ctx.createRadialGradient(cx, cy, baseR * 0.25, cx, cy, haloRadius)
    halo.addColorStop(0, `${c1}${live ? '2c' : '12'}`)
    halo.addColorStop(0.55, `${c2}${live ? '18' : '08'}`)
    halo.addColorStop(1, 'rgba(0,0,0,0)')
    ctx.fillStyle = halo
    ctx.beginPath()
    ctx.arc(cx, cy, haloRadius, 0, Math.PI * 2)
    ctx.fill()
    return
  }

  if (mode === 'cyberRibbon') {
    const ribbons = 4
    const ribbonColors = [c1, c2, c3, c1]
    const bandEnergy = [spec.bass, spec.mid, spec.treble, spec.rms]
    for (let r = 0; r < ribbons; r++) {
      const grad = ctx.createLinearGradient(0, 0, w, 0)
      grad.addColorStop(0, ribbonColors[r])
      grad.addColorStop(0.5, ribbonColors[(r + 1) % 3])
      grad.addColorStop(1, ribbonColors[(r + 2) % 3])

      ctx.strokeStyle = grad
      const energy = live ? bandEnergy[r] : 0.02
      ctx.globalAlpha = alphaBase * (live ? 0.45 + energy * 0.55 : 0.22)
      ctx.lineWidth = isStageBackdrop ? 2.2 + energy * 2.2 : 2.5 + energy * 2.4
      ctx.beginPath()
      const midY = h * (0.34 + r * 0.09)
      for (let x = 0; x <= w; x += 6) {
        const nx = x / w
        const env = Math.sin(nx * Math.PI)
        const fIdx = Math.min(30, Math.max(0, nx * 31))
        const i0 = Math.floor(fIdx)
        const frac = fIdx - i0
        const bVal = live ? bins[i0] + (bins[i0 + 1] - bins[i0]) * frac : 0.02
        const signed = (r % 2 === 0 ? 1 : -1) * Math.sin(nx * Math.PI * (3 + r) + t * 1.4)
        const disp = bVal * h * (0.14 + energy * 0.18) * sens * env * signed
        const y = midY + disp
        if (x === 0) ctx.moveTo(x, y)
        else ctx.lineTo(x, y)
      }
      ctx.stroke()
    }
    ctx.globalAlpha = 1
    return
  }

  if (mode === 'prismMatrix') {
    const cols = 32
    const gap = Math.max(3, w * 0.008)
    const colW = Math.max(4, (w - gap * (cols + 1)) / cols)
    const baseline = h * 0.74
    const maxH = h * 0.58

    for (let i = 0; i < cols; i++) {
      const norm = i / (cols - 1)
      const val = live ? bins[i] : 0.015
      const bh = Math.min(maxH, Math.max(3, val * maxH))
      const x = gap + i * (colW + gap)
      const hue = Math.round((norm * 290 + t * 24) % 360)

      ctx.fillStyle = `hsla(${hue}, 90%, ${darkMode ? 65 : 50}%, ${live ? alphaBase * 0.9 : alphaBase * 0.3})`
      ctx.beginPath()
      ctx.roundRect(x, baseline - bh, colW, bh, 3)
      ctx.fill()
    }
    return
  }

  if (mode === 'liquidPlasma') {
    const orbs = [
      { cx: 0.28, cy: 0.44, r: 0.3, color: c1, band: spec.bass, ph: 0 },
      { cx: 0.68, cy: 0.38, r: 0.31, color: c2, band: spec.mid, ph: 2.1 },
      { cx: 0.5, cy: 0.62, r: 0.28, color: c3, band: spec.treble, ph: 4.2 },
    ]
    ctx.globalAlpha = alphaBase
    for (const o of orbs) {
      const energy = live ? o.band : 0.05
      const ox = w * (o.cx + 0.08 * Math.sin(t * 0.45 + o.ph))
      const oy = h * (o.cy + 0.08 * Math.cos(t * 0.52 + o.ph))
      const rr = Math.min(w, h) * o.r * scl * (0.76 + energy * 0.85 * sens + spec.beatPulse * 0.25 * sens)
      const g = ctx.createRadialGradient(ox, oy, 4, ox, oy, rr)
      const aHex = live ? Math.round(64 + Math.min(1, energy) * 96).toString(16).padStart(2, '0') : '26'
      g.addColorStop(0, `${o.color}${aHex}`)
      g.addColorStop(0.55, `${o.color}28`)
      g.addColorStop(1, 'rgba(0,0,0,0)')
      ctx.fillStyle = g
      ctx.beginPath()
      ctx.arc(ox, oy, rr, 0, Math.PI * 2)
      ctx.fill()
    }
    ctx.globalAlpha = 1
  }
}

export interface UltraStageBackdropProps {
  proConfig: ProConfig
  accentHex: string
  albumHex?: string
  playing: boolean
  darkMode: boolean
  simplified: boolean
  bassEnergy: number
  showCenterHalo?: boolean
  waveSensitivity?: number
  waveScale?: number
}

export const UltraStageBackdrop: React.FC<UltraStageBackdropProps> = ({
  proConfig,
  accentHex,
  albumHex,
  playing,
  darkMode,
  simplified,
  bassEnergy,
  showCenterHalo = true,
  waveSensitivity = 1.0,
  waveScale = 1.0,
}) => {
  const canvasRef = useRef<HTMLCanvasElement | null>(null)
  const auraRef = useRef<HTMLDivElement | null>(null)
  const palette = resolveChromaticPalette(proConfig.finish, proConfig.customColors, accentHex)
  const spotlightHex = albumHex || accentHex || '#94a3b8'
  const auraAlpha = Math.max(0, Math.min(1, proConfig.edgeAura ?? 0))

  useEffect(() => {
    if (simplified || !proConfig.enabled) {
      document.documentElement.style.setProperty('--ultra-beat', '0')
      return
    }
    const [c1, c2] = palette
    return aetherEngine.subscribe(
      'AETHER.AURA',
      (ts, _dt, profile) => {
        const spec = sampleLiveSpectrum(playing)
        const beatVal = spec.isLive ? Math.min(1, spec.bass * 0.72 + spec.beatPulse * 0.58) : 0
        document.documentElement.style.setProperty('--ultra-beat', beatVal.toFixed(3))

        if (auraRef.current && auraAlpha > 0.02) {
          const dynOp =
            auraAlpha * (spec.isLive ? (darkMode ? 0.56 + beatVal * 0.36 : 0.58 + beatVal * 0.32) : darkMode ? 0.28 : 0.44)
          const spread = Math.round(36 + auraAlpha * 44 + beatVal * 38)
          auraRef.current.style.opacity = String(Math.min(1, dynOp))
          auraRef.current.style.boxShadow = darkMode
            ? `inset 0 0 ${spread}px ${spotlightHex}48, inset 18px 0 ${spread + 12}px ${c1}2e, inset -18px 0 ${spread + 12}px ${c2}2a`
            : `inset 0 0 ${spread + 8}px ${spotlightHex}54, inset 22px 0 ${spread + 18}px ${c1}48, inset -22px 0 ${spread + 18}px ${c2}44`
        }

        if (!showCenterHalo) return
        const canvas = canvasRef.current
        if (!canvas) return
        const ctx = canvas.getContext('2d')
        if (!ctx) return
        const w = canvas.clientWidth || window.innerWidth
        const h = canvas.clientHeight || window.innerHeight
        const dpr = Math.min(window.devicePixelRatio || 1, profile.maxDpr)
        if (canvas.width !== Math.round(w * dpr) || canvas.height !== Math.round(h * dpr)) {
          canvas.width = Math.round(w * dpr)
          canvas.height = Math.round(h * dpr)
        }
        ctx.save()
        ctx.scale(dpr, dpr)
        ctx.clearRect(0, 0, w, h)
        if (profile.tier === 0) {
          ctx.restore()
          return
        }

        const stageEl = document.querySelector('[data-coverflow-stage]')
        let stageCx = w * 0.5
        let stageCy = h * 0.42
        let stageLeft = 0
        let stageRight = w
        let stageWidth = w
        let artworkApprox = Math.min(w * 0.32, h * 0.42, 300)
        if (stageEl) {
          const sr = stageEl.getBoundingClientRect()
          if (sr.width > 40 && sr.height > 40) {
            stageLeft = sr.left
            stageRight = sr.right
            stageWidth = sr.width
            stageCx = sr.left + sr.width * 0.5
            stageCy = sr.top + sr.height * 0.5
            artworkApprox = Math.max(168, Math.min(sr.width * 0.36, sr.height * 0.72, 336))
          }
        }
        const stageRadius = artworkApprox * 0.64

        if (proConfig.stageVisualizer !== 'off' && profile.tier >= 2) {
          drawUltraVisualizerFrame(
            ctx,
            w,
            h,
            ts,
            proConfig.stageVisualizer,
            palette,
            playing,
            darkMode,
            bassEnergy,
            true,
            stageCx,
            stageCy,
            stageRadius,
            waveSensitivity,
            waveScale,
          )
        }

        // 1. Continuous Architectural Zenith Light Beam ("一束光" seamlessly echoing the opening film)
        const beamTopW = 24 + beatVal * 10
        const beamBotW = artworkApprox * (1.85 + beatVal * 0.16)
        const beamEndY = stageCy + artworkApprox * 0.68
        const beamGrad = ctx.createLinearGradient(stageCx, 0, stageCx, beamEndY)
        if (darkMode) {
          beamGrad.addColorStop(0, `${c2}${spec.isLive ? '38' : '24'}`)
          beamGrad.addColorStop(0.28, `${spotlightHex}${spec.isLive ? '22' : '15'}`)
          beamGrad.addColorStop(0.72, `${c1}${spec.isLive ? '12' : '0a'}`)
          beamGrad.addColorStop(1, 'rgba(0,0,0,0)')
        } else {
          beamGrad.addColorStop(0, `${c1}${spec.isLive ? '46' : '34'}`)
          beamGrad.addColorStop(0.32, `${c2}${spec.isLive ? '34' : '24'}`)
          beamGrad.addColorStop(0.68, `${spotlightHex}${spec.isLive ? '22' : '16'}`)
          beamGrad.addColorStop(1, 'rgba(255,255,255,0)')
        }
        ctx.fillStyle = beamGrad
        ctx.beginPath()
        ctx.moveTo(stageCx - beamTopW * 0.5, 0)
        ctx.lineTo(stageCx + beamTopW * 0.5, 0)
        ctx.lineTo(stageCx + beamBotW * 0.5, beamEndY)
        ctx.lineTo(stageCx - beamBotW * 0.5, beamEndY)
        ctx.closePath()
        ctx.fill()

        // Delicate zenith light source glint at top center of stage
        const zenithGlow = ctx.createRadialGradient(stageCx, 0, 2, stageCx, 0, 145 + beatVal * 32)
        zenithGlow.addColorStop(0, darkMode ? `rgba(255,255,255,${(0.24 + beatVal * 0.14).toFixed(3)})` : `rgba(255,255,255,0.72)`)
        zenithGlow.addColorStop(0.4, `${c1}${darkMode ? '22' : '38'}`)
        zenithGlow.addColorStop(1, 'rgba(0,0,0,0)')
        ctx.fillStyle = zenithGlow
        ctx.beginPath()
        ctx.arc(stageCx, 0, 180, 0, Math.PI * 2)
        ctx.fill()

        // 2. Museum-grade Album-Adaptive Gallery Spotlight behind Cover Flow
        const spotR = Math.max(240, artworkApprox * 1.52) * (1 + beatVal * 0.07)
        const spot = ctx.createRadialGradient(stageCx, stageCy - artworkApprox * 0.08, artworkApprox * 0.12, stageCx, stageCy, spotR)
        if (darkMode) {
          spot.addColorStop(0, `${spotlightHex}${spec.isLive ? '32' : '20'}`)
          spot.addColorStop(0.48, `${spotlightHex}12`)
          spot.addColorStop(1, 'rgba(0,0,0,0)')
        } else {
          spot.addColorStop(0, `${spotlightHex}${spec.isLive ? '42' : '30'}`)
          spot.addColorStop(0.45, `${c2}${spec.isLive ? '28' : '1c'}`)
          spot.addColorStop(1, 'rgba(255,255,255,0)')
        }
        ctx.fillStyle = spot
        ctx.beginPath()
        ctx.arc(stageCx, stageCy, spotR, 0, Math.PI * 2)
        ctx.fill()

        // 3. Sculptural Curved Planetary Horizon Plinth Arc (subtle architectural eclipse edge grounding the reflection)
        const arcTopY = stageCy + artworkApprox * 0.5 + 10
        const arcSpan = Math.min(stageWidth * 0.84, Math.max(460, artworkApprox * 2.9))
        const arcRadius = Math.max(1200, arcSpan * 2.65)
        const arcCy = arcTopY + arcRadius
        const halfAng = Math.asin(Math.min(0.45, (arcSpan * 0.5) / arcRadius))

        const arcGrad = ctx.createLinearGradient(stageCx - arcSpan * 0.5, arcTopY, stageCx + arcSpan * 0.5, arcTopY)
        if (darkMode) {
          arcGrad.addColorStop(0, 'rgba(255,255,255,0)')
          arcGrad.addColorStop(0.22, `${c1}44`)
          arcGrad.addColorStop(0.5, `rgba(241,248,255,${(0.36 + beatVal * 0.24).toFixed(3)})`)
          arcGrad.addColorStop(0.78, `${c2}44`)
          arcGrad.addColorStop(1, 'rgba(255,255,255,0)')
        } else {
          arcGrad.addColorStop(0, 'rgba(37,99,235,0)')
          arcGrad.addColorStop(0.2, `${c1}6e`)
          arcGrad.addColorStop(0.5, `rgba(30,64,175,${(0.44 + beatVal * 0.24).toFixed(3)})`)
          arcGrad.addColorStop(0.8, `${c2}6e`)
          arcGrad.addColorStop(1, 'rgba(37,99,235,0)')
        }
        ctx.save()
        ctx.strokeStyle = arcGrad
        ctx.lineWidth = darkMode ? 1.2 : 1.5
        ctx.beginPath()
        ctx.arc(stageCx, arcCy, arcRadius, -Math.PI / 2 - halfAng, -Math.PI / 2 + halfAng)
        ctx.stroke()

        // Soft volumetric upward glow hugging the curved plinth apex
        const plinthBloom = ctx.createRadialGradient(stageCx, arcTopY + 4, 6, stageCx, arcTopY + 4, arcSpan * 0.34)
        plinthBloom.addColorStop(0, darkMode ? `${c2}${spec.isLive ? '22' : '12'}` : `${c1}${spec.isLive ? '38' : '26'}`)
        plinthBloom.addColorStop(1, 'rgba(0,0,0,0)')
        ctx.fillStyle = plinthBloom
        ctx.beginPath()
        ctx.ellipse(stageCx, arcTopY + 4, arcSpan * 0.36, 36, 0, 0, Math.PI * 2)
        ctx.fill()
        ctx.restore()

        // 4. Bang & Olufsen / Devialet Dual-Side Precision Optical Acoustic Columns (Far Outer Wings Only)
        if (stageWidth >= 740) {
          const wingOffset = Math.max(24, Math.min(44, stageWidth * 0.038))
          const leftX = stageLeft + wingOffset
          const rightX = stageRight - wingOffset
          const colH = Math.min(220, artworkApprox * 0.72)
          const segCount = 16
          const segGap = 5
          const segH = (colH - segGap * (segCount - 1)) / segCount
          const startY = stageCy - colH * 0.5
          const bins = spec.bins

          const drawWingColumn = (x: number, mirrorRight: boolean) => {
            for (let i = 0; i < segCount; i++) {
              // Symmetric center-outward spectral distribution (bass at center, highs at top/bottom tips)
              const distNorm = Math.abs(i - (segCount - 1) * 0.5) / ((segCount - 1) * 0.5)
              const bIdx = Math.min(30, Math.floor(distNorm * 24) + (mirrorRight ? 1 : 0))
              const energy = spec.isLive ? bins[bIdx] : 0
              const barW = 2.5 + energy * 11.5
              const y = startY + i * (segH + segGap)
              const drawX = mirrorRight ? x - barW : x

              const baseAlpha = spec.isLive
                ? Math.min(0.92, (darkMode ? 0.16 : 0.28) + energy * 0.78)
                : darkMode
                  ? 0.13
                  : 0.28

              ctx.fillStyle =
                energy > 0.45
                  ? darkMode
                    ? `rgba(248, 250, 252, ${baseAlpha.toFixed(3)})`
                    : `${c1}`
                  : distNorm < 0.45
                    ? c2
                    : c1
              ctx.globalAlpha = baseAlpha
              ctx.beginPath()
              ctx.roundRect(drawX, y, barW, segH, 2)
              ctx.fill()
            }
            ctx.globalAlpha = 1
          }

          drawWingColumn(leftX, false)
          drawWingColumn(rightX, true)
        }

        ctx.restore()
      },
      10,
    )
  }, [
    simplified,
    proConfig.enabled,
    proConfig.stageVisualizer,
    showCenterHalo,
    waveSensitivity,
    waveScale,
    auraAlpha,
    spotlightHex,
    palette[0],
    palette[1],
    palette[2],
    playing,
    darkMode,
    bassEnergy,
  ])

  if (simplified || !proConfig.enabled) return null

  const [c1, c2] = palette

  return (
    <>
      {showCenterHalo && (
        <canvas
          ref={canvasRef}
          aria-hidden
          className="pointer-events-none fixed inset-0 z-[1] h-full w-full"
        />
      )}
      {auraAlpha > 0.02 && (
        <div
          ref={auraRef}
          aria-hidden
          className="pointer-events-none fixed inset-0 z-[2]"
          style={{
            opacity: auraAlpha * (darkMode ? 0.28 : 0.44),
            boxShadow: darkMode
              ? `
              inset 0 0 ${Math.round(36 + auraAlpha * 42)}px ${spotlightHex}48,
              inset 18px 0 ${Math.round(48 + auraAlpha * 48)}px ${c1}2e,
              inset -18px 0 ${Math.round(48 + auraAlpha * 48)}px ${c2}2a
            `
              : `
              inset 0 0 ${Math.round(44 + auraAlpha * 44)}px ${spotlightHex}54,
              inset 22px 0 ${Math.round(54 + auraAlpha * 48)}px ${c1}48,
              inset -22px 0 ${Math.round(54 + auraAlpha * 48)}px ${c2}44
            `,
          }}
        />
      )}
    </>
  )
}
