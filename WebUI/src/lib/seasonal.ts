export type SeasonalEditionId = 'off' | 'christmas' | 'spring'
export type UnlockableSeasonId = Exclude<SeasonalEditionId, 'off'>
export type SeasonalAutoSwitchMode = 'off' | 'auto'
export type SeasonalSceneDensity = 'sparse' | 'balanced' | 'rich'

export type WinterSceneElements = {
  santa: boolean
  snowCrew: boolean
  reindeer: boolean
  trees: boolean
  gifts: boolean
}

export const DEFAULT_WINTER_ELEMENTS: WinterSceneElements = {
  santa: true,
  snowCrew: true,
  reindeer: true,
  trees: true,
  gifts: true,
}

export type SeasonalOwnershipRecord = {
  unlockedAt: string // YYYY-MM-DD
  year: number
}

export type SeasonalOwnershipMap = Partial<Record<UnlockableSeasonId, SeasonalOwnershipRecord>>

export type SeasonalEditionMeta = {
  id: UnlockableSeasonId
  nameZh: string
  nameEn: string
  editionZh: string
  editionEn: string
  windowLabelZh: string
  windowLabelEn: string
  descriptionZh: string
  descriptionEn: string
  /** Inclusive month/day range [startMonth, startDay, endMonth, endDay] (1-indexed months). Wraps year when start > end. */
  window: readonly [number, number, number, number]
}

export const SEASONAL_EDITIONS: Record<UnlockableSeasonId, SeasonalEditionMeta> = {
  christmas: {
    id: 'christmas',
    nameZh: '圣诞初雪',
    nameEn: 'Snow',
    editionZh: '圣诞特别版',
    editionEn: 'Christmas Edition',
    windowLabelZh: '12月10日 – 1月5日',
    windowLabelEn: 'Dec 10 – Jan 5',
    descriptionZh: '圣诞限定期间登录即可永久解锁，雪花飘落于界面与专辑封面之上并自然积雪。',
    descriptionEn: 'Log in during Dec 10 – Jan 5 to unlock permanently. Snow falls across the UI and settles onto album covers.',
    window: [12, 10, 1, 5],
  },
  spring: {
    id: 'spring',
    nameZh: '春日樱雪',
    nameEn: 'Cherry Blossom',
    editionZh: '春日特别版',
    editionEn: 'Spring Edition',
    windowLabelZh: '3月1日 – 5月15日',
    windowLabelEn: 'Mar 1 – May 15',
    descriptionZh: '春日限定期间登录即可永久解锁，春风落樱掠过界面并在专辑封面与底栏轻柔堆积。',
    descriptionEn: 'Log in during Mar 1 – May 15 to unlock permanently. Spring sakura petals drift over the UI and settle on covers.',
    window: [3, 1, 5, 15],
  },
}

const OWNED_STORAGE_KEY = 'claibum.seasonal.owned.v1'
const ACTIVE_STORAGE_KEY = 'claibum.seasonal.active.v1'
const AUTO_SWITCH_STORAGE_KEY = 'claibum.seasonal.autoSwitch.v1'
const DENSITY_STORAGE_KEY = 'claibum.seasonal.density.v1'
const SPEED_STORAGE_KEY = 'claibum.seasonal.speed.v1'
const ACCUMULATION_STORAGE_KEY = 'claibum.seasonal.accumulation.v1'
const SCENE_ENABLED_STORAGE_KEY = 'claibum.seasonal.sceneEnabled.v1'
const SCENE_DENSITY_STORAGE_KEY = 'claibum.seasonal.sceneDensity.v1'
const WINTER_ELEMENTS_STORAGE_KEY = 'claibum.seasonal.winterElements.v1'
const CLAIMED_AUTO_ACTIVATED_KEY = 'claibum.seasonal.autoActivated.v1'

export function isDateInSeasonWindow(id: UnlockableSeasonId, now: Date = new Date()): boolean {
  const [sm, sd, em, ed] = SEASONAL_EDITIONS[id].window
  const mmdd = (now.getMonth() + 1) * 100 + now.getDate()
  const start = sm * 100 + sd
  const end = em * 100 + ed
  if (start <= end) {
    return mmdd >= start && mmdd <= end
  }
  // Wraps across New Year (e.g., Dec 10 -> Jan 5)
  return mmdd >= start || mmdd <= end
}

