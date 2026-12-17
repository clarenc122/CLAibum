// AETHER ENGINE 2.0 — Unified Visual Render Scheduler, Hardware Capability Prober,
// 5-Tier Adaptive Quality Controller (Tier 0..4), and Live Performance Telemetry.
//
// Architectural guarantees:
// - Single shared requestAnimationFrame loop across all visual modules.
// - Automatically suspends visual ticks when document.hidden (minimized/occluded), leaving audio untouched.
// - Real frame-budget telemetry with hysteresis auto-downgrade / gradual recovery.
// - Honest capability detection (WebGL2, WebGPU, OffscreenCanvas, AudioWorklet, maxTextureSize).

export type AetherQualityTier = 0 | 1 | 2 | 3 | 4

export interface AetherTierProfile {
  tier: AetherQualityTier
  name: string
  zhName: string
  maxDpr: number
  particleScale: number
  enableShaders: boolean
  enableReflections: boolean
  enableLivingArtwork: boolean
  targetFps: number
}

export const AETHER_TIER_PROFILES: Record<AetherQualityTier, AetherTierProfile> = {
  0: {
    tier: 0,
    name: 'Static',
    zhName: '静态节能',
    maxDpr: 1,
    particleScale: 0,
    enableShaders: false,
    enableReflections: false,
    enableLivingArtwork: false,
    targetFps: 30,
  },
  1: {
    tier: 1,
    name: 'Essential',
    zhName: '轻盈精简',
    maxDpr: 1,
    particleScale: 0.35,
    enableShaders: false,
    enableReflections: false,
    enableLivingArtwork: false,
    targetFps: 60,
  },
  2: {
    tier: 2,
    name: 'Balanced',
    zhName: '均衡流畅',
    maxDpr: 1.25,
    particleScale: 0.65,
    enableShaders: true,
    enableReflections: true,
    enableLivingArtwork: false,
    targetFps: 60,
  },
  3: {
    tier: 3,
    name: 'High',
    zhName: '高阶光影',
    maxDpr: 1.5,
    particleScale: 0.85,
    enableShaders: true,
    enableReflections: true,
    enableLivingArtwork: true,
    targetFps: 60,
  },
  4: {
    tier: 4,
    name: 'ULTRA',
    zhName: '旗舰 ULTRA',
    maxDpr: 2,
    particleScale: 1.0,
    enableShaders: true,
    enableReflections: true,
    enableLivingArtwork: true,
    targetFps: 120,
  },
}

export interface AetherCapabilities {
  webgl2: boolean
  webgpu: boolean
  canvas2d: boolean
  webAudio: boolean
  audioWorklet: boolean
  offscreenCanvas: boolean
  maxTextureSize: number
  gpuRenderer: string
  hardwareConcurrency: number
  devicePixelRatio: number
}

export interface AetherTelemetry {
  fps: number
  frameTimeMs: number
  activeLayers: number
  layerNames: string[]
  tier: AetherQualityTier
  autoTier: boolean
  effectiveDpr: number
  pausedHidden: boolean
  memoryUsedMB: number | null
  capabilities: AetherCapabilities
}

export type AetherFrameCallback = (now: number, dtMs: number, profile: AetherTierProfile) => void

interface LayerEntry {
  id: string
  priority: number
  cb: AetherFrameCallback
}

const STORAGE_TIER_KEY = 'aether.qualityTier.v2'
const STORAGE_AUTO_KEY = 'aether.autoQuality.v2'

