import { useEffect, useRef, useState } from 'react'

type LuminousThemeToggleProps = {
  checked: boolean // false = Day (Light), true = Night (Dark)
  onChange: (dark: boolean) => void
  onTransitionStart?: (toDark: boolean) => void
  compact?: boolean
  ariaLabel?: string
  title?: string
}

const ANIM_DURATION_MS = 740

function clamp(v: number, min: number, max: number) {
  return Math.max(min, Math.min(max, v))
}

function easeInOutCubic(t: number) {
  return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2
}

/**
 * RedNote-inspired frosted-glass light-curtain Day/Night toggle:
 * - Clean solid Sun (no 'A') on the left; Crescent Moon on the right.
 * - Day -> Night: Deep obsidian-black night curtain sweeps Right -> Left,
 *   physically wiping over and covering the Sun, passing through deep black
 *   at the midpoint, filling 100% of the pill, then the leading beam fades out.
 * - Night -> Day: Warm sunlit golden curtain sweeps Left -> Right,
 *   passing through obsidian dusk at the midpoint, physically wiping over and
 *   covering the Moon, filling 100% of the pill, then the leading beam fades out.
 */
export function LuminousThemeToggle({
  checked,
  onChange,
  onTransitionStart,
  compact = false,
  ariaLabel,
  title,
}: LuminousThemeToggleProps) {
  // Visual settled state vs active directional wipe animation
  const [visualDark, setVisualDark] = useState(checked)
  const [anim, setAnim] = useState<{
    active: boolean
    toDark: boolean
    progress: number // 0 -> 1
  }>({
    active: false,
    toDark: checked,
    progress: 1,
  })

  const rafRef = useRef<number | null>(null)
  const prevCheckedRef = useRef(checked)

  useEffect(() => {
    if (prevCheckedRef.current === checked) return
    prevCheckedRef.current = checked

    const reducedMotion =
      typeof window !== 'undefined' &&
      window.matchMedia?.('(prefers-reduced-motion: reduce)').matches

    if (reducedMotion) {
      setVisualDark(checked)
      setAnim({ active: false, toDark: checked, progress: 1 })
      return
    }

    if (rafRef.current !== null) {
      cancelAnimationFrame(rafRef.current)
    }

    const toDark = checked
    const startTime = performance.now()
    setAnim({ active: true, toDark, progress: 0 })

    const tick = (now: number) => {
      const raw = clamp((now - startTime) / ANIM_DURATION_MS, 0, 1)
      const p = easeInOutCubic(raw)
      if (raw < 1) {
        setAnim({ active: true, toDark, progress: p })
        rafRef.current = requestAnimationFrame(tick)
      } else {
        setVisualDark(toDark)
        setAnim({ active: false, toDark, progress: 1 })
        rafRef.current = null
      }
    }

    rafRef.current = requestAnimationFrame(tick)

    return () => {
      if (rafRef.current !== null) {
        cancelAnimationFrame(rafRef.current)
        rafRef.current = null
      }
    }
  }, [checked])

  const handleClick = () => {
    const nextDark = !checked
    onTransitionStart?.(nextDark)
    onChange(nextDark)
  }

  const width = compact ? 66 : 78
  const height = compact ? 30 : 34
  const iconPad = compact ? 9 : 11
  const sunSize = compact ? 15 : 17
  const moonSize = compact ? 13 : 15

  const p = anim.active ? anim.progress : 1
  const isAnimating = anim.active
  const toDark = anim.toDark

  // Midpoint obsidian blackout curve (peaks at p = 0.5)
  const midBlack = isAnimating ? Math.sin(p * Math.PI) : 0

  // Leading beam X position (0..100%)
  // Night -> Day (toDark=false): Sun sweeps Left -> Right (0% -> 100%), covering Moon
  // Day -> Night (toDark=true):  Moon sweeps Right -> Left (100% -> 0%), covering Sun
  const beamX = toDark ? (1 - p) * 100 : p * 100

  // Leading beam fades in quickly after start, stays vivid across sweep,
  // and disappears completely once the wipe fills 100% of the button ("铺满整个按钮，然后就没了")
  const beamFadeIn = clamp(p / 0.14, 0, 1)
  const beamFadeOut = clamp((1 - p) / 0.18, 0, 1)
  const beamStrength = isAnimating ? beamFadeIn * beamFadeOut : 0

  // Determine which layer is underneath vs wiping on top
  // Resting Day: Day layer 100%, Night layer hidden
  // Resting Night: Night layer 100%, Day layer hidden
  // Animating Day -> Night: Day layer underneath (full), Night layer on top wiping R -> L
  // Animating Night -> Day: Night layer underneath (full), Day layer on top wiping L -> R
  const dayZ = isAnimating ? (toDark ? 1 : 2) : visualDark ? 1 : 2
  const nightZ = isAnimating ? (toDark ? 2 : 1) : visualDark ? 2 : 1

  const dayClip = isAnimating
    ? toDark
      ? 'inset(0 0 0 0)' // Base layer being wiped over by Night
      : `inset(0 ${((1 - p) * 100).toFixed(2)}% 0 0)` // Incoming Sun sweeps L -> R covering Moon
    : visualDark
      ? 'inset(0 100% 0 0)'
      : 'inset(0 0 0 0)'

  const nightClip = isAnimating
    ? toDark
      ? `inset(0 0 0 ${((1 - p) * 100).toFixed(2)}%)` // Incoming Moon sweeps R -> L covering Sun
      : 'inset(0 0 0 0)' // Base layer being wiped over by Day
    : visualDark
      ? 'inset(0 0 0 0)'
      : 'inset(0 0 0 100%)'

  // Outer rim & glow reflect current visual phase
  const effectiveDark = isAnimating ? (toDark ? p > 0.45 : p < 0.55) : visualDark
  const outerRim = isAnimating && midBlack > 0.55
    ? 'inset 0 0 0 1px rgba(120, 126, 150, 0.34), inset 0 1px 2px rgba(255,255,255,0.16)'
    : effectiveDark
      ? 'inset 0 0 0 1px rgba(203, 213, 255, 0.24), inset 0 1px 2px rgba(255,255,255,0.16)'
      : 'inset 0 0 0 1px rgba(255, 240, 198, 0.88), inset 0 1px 2px rgba(255,255,255,0.62)'

  const outerShadow = effectiveDark
    ? '0 6px 18px rgba(0, 0, 0, 0.42), 0 0 14px rgba(129, 140, 248, 0.14)'
    : '0 6px 18px rgba(196, 146, 52, 0.20), 0 2px 8px rgba(15, 23, 42, 0.08)'

  // Beam color transitions smoothly through warm gold <-> dusk <-> cool moonlight
  const isWarmBeam = !toDark ? p > 0.32 : p < 0.36
  const beamCore = isWarmBeam
    ? `rgba(255, 252, 234, ${(0.98 * beamStrength).toFixed(3)})`
    : `rgba(232, 238, 255, ${(0.92 * beamStrength).toFixed(3)})`
  const beamHalo = isWarmBeam
    ? `rgba(255, 224, 140, ${(0.58 * beamStrength).toFixed(3)})`
    : `rgba(148, 163, 255, ${(0.48 * beamStrength).toFixed(3)})`

  // Midpoint darkening inside the sweeping layer so crossing the middle visibly turns deep black
  const midBlackOverlayAlpha = isAnimating ? (midBlack * midBlack * 0.72).toFixed(3) : '0'

  return (
    <button
      type="button"
      role="switch"
      aria-checked={checked}
      aria-label={ariaLabel}
      title={title}
      onClick={handleClick}
      style={{
        width,
        height,
        boxShadow: outerShadow,
      }}
      className="relative shrink-0 cursor-pointer overflow-hidden rounded-full outline-none transition-transform duration-150 active:scale-[0.95] focus-visible:ring-2 focus-visible:ring-violet-400"
    >
      {/* DAY FULL-PILL LAYER (Warm Golden Frosted Glass + Clean Solid Sun, NO 'A') */}
      <div
        aria-hidden
        style={{
          zIndex: dayZ,
          clipPath: dayClip,
          WebkitClipPath: dayClip,
          background:
            'linear-gradient(120deg, rgba(242, 198, 114, 0.78) 0%, rgba(253, 228, 164, 0.90) 54%, rgba(255, 244, 206, 0.94) 100%)',
          backdropFilter: 'blur(20px) saturate(165%)',
          WebkitBackdropFilter: 'blur(20px) saturate(165%)',
        }}
        className="pointer-events-none absolute inset-0 flex items-center"
      >
        {/* Subtle luminous sunlit bloom on left */}
        <div
          className="pointer-events-none absolute inset-0"
          style={{
            background:
              'radial-gradient(circle at 26% 50%, rgba(255, 252, 232, 0.65) 0%, rgba(255, 232, 162, 0.16) 55%, transparent 85%)',
          }}
        />
        <div
          className="relative z-10 flex items-center justify-center text-white"
          style={{
            paddingLeft: iconPad,
            filter: 'drop-shadow(0 0 6px rgba(255, 248, 210, 0.92))',
          }}
        >
          <svg width={sunSize} height={sunSize} viewBox="0 0 32 32" fill="none">
            <circle cx="16" cy="16" r="6.5" fill="currentColor" />
            <g stroke="currentColor" strokeWidth="2.6" strokeLinecap="round">
              <line x1="16" y1="3.1" x2="16" y2="6.1" />
              <line x1="16" y1="25.9" x2="16" y2="28.9" />
              <line x1="3.1" y1="16" x2="6.1" y2="16" />
              <line x1="25.9" y1="16" x2="28.9" y2="16" />
              <line x1="6.88" y1="6.88" x2="9.02" y2="9.02" />
              <line x1="22.98" y1="22.98" x2="25.12" y2="25.12" />
              <line x1="25.12" y1="6.88" x2="22.98" y2="9.02" />
              <line x1="9.02" y1="22.98" x2="6.88" y2="25.12" />
            </g>
          </svg>
        </div>
      </div>

      {/* NIGHT FULL-PILL LAYER (Deep Obsidian-Black Smoked Glass + Glowing Crescent Moon) */}
      <div
        aria-hidden
        style={{
          zIndex: nightZ,
          clipPath: nightClip,
          WebkitClipPath: nightClip,
          background:
            'linear-gradient(125deg, rgba(7, 8, 14, 0.96) 0%, rgba(13, 15, 28, 0.94) 55%, rgba(25, 29, 52, 0.90) 100%)',
          backdropFilter: 'blur(20px) saturate(160%)',
          WebkitBackdropFilter: 'blur(20px) saturate(160%)',
        }}
        className="pointer-events-none absolute inset-0 flex items-center justify-end"
      >
        {/* Soft moonlit aura on right */}
        <div
          className="pointer-events-none absolute inset-0"
          style={{
            background:
              'radial-gradient(circle at 76% 50%, rgba(165, 180, 252, 0.28) 0%, rgba(99, 102, 241, 0.08) 55%, transparent 85%)',
          }}
        />
        <div
          className="relative z-10 flex items-center justify-center text-[#eef2ff]"
          style={{
            paddingRight: iconPad + 1,
            filter: 'drop-shadow(0 0 6px rgba(199, 210, 254, 0.88))',
          }}
        >
          <svg width={moonSize} height={moonSize} viewBox="0 0 28 28" fill="none">
            <path
              d="M22.2 16.9A9.2 9.2 0 0 1 11.1 5.8a9.2 9.2 0 1 0 11.1 11.1z"
              fill="currentColor"
            />
          </svg>
        </div>
      </div>

      {/* MIDPOINT OBSIDIAN DARKENING LAYER (Gradually turns deep black as sweep crosses middle) */}
      {isAnimating && (
        <div
          aria-hidden
          style={{
            zIndex: 3,
            backgroundColor: `rgba(5, 6, 10, ${midBlackOverlayAlpha})`,
          }}
          className="pointer-events-none absolute inset-0"
        />
      )}

      {/* LEADING VERTICAL LUMINOUS BEAM EDGE (Sweeps across button, then disappears at 100%) */}
      {beamStrength > 0.01 && (
        <div
          aria-hidden
          style={{
            zIndex: 4,
            background: `linear-gradient(90deg,
              transparent ${Math.max(0, beamX - 18)}%,
              ${beamHalo} ${Math.max(0, beamX - 3.5)}%,
              ${beamCore} ${beamX.toFixed(2)}%,
              ${beamHalo} ${Math.min(100, beamX + 3.5)}%,
              transparent ${Math.min(100, beamX + 18)}%
            )`,
          }}
          className="pointer-events-none absolute inset-0"
        />
      )}

      {/* OUTER GLASS BEVEL SPECULAR RIM */}
      <div
        aria-hidden
        style={{
          zIndex: 5,
          boxShadow: outerRim,
        }}
        className="pointer-events-none absolute inset-0 rounded-full"
      />
    </button>
  )
}
