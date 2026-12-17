import { memo, useEffect, useRef, useState } from 'react'

import { LivingArtworkCanvas } from '@/components/LivingArtworkCanvas'
import { SeasonalCoverCap } from '@/components/SeasonalOverlay'
import { aetherEngine } from '@/lib/aetherEngine'
import type { AlbumTrack } from '@/data/albums'
import type { SeasonalEditionId } from '@/lib/seasonal'

export function AlbumArtwork({
  kind,
  title,
  artworkUrl,
}: {
  kind: AlbumTrack['artworkKind']
  title: string
  artworkUrl?: string
}) {
  const [imgFailed, setImgFailed] = useState(false)
  const [retryCount, setRetryCount] = useState(0)

  useEffect(() => {
    setImgFailed(false)
    setRetryCount(0)
  }, [artworkUrl])

  if (artworkUrl && !imgFailed) {
    const resolvedSrc =
      retryCount > 0
        ? `${artworkUrl}${artworkUrl.includes('?') ? '&' : '?'}r=${retryCount}`
        : artworkUrl
    return (
      <div className="relative h-full w-full overflow-hidden bg-[#121318]">
        <img
          key={`${artworkUrl}#${retryCount}`}
          src={resolvedSrc}
          alt={title}
          onError={() => {
            if (retryCount < 2) {
              window.setTimeout(() => setRetryCount((n) => n + 1), 650 * (retryCount + 1))
            } else {
              setImgFailed(true)
            }
          }}
          className="h-full w-full object-cover"
        />
      </div>
    )
  }

  if (kind === 'willow') {
    return (
      <div className="relative flex h-full w-full flex-col overflow-hidden bg-[#121318]">
        {/* Lakeside silhouette photography feel echoing user's screenshot */}
        <svg viewBox="0 0 400 320" className="h-[78%] w-full object-cover" preserveAspectRatio="xMidYMid slice" aria-label={title}>
          <defs>
            <linearGradient id="sky-willow" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stopColor="#d8e0e8" />
              <stop offset="52%" stopColor="#eef2f6" />
              <stop offset="100%" stopColor="#c5d2dd" />
            </linearGradient>
            <linearGradient id="lake-willow" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stopColor="#b9c6d2" />
              <stop offset="100%" stopColor="#8fa0ae" />
            </linearGradient>
          </defs>
          <rect width="400" height="210" fill="url(#sky-willow)" />
          <rect y="180" width="400" height="90" fill="url(#lake-willow)" />
          {/* Distant horizon hills */}
          <path d="M0 180 Q95 170 190 178 T400 176 L400 185 L0 185 Z" fill="#9daab5" opacity="0.55" />
          {/* Grass shore */}
          <rect y="264" width="400" height="60" fill="#2c3e1b" />
          <path d="M0 264 Q120 256 240 263 T400 260 L400 272 L0 272 Z" fill="#3a5223" />
          {/* Left willow trunk & hanging fronds */}
          <path d="M62 270 C65 200 72 135 55 40 L92 40 C98 125 90 195 88 270 Z" fill="#171e12" />
          <path d="M12 0 Q60 90 44 215 M32 0 Q78 88 68 205 M54 0 Q100 95 92 195 M88 0 Q125 90 120 185 M116 0 Q145 85 138 175 M145 0 Q168 75 162 155" stroke="#1d2716" strokeWidth="6" fill="none" strokeLinecap="round" opacity="0.88" />
          <path d="M24 0 Q66 95 54 220 M68 0 Q112 95 104 205 M102 0 Q135 90 128 190" stroke="#2c3c21" strokeWidth="4" fill="none" strokeLinecap="round" opacity="0.75" />
          {/* Right willow trunk & hanging fronds */}
          <path d="M312 270 C310 195 304 130 322 36 L354 36 C344 128 338 198 336 270 Z" fill="#151b10" />
          <path d="M245 0 Q275 82 268 165 M274 0 Q296 86 288 185 M304 0 Q320 90 314 205 M335 0 Q346 95 340 212 M366 0 Q374 92 368 208 M390 0 Q395 88 388 195" stroke="#1c2515" strokeWidth="6" fill="none" strokeLinecap="round" opacity="0.88" />
          {/* Person standing facing the water */}
          <ellipse cx="204" cy="272" rx="16" ry="3.5" fill="#11160d" opacity="0.55" />
          <path d="M196 268 L194 236 L191 206 C190 198 196 193 204 193 C212 193 218 198 217 206 L214 236 L212 268 L206 268 L204 242 L202 268 Z" fill="#11141a" />
          <circle cx="204" cy="184" r="7.5" fill="#11141a" />
        </svg>
        {/* Minimalist camera-style bottom plate */}
        <div className="flex flex-1 flex-col items-center justify-center bg-[#14151a] px-4 text-center">
          <span className="text-[10px] font-semibold tracking-[0.22em] text-white/85">
            CLAibum <span className="font-normal text-white/55">STUDIO</span>
          </span>
          <span className="mt-0.5 text-[8px] tracking-[0.18em] text-white/35">LOSSLESS EDITION</span>
        </div>
      </div>
    )
  }

  if (kind === 'reborn') {
    return (
      <div className="relative h-full w-full overflow-hidden bg-[#0b1326]">
        <svg viewBox="0 0 320 320" className="h-full w-full" aria-label={title}>
          <defs>
            <radialGradient id="reborn-glow" cx="62%" cy="34%" r="60%">
              <stop offset="0%" stopColor="#e0f2fe" />
              <stop offset="28%" stopColor="#38bdf8" />
              <stop offset="68%" stopColor="#1e3a8a" />
              <stop offset="100%" stopColor="#070d1f" />
            </radialGradient>
          </defs>
          <rect width="320" height="320" fill="url(#reborn-glow)" />
          <circle cx="205" cy="112" r="56" fill="#e0f2fe" opacity="0.35" />
          <path d="M120 320 C130 220 158 175 190 165 C222 155 245 195 256 320 Z" fill="#060c1d" opacity="0.72" />
          <circle cx="195" cy="122" r="24" fill="#ffffff" opacity="0.82" />
          <g fill="#ffffff" opacity="0.7">
            <circle cx="88" cy="76" r="2.2" />
            <circle cx="114" cy="126" r="1.5" />
            <circle cx="268" cy="212" r="2" />
            <circle cx="242" cy="58" r="1.6" />
          </g>
          <text x="28" y="274" fill="#ffffff" fontSize="24" fontWeight="700" fontStyle="italic" opacity="0.9">
            REBORN
          </text>
          <text x="30" y="296" fill="#bae6fd" fontSize="14" fontWeight="500" letterSpacing="3" opacity="0.85">
            IN LIGHT
          </text>
        </svg>
      </div>
    )
  }

  if (kind === 'nocturne') {
    return (
      <div className="relative h-full w-full overflow-hidden bg-[#12092b]">
        <svg viewBox="0 0 320 320" className="h-full w-full" aria-label={title}>
          <defs>
            <linearGradient id="noc-bg" x1="0" y1="0" x2="1" y2="1">
              <stop offset="0%" stopColor="#4c1d95" />
              <stop offset="52%" stopColor="#2e1065" />
              <stop offset="100%" stopColor="#09071a" />
            </linearGradient>
            <radialGradient id="noc-orb" cx="50%" cy="46%" r="42%">
              <stop offset="0%" stopColor="#f5f3ff" />
              <stop offset="45%" stopColor="#a78bfa" />
              <stop offset="100%" stopColor="rgba(139,92,246,0)" />
            </radialGradient>
          </defs>
          <rect width="320" height="320" fill="url(#noc-bg)" />
          <circle cx="160" cy="148" r="110" fill="url(#noc-orb)" opacity="0.8" />
          <rect x="78" y="78" width="124" height="124" rx="26" fill="rgba(255,255,255,0.16)" stroke="rgba(255,255,255,0.45)" strokeWidth="1.5" />
          <circle cx="195" cy="140" r="56" fill="rgba(165, 243, 252, 0.38)" stroke="rgba(255,255,255,0.55)" strokeWidth="1.5" />
          <text x="28" y="284" fill="#ede9fe" fontSize="12" fontWeight="600" letterSpacing="4" opacity="0.8">
            LIQUID PRISM II
          </text>
        </svg>
      </div>
    )
  }

  if (kind === 'prism') {
    return (
      <div className="relative h-full w-full overflow-hidden bg-[#171826]">
        <svg viewBox="0 0 320 320" className="h-full w-full" aria-label={title}>
          <defs>
            <linearGradient id="prism-grad" x1="0" y1="0" x2="1" y2="1">
              <stop offset="0%" stopColor="#312e81" />
              <stop offset="50%" stopColor="#1e1b4b" />
              <stop offset="100%" stopColor="#0f101a" />
            </linearGradient>
          </defs>
          <rect width="320" height="320" fill="url(#prism-grad)" />
          <polygon points="160,52 248,224 72,224" fill="rgba(167,139,250,0.22)" stroke="rgba(237,233,254,0.65)" strokeWidth="2" />
          <polygon points="160,86 216,204 104,204" fill="rgba(103,232,249,0.22)" stroke="rgba(186,230,253,0.45)" strokeWidth="1.5" />
          <line x1="20" y1="158" x2="128" y2="146" stroke="#f5f3ff" strokeWidth="2" opacity="0.7" />
          <line x1="202" y1="148" x2="310" y2="168" stroke="#67e8f9" strokeWidth="3" opacity="0.75" />
          <text x="160" y="276" textAnchor="middle" fill="#e0e7ff" fontSize="11" letterSpacing="3" opacity="0.75">
            GLASS SYMPHONY
          </text>
        </svg>
      </div>
    )
  }

  return (
    <div className="relative h-full w-full overflow-hidden bg-[#0a1c24]">
      <svg viewBox="0 0 320 320" className="h-full w-full" aria-label={title}>
        <defs>
          <radialGradient id="vel-grad" cx="40%" cy="35%" r="70%">
            <stop offset="0%" stopColor="#5eead4" />
            <stop offset="45%" stopColor="#0f766e" />
            <stop offset="100%" stopColor="#06121b" />
          </radialGradient>
        </defs>
        <rect width="320" height="320" fill="url(#vel-grad)" />
        <circle cx="160" cy="150" r="82" fill="rgba(255,255,255,0.12)" stroke="rgba(204,251,241,0.42)" strokeWidth="1.5" />
        <circle cx="160" cy="150" r="46" fill="rgba(94,234,212,0.2)" stroke="rgba(255,255,255,0.5)" strokeWidth="1" />
        <text x="160" y="280" textAnchor="middle" fill="#ccfbf1" fontSize="12" letterSpacing="3.5" opacity="0.85">
          SUBMERGED GLASS
        </text>
      </svg>
    </div>
  )
}

