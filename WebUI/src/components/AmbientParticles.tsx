import { memo, useEffect, useRef } from 'react'

import { FULLSCREEN_VERT, PARTICLE_FRAG, PARTICLE_VERT, VOLUMETRIC_FRAG } from '@/components/spatialShaders'
import { sampleLiveSpectrum } from '@/lib/audioSpectrum'

export type ParticleStyle = 'off' | 'starlight' | 'sakura' | 'prism' | 'aurora' | 'sparks' | 'wonderland'

type AmbientParticlesProps = {
  style: ParticleStyle
  density: number // 10 - 100
  speed: number // 0.3 - 2.2
  playing: boolean
  audioReactive: boolean
  accentHex: string
  darkMode: boolean
}

const STYLE_TO_INDEX: Record<Exclude<ParticleStyle, 'off'>, number> = {
  starlight: 0,
  sakura: 1,
  prism: 2,
  aurora: 3,
  sparks: 4,
  wonderland: 5,
}

const GPU_PARTICLE_COUNT = 4500

function hexToRgb01(hex: string): [number, number, number] {
  const clean = hex.replace('#', '')
  const full = clean.length === 3 ? clean.split('').map((c) => c + c).join('') : clean
  const n = parseInt(full, 16)
  if (Number.isNaN(n)) return [0.49, 0.23, 0.93]
  return [((n >> 16) & 255) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255]
}

function compileShader(gl: WebGL2RenderingContext, type: number, source: string): WebGLShader | null {
  const sh = gl.createShader(type)
  if (!sh) return null
  gl.shaderSource(sh, source)
  gl.compileShader(sh)
  if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) {
    console.warn('[SpatialCosmos] Shader compile error:', gl.getShaderInfoLog(sh))
    gl.deleteShader(sh)
    return null
  }
  return sh
}

function createProgram(gl: WebGL2RenderingContext, vsSrc: string, fsSrc: string): WebGLProgram | null {
  const vs = compileShader(gl, gl.VERTEX_SHADER, vsSrc)
  const fs = compileShader(gl, gl.FRAGMENT_SHADER, fsSrc)
  if (!vs || !fs) {
    if (vs) gl.deleteShader(vs)
    if (fs) gl.deleteShader(fs)
    return null
  }
  const prog = gl.createProgram()
  if (!prog) {
    gl.deleteShader(vs)
    gl.deleteShader(fs)
    return null
  }
  gl.attachShader(prog, vs)
  gl.attachShader(prog, fs)
  gl.linkProgram(prog)
  gl.deleteShader(vs)
  gl.deleteShader(fs)
  if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
    console.warn('[SpatialCosmos] Program link error:', gl.getProgramInfoLog(prog))
    gl.deleteProgram(prog)
    return null
  }
  return prog
}

// Deterministic seeded PRNG so the 4,500 GPU particles have rich, artifact-free blue-noise-like distribution
function buildParticleSeedBuffer(count: number): Float32Array {
  const data = new Float32Array(count * 8)
  let s = 0x51a7_c053
  const nextRand = () => {
    s = (Math.imul(s, 1664525) + 1013904223) >>> 0
    return s / 4294967295
  }
  for (let i = 0; i < count; i++) {
    const o = i * 8
    // Shuffle activation threshold via golden ratio so lowering density thins all depth layers evenly
    data[o + 0] = (i * 0.61803398875) % 1.0
    data[o + 1] = nextRand() // randA
    data[o + 2] = nextRand() // randB
    data[o + 3] = nextRand() // randC
    data[o + 4] = nextRand() // randD
    data[o + 5] = nextRand() // randE
    // Power-law size distribution (many fine dust stars, rare commanding giants)
    data[o + 6] = Math.pow(nextRand(), 1.85)
    data[o + 7] = nextRand() // layerKind
  }
  return data
}

