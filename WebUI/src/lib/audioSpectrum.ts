// Zero-overhead 60fps live 32-band FFT spectrum store fed directly by Swift
// (OnlinePlayback AnalyserNode for QQ Music / NetEase, and SoundLabDSP Goertzel for Local FLAC).

export interface LiveSpectrumFrame {
  bins: Float32Array
  peaks: Float32Array
  bass: number
  mid: number
  treble: number
  rms: number
  beatPulse: number
  isLive: boolean
}

const BAND_COUNT = 32
const rawBins = new Float32Array(BAND_COUNT)
const smoothBins = new Float32Array(BAND_COUNT)
const peaks = new Float32Array(BAND_COUNT)

let lastRxMs = 0
let lastStepMs = 0
let beatPulse = 0
let prevBass = 0
let activeFromSwift = false

const cachedFrame: LiveSpectrumFrame = {
  bins: smoothBins,
  peaks,
  bass: 0,
  mid: 0,
  treble: 0,
  rms: 0,
  beatPulse: 0,
  isLive: false,
}

if (typeof window !== 'undefined') {
  ;(window as unknown as { __crystalSpectrum?: (incoming: number[]) => void }).__crystalSpectrum = (
    incoming: number[],
  ) => {
    if (!Array.isArray(incoming)) return
    let maxVal = 0
    for (let i = 0; i < BAND_COUNT; i++) {
      const v = i < incoming.length ? Number(incoming[i]) : 0
      const clamped = Number.isFinite(v) ? Math.max(0, Math.min(1, v)) : 0
      rawBins[i] = clamped
      if (clamped > maxVal) maxVal = clamped
    }
    const bassAvg = (rawBins[0] + rawBins[1] + rawBins[2] + rawBins[3] + rawBins[4]) / 5
    const delta = bassAvg - prevBass
    if (delta > 0.065 && bassAvg > 0.2) {
      beatPulse = Math.min(1, beatPulse + delta * 2.6)
    }
    prevBass = bassAvg
    activeFromSwift = maxVal > 0.004
    lastRxMs = performance.now()
  }
}

export function sampleLiveSpectrum(playing: boolean): LiveSpectrumFrame {
  const now = performance.now()
  if (now - lastStepMs < 11) {
    return cachedFrame
  }
  const dtScale = Math.min(2.2, Math.max(0.4, (now - lastStepMs || 16.6) / 16.6))
  lastStepMs = now

  const stale = !playing || !activeFromSwift || now - lastRxMs > 380
  if (stale) {
    const decay = Math.pow(0.78, dtScale)
    for (let i = 0; i < BAND_COUNT; i++) {
      rawBins[i] *= decay
      smoothBins[i] *= decay
      peaks[i] = Math.max(0, peaks[i] - 0.024 * dtScale)
      if (smoothBins[i] < 0.002) smoothBins[i] = 0
    }
    beatPulse *= Math.pow(0.8, dtScale)
    if (beatPulse < 0.002) beatPulse = 0
    cachedFrame.bass = 0
    cachedFrame.mid = 0
    cachedFrame.treble = 0
    cachedFrame.rms = 0
    cachedFrame.beatPulse = beatPulse
    cachedFrame.isLive = false
    return cachedFrame
  }

  let bassSum = 0
  let midSum = 0
  let trebleSum = 0
  let sqSum = 0

  for (let i = 0; i < BAND_COUNT; i++) {
    const target = rawBins[i]
    const cur = smoothBins[i]
    const k = target > cur ? Math.min(1, 0.48 * dtScale) : Math.min(1, 0.22 * dtScale)
    const next = cur + (target - cur) * k
    smoothBins[i] = next
    peaks[i] = Math.max(next, peaks[i] - 0.011 * dtScale)
    sqSum += next * next
    if (i < 5) bassSum += next
    else if (i < 18) midSum += next
    else trebleSum += next
  }

  beatPulse *= Math.pow(0.88, dtScale)
  if (beatPulse < 0.002) beatPulse = 0

  const bass = bassSum / 5
  const mid = midSum / 13
  const treble = trebleSum / 14
  const rms = Math.sqrt(sqSum / BAND_COUNT)

  cachedFrame.bass = bass
  cachedFrame.mid = mid
  cachedFrame.treble = treble
  cachedFrame.rms = rms
  cachedFrame.beatPulse = beatPulse
  cachedFrame.isLive = rms > 0.006 || activeFromSwift
  return cachedFrame
}
