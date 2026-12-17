import React, { useEffect, useRef, useState } from 'react'
import { sampleLiveSpectrum } from '@/lib/audioSpectrum'
import { aetherEngine } from '@/lib/aetherEngine'

interface LivingArtworkCanvasProps {
  artworkUrl?: string
  playing: boolean
  ultraMode: boolean
  radiusPx: number
  pointerRef: React.MutableRefObject<{ x: number; y: number; active: boolean }>
}

interface SceneAnalysis {
  lightCore: [number, number]
  stormScore: number
  depthStrength: number
  coreColor: [number, number, number]
}

const DEFAULT_ANALYSIS: SceneAnalysis = {
  lightCore: [0.5, 0.45],
  stormScore: 0.42,
  depthStrength: 0.72,
  coreColor: [0.72, 0.88, 1.0],
}

const VERT_SRC = `#version 300 es
precision highp float;
const vec2 POS[4] = vec2[4](
  vec2(-1.0, -1.0),
  vec2( 1.0, -1.0),
  vec2(-1.0,  1.0),
  vec2( 1.0,  1.0)
);
out vec2 vUv;
void main() {
  vec2 p = POS[gl_VertexID];
  vUv = vec2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
  gl_Position = vec4(p, 0.0, 1.0);
}
`

const FRAG_SRC = `#version 300 es
precision highp float;

uniform sampler2D uTex;
uniform float uTime;
uniform vec2 uPointer;      // smoothed [-1, 1]
uniform float uBass;
uniform float uMid;
uniform float uTreble;
uniform float uBeat;
uniform float uPlaying;
uniform vec2 uLightCore;    // auto-detected bright focal core UV
uniform vec3 uCoreColor;    // extracted bright core tint
uniform float uStormScore;  // 0..1 atmospheric/stormy intensity
uniform float uDepthScale;  // 0.35..1.0 parallax depth factor
uniform float uLightning;   // 0..1 intermittent lightning envelope
uniform vec2 uLightningPos; // storm flash origin UV
uniform float uRadiusNorm;  // rounded corner radius in normalized UV

in vec2 vUv;
out vec4 fragColor;

float hash21(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float a = hash21(i);
  float b = hash21(i + vec2(1.0, 0.0));
  float c = hash21(i + vec2(0.0, 1.0));
  float d = hash21(i + vec2(1.0, 1.0));
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
  float v = 0.0;
  float a = 0.5;
  mat2 rot = mat2(0.80, 0.60, -0.60, 0.80);
  for (int i = 0; i < 4; i++) {
    v += a * noise(p);
    p = rot * p * 2.02 + vec2(1.7, 9.2);
    a *= 0.5;
  }
  return v;
}

float luma(vec3 c) {
  return dot(c, vec3(0.299, 0.587, 0.114));
}

// Rounded-rect signed distance for liquid-glass optical edge refraction
float sdRoundBox(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + r;
  return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

void main() {
  vec2 uv = vUv;
  float t = uTime;

  // 1. Multi-layer Procedural Depth Estimation (luminance + radial subject lift)
  vec3 raw = texture(uTex, uv).rgb;
  float lum = luma(raw);

  // Sobel edge magnitude protects crisp album typography & foreground outlines from cloud warp
  float px = 1.0 / 280.0;
  float lL = luma(texture(uTex, clamp(uv + vec2(-px, 0.0), 0.0, 1.0)).rgb);
  float lR = luma(texture(uTex, clamp(uv + vec2( px, 0.0), 0.0, 1.0)).rgb);
  float lU = luma(texture(uTex, clamp(uv + vec2(0.0, -px), 0.0, 1.0)).rgb);
  float lD = luma(texture(uTex, clamp(uv + vec2(0.0,  px), 0.0, 1.0)).rgb);
  float edge = clamp(length(vec2(lR - lL, lD - lU)) * 4.2, 0.0, 1.0);
  float smoothMask = 1.0 - smoothstep(0.18, 0.62, edge);

  // Depth heuristic: bright focal center & lower foreground sit closer; dark/upper skies sit deeper
  float radialCenter = 1.0 - clamp(length((uv - vec2(0.5, 0.52)) * vec2(1.25, 1.15)), 0.0, 1.0);
  float depth = clamp(0.22 + lum * 0.42 + radialCenter * 0.28 + (uv.y * 0.14), 0.0, 1.0);

  // 2. 2.5D Pointer Parallax + Subtle Bass Breathing Zoom
  float breathZoom = 1.0 - (0.016 + uBass * 0.014 * uPlaying + uBeat * 0.010 * uPlaying);
  vec2 zoomedUv = (uv - 0.5) * breathZoom + 0.5;
  vec2 parallaxShift = uPointer * (depth - 0.45) * 0.036 * uDepthScale;
  vec2 pUv = zoomedUv + parallaxShift;

  // 3. Flowing Clouds & Atmospheric Drift (masked by smoothMask so sharp art/text stays razor crisp!)
  float flowSpeed = mix(0.11, 0.24, uPlaying) + uBass * 0.16 * uPlaying;
  vec2 flowCoord = pUv * 3.4 + vec2(t * flowSpeed * 0.42, -t * flowSpeed * 0.26);
  float n1 = fbm(flowCoord);
  float n2 = fbm(flowCoord * 1.65 - vec2(t * flowSpeed * 0.31, t * flowSpeed * 0.19) + vec2(n1 * 0.8));
  vec2 cloudWarp = (vec2(n1 - 0.5, n2 - 0.5)) * 0.017 * smoothMask * (0.55 + uStormScore * 0.75 + uBass * 0.65 * uPlaying);

  // Mask cloud warp mostly to atmospheric clouds / mist (mid-to-bright smooth areas or upper sky)
  float skyWeight = smoothstep(0.95, 0.12, pUv.y) * 0.55 + smoothstep(0.18, 0.85, lum) * 0.45;
  vec2 finalUv = clamp(pUv + cloudWarp * skyWeight, 0.002, 0.998);

  // 4. Liquid-Glass Optical Edge Refraction (chromatic dispersion near rounded bevel)
  vec2 centered = uv - 0.5;
  float sd = sdRoundBox(centered, vec2(0.5), clamp(uRadiusNorm, 0.04, 0.24));
  float rimBand = smoothstep(-0.085, -0.004, sd);
  vec2 rimDir = normalize(centered + vec2(1e-4));
  float refractAmt = rimBand * (0.009 + uBeat * 0.005 * uPlaying);

  vec3 col;
  col.r = texture(uTex, clamp(finalUv + rimDir * refractAmt * 1.15, 0.002, 0.998)).r;
  col.g = texture(uTex, finalUv).g;
  col.b = texture(uTex, clamp(finalUv - rimDir * refractAmt * 1.15, 0.002, 0.998)).b;

  // 5. Breathing Central Light Core + Subtle Volumetric Bloom
  vec2 coreUv = uLightCore + uPointer * 0.025 * uDepthScale;
  float coreDist = length((uv - coreUv) * vec2(1.0, 1.0));
  float breath = 0.5 + 0.5 * sin(t * 1.65);
  float corePulse = (0.14 + breath * 0.12) + (uBass * 0.22 + uBeat * 0.26) * uPlaying;
  float coreGlow = exp(-coreDist * coreDist * 9.5) * corePulse * (0.55 + uStormScore * 0.65);
  // Subtle directional light rays from core
  vec2 toCore = uv - coreUv;
  float rayAngle = atan(toCore.y, toCore.x);
  float rays = pow(0.5 + 0.5 * sin(rayAngle * 5.0 + t * 0.35), 3.0) * exp(-coreDist * 3.6) * corePulse * 0.35;
  col += uCoreColor * (coreGlow + rays) * (0.35 + lum * 0.75);

  // 6. Intermittent Atmospheric Lightning (only for high-contrast/stormy artworks like Cryon!)
  if (uLightning > 0.01 && uStormScore > 0.28) {
    vec2 lPos = uLightningPos + uPointer * 0.02;
    float lDist = length(uv - lPos);
    // Volumetric cloud flash illumination
    float cloudLit = exp(-lDist * lDist * 5.5) * (0.35 + 0.65 * n2) * smoothMask;
    // Forked plasma bolt filament near flash origin
    vec2 boltCoord = (uv - lPos);
    float boltJitter = (fbm(vec2(boltCoord.y * 14.0, t * 8.0)) - 0.5) * 0.08;
    float boltLine = exp(-abs(boltCoord.x + boltJitter) * 95.0) * smoothstep(0.36, 0.0, abs(boltCoord.y)) * smoothstep(0.0, 0.04, boltCoord.y + 0.12);
    vec3 boltColor = mix(vec3(0.68, 0.90, 1.0), vec3(0.95, 0.98, 1.0), 0.55);
    col += boltColor * uLightning * uStormScore * (cloudLit * 0.75 + boltLine * 0.95);
  }

  // 7. Audio-Reactive Floating Atmospheric Dust / Light Motes
  float moteAccum = 0.0;
  for (int i = 0; i < 2; i++) {
    float fi = float(i);
    vec2 gridUv = uv * (6.5 + fi * 4.5) + vec2(t * (0.08 + fi * 0.05) + uPointer.x * (0.35 + fi * 0.2), -t * (0.14 + fi * 0.08) + uPointer.y * (0.35 + fi * 0.2));
    vec2 id = floor(gridUv);
    vec2 gv = fract(gridUv) - 0.5;
    float rnd = hash21(id + fi * 31.7);
    if (rnd > 0.78) {
      vec2 offset = vec2(hash21(id + 3.1) - 0.5, hash21(id + 7.7) - 0.5) * 0.58;
      float d = length(gv - offset);
      float twinkle = 0.5 + 0.5 * sin(t * (2.2 + rnd * 3.0) + rnd * 19.0);
      moteAccum += smoothstep(0.08, 0.0, d) * twinkle * (0.28 + uBass * 0.55 * uPlaying + uTreble * 0.35 * uPlaying);
    }
  }
  col += mix(vec3(0.85, 0.94, 1.0), uCoreColor, 0.5) * moteAccum * (0.35 + uStormScore * 0.55);

  // 8. Specular Liquid-Glass Top-Left Bevel Catchlight responding to pointer tilt
  vec2 lightDir = normalize(vec2(-0.62 + uPointer.x * 0.35, -0.74 + uPointer.y * 0.35));
  float rimSpec = rimBand * pow(max(0.0, dot(rimDir, lightDir)), 2.2) * 0.34;
  float fresnel = pow(rimBand, 2.2) * 0.14;
  col += vec3(0.92, 0.97, 1.0) * (rimSpec + fresnel);

  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
`