export function getActiveEventSeason(now: Date = new Date()): UnlockableSeasonId | null {
  if (isDateInSeasonWindow('christmas', now)) return 'christmas'
  if (isDateInSeasonWindow('spring', now)) return 'spring'
  return null
}

function formatIsoDate(d: Date): string {
  const y = d.getFullYear()
  const m = String(d.getMonth() + 1).padStart(2, '0')
  const day = String(d.getDate()).padStart(2, '0')
  return `${y}-${m}-${day}`
}

export function loadSeasonalOwnership(): SeasonalOwnershipMap {
  try {
    const raw = localStorage.getItem(OWNED_STORAGE_KEY)
    if (!raw) return {}
    const parsed = JSON.parse(raw) as unknown
    if (!parsed || typeof parsed !== 'object') return {}
    const out: SeasonalOwnershipMap = {}
    for (const key of ['christmas', 'spring'] as const) {
      const rec = (parsed as Record<string, unknown>)[key]
      if (rec && typeof rec === 'object' && typeof (rec as SeasonalOwnershipRecord).unlockedAt === 'string') {
        out[key] = {
          unlockedAt: (rec as SeasonalOwnershipRecord).unlockedAt,
          year: Number((rec as SeasonalOwnershipRecord).year) || new Date().getFullYear(),
        }
      }
    }
    return out
  } catch {
    return {}
  }
}

export function saveSeasonalOwnership(map: SeasonalOwnershipMap): void {
  try {
    localStorage.setItem(OWNED_STORAGE_KEY, JSON.stringify(map))
  } catch {
    /* ignore */
  }
}

/**
 * Checks whether the current local date falls inside any seasonal event window.
 * If the user is signed in / launches the app during the event window, permanently unlocks
 * that limited edition and returns the newly unlocked season IDs.
 */
export function claimEligibleSeasonalEditions(
  currentOwned: SeasonalOwnershipMap,
  now: Date = new Date(),
): { ownership: SeasonalOwnershipMap; newlyUnlocked: UnlockableSeasonId[] } {
  const next: SeasonalOwnershipMap = { ...currentOwned }
  const newlyUnlocked: UnlockableSeasonId[] = []
  for (const id of ['christmas', 'spring'] as const) {
    if (!next[id] && isDateInSeasonWindow(id, now)) {
      next[id] = {
        unlockedAt: formatIsoDate(now),
        year: now.getFullYear(),
      }
      newlyUnlocked.push(id)
    }
  }
  if (newlyUnlocked.length > 0) {
    saveSeasonalOwnership(next)
  }
  return { ownership: next, newlyUnlocked }
}

