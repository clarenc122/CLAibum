// Real procedural WebAudio Focus & Nature Ambience Synthesizer (Zero external assets).
// Plays soothing rain, ocean waves, midnight fireplace, or smooth brown noise layered gently under music.

export type AmbientSoundId = 'off' | 'rain' | 'ocean' | 'fireplace' | 'brown'

class ProceduralAmbienceEngine {
  private ctx: AudioContext | null = null
  private masterGain: GainNode | null = null
  private currentSource: AudioBufferSourceNode | null = null
  private currentLfo: OscillatorNode | null = null
  private currentNodes: AudioNode[] = []
  private mode: AmbientSoundId = 'off'
  private volume = 0.28

  private ensureContext(): AudioContext | null {
    if (typeof window === 'undefined') return null
    if (!this.ctx) {
      const Ctx = window.AudioContext || (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext
      if (!Ctx) return null
      this.ctx = new Ctx()
      this.masterGain = this.ctx.createGain()
      this.masterGain.gain.value = 0
      this.masterGain.connect(this.ctx.destination)
    }
    if (this.ctx.state === 'suspended') {
      this.ctx.resume().catch(() => {})
    }
    return this.ctx
  }

  private tearDownSource() {
    try { this.currentSource?.stop() } catch { /* ignore */ }
    try { this.currentLfo?.stop() } catch { /* ignore */ }
    this.currentNodes.forEach((n) => {
      try { n.disconnect() } catch { /* ignore */ }
    })
    this.currentSource = null
    this.currentLfo = null
    this.currentNodes = []
  }

  private buildBuffer(ctx: AudioContext, kind: Exclude<AmbientSoundId, 'off'>): AudioBuffer {
    const sr = ctx.sampleRate || 44100
    const len = sr * 6 // seamless 6-second stereo loop
    const buf = ctx.createBuffer(2, len, sr)

    for (let ch = 0; ch < 2; ch++) {
      const data = buf.getChannelData(ch)
      let b0 = 0, b1 = 0, b2 = 0, brown = 0
      for (let i = 0; i < len; i++) {
        const w = Math.random() * 2 - 1
        // Pink filter approximation
        b0 = 0.997 * b0 + w * 0.029
        b1 = 0.985 * b1 + w * 0.032
        b2 = 0.950 * b2 + w * 0.048
        const pink = (b0 + b1 + b2 + w * 0.018) * 1.4
        brown = (brown + 0.02 * w) / 1.02

        if (kind === 'rain') {
          let v = pink * 0.42
          // Delicate organic raindrop micro-taps
          if (Math.random() > 0.9992) {
            v += (Math.random() * 2 - 1) * 0.28
          }
          data[i] = v
        } else if (kind === 'ocean') {
          data[i] = brown * 1.85 + pink * 0.22
        } else if (kind === 'fireplace') {
          let v = brown * 1.65
          // Soft crackling hearth embers
          if (Math.random() > 0.99955) {
            v += (Math.random() * 2 - 1) * 0.55
          }
          data[i] = v
        } else {
          // Smooth deep brown noise focus cocoon
          data[i] = brown * 2.1
        }
      }
      // Crossfade last 2048 samples with first 2048 for click-free looping
      const fade = 2048
      for (let i = 0; i < fade; i++) {
        const t = i / fade
        data[len - fade + i] = data[len - fade + i] * (1 - t) + data[i] * t
      }
    }
    return buf
  }

  public setMode(next: AmbientSoundId, volume?: number) {
    if (volume !== undefined) {
      this.volume = Math.max(0, Math.min(1, volume))
    }
    if (next === 'off') {
      this.mode = 'off'
      if (this.ctx && this.masterGain) {
        const now = this.ctx.currentTime
        this.masterGain.gain.setTargetAtTime(0, now, 0.12)
        window.setTimeout(() => {
          if (this.mode === 'off') this.tearDownSource()
        }, 420)
      } else {
        this.tearDownSource()
      }
      return
    }

    const ctx = this.ensureContext()
    if (!ctx || !this.masterGain) return

    if (this.mode === next && this.currentSource) {
      this.masterGain.gain.setTargetAtTime(this.volume * 0.45, ctx.currentTime, 0.08)
      return
    }

    this.mode = next
    this.tearDownSource()

    const src = ctx.createBufferSource()
    src.buffer = this.buildBuffer(ctx, next)
    src.loop = true

    const filter = ctx.createBiquadFilter()
    const modGain = ctx.createGain()
    modGain.gain.value = 1.0

    if (next === 'rain') {
      filter.type = 'bandpass'
      filter.frequency.value = 1450
      filter.Q.value = 0.45
    } else if (next === 'ocean') {
      filter.type = 'lowpass'
      filter.frequency.value = 520
      filter.Q.value = 0.7
      const lfo = ctx.createOscillator()
      lfo.type = 'sine'
      lfo.frequency.value = 0.11 // gentle 9-second wave swell
      const lfoDepth = ctx.createGain()
      lfoDepth.gain.value = 0.36
      lfo.connect(lfoDepth)
      lfoDepth.connect(modGain.gain)
      lfo.start()
      this.currentLfo = lfo
      this.currentNodes.push(lfo, lfoDepth)
    } else if (next === 'fireplace') {
      filter.type = 'lowpass'
      filter.frequency.value = 920
      filter.Q.value = 0.6
    } else {
      filter.type = 'lowpass'
      filter.frequency.value = 340
      filter.Q.value = 0.5
    }

    src.connect(filter)
    filter.connect(modGain)
    modGain.connect(this.masterGain)
    src.start(0)

    this.currentSource = src
    this.currentNodes.push(src, filter, modGain)
    this.masterGain.gain.setTargetAtTime(this.volume * 0.45, ctx.currentTime, 0.14)
  }

  public setVolume(vol: number) {
    this.volume = Math.max(0, Math.min(1, vol))
    if (this.ctx && this.masterGain && this.mode !== 'off') {
      this.masterGain.gain.setTargetAtTime(this.volume * 0.45, this.ctx.currentTime, 0.06)
    }
  }
}

export const ambientMixer = new ProceduralAmbienceEngine()
