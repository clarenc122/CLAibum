import { HugeiconsIcon } from '@hugeicons/react'
import { Album02Icon, GridViewIcon, ListViewIcon, PlayIcon } from '@hugeicons/core-free-icons'
import { memo, useMemo, useState } from 'react'

import { AlbumArtwork } from '@/components/CoverFlow'
import { RefractionGrid } from '@/components/RefractionGrid'
import {
  GlassButton,
  GlassButtonGroup,
  GlassButtonGroupItem,
  GlassCard,
  GlassTabs,
} from '@/components/liquid-glass'
import type { AlbumCategory, AlbumTrack, ThemeAccent } from '@/data/albums'
import { t, type AppLanguage } from '@/lib/i18n'

type FilterKey = 'all' | AlbumCategory | 'duplicates' | 'missingArt'

type LibraryViewProps = {
  lang: AppLanguage
  darkMode: boolean
  albums: AlbumTrack[]
  totalCount: number
  activeIndex: number
  voiceFilter?: string
  initialSmartFilter?: FilterKey
  onClearVoiceFilter?: () => void
  onSelectAlbum: (idx: number, autoPlay?: boolean) => void
  onImportMusic?: () => void
  onLoadDemo?: () => void
  onOpenGuide?: () => void
  accent: ThemeAccent
  showGrid: boolean
  ultraMode?: boolean
}