type CoverFlowProps = {
  albums: AlbumTrack[]
  activeIndex: number
  flowFraction?: number
  flowActive?: boolean
  onSelect: (index: number) => void
  viewMode: 'coverflow' | 'grid'
  gridAlbums?: AlbumTrack[]
  activeAlbumId?: string
  onSelectGrid?: (album: AlbumTrack) => void
  layoutMode?: 'expanded' | 'compact' | 'minimum'
  coverSpacing?: 'compact' | 'medium' | 'wide'
  coverTilt?: 'subtle' | 'classic' | 'dramatic'
  ultraMode?: boolean
  playing?: boolean
  livingArtwork?: boolean
  seasonalEdition?: SeasonalEditionId
  seasonalAccumulation?: number
}

type FlowGeometry = { width: number; height: number }

export const CoverFlow = memo(function CoverFlow({
  albums,
  activeIndex,
  flowFraction = 0,
  flowActive = false,
  onSelect,
  viewMode,
  gridAlbums,
  activeAlbumId,
  onSelectGrid,
  layoutMode = 'expanded',
  coverSpacing = 'medium',
  coverTilt = 'classic',
  ultraMode = false,
  playing = false,
  livingArtwork = true,
  seasonalEdition = 'off',
  seasonalAccumulation = 0,
}: CoverFlowProps) {
  const stageRef = useRef<HTMLDivElement | null>(null)
  const pointerRef = useRef<{ x: number; y: number; active: boolean }>({ x: 0, y: 0, active: false })
  const activeCardRef = useRef<HTMLButtonElement | null>(null)
  const [geometry, setGeometry] = useState<FlowGeometry>({ width: 0, height: 0 })

  // Smooth pointer-driven 3D hardware tilt via unified AETHER ENGINE scheduler
  useEffect(() => {
    if (!ultraMode || !livingArtwork || viewMode !== 'coverflow') {
      if (activeCardRef.current) activeCardRef.current.style.transform = ''
      return
    }
    let curX = 0
    let curY = 0
    const unsub = aetherEngine.subscribe(
      'AETHER.TRACE_COVERFLOW',
      (_now, _dt, profile) => {
        if (profile.tier === 0) return
        const tx = pointerRef.current.active ? pointerRef.current.x : 0
        const ty = pointerRef.current.active ? pointerRef.current.y : 0
        curX += (tx - curX) * 0.1
        curY += (ty - curY) * 0.1
        const el = activeCardRef.current
        if (el) {
          const rx = (-curY * 5.2).toFixed(2)
          const ry = (curX * 6.2).toFixed(2)
          el.style.transform = `perspective(720px) rotateX(${rx}deg) rotateY(${ry}deg)`
        }
      },
      18,
    )
    return () => {
      unsub()
      if (activeCardRef.current) activeCardRef.current.style.transform = ''
    }
  }, [ultraMode, livingArtwork, viewMode])

  useEffect(() => {
    const node = stageRef.current
    if (!node) return
    let frame = 0
    const measure = () => {
      cancelAnimationFrame(frame)
      frame = requestAnimationFrame(() => {
        const rect = node.getBoundingClientRect()
        setGeometry((prev) =>
          Math.abs(prev.width - rect.width) < 1 && Math.abs(prev.height - rect.height) < 1
            ? prev
            : { width: rect.width, height: rect.height },
        )
      })
    }
    const observer = new ResizeObserver(measure)
    observer.observe(node)
    measure()
    return () => {
      cancelAnimationFrame(frame)
      observer.disconnect()
    }
  }, [viewMode])

  const stageWidth = geometry.width || (layoutMode === 'minimum' ? 720 : layoutMode === 'compact' ? 900 : 1120)
  const stageHeight = geometry.height || (layoutMode === 'minimum' ? 280 : 480)

  if (viewMode === 'grid') {
    const display = gridAlbums ?? albums.slice(0, 15)
    const columns = stageWidth >= 1040 ? 5 : stageWidth >= 860 ? 4 : 3
    return (
      <div ref={stageRef} data-coverflow-stage className="min-h-0 w-full flex-1 overflow-y-auto overflow-x-hidden py-2">
        <div
          className="mx-auto grid w-full max-w-[860px] gap-3 px-3"
          style={{ gridTemplateColumns: `repeat(${columns}, minmax(0, 1fr))` }}
        >
          {display.map((item, idx) => {
            const isActive = activeAlbumId ? item.id === activeAlbumId : idx === activeIndex
            return (
              <button
                key={item.id}
                type="button"
                onClick={() => (onSelectGrid ? onSelectGrid(item) : onSelect(idx))}
                className={`group relative aspect-square cursor-pointer overflow-hidden rounded-[18px] border text-left transition-[transform,box-shadow,border-color] duration-500 [transition-timing-function:cubic-bezier(.34,1.56,.64,1)] outline-none focus-visible:ring-2 focus-visible:ring-violet-400 ${
                  isActive
                    ? 'scale-[1.04] border-violet-300/70 shadow-[0_14px_34px_rgba(139,92,246,0.42)]'
                    : 'border-white/15 opacity-80 hover:scale-[1.03] hover:opacity-100'
                }`}
              >
                <AlbumArtwork kind={item.artworkKind} title={item.title} artworkUrl={item.artworkUrl} />
                {seasonalEdition !== 'off' && (
                  <SeasonalCoverCap
                    edition={seasonalEdition}
                    accumulation={isActive ? seasonalAccumulation : seasonalAccumulation * 0.65}
                    compact
                  />
                )}
                <div className="pointer-events-none absolute inset-0 rounded-[inherit] border border-white/25" />
              </button>
            )
          })}
        </div>
      </div>
    )
  }

  // Artwork follows BOTH axes so cards fit cleanly without colliding with info/transport,
  // while giving minimized windows a larger, punchier hero cover (only 3 cards shown).
  const artworkSize =
    layoutMode === 'minimum'
      ? Math.floor(Math.max(188, Math.min(stageWidth * 0.48, stageHeight * 0.82, 268)))
      : Math.floor(Math.max(168, Math.min(stageWidth * 0.36, stageHeight * 0.72, 336)))

  const radius =
    layoutMode === 'minimum'
      ? 1
      : stageWidth >= artworkSize * 2.6
        ? 2
        : 1

  // Only trust the fractional offset while a gesture is live; a stale fraction
  // must never skew the resting deck. Softly clamp past the first/last album.
  const rawCenter = activeIndex + (flowActive ? flowFraction : 0)
  const maxIndex = Math.max(0, albums.length - 1)
  const center =
    rawCenter < 0
      ? rawCenter * 0.25
      : rawCenter > maxIndex
        ? maxIndex + (rawCenter - maxIndex) * 0.25
        : rawCenter

  const visibleItems = albums
    .map((item, idx) => ({ item, idx }))
    .filter(({ idx }) => Math.abs(idx - center) <= radius + 0.35)

  return (
    <div
      ref={stageRef}
      data-coverflow-stage
      onPointerMove={(e) => {
        const rect = stageRef.current?.getBoundingClientRect()
        if (!rect || rect.width < 10 || rect.height < 10) return
        const nx = ((e.clientX - rect.left) / rect.width) * 2 - 1
        const ny = ((e.clientY - rect.top) / rect.height) * 2 - 1
        pointerRef.current.x = Math.max(-1, Math.min(1, nx))
        pointerRef.current.y = Math.max(-1, Math.min(1, ny))
        pointerRef.current.active = true
      }}
      onPointerLeave={() => {
        pointerRef.current.active = false
      }}
      className="relative flex min-h-0 w-full flex-1 items-center justify-center select-none"
    >
      {visibleItems.map(({ item, idx }) => {
        const offset = idx - center
        const abs = Math.abs(offset)
        const slideDir = offset === 0 ? 1 : Math.sign(offset)
        const isActive = abs < 0.001

        // Reference 5-card concave half-wrap Cover Flow with customizable spacing & tilt:
        const baseStep = coverSpacing === 'compact' ? 0.56 : coverSpacing === 'wide' ? 0.78 : 0.68
        const outerStep = coverSpacing === 'compact' ? 0.28 : coverSpacing === 'wide' ? 0.40 : 0.34
        const step = abs <= 1 ? baseStep * abs : baseStep + outerStep * (abs - 1)
        const translateX = slideDir * artworkSize * step
        const baseTilt = coverTilt === 'subtle' ? 20 : coverTilt === 'dramatic' ? 38 : 30
        const maxTilt = coverTilt === 'subtle' ? 25 : coverTilt === 'dramatic' ? 44 : 36
        const angle = abs <= 1 ? baseTilt * abs : Math.min(maxTilt, baseTilt + 4 * (abs - 1))
        const rotateY = offset === 0 ? 0 : -slideDir * angle
        const scale =
          abs <= 1 ? 1 - 0.24 * abs : Math.max(0.5, 0.76 - 0.14 * (abs - 1))
        const opacity =
          abs <= radius ? 1 : Math.max(0, 1 - (abs - radius) / 0.35)
        const brightness = Math.max(0.82, 1 - 0.08 * abs)

        const radiusPx = Math.max(16, Math.round(artworkSize * 0.085))
        return (
          <div
            key={item.id}
            style={{
              width: artworkSize,
              height: artworkSize,
              borderRadius: radiusPx,
              transform: `translate3d(${translateX}px, 0px, 0px) perspective(620px) rotateY(${rotateY}deg) scale(${scale})`,
              zIndex: Math.round(100 - abs * 20),
              opacity,
              filter: abs > 0.01 ? `brightness(${brightness.toFixed(3)})` : undefined,
              willChange: 'transform, opacity',
              backfaceVisibility: 'hidden',
              WebkitBackfaceVisibility: 'hidden',
            }}
            className={`absolute aspect-square ${
              flowActive
                ? 'transition-none'
                : 'transition-[transform,opacity,filter] duration-[240ms] ease-[cubic-bezier(0.16,1,0.3,1)]'
            }`}
          >
            <button
              ref={isActive ? activeCardRef : undefined}
              type="button"
              aria-label={`选择专辑 ${item.title}`}
              onClick={() => onSelect(idx)}
              style={{
                borderRadius: radiusPx,
                boxShadow: isActive
                  ? ultraMode
                    ? '0 0 calc(26px + var(--ultra-beat, 0) * 44px) rgba(var(--ultra-album-rgb, 148, 163, 184), calc(0.24 + var(--ultra-beat, 0) * 0.30)), 0 30px 72px rgba(0, 0, 0, 0.56), 0 2px 12px rgba(0, 0, 0, 0.28)'
                    : '0 0 calc(var(--ultra-beat, 0) * 44px) rgba(139, 92, 246, calc(var(--ultra-beat, 0) * 0.55)), 0 26px 62px rgba(0, 0, 0, 0.48)'
                  : undefined,
                willChange: isActive && ultraMode ? 'transform' : undefined,
              }}
              className={`relative h-full w-full cursor-pointer overflow-hidden outline-none focus-visible:ring-2 focus-visible:ring-violet-400 ${
                isActive && ultraMode ? 'ultra-prism-ring' : ''
              } ${
                isActive
                  ? ultraMode
                    ? 'border border-white/55 dark:border-white/24'
                    : 'border border-white/45 dark:border-white/18 shadow-[0_24px_58px_rgba(15,23,42,0.28),0_8px_20px_rgba(15,23,42,0.14)] dark:shadow-[0_28px_66px_rgba(0,0,0,0.58),0_8px_24px_rgba(0,0,0,0.34)]'
                  : 'border border-white/25 dark:border-white/10 shadow-[0_14px_32px_rgba(15,23,42,0.16)] dark:shadow-[0_16px_36px_rgba(0,0,0,0.44)] hover:border-white/45'
              }`}
            >
              <AlbumArtwork kind={item.artworkKind} title={item.title} artworkUrl={item.artworkUrl} />
              {isActive && ultraMode && livingArtwork && (
                <LivingArtworkCanvas
                  artworkUrl={item.artworkUrl}
                  playing={playing}
                  ultraMode={ultraMode}
                  radiusPx={radiusPx}
                  pointerRef={pointerRef}
                />
              )}
              {seasonalEdition !== 'off' && abs <= 1.25 && (
                <SeasonalCoverCap
                  edition={seasonalEdition}
                  accumulation={isActive ? seasonalAccumulation : seasonalAccumulation * 0.58}
                  compact={!isActive}
                />
              )}
              {/* Restrained machined optical bevel catchlight */}
              <div
                aria-hidden
                className="pointer-events-none absolute inset-0"
                style={{
                  borderRadius: 'inherit',
                  background: ultraMode
                    ? 'linear-gradient(155deg, rgba(255,255,255,0.24) 0%, rgba(255,255,255,0.04) 22%, transparent 48%, rgba(0,0,0,0.14) 100%)'
                    : 'linear-gradient(155deg, rgba(255,255,255,0.18) 0%, rgba(255,255,255,0.03) 24%, transparent 52%)',
                  boxShadow: ultraMode
                    ? 'inset 0 1px 1px rgba(255,255,255,0.42), inset 0 -1px 1px rgba(255,255,255,0.10)'
                    : 'inset 0 1px 1px rgba(255,255,255,0.32)',
                }}
              />
            </button>

            {/* ULTRA Flagship Mirror-Glass Floor Reflection (tracks exact 3D Cover Flow perspective) */}
            {ultraMode && abs <= 1.6 && (
              <div
                aria-hidden
                className="pointer-events-none absolute inset-x-0 overflow-hidden"
                style={{
                  top: 'calc(100% + 5px)',
                  height: Math.round(artworkSize * 0.36),
                  borderRadius: radiusPx,
                  opacity: isActive ? 0.52 : Math.max(0.12, 0.34 - abs * 0.14),
                  maskImage:
                    'linear-gradient(to bottom, rgba(0,0,0,0.85) 0%, rgba(0,0,0,0.32) 38%, rgba(0,0,0,0.06) 72%, transparent 100%)',
                  WebkitMaskImage:
                    'linear-gradient(to bottom, rgba(0,0,0,0.85) 0%, rgba(0,0,0,0.32) 38%, rgba(0,0,0,0.06) 72%, transparent 100%)',
                }}
              >
                <div
                  className="h-full w-full"
                  style={{
                    height: artworkSize,
                    transform: 'scaleY(-1)',
                    transformOrigin: 'center center',
                    filter: 'blur(1.4px) saturate(1.12)',
                  }}
                >
                  <AlbumArtwork kind={item.artworkKind} title={item.title} artworkUrl={item.artworkUrl} />
                </div>
              </div>
            )}
          </div>
        )
      })}
    </div>
  )
})