function compileShader(gl: WebGL2RenderingContext, type: number, src: string): WebGLShader | null {
  const sh = gl.createShader(type)
  if (!sh) return null
  gl.shaderSource(sh, src)
  gl.compileShader(sh)
  if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) {
    gl.deleteShader(sh)
    return null
  }
  return sh
}

function analyzeImage(img: HTMLImageElement): SceneAnalysis {
  try {
    const size = 32
    const c = document.createElement('canvas')
    c.width = size
    c.height = size
    const ctx = c.getContext('2d')
    if (!ctx) return DEFAULT_ANALYSIS
    ctx.drawImage(img, 0, 0, size, size)
    const data = ctx.getImageData(0, 0, size, size).data

    let sumLum = 0
    let sumSq = 0
    let darkPixels = 0
    let brightPixels = 0
    let bestLum = -1
    let coreX = 0.5
    let coreY = 0.45
    let coreR = 0.72
    let coreG = 0.88
    let coreB = 1.0

    for (let y = 0; y < size; y++) {
      for (let x = 0; x < size; x++) {
        const idx = (y * size + x) * 4
        const r = data[idx] / 255
        const g = data[idx + 1] / 255
        const b = data[idx + 2] / 255
        const lum = r * 0.299 + g * 0.587 + b * 0.114
        sumLum += lum
        sumSq += lum * lum
        if (lum < 0.28) darkPixels++
        if (lum > 0.68) brightPixels++

        // Prefer bright focal light cores inside the central 70% of the artwork
        const dx = x / (size - 1) - 0.5
        const dy = y / (size - 1) - 0.48
        const centerWeight = Math.max(0.25, 1.0 - Math.hypot(dx, dy) * 1.15)
        const score = lum * centerWeight
        if (score > bestLum) {
          bestLum = score
          coreX = x / (size - 1)
          coreY = y / (size - 1)
          coreR = Math.max(0.45, Math.min(1.0, r * 1.1 + 0.18))
          coreG = Math.max(0.45, Math.min(1.0, g * 1.1 + 0.18))
          coreB = Math.max(0.50, Math.min(1.0, b * 1.1 + 0.22))
        }
      }
    }

    const total = size * size
    const mean = sumLum / total
    const std = Math.sqrt(Math.max(0, sumSq / total - mean * mean))
    const darkRatio = darkPixels / total
    const brightRatio = brightPixels / total

    // Moody / stormy covers (like Cryon): strong contrast + plenty of dark clouds + bright core
    const stormScore = Math.max(
      0.15,
      Math.min(1.0, std * 2.15 + (darkRatio > 0.35 && brightRatio > 0.04 ? 0.32 : 0.0)),
    )
    // Flat minimalist covers automatically fall back to subtle lightweight parallax
    const depthStrength = Math.max(0.38, Math.min(1.0, 0.35 + std * 2.3))

    return {
      lightCore: [coreX, coreY],
      stormScore,
      depthStrength,
      coreColor: [coreR, coreG, coreB],
    }
  } catch {
    return DEFAULT_ANALYSIS
  }
}

