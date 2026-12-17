import React, { useEffect, useState } from 'react'
import { GlassButton, GlassCard } from '@/components/liquid-glass'
import type { CinematicSceneId } from '@/lib/aiConductor'
import type { AmbientSoundId } from '@/lib/ambientMixer'

export type WeatherConditionId =
  | 'clear'
  | 'cloudy'
  | 'lightRain'
  | 'heavyRain'
  | 'thunderstorm'
  | 'fog'
  | 'sunrise'
  | 'sunset'
  | 'night'
  | 'aurora'

export interface MusicWeatherState {
  city: string
  condition: WeatherConditionId
  tempC: number | null
  isLive: boolean
  updatedAt: number | null
  statusNote: string
}

const PRESET_CITIES = [
  { name: 'Melbourne', lat: -37.8136, lon: 144.9631 },
  { name: 'Sydney', lat: -33.8688, lon: 151.2093 },
  { name: 'Shanghai', lat: 31.2304, lon: 121.4737 },
  { name: 'Beijing', lat: 39.9042, lon: 116.4074 },
  { name: 'Tokyo', lat: 35.6762, lon: 139.6503 },
  { name: 'London', lat: 51.5072, lon: -0.1276 },
]

export const WEATHER_CATALOG: Record<
  WeatherConditionId,
  { zh: string; en: string; tint: string; scene: CinematicSceneId; ambience: AmbientSoundId }
> = {
  clear: { zh: '晴天', en: 'Clear Sky', tint: '#38bdf8', scene: 'cloudSea', ambience: 'off' },
  cloudy: { zh: '阴天', en: 'Overcast', tint: '#94a3b8', scene: 'cloudSea', ambience: 'brown' },
  lightRain: { zh: '小雨', en: 'Light Rain', tint: '#60a5fa', scene: 'rainyWindow', ambience: 'rain' },
  heavyRain: { zh: '暴雨', en: 'Heavy Rain', tint: '#3b82f6', scene: 'emptyAirport', ambience: 'rain' },
  thunderstorm: { zh: '雷雨', en: 'Thunderstorm', tint: '#818cf8', scene: 'melbourneNight', ambience: 'rain' },
  fog: { zh: '大雾', en: 'Misty Fog', tint: '#cbd5e1', scene: 'dreamForest', ambience: 'brown' },
  sunrise: { zh: '日出', en: 'Sunrise', tint: '#fb923c', scene: 'cloudSea', ambience: 'off' },
  sunset: { zh: '日落', en: 'Sunset', tint: '#f472b6', scene: 'cloudSea', ambience: 'ocean' },
  night: { zh: '深夜', en: 'Late Night', tint: '#6366f1', scene: 'melbourneNight', ambience: 'off' },
  aurora: { zh: '极光主题', en: 'Aurora Night', tint: '#34d399', scene: 'aurora', ambience: 'brown' },
}

function localTimeFallbackCondition(): WeatherConditionId {
  const hr = new Date().getHours()
  if (hr >= 5 && hr < 8) return 'sunrise'
  if (hr >= 8 && hr < 17) return 'clear'
  if (hr >= 17 && hr < 20) return 'sunset'
  return 'night'
}

function mapWmoCode(code: number, isDay: number): WeatherConditionId {
  if (code >= 95) return 'thunderstorm'
  if (code >= 63 && code <= 67) return 'heavyRain'
  if ((code >= 51 && code <= 62) || (code >= 80 && code <= 82)) return 'lightRain'
  if (code === 45 || code === 48) return 'fog'
  if (code >= 2 && code <= 3) return 'cloudy'
  if (!isDay) return 'night'
  return 'clear'
}

export interface MusicWeatherModalProps {
  open: boolean
  onClose: () => void
  darkMode: boolean
  lang: 'zh' | 'en'
  accentHex: string
  weather: MusicWeatherState
  onUpdateWeather: (next: MusicWeatherState) => void
  onApplyEnvironment: (scene: CinematicSceneId, ambience: AmbientSoundId) => void
}

