import { HugeiconsIcon } from '@hugeicons/react'
import { Album02Icon, GridViewIcon, ListViewIcon, PlayIcon } from '@hugeicons/core-free-icons'
import { memo, useMemo, useState } from 'react'

import { AlbumArtwork } from '@/components/CoverFlow'
import { RefractionGrid } from '@/components/RefractionGrid'
import {
  GlassBadge,
  GlassButton,
  GlassButtonGroup,
  GlassButtonGroupItem,
  GlassCard,
  GlassTabs,
} from '@/components/liquid-glass'
import type { AlbumCategory, AlbumTrack, ThemeAccent } from '@/data/albums'

type FilterKey = 'all' | AlbumCategory

const FILTER_OPTIONS = [
  { value: 'all', label: '全部专辑' },
  { value: 'master', label: '母带无损' },
  { value: 'recent', label: '最近收藏' },
  { value: 'hires', label: '高解析' },
] as const

type LibraryViewProps = {
  albums: AlbumTrack[]
  totalCount: number
  activeIndex: number
  voiceFilter?: string
  onClearVoiceFilter?: () => void
  onSelectAlbum: (idx: number, autoPlay?: boolean) => void
  onImportMusic?: () => void
  onLoadDemo?: () => void
  accent: ThemeAccent
  showGrid: boolean
}