function probeCapabilities(): AetherCapabilities {
  if (typeof window === 'undefined' || typeof document === 'undefined') {
    return {
      webgl2: false,
      webgpu: false,
      canvas2d: false,
      webAudio: false,
      audioWorklet: false,
      offscreenCanvas: false,
      maxTextureSize: 0,
      gpuRenderer: '暂不可用',
      hardwareConcurrency: 1,
      devicePixelRatio: 1,
    }
  }

  let webgl2 = false
  let maxTextureSize = 0
  let gpuRenderer = '暂不可用'
  try {
    const c = document.createElement('canvas')
    const gl = c.getContext('webgl2')
    if (gl) {
      webgl2 = true
      maxTextureSize = Number(gl.getParameter(gl.MAX_TEXTURE_SIZE)) || 0
      const dbg = gl.getExtension('WEBGL_debug_renderer_info')
      if (dbg) {
        const raw = gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL)
        if (typeof raw === 'string' && raw.trim()) gpuRenderer = raw.trim()
      } else {
        const raw = gl.getParameter(gl.RENDERER)
        if (typeof raw === 'string' && raw.trim()) gpuRenderer = raw.trim()
      }
      gl.getExtension('WEBGL_lose_context')?.loseContext()
    }
  } catch {
    // ignore probe error
  }

  const webgpu = typeof navigator !== 'undefined' && 'gpu' in navigator
  const webAudio = typeof AudioContext !== 'undefined' || typeof (window as unknown as { webkitAudioContext?: unknown }).webkitAudioContext !== 'undefined'
  const audioWorklet = typeof AudioWorkletNode !== 'undefined'
  const offscreenCanvas = typeof OffscreenCanvas !== 'undefined'

  return {
    webgl2,
    webgpu,
    canvas2d: true,
    webAudio,
    audioWorklet,
    offscreenCanvas,
    maxTextureSize,
    gpuRenderer,
    hardwareConcurrency: navigator.hardwareConcurrency || 2,
    devicePixelRatio: window.devicePixelRatio || 1,
  }
}

class AetherEngineController {
  private layers = new Map<string, LayerEntry>()
  private sortedLayers: LayerEntry[] = []
  private raf = 0
  private lastNow = 0
  private emaFrameMs = 16.6
  private fpsWindowFrames = 0
  private fpsWindowStart = 0
  private currentFps = 60
  private overBudgetMs = 0
  private underBudgetMs = 0
  private pausedHidden = false
  private capabilities: AetherCapabilities
  private tier: AetherQualityTier
  private autoTier: boolean
  private telemetryListeners = new Set<(t: AetherTelemetry) => void>()
  private lastTelemetryEmit = 0

  constructor() {
    this.capabilities = probeCapabilities()
    const savedAuto = typeof localStorage !== 'undefined' ? localStorage.getItem(STORAGE_AUTO_KEY) : null
    this.autoTier = savedAuto === null ? true : savedAuto === '1'
    const savedTier = typeof localStorage !== 'undefined' ? Number(localStorage.getItem(STORAGE_TIER_KEY)) : NaN
    if (savedTier >= 0 && savedTier <= 4) {
      this.tier = savedTier as AetherQualityTier
    } else {
      const reduced = typeof window !== 'undefined' && window.matchMedia?.('(prefers-reduced-motion: reduce)').matches
      this.tier = reduced ? 1 : this.capabilities.webgl2 ? 4 : 2
    }

    if (typeof document !== 'undefined') {
      this.pausedHidden = document.hidden
      document.addEventListener('visibilitychange', () => {
        this.pausedHidden = document.hidden
        if (this.pausedHidden) {
          this.stopLoop()
        } else if (this.layers.size > 0) {
          this.lastNow = performance.now()
          this.startLoop()
        }
        this.emitTelemetry(true)
      })
    }
  }

  public getCapabilities(): AetherCapabilities {
    return this.capabilities
  }

  public getTier(): AetherQualityTier {
    return this.tier
  }

  public getProfile(): AetherTierProfile {
    return AETHER_TIER_PROFILES[this.tier]
  }

  public isAutoTier(): boolean {
    return this.autoTier
  }

  public getEffectiveDpr(): number {
    const nativeDpr = typeof window !== 'undefined' ? window.devicePixelRatio || 1 : 1
    return Math.min(nativeDpr, this.getProfile().maxDpr)
  }

  public setTier(next: AetherQualityTier, disableAuto = true): void {
    const clamped = Math.max(0, Math.min(4, Math.round(next))) as AetherQualityTier
    this.tier = clamped
    if (disableAuto) this.autoTier = false
    try {
      localStorage.setItem(STORAGE_TIER_KEY, String(clamped))
      localStorage.setItem(STORAGE_AUTO_KEY, this.autoTier ? '1' : '0')
    } catch { /* ignore */ }
    this.overBudgetMs = 0
    this.underBudgetMs = 0
    this.emitTelemetry(true)
  }

  public setAutoTier(enabled: boolean): void {
    this.autoTier = enabled
    try {
      localStorage.setItem(STORAGE_AUTO_KEY, enabled ? '1' : '0')
    } catch { /* ignore */ }
    this.overBudgetMs = 0
    this.underBudgetMs = 0
    this.emitTelemetry(true)
  }