export const LibraryView = memo(function LibraryView({
  lang,
  darkMode,
  albums,
  totalCount,
  activeIndex,
  voiceFilter = '',
  initialSmartFilter,
  onClearVoiceFilter,
  onSelectAlbum,
  onImportMusic,
  onLoadDemo,
  onOpenGuide: _onOpenGuide,
  accent,
  showGrid,
  ultraMode = false,
}: LibraryViewProps) {
  const duplicateIds = useMemo(() => {
    const buckets = new Map<string, string[]>()
    for (const item of albums) {
      const sig = `${item.title.trim().toLowerCase()}|${item.artist.trim().toLowerCase()}`
      const arr = buckets.get(sig)
      if (arr) arr.push(item.id)
      else buckets.set(sig, [item.id])
    }
    const dupSet = new Set<string>()
    for (const ids of buckets.values()) {
      if (ids.length > 1) ids.forEach((id) => dupSet.add(id))
    }
    return dupSet
  }, [albums])

  const missingArtCount = useMemo(
    () => albums.filter((item) => !item.artworkUrl || item.artworkUrl.trim() === '').length,
    [albums],
  )

  const filterOptions = [
    { value: 'all', label: t(lang, '全部专辑', 'All') },
    { value: 'master', label: t(lang, '母带无损', 'Lossless') },
    { value: 'hires', label: t(lang, '高解析', 'Hi-Res') },
    { value: 'duplicates', label: `${t(lang, '重复检测', 'Duplicates')} (${duplicateIds.size})` },
    { value: 'missingArt', label: `${t(lang, '缺失封面', 'No Art')} (${missingArtCount})` },
  ] as const
  const [filter, setFilter] = useState<FilterKey>(initialSmartFilter ?? 'all')
  const [sortAsc, setSortAsc] = useState(true)
  const [compactList, setCompactList] = useState(false)

  useMemo(() => {
    if (initialSmartFilter) setFilter(initialSmartFilter)
  }, [initialSmartFilter])

  const visibleAlbums = useMemo(() => {
    const q = voiceFilter.trim().toLowerCase()
    const base = albums.filter((item) => {
      if (filter === 'duplicates') {
        if (!duplicateIds.has(item.id)) return false
      } else if (filter === 'missingArt') {
        if (item.artworkUrl && item.artworkUrl.trim() !== '') return false
      } else if (filter !== 'all' && !item.categories.includes(filter)) {
        return false
      }
      if (q) {
        const hay = `${item.title} ${item.artist} ${item.album}`.toLowerCase()
        return hay.includes(q)
      }
      return true
    })
    return sortAsc ? base : [...base].reverse()
  }, [albums, filter, sortAsc, voiceFilter, duplicateIds])

  const handleExportPlaylist = () => {
    const payload = {
      exportedAt: new Date().toISOString(),
      app: 'CLAibum ULTRA 2.0',
      count: visibleAlbums.length,
      tracks: visibleAlbums.map((a) => ({
        title: a.title,
        artist: a.artist,
        album: a.album,
        year: a.year,
        format: a.format,
        durationSec: a.durationSec,
      })),
    }
    const blob = new Blob([JSON.stringify(payload, null, 2)], { type: 'application/json' })
    const url = URL.createObjectURL(blob)
    const a = document.createElement('a')
    a.href = url
    a.download = `claibum-library-${new Date().toISOString().slice(0, 10)}.json`
    a.click()
    URL.revokeObjectURL(url)
  }

  const getIndex = (album: AlbumTrack) => albums.findIndex((a) => a.id === album.id)

  return (
    <section className="relative flex min-h-0 flex-col gap-5 overflow-auto px-8 pt-2 pb-6">
      {showGrid && <RefractionGrid className="absolute top-0 left-1/2 -z-10 -translate-x-1/2" />}

      {/* Filter & Sort Control Row */}
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div data-tour="tour-lib-filters">
          <GlassTabs<FilterKey>
            aria-label={t(lang, '资料库分类', 'Library Categories')}
            size="md"
            value={filter}
            onValueChange={setFilter}
            options={filterOptions}
          />
        </div>

        <div data-tour="tour-lib-actions">
          <GlassButtonGroup size="md" material="clear" aria-label={t(lang, '资料库排序与布局', 'Sort and Layout')}>
            {voiceFilter.trim() && onClearVoiceFilter && (
              <GlassButtonGroupItem aria-label={t(lang, '清除语音筛选', 'Clear Voice Filter')} onClick={onClearVoiceFilter}>
                <span>{t(lang, '清除筛选', 'Clear')}: {voiceFilter.trim().slice(0, 10)}</span>
              </GlassButtonGroupItem>
            )}
            {onImportMusic && (
              <GlassButtonGroupItem aria-label={t(lang, '导入本地音乐', 'Import Local Music')} onClick={onImportMusic}>
                <span>{t(lang, '导入音乐', 'Import')}</span>
              </GlassButtonGroupItem>
            )}
            <GlassButtonGroupItem aria-label={t(lang, '导出歌单备份', 'Export JSON')} onClick={handleExportPlaylist}>
              <span>{t(lang, '导出', 'Export')}</span>
            </GlassButtonGroupItem>
            {albums.length === 0 && onLoadDemo && (
              <GlassButtonGroupItem aria-label={t(lang, '加载内置演示专辑', 'Load Demo Tracks')} onClick={onLoadDemo}>
                <span>{t(lang, '演示专辑', 'Demo')}</span>
              </GlassButtonGroupItem>
            )}
            <GlassButtonGroupItem
              aria-label={t(lang, '切换正序或倒序', 'Toggle Sort Order')}
              onClick={() => setSortAsc((v) => !v)}
            >
              <span>{sortAsc ? t(lang, '序号正序', 'Asc') : t(lang, '序号倒序', 'Desc')}</span>
            </GlassButtonGroupItem>
            <GlassButtonGroupItem
              aria-label={compactList ? t(lang, '切换为卡片架视图', 'Grid View') : t(lang, '切换为紧凑列表', 'List View')}
              className="px-0"
              onClick={() => setCompactList((v) => !v)}
            >
              <HugeiconsIcon icon={compactList ? GridViewIcon : ListViewIcon} />
            </GlassButtonGroupItem>
          </GlassButtonGroup>
        </div>
      </div>

      {/* Flagship Hero Summary Card */}
      <div className="relative isolate flex flex-wrap items-center justify-between gap-4 rounded-[32px] p-1">
        <div
          aria-hidden
          className="pointer-events-none absolute inset-0 -z-10 rounded-[32px]"
          style={{
            background: `radial-gradient(ellipse at 20% 35%, ${accent.primaryAura}, transparent 58%), radial-gradient(ellipse at 84% 58%, ${accent.secondaryAura}, transparent 60%)`,
          }}
        />
        <GlassCard
          className={`flex w-full items-center justify-between gap-6 border px-6 py-4 ${
            darkMode
              ? 'border-white/15 shadow-[0_18px_46px_rgba(0,0,0,0.32)]'
              : 'border-slate-900/10 shadow-[0_12px_32px_rgba(15,23,42,0.09)]'
          }`}
        >
          <div className="flex items-center gap-4">
            <div
              className={`flex size-12 shrink-0 items-center justify-center rounded-[16px] border shadow-inner ${
                darkMode ? 'border-white/18 text-white' : 'border-slate-900/10 text-neutral-900'
              }`}
              style={{ background: `linear-gradient(145deg, ${accent.hex}${darkMode ? '44' : '28'}, ${accent.hex}${darkMode ? '16' : '0e'})` }}
            >
              <HugeiconsIcon icon={Album02Icon} className="size-6" />
            </div>
            <div>
              <div className="flex items-center gap-2.5">
                <h2 className="text-[17px] font-bold tracking-tight">
                  {t(lang, '曲库概览 · 精选无损', 'Library · Lossless Collection')}
                </h2>
                <span
                  className={`inline-flex shrink-0 items-center whitespace-nowrap rounded-full border border-white/20 px-2.5 py-0.5 text-[11px] font-semibold tracking-wide shadow-sm ${accent.badgeBgClass}`}
                >
                  Hi-Res
                </span>
              </div>
              <p className={`mt-0.5 text-[12.5px] ${darkMode ? 'opacity-65' : 'text-neutral-700'}`}>
                {t(
                  lang,
                  `${totalCount} 首曲目 · 24-bit / 192 kHz 无损折射引擎就绪 · 当前显示 ${visibleAlbums.length} 项`,
                  `${totalCount} tracks · 24-bit / 192 kHz Spatial Engine ready · Showing ${visibleAlbums.length}`,
                )}
              </p>
            </div>
          </div>

          <div data-tour="tour-lib-playall">
            <GlassButton
              size="md"
              material="tinted"
              className={accent.buttonBgClass}
              icon={<HugeiconsIcon icon={PlayIcon} />}
              iconPosition="start"
              onClick={() => {
                const first = visibleAlbums[0]
                if (first) {
                  onSelectAlbum(getIndex(first), true)
                } else if (onLoadDemo) {
                  onLoadDemo()
                } else if (onImportMusic) {
                  onImportMusic()
                }
              }}
            >
              {visibleAlbums.length > 0
                ? t(lang, '播放全部', 'Play All')
                : onLoadDemo
                  ? t(lang, '体验演示专辑', 'Try Demo')
                  : t(lang, '导入音乐', 'Import')}
            </GlassButton>
          </div>
        </GlassCard>
      </div>

      {/* Elevated Album Shelf / Tracklist */}
      <div
        className={
          compactList
            ? 'flex flex-col gap-2.5'
            : 'grid grid-cols-1 gap-4 md:grid-cols-2 lg:grid-cols-3'
        }
      >
        {visibleAlbums.map((item) => {
          const idx = getIndex(item)
          const isActive = idx === activeIndex
          return (
            <div
              key={item.id}
              onClick={() => onSelectAlbum(idx, true)}
              style={
                isActive
                  ? {
                      borderColor: `${accent.hex}${darkMode ? '66' : '88'}`,
                      boxShadow: darkMode
                        ? `0 16px 38px rgba(0,0,0,0.36), 0 0 24px ${accent.hex}24, inset 0 1px 0 rgba(255,255,255,0.18)`
                        : `0 12px 28px rgba(15,23,42,0.10), 0 0 20px ${accent.hex}1f, inset 0 1px 0 rgba(255,255,255,0.92)`,
                    }
                  : undefined
              }
              className={`group relative flex cursor-pointer items-center justify-between gap-4 overflow-hidden rounded-[24px] border p-3 backdrop-blur-xl transition-all duration-200 hover:-translate-y-0.5 ${
                isActive && ultraMode ? 'ultra-prism-ring' : ''
              } ${
                isActive
                  ? darkMode
                    ? ultraMode ? 'bg-slate-900/45' : 'bg-white/[0.11]'
                    : 'bg-white/92 text-neutral-950'
                  : darkMode
                    ? ultraMode
                      ? 'border-cyan-200/16 bg-slate-950/38 hover:border-cyan-200/32 hover:bg-slate-900/48'
                      : 'border-white/[0.09] bg-white/[0.04] hover:border-white/[0.18] hover:bg-white/[0.075]'
                    : ultraMode
                      ? 'border-indigo-400/20 bg-white/68 text-neutral-950 shadow-[0_8px_24px_rgba(30,58,138,0.08)] hover:border-cyan-500/35 hover:bg-white/86'
                      : 'border-slate-900/10 bg-white/80 text-neutral-950 shadow-[0_6px_20px_rgba(15,23,42,0.06)] hover:border-slate-900/20 hover:bg-white/92'
              }`}
            >
              <div
                aria-hidden
                className={`pointer-events-none absolute -right-5 -bottom-5 size-28 rounded-full transition-opacity duration-300 ${
                  darkMode ? 'opacity-45 group-hover:opacity-75' : 'opacity-28 group-hover:opacity-45'
                }`}
                style={{
                  background: `radial-gradient(circle, ${item.glowRgba} 0%, transparent 72%)`,
                }}
              />
              <div className="relative z-10 flex min-w-0 items-center gap-3.5">
                <div
                  className={`relative size-15 shrink-0 overflow-hidden rounded-[14px] border shadow-md transition-transform duration-300 group-hover:scale-[1.04] ${
                    darkMode ? 'border-white/20' : 'border-slate-900/10'
                  }`}
                >
                  <AlbumArtwork kind={item.artworkKind} title={item.title} artworkUrl={item.artworkUrl} />
                  {isActive && (
                    <div className="absolute inset-0 flex items-center justify-center bg-black/35 backdrop-blur-[1px]">
                      <span className="flex h-3.5 items-end gap-[2.5px]">
                        <span className="eq-bar-1 h-full w-[2.5px] rounded-full bg-white" />
                        <span className="eq-bar-2 h-full w-[2.5px] rounded-full bg-white" />
                        <span className="eq-bar-3 h-full w-[2.5px] rounded-full bg-white" />
                      </span>
                    </div>
                  )}
                </div>
                <div className="min-w-0">
                  <p className="truncate text-[14px] font-semibold leading-snug">{item.title}</p>
                  <p className={`mt-0.5 truncate text-[12px] ${darkMode ? 'opacity-65' : 'text-neutral-700'}`}>
                    {item.artist} · {item.album}
                  </p>
                  <p className={`mt-1 text-[11px] tabular-nums ${darkMode ? 'opacity-48' : 'text-neutral-600'}`}>
                    {item.format} · {item.durationLabel}
                  </p>
                </div>
              </div>

              <div className="relative z-10 shrink-0" onClick={(e) => e.stopPropagation()}>
                <GlassButton
                  size="sm"
                  material={isActive ? 'tinted' : 'clear'}
                  className={isActive ? accent.buttonBgClass : ''}
                  icon={<HugeiconsIcon icon={PlayIcon} />}
                  iconPosition="start"
                  onClick={() => onSelectAlbum(idx, true)}
                >
                  {isActive ? t(lang, '播放中', 'Playing') : t(lang, '播放', 'Play')}
                </GlassButton>
              </div>
            </div>
          )
        })}
      </div>
    </section>
  )
})
