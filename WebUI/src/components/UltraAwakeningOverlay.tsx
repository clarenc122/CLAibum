import React, { useEffect, useRef, useState } from 'react'
import { aetherEngine } from '@/lib/aetherEngine'

export interface UltraAwakeningOverlayProps {
  seq: number
  palette: [string, string, string]
  lang: 'zh' | 'en'
  onDone: () => void
}

function hexToRgb01(hex: string): [number, number, number] {
  const clean = hex.replace('#', '').trim()
  const full = clean.length === 3 ? clean.split('').map((c) => c + c).join('') : clean
  const n = parseInt(full, 16)
  if (Number.isNaN(n)) return [0.38, 0.65, 0.98]
  return [((n >> 16) & 255) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255]
}

// Monumental IMAX / Apple Keynote procedural WebAudio ignition (deep sub-bass THOOM + glass prism fifths)
function playUltraMonolithAudio() {
  try {
    const AudioCtx =
      window.AudioContext ||
      (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext
    if (!AudioCtx) return
    const ctx = new AudioCtx()
    const now = ctx.currentTime

    const master = ctx.createGain()
    master.gain.setValueAtTime(0.0008, now)
    master.gain.linearRampToValueAtTime(0.26, now + 0.14)
    master.gain.setValueAtTime(0.26, now + 2.45)
    master.gain.exponentialRampToValueAtTime(0.0008, now + 3.55)
    master.connect(ctx.destination)

    // 1. Act 1 Void Descent: velvet rising sub-breath (0.00s -> 0.85s)
    const pre = ctx.createOscillator()
    const preG = ctx.createGain()
    pre.type = 'sine'
    pre.frequency.setValueAtTime(44, now)
    pre.frequency.exponentialRampToValueAtTime(92, now + 0.84)
    preG.gain.setValueAtTime(0.0008, now)
    preG.gain.exponentialRampToValueAtTime(0.28, now + 0.82)
    preG.gain.exponentialRampToValueAtTime(0.001, now + 0.95)
    pre.connect(preG)
    preG.connect(master)
    pre.start(now)
    pre.stop(now + 1.0)

    // High crystalline beam shimmer descent
    const shimmer = ctx.createOscillator()
    const shimmerG = ctx.createGain()
    shimmer.type = 'triangle'
    shimmer.frequency.setValueAtTime(1760, now + 0.05)
    shimmer.frequency.exponentialRampToValueAtTime(1046.5, now + 0.85)
    shimmerG.gain.setValueAtTime(0.0005, now + 0.05)
    shimmerG.gain.linearRampToValueAtTime(0.045, now + 0.45)
    shimmerG.gain.exponentialRampToValueAtTime(0.0005, now + 0.95)
    shimmer.connect(shimmerG)
    shimmerG.connect(master)
    shimmer.start(now + 0.05)
    shimmer.stop(now + 1.0)

    // 2. Act 2 Monolith Strike at t = 0.85s: IMAX Cinema Sub-Bass THOOM
    const hit = now + 0.85
    const thoom = ctx.createOscillator()
    const thoomG = ctx.createGain()
    thoom.type = 'sine'
    thoom.frequency.setValueAtTime(112, hit)
    thoom.frequency.exponentialRampToValueAtTime(34, hit + 0.72)
    thoomG.gain.setValueAtTime(0.001, hit)
    thoomG.gain.linearRampToValueAtTime(0.92, hit + 0.03)
    thoomG.gain.exponentialRampToValueAtTime(0.0008, hit + 1.95)
    thoom.connect(thoomG)
    thoomG.connect(master)
    thoom.start(hit)
    thoom.stop(hit + 2.05)

    // 3. Stereo Glass-Organ Coronation Chord (C3 + G3 + D4 + E4 + B4 + G5 — pure flagship luxury)
    const chord = [
      { f: 130.81, vol: 0.14, pan: -0.25, delay: 0.0 },
      { f: 196.0, vol: 0.12, pan: 0.25, delay: 0.03 },
      { f: 293.66, vol: 0.09, pan: -0.45, delay: 0.06 },
      { f: 329.63, vol: 0.09, pan: 0.45, delay: 0.09 },
      { f: 493.88, vol: 0.065, pan: -0.6, delay: 0.13 },
      { f: 783.99, vol: 0.055, pan: 0.6, delay: 0.17 },
      { f: 1046.5, vol: 0.04, pan: 0.0, delay: 0.22 },
    ]
    chord.forEach((n) => {
      const osc = ctx.createOscillator()
      const g = ctx.createGain()
      const panner = typeof ctx.createStereoPanner === 'function' ? ctx.createStereoPanner() : null
      osc.type = n.f < 250 ? 'sine' : 'triangle'
      osc.frequency.setValueAtTime(n.f, hit + n.delay)
      g.gain.setValueAtTime(0.0005, hit + n.delay)
      g.gain.linearRampToValueAtTime(n.vol, hit + n.delay + 0.28)
      g.gain.exponentialRampToValueAtTime(0.0005, hit + n.delay + 2.35)
      osc.connect(g)
      if (panner) {
        panner.pan.setValueAtTime(n.pan, hit + n.delay)
        g.connect(panner)
        panner.connect(master)
      } else {
        g.connect(master)
      }
      osc.start(hit + n.delay)
      osc.stop(hit + n.delay + 2.45)
    })

    window.setTimeout(() => {
      ctx.close().catch(() => {})
    }, 3900)
  } catch {
    // WebAudio blocked — silently continue GPU visual ceremony
  }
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
  vUv = p * 0.5 + 0.5;
  gl_Position = vec4(p, 0.0, 1.0);
}
`

// Pure GPU Volumetric Single-Beam + Chromatic Prism Dispersion + Planetary Horizon Eclipse Shader
const FRAG_SRC = `#version 300 es
precision highp float;

uniform vec2 uRes;
uniform float uTime;   // 0.0 -> 3.60 seconds
uniform vec3 uCol1;
uniform vec3 uCol2;
uniform vec3 uCol3;

in vec2 vUv;
out vec4 fragColor;

float hash21(vec2 p) {
  p = fract(p * vec2(127.1, 311.7));
  p += dot(p, p + 34.5);
  return fract(p.x * p.y);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
    mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
    f.y
  );
}

