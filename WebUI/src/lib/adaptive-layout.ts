import { useSyncExternalStore } from 'react'

export type AdaptiveLayoutMode = 'expanded' | 'compact' | 'minimum'
export type SidebarPreference = 'automatic' | 'expanded' | 'icons'

export type AdaptivePreferences = {
  sidebar: SidebarPreference
  compactControls: boolean
  autoSimplifyToolbar: boolean
  animateLayout: boolean
}

export type AdaptiveLayout = {
  mode: AdaptiveLayoutMode
  width: number
  compactControls: boolean
  autoSimplifyToolbar: boolean
  animateLayout: boolean
  sidebarPreference: SidebarPreference
  sidebarWidth: number
  showsSidebarLabels: boolean
  showsBrandName: boolean
  // A preference may force an expanded rail on medium widths, but never below
  // the practical 1000pt threshold where the content would start to clip.
  preferenceCapped: boolean
}

const STORAGE_KEY = 'claibum.adaptive.layout.v1'

const DEFAULT_PREFERENCES: AdaptivePreferences = {
  sidebar: 'automatic',
  compactControls: false,
  autoSimplifyToolbar: true,
  animateLayout: true,
}

function readPreferences(): AdaptivePreferences {
  if (typeof window === 'undefined') return DEFAULT_PREFERENCES
  try {
    const raw = window.localStorage.getItem(STORAGE_KEY)
    if (!raw) return DEFAULT_PREFERENCES
    const parsed = JSON.parse(raw) as Partial<AdaptivePreferences>
    return {
      sidebar: parsed.sidebar === 'expanded' || parsed.sidebar === 'icons' ? parsed.sidebar : 'automatic',
      compactControls: Boolean(parsed.compactControls),
      autoSimplifyToolbar: parsed.autoSimplifyToolbar === false ? false : true,
      animateLayout: parsed.animateLayout === false ? false : true,
    }
  } catch {
    return DEFAULT_PREFERENCES
  }
}

let preferences = readPreferences()
let reduceMotion = false
let rawMode: AdaptiveLayoutMode = resolveInitialMode()
let snapshot: AdaptiveLayout = buildSnapshot()

const listeners = new Set<() => void>()
let started = false
let frame = 0

function resolveInitialMode(): AdaptiveLayoutMode {
  if (typeof window === 'undefined') return 'expanded'
  const width = contentWidth()
  if (width >= 1280) return 'expanded'
  if (width >= 1000) return 'compact'
  return 'minimum'
}

function contentWidth(): number {
  if (typeof document === 'undefined') return 1440
  return Math.max(320, document.documentElement.clientWidth || window.innerWidth)
}

/// Hysteresis keeps the expensive structural transition from strobing when a
/// trackpad drag lands exactly on 1000 or 1280. The bands are intentionally
/// narrow: 12pt on either side of the published breakpoints.
function nextRawMode(width: number, previous: AdaptiveLayoutMode): AdaptiveLayoutMode {
  if (previous === 'expanded') {
    if (width < 1268) return width < 1000 ? 'minimum' : 'compact'
    return 'expanded'
  }
  if (previous === 'compact') {
    if (width >= 1280) return 'expanded'
    if (width < 1000) return 'minimum'
    return 'compact'
  }
  if (width >= 1280) return 'expanded'
  if (width >= 1000) return 'compact'
  return 'minimum'
}

function sidebarWidthFor(mode: AdaptiveLayoutMode): number {
  if (mode === 'expanded') return 224
  if (mode === 'compact') return 78
  return 70
}