/**
 * Monumental 60fps GPU WebGL2 Spatial Environment & 4,500-Particle 3D Perspective Engine.
 * Pass 1: Full-screen volumetric domain-warped FBM / 16-step raymarched spatial environment.
 * Pass 2: 4,500 true 3D-projected GPU point sprites (Keplerian spiral galaxy, polar ice dust,
 *         faceted cathedral crystal shards, 3D notched Kyoto sakura currents, blackbody solar embers).
 */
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
  const meteorCanvasRef = useRef<HTMLCanvasElement | null>(null)

  const configRef = useRef({
    style,
    density,
    speed,
    playing,
    audioReactive,
    accentRgb: hexToRgb01(accentHex),
    darkMode,
  })
  configRef.current = {
    style,
    density,
    speed,
    playing,
    audioReactive,
    accentRgb: hexToRgb01(accentHex),
    darkMode,
  }

  const mouseRef = useRef({ tx: 0, ty: 0, x: 0, y: 0 })

  useEffect(() => {
    if (style === 'off') return
    const canvas = canvasRef.current
    if (!canvas) return

    const gl = canvas.getContext('webgl2', {
      alpha: true,
      antialias: false,
      depth: false,
      stencil: false,
      premultipliedAlpha: true,
      powerPreference: 'high-performance',
    })
    if (!gl) return

    const volProg = createProgram(gl, FULLSCREEN_VERT, VOLUMETRIC_FRAG)
    const ptProg = createProgram(gl, PARTICLE_VERT, PARTICLE_FRAG)
    if (!volProg || !ptProg) {
      if (volProg) gl.deleteProgram(volProg)
      if (ptProg) gl.deleteProgram(ptProg)
      return
    }

    // Empty VAO for Pass 1 fullscreen triangle
    const fullVao = gl.createVertexArray()

    // VAO + VBO for Pass 2 (4,500 GPU particles, uploaded once)
    const ptVao = gl.createVertexArray()
    const ptVbo = gl.createBuffer()
    gl.bindVertexArray(ptVao)
    gl.bindBuffer(gl.ARRAY_BUFFER, ptVbo)
    gl.bufferData(gl.ARRAY_BUFFER, buildParticleSeedBuffer(GPU_PARTICLE_COUNT), gl.STATIC_DRAW)
    gl.enableVertexAttribArray(0)
    gl.vertexAttribPointer(0, 4, gl.FLOAT, false, 32, 0)
    gl.enableVertexAttribArray(1)
    gl.vertexAttribPointer(1, 4, gl.FLOAT, false, 32, 16)
    gl.bindVertexArray(null)

    // Uniform locations — Pass 1
    const vLoc = {
      res: gl.getUniformLocation(volProg, 'uRes'),
      time: gl.getUniformLocation(volProg, 'uTime'),
      style: gl.getUniformLocation(volProg, 'uStyle'),
      energy: gl.getUniformLocation(volProg, 'uEnergy'),
      pulse: gl.getUniformLocation(volProg, 'uPulse'),
      density: gl.getUniformLocation(volProg, 'uDensity'),
      mouse: gl.getUniformLocation(volProg, 'uMouse'),
      accent: gl.getUniformLocation(volProg, 'uAccent'),
      dark: gl.getUniformLocation(volProg, 'uDark'),
      bass: gl.getUniformLocation(volProg, 'uBass'),
      mid: gl.getUniformLocation(volProg, 'uMid'),
      treble: gl.getUniformLocation(volProg, 'uTreble'),
      beat: gl.getUniformLocation(volProg, 'uBeat'),
    }

    // Uniform locations — Pass 2
    const pLoc = {
      res: gl.getUniformLocation(ptProg, 'uRes'),
      dpr: gl.getUniformLocation(ptProg, 'uDpr'),
      time: gl.getUniformLocation(ptProg, 'uTime'),
      style: gl.getUniformLocation(ptProg, 'uStyle'),
      energy: gl.getUniformLocation(ptProg, 'uEnergy'),
      pulse: gl.getUniformLocation(ptProg, 'uPulse'),
      density: gl.getUniformLocation(ptProg, 'uDensity'),
      mouse: gl.getUniformLocation(ptProg, 'uMouse'),
      accent: gl.getUniformLocation(ptProg, 'uAccent'),
      dark: gl.getUniformLocation(ptProg, 'uDark'),
      bass: gl.getUniformLocation(ptProg, 'uBass'),
      mid: gl.getUniformLocation(ptProg, 'uMid'),
      treble: gl.getUniformLocation(ptProg, 'uTreble'),
      beat: gl.getUniformLocation(ptProg, 'uBeat'),
    }

    // Optional lightweight high-altitude shooting meteor streaks overlay (for Galactic Cosmos & Aurora)
    const meteorCanvas = meteorCanvasRef.current
    const mCtx = meteorCanvas?.getContext('2d') ?? null
    const meteor = {
      active: false,
      x: 0,
      y: 0,
      vx: 0,
      vy: 0,
      life: 0,
      maxLife: 1.0,
      len: 180,
      cooldown: 3.2,
    }

    let cssW = window.innerWidth
    let cssH = window.innerHeight
    let dpr = Math.min(window.devicePixelRatio || 1, 1.75)

    const resize = () => {
      cssW = window.innerWidth
      cssH = window.innerHeight
      dpr = Math.min(window.devicePixelRatio || 1, 1.75)
      canvas.width = Math.max(1, Math.floor(cssW * dpr))
      canvas.height = Math.max(1, Math.floor(cssH * dpr))
      gl.viewport(0, 0, canvas.width, canvas.height)

      if (meteorCanvas && mCtx) {
        meteorCanvas.width = Math.max(1, Math.floor(cssW * dpr))
        meteorCanvas.height = Math.max(1, Math.floor(cssH * dpr))
        mCtx.setTransform(dpr, 0, 0, dpr, 0, 0)
      }
    }
    resize()
    window.addEventListener('resize', resize)

    const onMouseMove = (e: MouseEvent) => {
      mouseRef.current.tx = (e.clientX / Math.max(1, cssW) - 0.5) * 2
      mouseRef.current.ty = (0.5 - e.clientY / Math.max(1, cssH)) * 2
    }
    const onMouseLeave = () => {
      mouseRef.current.tx = 0
      mouseRef.current.ty = 0
    }
    window.addEventListener('mousemove', onMouseMove, { passive: true })
    window.addEventListener('mouseleave', onMouseLeave, { passive: true })

    let raf = 0
    let lastTs = performance.now()
    let simTime = 0
    let smoothEnergy = 0
    let smoothBass = 0
    let smoothMid = 0
    let smoothTreble = 0
    let smoothBeat = 0
    let smoothAccent: [number, number, number] = [...configRef.current.accentRgb]

    gl.enable(gl.BLEND)

    const frame = (ts: number) => {
      raf = requestAnimationFrame(frame)
      if (document.hidden) {
        lastTs = ts
        return
      }
      const cfg = configRef.current
      if (cfg.style === 'off') return

      const dt = Math.min(0.05, Math.max(0.001, (ts - lastTs) / 1000))
      lastTs = ts

      // Real 32-band audio FFT coupling
      const spec = sampleLiveSpectrum(cfg.playing && cfg.audioReactive)
      const reactive = cfg.audioReactive && spec.isLive
      const targetBass = reactive ? spec.bass : 0
      const targetMid = reactive ? spec.mid : 0
      const targetTreble = reactive ? spec.treble : 0
      const targetBeat = reactive ? spec.beatPulse : 0

      smoothBass += (targetBass - smoothBass) * Math.min(1, dt * (targetBass > smoothBass ? 14 : 6))
      smoothMid += (targetMid - smoothMid) * Math.min(1, dt * 10)
      smoothTreble += (targetTreble - smoothTreble) * Math.min(1, dt * 10)
      smoothBeat += (targetBeat - smoothBeat) * Math.min(1, dt * (targetBeat > smoothBeat ? 22 : 9))

      const targetEnergy = cfg.playing && cfg.audioReactive ? (spec.isLive ? Math.min(1, 0.35 + spec.rms * 1.4) : 0.45) : 0.0
      smoothEnergy += (targetEnergy - smoothEnergy) * Math.min(1, dt * 3.0)

      smoothAccent[0] += (cfg.accentRgb[0] - smoothAccent[0]) * Math.min(1, dt * 3.0)
      smoothAccent[1] += (cfg.accentRgb[1] - smoothAccent[1]) * Math.min(1, dt * 3.0)
      smoothAccent[2] += (cfg.accentRgb[2] - smoothAccent[2]) * Math.min(1, dt * 3.0)

      // Weighty observatory camera parallax inertia
      const m = mouseRef.current
      const ease = Math.min(1, dt * 3.6)
      m.x += (m.tx - m.x) * ease
      m.y += (m.ty - m.y) * ease

      const speedBoost = cfg.speed * (1.0 + 0.25 * smoothEnergy + 0.18 * smoothBass)
      simTime += dt * speedBoost

      const pulse = reactive
        ? Math.min(1, smoothBass * 0.68 + smoothBeat * 0.65)
        : smoothEnergy * 0.18

      const styleIndex = STYLE_TO_INDEX[cfg.style]
      const densityNorm = Math.max(0.1, Math.min(1.0, cfg.density / 100))
      const darkFlag = cfg.darkMode ? 1.0 : 0.0

      gl.clearColor(0, 0, 0, 0)
      gl.clear(gl.COLOR_BUFFER_BIT)

      // --- PASS 1: Monumental Full-Screen Volumetric Environment ---
      gl.useProgram(volProg)
      gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA)
      gl.uniform2f(vLoc.res, canvas.width, canvas.height)
      gl.uniform1f(vLoc.time, simTime)
      gl.uniform1i(vLoc.style, styleIndex)
      gl.uniform1f(vLoc.energy, smoothEnergy)
      gl.uniform1f(vLoc.pulse, pulse)
      gl.uniform1f(vLoc.density, densityNorm)
      gl.uniform2f(vLoc.mouse, m.x, m.y)
      gl.uniform3f(vLoc.accent, smoothAccent[0], smoothAccent[1], smoothAccent[2])
      gl.uniform1f(vLoc.dark, darkFlag)
      gl.uniform1f(vLoc.bass, smoothBass)
      gl.uniform1f(vLoc.mid, smoothMid)
      gl.uniform1f(vLoc.treble, smoothTreble)
      gl.uniform1f(vLoc.beat, smoothBeat)
      gl.bindVertexArray(fullVao)
      gl.drawArrays(gl.TRIANGLES, 0, 3)

      // --- PASS 2: 4,500 True 3D Perspective GPU Particles ---
      gl.useProgram(ptProg)
      // Additive optical bloom on dark skies (except solid sakura petals which layer with soft translucency)
      if (cfg.darkMode && styleIndex !== 1) {
        gl.blendFunc(gl.ONE, gl.ONE)
      } else {
        gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA)
      }
      gl.uniform2f(pLoc.res, canvas.width, canvas.height)
      gl.uniform1f(pLoc.dpr, dpr)
      gl.uniform1f(pLoc.time, simTime)
      gl.uniform1i(pLoc.style, styleIndex)
      gl.uniform1f(pLoc.energy, smoothEnergy)
      gl.uniform1f(pLoc.pulse, pulse)
      gl.uniform1f(pLoc.density, densityNorm)
      gl.uniform2f(pLoc.mouse, m.x, m.y)
      gl.uniform3f(pLoc.accent, smoothAccent[0], smoothAccent[1], smoothAccent[2])
      gl.uniform1f(pLoc.dark, darkFlag)
      gl.uniform1f(pLoc.bass, smoothBass)
      gl.uniform1f(pLoc.mid, smoothMid)
      gl.uniform1f(pLoc.treble, smoothTreble)
      gl.uniform1f(pLoc.beat, smoothBeat)
      gl.bindVertexArray(ptVao)
      gl.drawArrays(gl.POINTS, 0, GPU_PARTICLE_COUNT)
      gl.bindVertexArray(null)

      // --- PASS 3 (Optional): High-altitude luminous shooting meteors for Cosmos, Aurora & Wonderland ---
      if (mCtx) {
        mCtx.clearRect(0, 0, cssW, cssH)
        if (styleIndex === 0 || styleIndex === 3 || styleIndex === 5) {
          if (!meteor.active) {
            meteor.cooldown -= dt
            if (meteor.cooldown <= 0) {
              meteor.active = true
              meteor.life = 0
              meteor.maxLife = 0.72 + Math.random() * 0.45
              meteor.x = cssW * (0.12 + Math.random() * 0.76)
              meteor.y = cssH * (0.04 + Math.random() * 0.30)
              const dir = Math.random() > 0.35 ? 1 : -1
              const spd = 560 + Math.random() * 340
              const ang = dir > 0 ? 0.32 + Math.random() * 0.24 : Math.PI - 0.32 - Math.random() * 0.24
              meteor.vx = Math.cos(ang) * spd
              meteor.vy = Math.sin(ang) * spd
              meteor.len = 160 + Math.random() * 140
              meteor.cooldown = 4.5 + Math.random() * 6.5
            }
          } else {
            meteor.life += dt
            meteor.x += meteor.vx * dt
            meteor.y += meteor.vy * dt
            const frac = meteor.life / meteor.maxLife
            if (frac >= 1) {
              meteor.active = false
            } else {
              const alpha = Math.sin(frac * Math.PI) * (cfg.darkMode ? 0.88 : 0.78)
              const mag = Math.hypot(meteor.vx, meteor.vy) || 1
              const tx = meteor.x - (meteor.vx / mag) * meteor.len
              const ty = meteor.y - (meteor.vy / mag) * meteor.len
              const grad = mCtx.createLinearGradient(meteor.x, meteor.y, tx, ty)
              if (cfg.darkMode) {
                grad.addColorStop(0, `rgba(255, 255, 255, ${alpha.toFixed(3)})`)
                grad.addColorStop(
                  0.28,
                  styleIndex === 3
                    ? `rgba(110, 245, 210, ${(alpha * 0.58).toFixed(3)})`
                    : `rgba(170, 215, 255, ${(alpha * 0.62).toFixed(3)})`,
                )
                grad.addColorStop(1, 'rgba(170, 215, 255, 0)')
              } else {
                grad.addColorStop(0, `rgba(37, 99, 235, ${alpha.toFixed(3)})`)
                grad.addColorStop(
                  0.32,
                  styleIndex === 3
                    ? `rgba(13, 148, 136, ${(alpha * 0.62).toFixed(3)})`
                    : `rgba(79, 70, 229, ${(alpha * 0.52).toFixed(3)})`,
                )
                grad.addColorStop(1, 'rgba(79, 70, 229, 0)')
              }

              mCtx.save()
              mCtx.strokeStyle = grad
              mCtx.lineWidth = cfg.darkMode ? 1.65 : 1.9
              mCtx.lineCap = 'round'
              mCtx.beginPath()
              mCtx.moveTo(meteor.x, meteor.y)
              mCtx.lineTo(tx, ty)
              mCtx.stroke()

              // Crisp meteor head glint
              const glow = mCtx.createRadialGradient(meteor.x, meteor.y, 0, meteor.x, meteor.y, 9)
              glow.addColorStop(
                0,
                cfg.darkMode
                  ? `rgba(255, 255, 255, ${alpha.toFixed(3)})`
                  : `rgba(59, 130, 246, ${alpha.toFixed(3)})`,
              )
              glow.addColorStop(1, 'rgba(59, 130, 246, 0)')
              mCtx.fillStyle = glow
              mCtx.beginPath()
              mCtx.arc(meteor.x, meteor.y, 9, 0, Math.PI * 2)
              mCtx.fill()
              mCtx.restore()
            }
          }
        }
      }
    }

    raf = requestAnimationFrame(frame)
    return () => {
      cancelAnimationFrame(raf)
      window.removeEventListener('resize', resize)
      window.removeEventListener('mousemove', onMouseMove)
      window.removeEventListener('mouseleave', onMouseLeave)
      gl.deleteBuffer(ptVbo)
      gl.deleteVertexArray(ptVao)
      gl.deleteVertexArray(fullVao)
      gl.deleteProgram(volProg)
      gl.deleteProgram(ptProg)
    }
  }, [style === 'off'])

  if (style === 'off') return null

  return (
    <div aria-hidden className="pointer-events-none fixed inset-0 z-[1] overflow-hidden">
      <canvas ref={canvasRef} className="h-full w-full" />
      <canvas ref={meteorCanvasRef} className="absolute inset-0 h-full w-full" />
    </div>
  )
})