export function loadSavedSeasonalConfig(owned: SeasonalOwnershipMap, now: Date = new Date()): {
  edition: SeasonalEditionId
  autoSwitch: SeasonalAutoSwitchMode
  density: number
  speed: number
  accumulation: number
  sceneEnabled: boolean
  sceneDensity: SeasonalSceneDensity
  winterElements: WinterSceneElements
  autoActivatedSeason: UnlockableSeasonId | null
} {
  let autoSwitch: SeasonalAutoSwitchMode = 'off'
  let density = 72
  let speed = 1.0
  let accumulation = 74
  let sceneEnabled = true
  let sceneDensity: SeasonalSceneDensity = 'balanced'
  let winterElements: WinterSceneElements = { ...DEFAULT_WINTER_ELEMENTS }
  let storedEdition: SeasonalEditionId | null = null
  let alreadyAutoActivated = false

  try {
    const a = localStorage.getItem(AUTO_SWITCH_STORAGE_KEY)
    if (a === 'auto' || a === 'off') autoSwitch = a
    const d = Number(localStorage.getItem(DENSITY_STORAGE_KEY))
    if (Number.isFinite(d) && localStorage.getItem(DENSITY_STORAGE_KEY) !== null) {
      density = Math.max(10, Math.min(100, Math.round(d)))
    }
    const s = Number(localStorage.getItem(SPEED_STORAGE_KEY))
    if (Number.isFinite(s) && localStorage.getItem(SPEED_STORAGE_KEY) !== null) {
      speed = Math.max(0.3, Math.min(2.2, s))
    }
    const acc = Number(localStorage.getItem(ACCUMULATION_STORAGE_KEY))
    if (Number.isFinite(acc) && localStorage.getItem(ACCUMULATION_STORAGE_KEY) !== null) {
      accumulation = Math.max(0, Math.min(100, Math.round(acc)))
    }
    const se = localStorage.getItem(SCENE_ENABLED_STORAGE_KEY)
    if (se === 'false') sceneEnabled = false
    const sd = localStorage.getItem(SCENE_DENSITY_STORAGE_KEY)
    if (sd === 'sparse' || sd === 'balanced' || sd === 'rich') sceneDensity = sd
    const weRaw = localStorage.getItem(WINTER_ELEMENTS_STORAGE_KEY)
    if (weRaw) {
      const parsed = JSON.parse(weRaw) as Partial<WinterSceneElements>
      if (parsed && typeof parsed === 'object') {
        winterElements = {
          santa: parsed.santa ?? true,
          snowCrew: parsed.snowCrew ?? true,
          reindeer: parsed.reindeer ?? true,
          trees: parsed.trees ?? true,
          gifts: parsed.gifts ?? true,
        }
      }
    }
    const e = localStorage.getItem(ACTIVE_STORAGE_KEY)
    if (e === 'off' || e === 'christmas' || e === 'spring') {
      storedEdition = e
    }
    alreadyAutoActivated = localStorage.getItem(CLAIMED_AUTO_ACTIVATED_KEY) === '1'
  } catch {
    /* ignore */
  }

  let edition: SeasonalEditionId = 'off'
  let autoActivatedSeason: UnlockableSeasonId | null = null

  if (autoSwitch === 'auto') {
    const eventNow = getActiveEventSeason(now)
    edition = eventNow && owned[eventNow] ? eventNow : 'off'
  } else if (storedEdition !== null) {
    // Only allow restoring an owned edition (never allow unowned editions to activate)
    if (storedEdition === 'off' || owned[storedEdition]) {
      edition = storedEdition
    }
  } else if (!alreadyAutoActivated) {
    // First visit during an active holiday window: celebrate by auto-activating the newly unlocked season!
    const eventNow = getActiveEventSeason(now)
    if (eventNow && owned[eventNow]) {
      edition = eventNow
      autoActivatedSeason = eventNow
      try {
        localStorage.setItem(ACTIVE_STORAGE_KEY, eventNow)
        localStorage.setItem(CLAIMED_AUTO_ACTIVATED_KEY, '1')
      } catch {
        /* ignore */
      }
    }
  }

  return {
    edition,
    autoSwitch,
    density,
    speed,
    accumulation,
    sceneEnabled,
    sceneDensity,
    winterElements,
    autoActivatedSeason,
  }
}

export function persistSeasonalEdition(edition: SeasonalEditionId): void {
  try {
    localStorage.setItem(ACTIVE_STORAGE_KEY, edition)
    localStorage.setItem(CLAIMED_AUTO_ACTIVATED_KEY, '1')
  } catch {
    /* ignore */
  }
}

export function persistSeasonalAutoSwitch(mode: SeasonalAutoSwitchMode): void {
  try {
    localStorage.setItem(AUTO_SWITCH_STORAGE_KEY, mode)
  } catch {
    /* ignore */
  }
}

export function persistSeasonalDensity(density: number): void {
  try {
    localStorage.setItem(DENSITY_STORAGE_KEY, String(density))
  } catch {
    /* ignore */
  }
}

export function persistSeasonalSpeed(speed: number): void {
  try {
    localStorage.setItem(SPEED_STORAGE_KEY, String(speed))
  } catch {
    /* ignore */
  }
}

export function persistSeasonalAccumulation(accumulation: number): void {
  try {
    localStorage.setItem(ACCUMULATION_STORAGE_KEY, String(accumulation))
  } catch {
    /* ignore */
  }
}

export function persistSeasonalSceneEnabled(enabled: boolean): void {
  try {
    localStorage.setItem(SCENE_ENABLED_STORAGE_KEY, String(enabled))
  } catch {
    /* ignore */
  }
}

export function persistSeasonalSceneDensity(density: SeasonalSceneDensity): void {
  try {
    localStorage.setItem(SCENE_DENSITY_STORAGE_KEY, density)
  } catch {
    /* ignore */
  }
}

export function persistWinterElements(elements: WinterSceneElements): void {
  try {
    localStorage.setItem(WINTER_ELEMENTS_STORAGE_KEY, JSON.stringify(elements))
  } catch {
    /* ignore */
  }
}