function buildSnapshot(): AdaptiveLayout {
  const width = contentWidth()
  let mode = rawMode
  let preferenceCapped = false

  if (preferences.sidebar === 'icons') {
    mode = 'minimum'
  } else if (preferences.sidebar === 'expanded') {
    if (width >= 1280) {
      mode = 'expanded'
    } else {
      // A sticky "Full" preference never sacrifices usable controls: below
      // the expanded breakpoint the engine temporarily uses compact/minimum
      // and surfaces this in Settings instead of clipping the toolbar.
      mode = width >= 1000 ? 'compact' : 'minimum'
      preferenceCapped = true
    }
  }

  const animate = preferences.animateLayout && !reduceMotion
  return {
    mode,
    width,
    compactControls: preferences.compactControls,
    autoSimplifyToolbar: preferences.autoSimplifyToolbar,
    animateLayout: animate,
    sidebarPreference: preferences.sidebar,
    sidebarWidth: sidebarWidthFor(mode),
    showsSidebarLabels: mode === 'expanded',
    showsBrandName: mode === 'expanded',
    preferenceCapped,
  }
}

function sameSnapshot(a: AdaptiveLayout, b: AdaptiveLayout): boolean {
  return a.mode === b.mode &&
    a.width === b.width &&
    a.compactControls === b.compactControls &&
    a.autoSimplifyToolbar === b.autoSimplifyToolbar &&
    a.animateLayout === b.animateLayout &&
    a.sidebarPreference === b.sidebarPreference &&
    a.preferenceCapped === b.preferenceCapped
}

function emitIfChanged(): void {
  const next = buildSnapshot()
  if (sameSnapshot(snapshot, next)) return
  snapshot = next
  listeners.forEach((listener) => listener())
}

function scheduleMeasure(): void {
  if (frame) return
  frame = window.requestAnimationFrame(() => {
    frame = 0
    // WebKit can keep a horizontal scroll offset when the window shrinks,
    // which pushes the sidebar off-screen. The app never scrolls sideways.
    if (window.scrollX !== 0) window.scrollTo(0, window.scrollY)
    const width = contentWidth()
    const candidate = nextRawMode(width, rawMode)
    if (candidate !== rawMode) {
      rawMode = candidate
      emitIfChanged()
      return
    }
    // Width only matters to consumers when it changes a layout decision; keeping
    // it out of the hot path avoids re-rendering the whole tree every pixel.
    if (width !== snapshot.width && (preferences.sidebar !== 'automatic' || Math.abs(width - snapshot.width) >= 24)) {
      emitIfChanged()
    }
  })
}

function start(): void {
  if (started || typeof window === 'undefined') return
  started = true
  const media = window.matchMedia('(prefers-reduced-motion: reduce)')
  reduceMotion = media.matches
  const onMotionChange = () => {
    reduceMotion = media.matches
    emitIfChanged()
  }
  media.addEventListener?.('change', onMotionChange)
  window.addEventListener('resize', scheduleMeasure, { passive: true })
  window.addEventListener('orientationchange', scheduleMeasure, { passive: true })
  // WKWebView often inserts the hosting view at its final size without a
  // window-level resize event. Observing the root catches that first layout.
  if (typeof ResizeObserver !== 'undefined') {
    new ResizeObserver(scheduleMeasure).observe(document.documentElement)
  }
  window.visualViewport?.addEventListener('resize', scheduleMeasure, { passive: true })
  scheduleMeasure()
}

export function useAdaptiveLayout(): AdaptiveLayout {
  start()
  return useSyncExternalStore(
    (listener) => {
      listeners.add(listener)
      return () => listeners.delete(listener)
    },
    () => snapshot,
    () => snapshot,
  )
}

export function updateAdaptivePreferences(patch: Partial<AdaptivePreferences>): void {
  preferences = { ...preferences, ...patch }
  try {
    window.localStorage.setItem(STORAGE_KEY, JSON.stringify(preferences))
  } catch {
    // Private browsing or a locked container: the in-memory preference still
    // applies for this session rather than breaking the settings page.
  }
  emitIfChanged()
}

export function resetAdaptivePreferences(): void {
  preferences = { ...DEFAULT_PREFERENCES }
  try {
    window.localStorage.removeItem(STORAGE_KEY)
  } catch { /* ignore */ }
  emitIfChanged()
}

export const ADAPTIVE_PREFERENCES_KEY = STORAGE_KEY
