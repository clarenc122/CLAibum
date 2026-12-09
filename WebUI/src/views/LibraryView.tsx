import { HugeiconsIcon } from '@hugeicons/react'
import { Album02Icon, GridViewIcon, ListViewIcon, PlayIcon } from '@hugeicons/core-free-icons'
import { memo, useMemo, useState } from 'react'

import { AlbumArtwork } from '@/components/CoverFlow'
import { FeatureGuide } from '@/components/FeatureGuide'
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

type FilterKey = 'all' | AlbumCategory

type LibraryViewProps = {
  lang: AppLanguage
  albums: AlbumTrack[]
  totalCount: number
  activeIndex: number
  voiceFilter?: string
  onClearVoiceFilter?: () => void
  onSelectAlbum: (idx: number, autoPlay?: boolean) => void
  onImportMusic?: () => void
  onLoadDemo?: () => void
  onOpenGuide?: () => void
  accent: ThemeAccent
  showGrid: boolean
}

export const LibraryView = memo(function LibraryView({
  lang,
  albums,
  totalCount,
  activeIndex,
  voiceFilter = '',
  onClearVoiceFilter,
  onSelectAlbum,
  onImportMusic,
  onLoadDemo,
  onOpenGuide,
  accent,
  showGrid,
}: LibraryViewProps) {
  const filterOptions = [
    { value: 'all', label: t(lang, '全部专辑', 'All Albums') },
    { value: 'master', label: t(lang, '母带无损', 'Lossless') },
    { value: 'recent', label: t(lang, '最近收藏', 'Recent') },
    { value: 'hires', label: t(lang, '高解析', 'Hi-Res') },
  ] as const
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
          aria-label={t(lang, '资料库分类', 'Library Categories')}
          size="md"
          value={filter}
          onValueChange={setFilter}
          options={filterOptions}
        />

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
                <h2 className="text-[17px] font-bold tracking-tight">
                  {t(lang, '曲库概览 · 精选无损', 'Library · Lossless Collection')}
                </h2>
                <span
                  className={`inline-flex shrink-0 items-center whitespace-nowrap rounded-full border border-white/20 px-2.5 py-0.5 text-[11px] font-semibold tracking-wide shadow-sm ${accent.badgeBgClass}`}
                >
                  Hi-Res
                </span>
              </div>
              <p className="mt-0.5 text-[13px] opacity-65">
                {t(
                  lang,
                  `${totalCount} 首曲目 · 24-bit / 192 kHz 无损折射引擎就绪 · 当前显示 ${visibleAlbums.length} 项`,
                  `${totalCount} tracks · 24-bit / 192 kHz Spatial Engine ready · Showing ${visibleAlbums.length}`,
                )}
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
            {visibleAlbums.length > 0
              ? t(lang, '播放全部', 'Play All')
              : onLoadDemo
                ? t(lang, '体验演示专辑', 'Try Demo')
                : t(lang, '导入音乐', 'Import')}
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
                  {isActive ? t(lang, '播放中', 'Playing') : t(lang, '播放', 'Play')}
                </GlassButton>
              </div>
            </div>
          )
        })}
      </div>

      <FeatureGuide
        lang={lang}
        title={t(lang, '什么是「资料库」？', 'What is Library?')}
        summary={t(
          lang,
          '按音质分类、关键词筛选或列表模式浏览所有专辑，并支持导入本机无损音频。',
          'Filter tracks by audio quality, sort order, or layout, and import local lossless folders.',
        )}
        whatItIs={t(
          lang,
          '资料库汇总了当前激活歌单与本地曲库的全部专辑信息，可快速定位曲目、切换布局并直达无损播放。',
          'Library displays every album from your active playlist or local collection so you can browse, filter, and play any track directly.',
        )}
        steps={
          lang === 'en'
            ? [
                'Click top category tabs (All Albums, Lossless, Recent, Hi-Res) to filter tracks by tier.',
                'Use Import to pick local folders/audio files, or click Asc/Desc & Grid/List icons to switch views.',
                'Click any album card or its Play button to jump straight to that track.',
              ]
            : [
                '点击顶部分类标签（全部专辑 / 母带无损 / 最近收藏 / 高解析）按音质与时间筛选曲目。',
                '点击右上角「导入音乐」添加电脑本地音乐，或切换正序/倒序与卡片架/紧凑列表视图。',
                '直接点击专辑卡片或右侧「播放」按钮即可立即开始播放。',
              ]
        }
        tips={[
          t(lang, '支持语音关键词联动筛选', 'Syncs with Voice Filter'),
          t(lang, '支持 FLAC / ALAC / WAV / MP3', 'FLAC / ALAC / WAV / MP3'),
        ]}
        onOpenFullGuide={onOpenGuide}
      />
    </section>
  )
})