export const LivingArtworkCanvas: React.FC<LivingArtworkCanvasProps> = ({
  artworkUrl,
  playing,
  ultraMode,
  radiusPx,
  pointerRef,
}) => {
  const canvasRef = useRef<HTMLCanvasElement | null>(null)
  const [webglReady, setWebglReady] = useState(false)
  const [fallbackActive, setFallbackActive] = useState(false)
  const fallbackGlowRef = useRef<HTMLDivElement | null>(null)
  const analysisRef = useRef<SceneAnalysis>(DEFAULT_ANALYSIS)
  const playingRef = useRef(playing)
  playingRef.current = playing

  useEffect(() => {
    setWebglReady(false)
    setFallbackActive(false)
    if (!ultraMode || !artworkUrl) return

    const canvas = canvasRef.current
    if (!canvas) return
    const gl = canvas.getContext('webgl2', {
      alpha: false,
      antialias: true,
      depth: false,
      stencil: false,
      powerPreference: 'high-performance',
    })
    if (!gl) {
      setFallbackActive(true)
      return
    }

    const vs = compileShader(gl, gl.VERTEX_SHADER, VERT_SRC)
    const fs = compileShader(gl, gl.FRAGMENT_SHADER, FRAG_SRC)
    if (!vs || !fs) {
      setFallbackActive(true)
      return
    }
    const prog = gl.createProgram()
    if (!prog) {
      setFallbackActive(true)
      return
    }
    gl.attachShader(prog, vs)
    gl.attachShader(prog, fs)
    gl.linkProgram(prog)
    gl.deleteShader(vs)
    gl.deleteShader(fs)
    if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
      gl.deleteProgram(prog)
      setFallbackActive(true)
      return
    }

    const vao = gl.createVertexArray()
    const tex = gl.createTexture()
    gl.bindTexture(gl.TEXTURE_2D, tex)
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR)
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR)

    const uTex = gl.getUniformLocation(prog, 'uTex')
    const uTime = gl.getUniformLocation(prog, 'uTime')
    const uPointer = gl.getUniformLocation(prog, 'uPointer')
    const uBass = gl.getUniformLocation(prog, 'uBass')
    const uMid = gl.getUniformLocation(prog, 'uMid')
    const uTreble = gl.getUniformLocation(prog, 'uTreble')
    const uBeat = gl.getUniformLocation(prog, 'uBeat')
    const uPlaying = gl.getUniformLocation(prog, 'uPlaying')
    const uLightCore = gl.getUniformLocation(prog, 'uLightCore')
    const uCoreColor = gl.getUniformLocation(prog, 'uCoreColor')
    const uStormScore = gl.getUniformLocation(prog, 'uStormScore')
    const uDepthScale = gl.getUniformLocation(prog, 'uDepthScale')
    const uLightning = gl.getUniformLocation(prog, 'uLightning')
    const uLightningPos = gl.getUniformLocation(prog, 'uLightningPos')
    const uRadiusNorm = gl.getUniformLocation(prog, 'uRadiusNorm')

    let cancelled = false
    let unsubEngine: (() => void) | null = null
    let smoothPx = 0
    let smoothPy = 0
    let lightningEnv = 0
    let nextLightningTs = performance.now() + 2600 + Math.random() * 2800
    let lightningPos: [number, number] = [0.52, 0.24]
    let doubleFlashPending = 0
    const startTs = performance.now()

    const startLoop = () => {
      unsubEngine = aetherEngine.subscribe(
        'AETHER.LIVING_ART',
        (now, _dt, profile) => {
          if (cancelled || profile.tier < 2) return
          const w = canvas.clientWidth || 300
          const h = canvas.clientHeight || 300
          const dpr = Math.min(window.devicePixelRatio || 1, profile.maxDpr)
          const pw = Math.max(2, Math.round(w * dpr))
          const ph = Math.max(2, Math.round(h * dpr))
          if (canvas.width !== pw || canvas.height !== ph) {
            canvas.width = pw
            canvas.height = ph
          }
          gl.viewport(0, 0, pw, ph)

          const spec = sampleLiveSpectrum(playingRef.current)
          const t = (now - startTs) * 0.001

          const targetX = pointerRef.current.active
            ? pointerRef.current.x
            : Math.sin(t * 0.55) * 0.22
          const targetY = pointerRef.current.active
            ? pointerRef.current.y
            : Math.cos(t * 0.42) * 0.16
          smoothPx += (targetX - smoothPx) * 0.09
          smoothPy += (targetY - smoothPy) * 0.09

          const an = analysisRef.current
          if (an.stormScore > 0.34) {
            const beatStrike = spec.isLive && spec.beatPulse > 0.62 && now > nextLightningTs - 1400
            if (now >= nextLightningTs || beatStrike) {
              lightningEnv = 0.85 + Math.random() * 0.15
              lightningPos = [
                0.24 + Math.random() * 0.52,
                0.14 + Math.random() * 0.26,
              ]
              doubleFlashPending = now + 115 + Math.random() * 75
              nextLightningTs = now + (spec.isLive ? 2800 : 5200) + Math.random() * 4400
            } else if (doubleFlashPending > 0 && now >= doubleFlashPending) {
              lightningEnv = Math.max(lightningEnv, 0.58)
              doubleFlashPending = 0
            }
          }
          lightningEnv *= 0.86

          gl.useProgram(prog)
          gl.bindVertexArray(vao)
          gl.activeTexture(gl.TEXTURE0)
          gl.bindTexture(gl.TEXTURE_2D, tex)
          gl.uniform1i(uTex, 0)
          gl.uniform1f(uTime, t)
          gl.uniform2f(uPointer, smoothPx, smoothPy)
          gl.uniform1f(uBass, spec.isLive ? spec.bass : 0)
          gl.uniform1f(uMid, spec.isLive ? spec.mid : 0)
          gl.uniform1f(uTreble, spec.isLive ? spec.treble : 0)
          gl.uniform1f(uBeat, spec.isLive ? spec.beatPulse : 0)
          gl.uniform1f(uPlaying, spec.isLive ? 1.0 : 0.22)
          gl.uniform2f(uLightCore, an.lightCore[0], an.lightCore[1])
          gl.uniform3f(uCoreColor, an.coreColor[0], an.coreColor[1], an.coreColor[2])
          gl.uniform1f(uStormScore, an.stormScore)
          gl.uniform1f(uDepthScale, an.depthStrength)
          gl.uniform1f(uLightning, lightningEnv)
          gl.uniform2f(uLightningPos, lightningPos[0], lightningPos[1])
          gl.uniform1f(uRadiusNorm, radiusPx / Math.max(120, w))

          gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4)
        },
        20,
      )
    }

    const img = new Image()
    img.crossOrigin = 'anonymous'
    img.onload = () => {
      if (cancelled) return
      try {
        analysisRef.current = analyzeImage(img)
        gl.bindTexture(gl.TEXTURE_2D, tex)
        gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, img)
        setWebglReady(true)
        startLoop()
      } catch {
        setFallbackActive(true)
      }
    }
    img.onerror = () => {
      if (!cancelled) setFallbackActive(true)
    }
    img.src = artworkUrl

    return () => {
      cancelled = true
      unsubEngine?.()
      gl.deleteTexture(tex)
      gl.deleteVertexArray(vao)
      gl.deleteProgram(prog)
    }
  }, [artworkUrl, ultraMode, radiusPx])

  // Graceful lightweight parallax & breathing core fallback for CORS-locked artworks
  useEffect(() => {
    if (!fallbackActive || !ultraMode) return
    return aetherEngine.subscribe(
      'AETHER.LIVING_FALLBACK',
      (now) => {
        const el = fallbackGlowRef.current
        if (!el) return
        const spec = sampleLiveSpectrum(playingRef.current)
        const t = now * 0.001
        const px = pointerRef.current.active ? pointerRef.current.x : Math.sin(t * 0.5) * 0.2
        const py = pointerRef.current.active ? pointerRef.current.y : Math.cos(t * 0.4) * 0.15
        const glow = 0.22 + (spec.isLive ? spec.bass * 0.34 + spec.beatPulse * 0.28 : 0.08 * (0.5 + 0.5 * Math.sin(t * 1.5)))
        el.style.opacity = glow.toFixed(3)
        el.style.transform = `translate3d(${(px * 14).toFixed(1)}px, ${(py * 14).toFixed(1)}px, 0) scale(${(1 + (spec.isLive ? spec.bass * 0.08 : 0)).toFixed(3)})`
      },
      21,
    )
  }, [fallbackActive, ultraMode])

  if (!ultraMode || !artworkUrl) return null

  return (
    <>
      <canvas
        ref={canvasRef}
        aria-hidden
        className={`pointer-events-none absolute inset-0 h-full w-full transition-opacity duration-500 ${
          webglReady ? 'opacity-100' : 'opacity-0'
        }`}
      />
      {fallbackActive && (
        <div
          ref={fallbackGlowRef}
          aria-hidden
          className="pointer-events-none absolute inset-[-12%] mix-blend-screen"
          style={{
            background:
              'radial-gradient(circle at 50% 42%, rgba(var(--ultra-album-rgb, 148, 163, 184), 0.72) 0%, rgba(255,255,255,0.22) 28%, transparent 66%)',
          }}
        />
      )}
    </>
  )
}