float fbm(vec2 p) {
  float v = 0.0;
  float a = 0.5;
  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);
  for (int i = 0; i < 4; i++) {
    v += a * noise(p);
    p = rot * p * 2.03 + vec2(1.9, 7.3);
    a *= 0.5;
  }
  return v;
}

float easeOutCubic(float x) {
  float t = clamp(x, 0.0, 1.0);
  return 1.0 - pow(1.0 - t, 3.0);
}

void main() {
  float aspect = uRes.x / max(1.0, uRes.y);
  vec2 uv = vUv;
  // Center coordinate system: (0,0) slightly above vertical middle for editorial balance
  vec2 p = (uv - vec2(0.5, 0.53)) * vec2(aspect, 1.0);
  float t = uTime;

  // Master cinema envelope: crisp fade-in (0..0.22s), smoky translucent finale reveal (1.50..2.90s: 1.0 -> 0.48), optical dissolve (2.92..3.58s)
  float fadeIn = easeOutCubic(t / 0.22);
  float curtainSoften = smoothstep(1.50, 2.25, t) * 0.44 + smoothstep(2.25, 2.90, t) * 0.08;
  float fadeOut = 1.0 - smoothstep(2.92, 3.58, t);
  float master = fadeIn * (1.0 - curtainSoften) * fadeOut;

  // Deep velvety IMAX obsidian backdrop
  vec3 col = vec3(0.012, 0.016, 0.032);
  float radialBg = exp(-dot(p, p) * 1.4);
  col += mix(uCol1, vec3(0.05, 0.08, 0.16), 0.7) * radialBg * 0.12;

  // =========================================================================
  // ACT 1: THE MONUMENTAL SINGLE BEAM OF LIGHT (0.00s -> 3.60s)
  // =========================================================================
  float beamDrop = easeOutCubic(t / 0.85);
  float beamTipY = mix(0.62, -0.02, beamDrop);
  float aboveTip = smoothstep(beamTipY - 0.08, beamTipY + 0.12, p.y);
  float topY = clamp((0.55 - p.y), 0.0, 1.2);

  // Volumetric atmospheric mist swirling softly inside the beam
  float mist = fbm(vec2(p.x * 5.2, p.y * 3.4 - t * 0.45));
  float mist2 = fbm(vec2(p.x * 11.0 + mist * 0.6, p.y * 6.5 - t * 0.85));

  // Beam widens gracefully after the strike at t = 0.85s
  float strike = easeOutCubic((t - 0.85) / 1.05);
  float coneHalfW = mix(0.014, 0.055, strike) + topY * mix(0.085, 0.34, strike);
  float xNorm = abs(p.x) / max(0.004, coneHalfW);

  // Volumetric cone glow + razor-sharp incandescent core shaft
  float volBeam = exp(-xNorm * xNorm * 1.65) * aboveTip * smoothstep(-0.62, 0.25, p.y);
  float coreShaft = exp(-abs(p.x) / mix(0.0032, 0.012, strike)) * aboveTip * smoothstep(-0.14, 0.06, p.y);
  float beamDamp = mix(1.0, 0.56, smoothstep(1.25, 2.65, t));

  vec3 beamColor = mix(uCol1, uCol2, clamp(0.35 + mist * 0.5, 0.0, 1.0));
  col += beamColor * volBeam * (0.34 + mist2 * 0.38) * beamDamp;
  col += mix(vec3(0.95, 0.98, 1.0), uCol2, 0.28) * coreShaft * (0.95 + mist * 0.25) * beamDamp;

  // Zenith origin starlight flare at top center
  float zenithDist = length(p - vec2(0.0, 0.48));
  col += mix(vec3(1.0), uCol2, 0.35) * exp(-zenithDist * 5.2) * 0.65 * beamDamp;

  // =========================================================================
  // ACT 2: MONOLITH PRISM STRIKE & PLANETARY HORIZON ECLIPSE (t >= 0.85s)
  // =========================================================================
  float st = max(0.0, t - 0.85);
  if (st > 0.0) {
    float sEase = easeOutCubic(st / 0.95);

    // 2A. Incandescent Strike Flash at exact center (0.00s..0.38s post-strike)
    float flash = exp(-st * 6.8) * smoothstep(0.0, 0.035, st);
    float dCenter = length(p);
    col += mix(vec3(1.0), uCol2, 0.22) * exp(-dCenter * 2.4) * flash * 1.45;

    // 2B. Monumental Curved Planetary Horizon Eclipse Arc (Apple Pro / M4 Ultra signature!)
    // Giant sphere sitting below center, whose sunlit top rim slices horizontally across center!
    float planetR = 1.68;
    vec2 planetCenter = vec2(0.0, -planetR - 0.02 + (1.0 - sEase) * 0.06);
    float dPlanet = length(p - planetCenter) - planetR;

    // Chromatic RGB dispersion right along the razor-sharp planetary horizon rim!
    float arcReveal = smoothstep(0.0, 0.55, st);
    float xMask = exp(-p.x * p.x * mix(5.5, 1.25, sEase));
    float rimR = exp(-abs(dPlanet - 0.004) * 145.0);
    float rimG = exp(-abs(dPlanet) * 175.0);
    float rimB = exp(-abs(dPlanet + 0.004) * 145.0);
    vec3 prismRim = vec3(rimR, rimG, rimB);
    vec3 rimTint = mix(uCol1, uCol2, 0.5 + 0.5 * sin(p.x * 2.2 + t * 0.7));
    col += (prismRim * 0.92 + rimTint * exp(-abs(dPlanet) * 26.0) * 0.68) * xMask * arcReveal;

    // Atmospheric sunrise bloom rising just above the curved horizon
    float aboveHorizon = smoothstep(-0.02, 0.06, dPlanet);
    float horizonHalo = exp(-max(0.0, dPlanet) * 4.8) * aboveHorizon * xMask * arcReveal;
    col += mix(uCol1, uCol2, 0.55) * horizonHalo * (0.52 + mist * 0.28);

    // Subtle deep shadow occlusion beneath the curved horizon so the luminous edge pops like glass
    float underShadow = smoothstep(0.015, -0.04, dPlanet) * arcReveal;
    col = mix(col, col * 0.34 + uCol1 * 0.045 * xMask, underShadow * 0.68);

    // 2C. Razor-Sharp Horizontal Anamorphic Cinema Blade ("寒芒")
    float bladeEnv = smoothstep(0.0, 0.06, st) * mix(1.0, 0.24, smoothstep(0.28, 1.85, st));
    float bladeLen = mix(0.18, 1.55, easeOutCubic(st / 0.42));
    float bladeX = smoothstep(bladeLen, 0.0, abs(p.x));
    float bladeCore = exp(-abs(p.y) * 280.0) * bladeX;
    float bladeBloom = exp(-abs(p.y) * 22.0) * exp(-abs(p.x) * 2.1);
    col += mix(vec3(1.0), uCol2, 0.25) * bladeCore * bladeEnv * 1.35;
    col += mix(uCol2, uCol3, 0.35) * bladeBloom * bladeEnv * 0.48;

    // 2D. Dual Prismatic Optical Shockwave Caustics expanding cleanly to the window edge
    for (int k = 0; k < 2; k++) {
      float fk = float(k);
      float wt = max(0.0, st - fk * 0.11);
      if (wt > 0.0 && wt < 1.75) {
        float wu = easeOutCubic(wt / 1.65);
        float wr = 0.04 + wu * 1.48;
        float ringD = abs(dCenter - wr);
        float ringA = (1.0 - wu) * (1.0 - wu) * (0.72 - fk * 0.22);
        float rC = exp(-abs(dCenter - (wr + 0.006)) * 88.0);
        float gC = exp(-ringD * 96.0);
        float bC = exp(-abs(dCenter - (wr - 0.006)) * 88.0);
        vec3 waveTint = k == 0 ? mix(vec3(1.0), uCol2, 0.45) : mix(uCol1, uCol3, 0.5);
        col += vec3(rC, gC, bC) * waveTint * ringA * 0.95;
      }
    }

    // 2E. Whisper-Thin Prismatic Screen Border Catchlight (ignites the app's Edge Aura)
    vec2 edgeD = min(uv, 1.0 - uv);
    float borderDist = min(edgeD.x, edgeD.y);
    float borderPulse = smoothstep(0.32, 0.85, st) * (1.0 - smoothstep(1.45, 2.45, st));
    float borderGlow = exp(-borderDist * 65.0) * borderPulse;
    col += mix(uCol1, uCol2, uv.x) * borderGlow * 0.55;
  }

  // Subtle floating optical dust motes illuminated purely by the light field
  float moteLayer = 0.0;
  vec2 mUv = p * 8.5 + vec2(0.0, -t * 0.28);
  vec2 mId = floor(mUv);
  vec2 mGv = fract(mUv) - 0.5;
  float mRnd = hash21(mId);
  if (mRnd > 0.82) {
    vec2 mOff = vec2(hash21(mId + 4.2) - 0.5, hash21(mId + 9.1) - 0.5) * 0.65;
    float md = length(mGv - mOff);
    float twinkle = 0.45 + 0.55 * sin(t * 2.6 + mRnd * 24.0);
    float litMask = exp(-abs(p.x) * 2.2) + smoothstep(0.85, 1.4, t) * 0.45;
    moteLayer = smoothstep(0.065, 0.0, md) * twinkle * litMask;
  }
  col += vec3(0.92, 0.97, 1.0) * moteLayer * 0.48;

  // Filmic ACES-like gentle tone curve so highlights gleam platinum without harsh clipping
  col = (col * (2.51 * col + 0.03)) / (col * (2.43 * col + 0.59) + 0.14);

  // Subtle cinema vignette & micro film grain
  float vig = 1.0 - smoothstep(0.55, 1.45, length(p));
  col *= (0.72 + 0.28 * vig);
  col += (hash21(gl_FragCoord.xy + fract(t) * 100.0) - 0.5) * 0.012;

  fragColor = vec4(clamp(col, 0.0, 1.0), clamp(master, 0.0, 1.0));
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

export const UltraAwakeningOverlay: React.FC<UltraAwakeningOverlayProps> = ({
  seq,
  palette,
  lang,
  onDone,
}) => {
  const canvasRef = useRef<HTMLCanvasElement | null>(null)
  const heroRef = useRef<HTMLDivElement | null>(null)
  const wordmarkRef = useRef<HTMLDivElement | null>(null)
  const sheenRef = useRef<HTMLDivElement | null>(null)
  const [fallbackMode, setFallbackMode] = useState(false)
  const doneRef = useRef(false)
  const onDoneRef = useRef(onDone)
  onDoneRef.current = onDone

  useEffect(() => {
    doneRef.current = false
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape' && !doneRef.current) {
        doneRef.current = true
        onDoneRef.current()
      }
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [seq])

  useEffect(() => {
    const canvas = canvasRef.current
    if (!canvas) return

    playUltraMonolithAudio()

    const c1 = hexToRgb01(palette[0])
    const c2 = hexToRgb01(palette[1])
    const c3 = hexToRgb01(palette[2])
    const startTs = performance.now()
    const TOTAL_MS = 3600

    const gl = canvas.getContext('webgl2', {
      alpha: true,
      antialias: true,
      depth: false,
      stencil: false,
      premultipliedAlpha: false,
      powerPreference: 'high-performance',
    })

    let prog: WebGLProgram | null = null
    let vao: WebGLVertexArrayObject | null = null
    let uRes: WebGLUniformLocation | null = null
    let uTime: WebGLUniformLocation | null = null
    let uCol1: WebGLUniformLocation | null = null
    let uCol2: WebGLUniformLocation | null = null
    let uCol3: WebGLUniformLocation | null = null

    if (gl) {
      const vs = compileShader(gl, gl.VERTEX_SHADER, VERT_SRC)
      const fs = compileShader(gl, gl.FRAGMENT_SHADER, FRAG_SRC)
      if (vs && fs) {
        prog = gl.createProgram()
        if (prog) {
          gl.attachShader(prog, vs)
          gl.attachShader(prog, fs)
          gl.linkProgram(prog)
          if (gl.getProgramParameter(prog, gl.LINK_STATUS)) {
            vao = gl.createVertexArray()
            uRes = gl.getUniformLocation(prog, 'uRes')
            uTime = gl.getUniformLocation(prog, 'uTime')
            uCol1 = gl.getUniformLocation(prog, 'uCol1')
            uCol2 = gl.getUniformLocation(prog, 'uCol2')
            uCol3 = gl.getUniformLocation(prog, 'uCol3')
          } else {
            gl.deleteProgram(prog)
            prog = null
          }
        }
      }
      if (vs) gl.deleteShader(vs)
      if (fs) gl.deleteShader(fs)
    }

    if (!gl || !prog) {
      setFallbackMode(true)
    }

    const unsub = aetherEngine.subscribe(
      'AETHER.AWAKENING_GL',
      (now, _dt, profile) => {
        const elapsedMs = now - startTs
        if (elapsedMs >= TOTAL_MS) {
          if (!doneRef.current) {
            doneRef.current = true
            onDoneRef.current()
          }
          return
        }

        const t = elapsedMs * 0.001
        if (gl && prog && vao) {
          const w = canvas.clientWidth || window.innerWidth
          const h = canvas.clientHeight || window.innerHeight
          const dpr = Math.min(window.devicePixelRatio || 1, Math.max(1.5, profile.maxDpr))
          const pw = Math.max(2, Math.round(w * dpr))
          const ph = Math.max(2, Math.round(h * dpr))
          if (canvas.width !== pw || canvas.height !== ph) {
            canvas.width = pw
            canvas.height = ph
          }
          gl.viewport(0, 0, pw, ph)
          gl.useProgram(prog)
          gl.bindVertexArray(vao)
          gl.uniform2f(uRes, pw, ph)
          gl.uniform1f(uTime, t)
          gl.uniform3f(uCol1, c1[0], c1[1], c1[2])
          gl.uniform3f(uCol2, c2[0], c2[1], c2[2])
          gl.uniform3f(uCol3, c3[0], c3[1], c3[2])
          gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4)
        }

        // Synchronized Sculptural Keynote Typography & Glass Monolith Emblem (zero React re-renders!)
        const fadeOut = t > 2.92 ? Math.max(0, 1 - (t - 2.92) / 0.62) : 1
        const emblemIn = Math.max(0, Math.min(1, (t - 0.88) / 0.62))
        const emblemEase = 1 - Math.pow(1 - emblemIn, 3)

        if (heroRef.current) {
          const pushScale = 0.90 + emblemEase * 0.10 + (t > 2.92 ? ((t - 2.92) / 0.68) * 0.05 : 0)
          const liftY = (1 - emblemEase) * 14
          heroRef.current.style.opacity = (emblemEase * fadeOut).toFixed(3)
          heroRef.current.style.transform = `translate3d(0, ${liftY.toFixed(1)}px, 0) scale(${pushScale.toFixed(4)})`
        }

        if (wordmarkRef.current) {
          const wIn = Math.max(0, Math.min(1, (t - 1.08) / 0.75))
          const wEase = 1 - Math.pow(1 - wIn, 3)
          const tracking = 0.66 - wEase * 0.24 // silky Apple Keynote tracking contraction
          const sweepPct = Math.max(-40, Math.min(150, ((t - 1.15) / 1.45) * 170 - 30))
          wordmarkRef.current.style.opacity = (wEase * fadeOut).toFixed(3)
          wordmarkRef.current.style.letterSpacing = `${tracking.toFixed(3)}em`
          wordmarkRef.current.style.backgroundPosition = `${sweepPct.toFixed(1)}% 50%`
        }

        if (sheenRef.current) {
          const sPos = Math.max(-120, Math.min(220, ((t - 1.05) / 1.15) * 320 - 110))
          sheenRef.current.style.transform = `translateX(${sPos.toFixed(1)}%) skewX(-24deg)`
        }
      },
      5,
    )

    return () => {
      unsub()
      if (gl) {
        if (vao) gl.deleteVertexArray(vao)
        if (prog) gl.deleteProgram(prog)
      }
    }
  }, [seq, palette[0], palette[1], palette[2]])

  return (
    <div
      onClick={() => {
        if (!doneRef.current) {
          doneRef.current = true
          onDoneRef.current()
        }
      }}
      className={`fixed inset-0 z-[130] flex cursor-pointer items-center justify-center overflow-hidden select-none ${
        fallbackMode ? 'bg-[#040612]/55 backdrop-blur-xs' : ''
      }`}
      aria-label={lang === 'en' ? 'CLAibum ULTRA Awakening' : 'CLAibum ULTRA 觉醒开屏动画'}
    >
      <canvas ref={canvasRef} className="absolute inset-0 block h-full w-full" />

      {/* Sculptural Keynote Monolith Emblem & Monumental Metallic ULTRA Coronation */}
      <div
        ref={heroRef}
        className="pointer-events-none relative z-10 flex flex-col items-center text-center"
        style={{ opacity: 0, willChange: 'transform, opacity' }}
      >
        {/* Levitating Machined Glass CLAibum Emblem */}
        <div
          className="relative mb-6 size-[86px] overflow-hidden rounded-[22px] p-[1.5px]"
          style={{
            background: `linear-gradient(145deg, rgba(255,255,255,0.65) 0%, ${palette[1]}88 45%, rgba(255,255,255,0.18) 100%)`,
            boxShadow: `0 0 42px ${palette[1]}55, 0 24px 60px rgba(0,0,0,0.68)`,
          }}
        >
          <div className="relative h-full w-full overflow-hidden rounded-[20.5px] bg-[#0a0d1c]">
            <img
              src="./crystal-logo.png"
              alt="CLAibum"
              className="h-full w-full object-cover"
            />
            {/* Specular blade sweep across glass face */}
            <div
              ref={sheenRef}
              aria-hidden
              className="pointer-events-none absolute inset-y-0 left-0 w-1/2"
              style={{
                background:
                  'linear-gradient(90deg, transparent 0%, rgba(255,255,255,0.52) 50%, transparent 100%)',
                transform: 'translateX(-120%) skewX(-24deg)',
              }}
            />
          </div>
        </div>

        {/* Editorial Brand Prefix */}
        <div className="text-[12px] font-semibold tracking-[0.42em] text-white/65 uppercase">
          CLAibum
        </div>

        {/* Monumental Brushed-Platinum ULTRA Wordmark with Live Specular Reflection */}
        <div
          ref={wordmarkRef}
          className="mt-2 pl-[0.42em] text-[56px] leading-none font-bold tracking-[0.42em] text-transparent sm:text-[66px]"
          style={{
            opacity: 0,
            backgroundImage: `linear-gradient(108deg, rgba(226,232,240,0.72) 0%, rgba(255,255,255,0.98) 38%, ${palette[1]} 50%, rgba(255,255,255,0.98) 62%, rgba(203,213,225,0.72) 100%)`,
            backgroundSize: '240% 100%',
            backgroundClip: 'text',
            WebkitBackgroundClip: 'text',
            filter: `drop-shadow(0 0 28px ${palette[1]}55)`,
            willChange: 'opacity, letter-spacing, background-position',
          }}
        >
          ULTRA
        </div>

        {/* Whisper-Quiet Flagship Architecture Signature */}
        <div className="mt-4 text-[10.5px] font-medium tracking-[0.34em] text-white/48 uppercase">
          {lang === 'en' ? 'SPATIAL ACOUSTIC ARCHITECTURE' : '超 感 声 学 引 擎  ·  全 域 觉 醒'}
        </div>
      </div>
    </div>
  )
}