export const MusicWeatherModal: React.FC<MusicWeatherModalProps> = ({
  open,
  onClose,
  darkMode,
  lang,
  accentHex,
  weather,
  onUpdateWeather,
  onApplyEnvironment,
}) => {
  const [cityInput, setCityInput] = useState(weather.city)
  const [loading, setLoading] = useState(false)

  const fetchRealWeather = async (cityName: string, coords?: { lat: number; lon: number }) => {
    setLoading(true)
    try {
      let lat = coords?.lat
      let lon = coords?.lon
      let resolvedName = cityName
      if (lat === undefined || lon === undefined) {
        const geoRes = await fetch(
          `https://geocoding-api.open-meteo.com/v1/search?name=${encodeURIComponent(cityName)}&count=1&format=json`,
        )
        if (!geoRes.ok) throw new Error('Geo unavailable')
        const geo = (await geoRes.json()) as { results?: { name: string; latitude: number; longitude: number }[] }
        const first = geo.results?.[0]
        if (!first) throw new Error('City not found')
        lat = first.latitude
        lon = first.longitude
        resolvedName = first.name
      }

      const wxRes = await fetch(
        `https://api.open-meteo.com/v1/forecast?latitude=${lat}&longitude=${lon}&current=temperature_2m,weather_code,is_day`,
      )
      if (!wxRes.ok) throw new Error('Weather API unavailable')
      const wx = (await wxRes.json()) as {
        current?: { temperature_2m?: number; weather_code?: number; is_day?: number }
      }
      const cur = wx.current
      if (!cur || typeof cur.weather_code !== 'number') throw new Error('Empty payload')
      const cond = mapWmoCode(cur.weather_code, cur.is_day ?? 1)
      onUpdateWeather({
        city: resolvedName,
        condition: cond,
        tempC: typeof cur.temperature_2m === 'number' ? Math.round(cur.temperature_2m * 10) / 10 : null,
        isLive: true,
        updatedAt: Date.now(),
        statusNote: lang === 'en' ? 'Live Open-Meteo Telemetry' : '已同步真实天气服务 (Open-Meteo)',
      })
    } catch {
      // Strictly honest fallback: never fabricate live temperature or live weather
      const fallback = localTimeFallbackCondition()
      onUpdateWeather({
        city: cityName,
        condition: fallback,
        tempC: null,
        isLive: false,
        updatedAt: Date.now(),
        statusNote:
          lang === 'en'
            ? 'Weather service unavailable — using local time scene (not live data)'
            : '天气服务暂不可用 — 已降级为本地时间场景（未伪造实时天气）',
      })
    } finally {
      setLoading(false)
    }
  }

  useEffect(() => {
    if (open && !weather.updatedAt) {
      const preset = PRESET_CITIES.find((c) => c.name.toLowerCase() === weather.city.toLowerCase())
      void fetchRealWeather(weather.city, preset)
    }
  }, [open])

  if (!open) return null

  const meta = WEATHER_CATALOG[weather.condition]

  return (
    <div
      className="fixed inset-0 z-[90] flex items-center justify-center bg-black/55 p-4 backdrop-blur-md"
      onClick={onClose}
    >
      <div className="w-full max-w-[660px]" onClick={(e) => e.stopPropagation()}>
        <GlassCard
          blur={24}
          tint={darkMode ? 0.68 : 0.92}
          className={`!rounded-[28px] p-5 shadow-[0_28px_80px_rgba(0,0,0,0.55)] ${
            darkMode ? 'text-white' : 'text-neutral-950'
          }`}
        >
          <div className="flex items-start justify-between gap-3">
            <div>
              <h3 className="text-[17px] font-bold tracking-tight">
                {lang === 'en' ? 'Music Weather' : '音乐天气 · Music Weather'}
              </h3>
              <p className="mt-0.5 text-[12px] opacity-65">
                {weather.statusNote || (lang === 'en' ? 'Real city weather or manual atmospheric mode' : '根据真实城市天气或手动场景联动环境光、伴音与展厅')}
              </p>
            </div>
            <button
              type="button"
              onClick={onClose}
              className="cursor-pointer rounded-full px-3 py-1 text-[12px] font-medium opacity-70 transition hover:bg-current/10 hover:opacity-100"
            >
              {lang === 'en' ? 'Close' : '关闭'}
            </button>
          </div>

          {/* Current Weather Hero Card */}
          <div
            className="mt-3.5 flex flex-wrap items-center justify-between gap-3 rounded-2xl border border-current/12 p-4"
            style={{
              background: `linear-gradient(135deg, ${meta.tint}26 0%, transparent 100%)`,
            }}
          >
            <div>
              <div className="flex items-center gap-2">
                <span className="text-[20px] font-bold">{weather.city}</span>
                <span className="rounded-full border border-current/15 px-2.5 py-0.5 text-[11px] font-semibold">
                  {lang === 'en' ? meta.en : meta.zh}
                </span>
                {weather.isLive ? (
                  <span className="rounded-full bg-emerald-500/20 px-2 py-0.5 text-[10px] font-bold text-emerald-600 dark:text-emerald-300">
                    LIVE
                  </span>
                ) : (
                  <span className="rounded-full bg-amber-500/20 px-2 py-0.5 text-[10px] font-bold text-amber-600 dark:text-amber-300">
                    {lang === 'en' ? 'LOCAL / MANUAL' : '本地 / 手动'}
                  </span>
                )}
              </div>
              <div className="mt-1 text-[12px] opacity-70">
                {weather.tempC !== null
                  ? `${weather.tempC}°C`
                  : lang === 'en'
                    ? 'Temperature unavailable offline'
                    : '温度暂不可用（离线或手动模式）'}
              </div>
            </div>
            <GlassButton
              size="sm"
              material="tinted"
              className="!text-white"
              style={{ backgroundColor: accentHex }}
              onClick={() => {
                onApplyEnvironment(meta.scene, meta.ambience)
                onClose()
              }}
            >
              {lang === 'en' ? 'Launch Matched Scene & Ambience' : '联动进入对应沉浸场景与环境音'}
            </GlassButton>
          </div>

          {/* Manual City Selector (Privacy-first: zero automatic GPS) */}
          <div className="mt-3.5 space-y-2">
            <div className="flex gap-2">
              <input
                type="text"
                value={cityInput}
                onChange={(e) => setCityInput(e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === 'Enter' && cityInput.trim()) void fetchRealWeather(cityInput.trim())
                }}
                placeholder={lang === 'en' ? 'Enter city (e.g. Melbourne)…' : '输入城市名（如 Melbourne / Shanghai）…'}
                className={`min-w-0 flex-1 rounded-xl border px-3 py-1.5 text-[12.5px] outline-none ${
                  darkMode
                    ? 'border-white/15 bg-black/25 text-white placeholder:text-white/35'
                    : 'border-slate-900/15 bg-white text-slate-900 placeholder:text-slate-400'
                }`}
              />
              <GlassButton
                size="sm"
                material="clear"
                disabled={loading}
                onClick={() => {
                  if (cityInput.trim()) void fetchRealWeather(cityInput.trim())
                }}
              >
                {loading ? (lang === 'en' ? 'Syncing…' : '获取中…') : lang === 'en' ? 'Fetch Live Weather' : '获取实时天气'}
              </GlassButton>
            </div>
            <div className="flex flex-wrap gap-1.5">
              {PRESET_CITIES.map((c) => (
                <button
                  key={c.name}
                  type="button"
                  onClick={() => {
                    setCityInput(c.name)
                    void fetchRealWeather(c.name, c)
                  }}
                  className={`cursor-pointer rounded-full border px-2.5 py-1 text-[11px] font-medium transition ${
                    weather.city.toLowerCase() === c.name.toLowerCase()
                      ? 'border-cyan-400/60 bg-cyan-500/20 text-cyan-700 dark:text-cyan-200'
                      : 'border-current/12 opacity-70 hover:opacity-100'
                  }`}
                >
                  {c.name}
                </button>
              ))}
            </div>
          </div>

          {/* Manual Weather Atmosphere Override */}
          <div className="mt-3.5">
            <div className="mb-1.5 text-[11px] font-semibold opacity-65">
              {lang === 'en' ? 'Manual Atmosphere Override' : '手动切换氛围天气'}
            </div>
            <div className="grid grid-cols-5 gap-1.5">
              {(Object.keys(WEATHER_CATALOG) as WeatherConditionId[]).map((cid) => {
                const item = WEATHER_CATALOG[cid]
                const sel = weather.condition === cid
                return (
                  <button
                    key={cid}
                    type="button"
                    onClick={() =>
                      onUpdateWeather({
                        ...weather,
                        condition: cid,
                        isLive: false,
                        statusNote: lang === 'en' ? 'Manual weather scene selected' : '已手动切换天气氛围',
                      })
                    }
                    className={`cursor-pointer rounded-xl border px-2 py-1.5 text-[11px] font-semibold transition ${
                      sel
                        ? 'border-cyan-400/65 bg-cyan-500/20 text-cyan-700 dark:text-cyan-200'
                        : 'border-current/12 opacity-75 hover:opacity-100'
                    }`}
                  >
                    {lang === 'en' ? item.en : item.zh}
                  </button>
                )
              })}
            </div>
          </div>
        </GlassCard>
      </div>
    </div>
  )
}