export const LibraryView = memo(function LibraryView({
  albums,
  totalCount,
  activeIndex,
  voiceFilter = '',
  onClearVoiceFilter,
  onSelectAlbum,
  onImportMusic,
  onLoadDemo,
  accent,
  showGrid,
}: LibraryViewProps) {
  const [filter, setFilter] = useState<FilterKey>('all')
  const [sortAsc, setSortAsc] = useState(true)
  const [compactList, setCompactList] = useState(false)

  const visibleAlbums = useMemo(() => {
    const q = voiceFilter.trim().toLowerCase()
    const base = albums.filter((item) => {
      if (filter !== 'all' && !item.categories.includes(filter)) return false
      if (q) {
        const hay = `${item.title} ${item.artist} ${item.album}`.toLowerCase()
        return hay.includes(q)
      }
      return true
    })
    return sortAsc ? base : [...base].reverse()
  }, [albums, filter, sortAsc, voiceFilter])

  const getIndex = (album: AlbumTrack) => albums.findIndex((a) => a.id === album.id)

  return (
    <section className="relative flex min-h-0 flex-col gap-5 overflow-auto px-8 pt-2 pb-6">
      {showGrid && <RefractionGrid className="absolute top-0 left-1/2 -z-10 -translate-x-1/2" />}

      {/* 40px Filter & Sort Control Row */}
      <div className="flex flex-wrap items-center justify-between gap-3">
        <GlassTabs<FilterKey>
          aria-label="资料库分类"
          size="md"
          value={filter}
          onValueChange={setFilter}
          options={FILTER_OPTIONS}
        />

        <GlassButtonGroup size="md" material="clear" aria-label="资料库排序与布局">
          {voiceFilter.trim() && onClearVoiceFilter && (
            <GlassButtonGroupItem aria-label="清除语音筛选" onClick={onClearVoiceFilter}>
              <span>清除筛选: {voiceFilter.trim().slice(0, 10)}</span>
            </GlassButtonGroupItem>
          )}
          {onImportMusic && (
            <GlassButtonGroupItem aria-label="导入本地音乐" onClick={onImportMusic}>
              <span>导入音乐</span>
            </GlassButtonGroupItem>
          )}
          {albums.length === 0 && onLoadDemo && (
            <GlassButtonGroupItem aria-label="加载内置演示专辑" onClick={onLoadDemo}>
              <span>演示专辑</span>
            </GlassButtonGroupItem>
          )}
          <GlassButtonGroupItem
            aria-label="切换正序或倒序"
            onClick={() => setSortAsc((v) => !v)}
          >
            <span>{sortAsc ? '序号正序' : '序号倒序'}</span>
          </GlassButtonGroupItem>
          <GlassButtonGroupItem
            aria-label={compactList ? '切换为卡片架视图' : '切换为紧凑列表'}
            className="px-0"
            onClick={() => setCompactList((v) => !v)}
          >
            <HugeiconsIcon icon={compactList ? GridViewIcon : ListViewIcon} />
          </GlassButtonGroupItem>
        </GlassButtonGroup>
      </div>

      {/* Concentric outer wrapper (32px = 28px card + 4px padding) */}
      <div className="relative isolate flex flex-wrap items-center justify-between gap-4 rounded-[32px] p-1">
        <div
          aria-hidden
          className="pointer-events-none absolute inset-0 -z-10 rounded-[32px]"
          style={{
            background: `radial-gradient(ellipse at 22% 40%, ${accent.primaryAura}, transparent 58%), radial-gradient(ellipse at 82% 55%, ${accent.secondaryAura}, transparent 60%)`,
          }}
        />
        <GlassCard className="flex w-full items-center justify-between gap-6 px-6 py-4">
          <div className="flex items-center gap-4">
            <div className="flex size-12 shrink-0 items-center justify-center rounded-[16px] bg-current/10">
              <HugeiconsIcon icon={Album02Icon} className="size-6" />
            </div>
            <div>
              <div className="flex items-center gap-2.5">
                <h2 className="text-[17px] font-bold tracking-tight">曲库概览 · 精选无损</h2>
                <GlassBadge className={accent.badgeBgClass}>Hi-Res</GlassBadge>
              </div>
              <p className="mt-0.5 text-[13px] opacity-65">
                {totalCount} 首曲目 · 24-bit / 192 kHz 无损折射引擎就绪 · 当前显示 {visibleAlbums.length} 项
              </p>
            </div>
          </div>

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
            {visibleAlbums.length > 0 ? '播放全部' : onLoadDemo ? '体验演示专辑' : '导入音乐'}
          </GlassButton>
        </GlassCard>
      </div>

      {/* Scrollable Album Shelf / Tracklist with concentric radii (26px outer = 14px inner + 12px padding) */}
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
              className={`relative flex items-center justify-between gap-4 rounded-[26px] border p-3 transition-all ${
                isActive
                  ? 'border-white/25 bg-white/10 shadow-[0_14px_34px_rgba(0,0,0,0.35)]'
                  : 'border-white/10 bg-white/[0.04] hover:border-white/20 hover:bg-white/[0.07]'
              }`}
            >
              <div
                aria-hidden
                className="pointer-events-none absolute -right-4 -bottom-4 size-28 rounded-full opacity-55"
                style={{
                  background: `radial-gradient(circle, ${item.glowRgba} 0%, transparent 72%)`,
                }}
              />
              <div className="relative z-10 flex min-w-0 items-center gap-3.5">
                <div className="size-16 shrink-0 overflow-hidden rounded-[14px] border border-white/20">
                  <AlbumArtwork kind={item.artworkKind} title={item.title} artworkUrl={item.artworkUrl} />
                </div>
                <div className="min-w-0">
                  <p className="truncate text-[14px] font-semibold">{item.title}</p>
                  <p className="mt-0.5 truncate text-[12px] opacity-65">
                    {item.artist} · {item.album}
                  </p>
                  <p className="mt-1 text-[11px] opacity-50 tabular-nums">
                    {item.format} · {item.durationLabel}
                  </p>
                </div>
              </div>

              <div className="relative z-10 shrink-0">
                <GlassButton
                  size="sm"
                  material={isActive ? 'tinted' : 'clear'}
                  className={isActive ? accent.buttonBgClass : ''}
                  icon={<HugeiconsIcon icon={PlayIcon} />}
                  iconPosition="start"
                  onClick={() => onSelectAlbum(idx, true)}
                >
                  {isActive ? '播放中' : '播放'}
                </GlassButton>
              </div>
            </div>
          )
        })}
      </div>
    </section>
  )
})
