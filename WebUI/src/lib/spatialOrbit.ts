import type { SoundLabFXConfig } from './nativeBridge'

// SoundLabDSP and the Web Audio rack both use a peak elevation of 1.05 radians.
export const peakDegrees = 1.05 * 180 / Math.PI
export const orbitHz = 0.095

export const harmanOrbit = {
  surroundMode: '9d',
  orbitSpeed: 0.85,
  orbitRadius: 0.90,
  elevationDepth: 50 / peakDegrees,
} as const

export function orbitElevation(phase: number, depth: number) {
  // Both radar views normalize the elevation axis to ±75 degrees.
  return Math.sin(phase * 1.25) * depth * peakDegrees / 75
}

// Toggling the spatial layer must not apply a full preset over a user's mix.
export function spatialLayer(fx: SoundLabFXConfig, enabled: boolean): Partial<SoundLabFXConfig> {
  if (!enabled) {
    return {
      surroundMode: 'off',
      atmospherePreset: fx.atmospherePreset === 'harman9d' ? 'harman' : 'custom',
    }
  }
  if (fx.atmospherePreset === 'harman') return { ...harmanOrbit, atmospherePreset: 'harman9d' }
  return {
    surroundMode: '9d',
    atmospherePreset: 'custom',
    elevationDepth: fx.elevationDepth || harmanOrbit.elevationDepth,
    orbitRadius: fx.orbitRadius || harmanOrbit.orbitRadius,
  }
}

export const infinityDefaults = {
  infinityStrength: 0.92,
  infinityPulse: 0.88,
  infinityPeriod: 7.2,
} as const

export function infinityOrbit(phase: number) {
  const sweep = Math.sin(2 * phase)
  return {
    theta: phase + 0.18 * sweep,
    elevation: 1.03 * sweep * 180 / (Math.PI * 75),
  }
}