  public subscribe(id: string, cb: AetherFrameCallback, priority = 10): () => void {
    this.layers.set(id, { id, priority, cb })
    this.rebuildSorted()
    if (!this.pausedHidden && !this.raf) {
      this.lastNow = performance.now()
      this.fpsWindowStart = this.lastNow
      this.fpsWindowFrames = 0
      this.startLoop()
    }
    this.emitTelemetry(true)
    return () => {
      this.layers.delete(id)
      this.rebuildSorted()
      if (this.layers.size === 0) {
        this.stopLoop()
      }
      this.emitTelemetry(true)
    }
  }

  public subscribeTelemetry(listener: (t: AetherTelemetry) => void): () => void {
    this.telemetryListeners.add(listener)
    listener(this.snapshotTelemetry())
    return () => {
      this.telemetryListeners.delete(listener)
    }
  }

  public snapshotTelemetry(): AetherTelemetry {
    const perfMem = (performance as unknown as { memory?: { usedJSHeapSize?: number } }).memory
    const memoryUsedMB =
      perfMem && typeof perfMem.usedJSHeapSize === 'number'
        ? Math.round((perfMem.usedJSHeapSize / (1024 * 1024)) * 10) / 10
        : null
    return {
      fps: this.pausedHidden ? 0 : Math.round(this.currentFps),
      frameTimeMs: Math.round(this.emaFrameMs * 10) / 10,
      activeLayers: this.layers.size,
      layerNames: this.sortedLayers.map((l) => l.id),
      tier: this.tier,
      autoTier: this.autoTier,
      effectiveDpr: this.getEffectiveDpr(),
      pausedHidden: this.pausedHidden,
      memoryUsedMB,
      capabilities: this.capabilities,
    }
  }

  private rebuildSorted(): void {
    this.sortedLayers = Array.from(this.layers.values()).sort((a, b) => a.priority - b.priority)
  }

  private startLoop(): void {
    if (this.raf || this.pausedHidden || this.layers.size === 0) return
    const tick = (now: number) => {
      if (this.pausedHidden || this.layers.size === 0) {
        this.raf = 0
        return
      }
      this.raf = requestAnimationFrame(tick)
      const dt = Math.min(80, Math.max(1, now - (this.lastNow || now)))
      this.lastNow = now

      const frameStart = performance.now()
      const profile = this.getProfile()
      for (let i = 0; i < this.sortedLayers.length; i++) {
        try {
          this.sortedLayers[i].cb(now, dt, profile)
        } catch {
          // Isolate visual layer exceptions so playback & UI never crash
        }
      }
      const workMs = performance.now() - frameStart
      this.emaFrameMs = this.emaFrameMs * 0.9 + Math.max(dt, workMs) * 0.1

      this.fpsWindowFrames++
      if (now - this.fpsWindowStart >= 500) {
        this.currentFps = (this.fpsWindowFrames * 1000) / Math.max(1, now - this.fpsWindowStart)
        this.fpsWindowFrames = 0
        this.fpsWindowStart = now
      }

      // Hysteresis adaptive quality controller (prevents oscillation)
      if (this.autoTier && this.layers.size > 0) {
        if (this.emaFrameMs > 26 && this.tier > 1) {
          this.overBudgetMs += dt
          this.underBudgetMs = 0
          if (this.overBudgetMs > 3200) {
            this.tier = (this.tier - 1) as AetherQualityTier
            this.overBudgetMs = 0
            this.emitTelemetry(true)
          }
        } else if (this.emaFrameMs < 15.5 && this.tier < (this.capabilities.webgl2 ? 4 : 2)) {
          this.underBudgetMs += dt
          this.overBudgetMs = 0
          if (this.underBudgetMs > 7500) {
            this.tier = (this.tier + 1) as AetherQualityTier
            this.underBudgetMs = 0
            this.emitTelemetry(true)
          }
        } else {
          this.overBudgetMs = Math.max(0, this.overBudgetMs - dt * 0.5)
          this.underBudgetMs = Math.max(0, this.underBudgetMs - dt * 0.5)
        }
      }

      if (now - this.lastTelemetryEmit >= 450) {
        this.lastTelemetryEmit = now
        this.emitTelemetry(false)
      }
    }
    this.raf = requestAnimationFrame(tick)
  }

  private stopLoop(): void {
    if (this.raf) {
      cancelAnimationFrame(this.raf)
      this.raf = 0
    }
  }

  private emitTelemetry(force: boolean): void {
    if (this.telemetryListeners.size === 0 && !force) return
    const snap = this.snapshotTelemetry()
    this.telemetryListeners.forEach((fn) => fn(snap))
  }
}

export const aetherEngine = new AetherEngineController()
