import React, { useMemo, useState } from 'react'
import { GlassButton, GlassCard, GlassTabs } from '@/components/liquid-glass'
import type { AlbumTrack } from '@/data/albums'

export interface PlayLogEntry {
  id: string
  trackId: string
  title: string
  artist: string
  album: string
  artworkUrl?: string
  playedAt: number
}

export interface MusicMemoryEntry {
  id: string
  trackId: string
  title: string
  artist: string
  artworkUrl?: string
  note: string
  photoDataUrl?: string
  createdAt: number
}

export interface TimeCapsuleEntry {
  id: string
  trackId: string
  title: string
  artist: string
  artworkUrl?: string
  message: string
  createdAt: number
  unlockAt: number
}

export const PLAY_LOG_STORAGE_KEY = 'crystal.playHistoryLog.v1'
const MEMORIES_STORAGE_KEY = 'crystal.musicMemories.v1'
const CAPSULES_STORAGE_KEY = 'crystal.timeCapsules.v1'

export function appendPlayLog(track: AlbumTrack): void {
  try {
    const raw = localStorage.getItem(PLAY_LOG_STORAGE_KEY)
    const list: PlayLogEntry[] = raw ? JSON.parse(raw) : []
    const last = list[0]
    if (last && last.trackId === track.id && Date.now() - last.playedAt < 25000) return
    const next: PlayLogEntry[] = [
      {
        id: `${Date.now()}_${Math.random().toString(36).slice(2, 6)}`,
        trackId: track.id,
        title: track.title,
        artist: track.artist,
        album: track.album,
        artworkUrl: track.artworkUrl,
        playedAt: Date.now(),
      },
      ...list,
    ].slice(0, 600)
    localStorage.setItem(PLAY_LOG_STORAGE_KEY, JSON.stringify(next))
  } catch {
    // ignore storage quota
  }
}

export interface MusicTimeMachineModalProps {
  open: boolean
  onClose: () => void
  darkMode: boolean
  lang: 'zh' | 'en'
  accentHex: string
  currentAlbum: AlbumTrack
  onPlayTrackId: (trackId: string) => void
}

type MachineTab = 'timeline' | 'memories' | 'capsules'
type RangeFilter = 'today' | 'yesterday' | 'week' | 'month' | 'all'

export const MusicTimeMachineModal: React.FC<MusicTimeMachineModalProps> = ({
  open,
  onClose,
  darkMode,
  lang,
  accentHex,
  currentAlbum,
  onPlayTrackId,
}) => {
  const [tab, setTab] = useState<MachineTab>('timeline')
  const [range, setRange] = useState<RangeFilter>('all')

  const playLog = useMemo<PlayLogEntry[]>(() => {
    if (!open) return []
    try {
      const raw = localStorage.getItem(PLAY_LOG_STORAGE_KEY)
      return raw ? (JSON.parse(raw) as PlayLogEntry[]) : []
    } catch {
      return []
    }
  }, [open])

  const [memories, setMemories] = useState<MusicMemoryEntry[]>(() => {
    try {
      const raw = localStorage.getItem(MEMORIES_STORAGE_KEY)
      return raw ? (JSON.parse(raw) as MusicMemoryEntry[]) : []
    } catch {
      return []
    }
  })
  const [memoryNote, setMemoryNote] = useState('')
  const [memoryPhoto, setMemoryPhoto] = useState<string | undefined>(undefined)

  const [capsules, setCapsules] = useState<TimeCapsuleEntry[]>(() => {
    try {
      const raw = localStorage.getItem(CAPSULES_STORAGE_KEY)
      return raw ? (JSON.parse(raw) as TimeCapsuleEntry[]) : []
    } catch {
      return []
    }
  })
  const [capsuleMsg, setCapsuleMsg] = useState('')
  const [capsuleDate, setCapsuleDate] = useState(() => {
    const d = new Date(Date.now() + 7 * 86400 * 1000)
    return d.toISOString().slice(0, 10)
  })

  const filteredLog = useMemo(() => {
    const now = new Date()
    const startOfToday = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
    const startOfYesterday = startOfToday - 86400000
    const weekAgo = startOfToday - 7 * 86400000
    const monthAgo = startOfToday - 30 * 86400000

    return playLog.filter((item) => {
      if (range === 'today') return item.playedAt >= startOfToday
      if (range === 'yesterday') return item.playedAt >= startOfYesterday && item.playedAt < startOfToday
      if (range === 'week') return item.playedAt >= weekAgo
      if (range === 'month') return item.playedAt >= monthAgo
      return true
    })
  }, [playLog, range])

  const topArtist = useMemo(() => {
    const map = new Map<string, number>()
    for (const item of filteredLog) {
      map.set(item.artist, (map.get(item.artist) ?? 0) + 1)
    }
    return Array.from(map.entries()).sort((a, b) => b[1] - a[1])[0]
  }, [filteredLog])

  if (!open) return null

  const saveMemory = () => {
    const note = memoryNote.trim()
    if (!note) return
    const next: MusicMemoryEntry[] = [
      {
        id: `mem_${Date.now()}`,
        trackId: currentAlbum.id,
        title: currentAlbum.title,
        artist: currentAlbum.artist,
        artworkUrl: currentAlbum.artworkUrl,
        note,
        photoDataUrl: memoryPhoto,
        createdAt: Date.now(),
      },
      ...memories,
    ]
    setMemories(next)
    setMemoryNote('')
    setMemoryPhoto(undefined)
    try { localStorage.setItem(MEMORIES_STORAGE_KEY, JSON.stringify(next)) } catch { /* ignore */ }
  }

  const sealCapsule = () => {
    const msg = capsuleMsg.trim()
    if (!msg) return
    const unlockAt = new Date(`${capsuleDate}T00:00:00`).getTime()
    const next: TimeCapsuleEntry[] = [
      {
        id: `cap_${Date.now()}`,
        trackId: currentAlbum.id,
        title: currentAlbum.title,
        artist: currentAlbum.artist,
        artworkUrl: currentAlbum.artworkUrl,
        message: msg,
        createdAt: Date.now(),
        unlockAt: Number.isFinite(unlockAt) ? unlockAt : Date.now() + 86400000,
      },
      ...capsules,
    ]
    setCapsules(next)
    setCapsuleMsg('')
    try { localStorage.setItem(CAPSULES_STORAGE_KEY, JSON.stringify(next)) } catch { /* ignore */ }
  }

  return (
    <div
      className="fixed inset-0 z-[90] flex items-center justify-center bg-black/55 p-4 backdrop-blur-md"
      onClick={onClose}
    >
      <div className="w-full max-w-[780px]" onClick={(e) => e.stopPropagation()}>
        <GlassCard
          blur={24}
          tint={darkMode ? 0.68 : 0.92}
          className={`!rounded-[28px] p-5 shadow-[0_28px_80px_rgba(0,0,0,0.55)] ${
            darkMode ? 'text-white' : 'text-neutral-950'
          }`}
        >
          <div className="flex items-center justify-between gap-3">
            <div>
              <h3 className="text-[17px] font-bold tracking-tight">
                {lang === 'en' ? 'Music Time Machine' : '音乐时光机 · Music Time Machine'}
              </h3>
              <p className="mt-0.5 text-[12px] opacity-65">
                {lang === 'en'
                  ? 'Playback timeline, attached photo memories, and future-locked time capsules'
                  : '真实播放时间轴 · 关联照片与心情的音乐记忆 · 定时启封的未来时间胶囊'}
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

          <div className="mt-3.5">
            <GlassTabs<MachineTab>
              aria-label={lang === 'en' ? 'Time Machine Sections' : '音乐时光机视图'}
              size="sm"
              value={tab}
              onValueChange={setTab}
              options={[
                { value: 'timeline', label: lang === 'en' ? `Timeline (${playLog.length})` : `时光时间轴 (${playLog.length})` },
                { value: 'memories', label: lang === 'en' ? `Memories (${memories.length})` : `音乐记忆 (${memories.length})` },
                { value: 'capsules', label: lang === 'en' ? `Time Capsules (${capsules.length})` : `时间胶囊 (${capsules.length})` },
              ]}
            />
          </div>

          {tab === 'timeline' && (
            <div className="mt-3.5 space-y-3">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <div className="flex flex-wrap gap-1.5">
                  {(
                    [
                      ['today', '今天', 'Today'],
                      ['yesterday', '昨天', 'Yesterday'],
                      ['week', '过去一周', '7 Days'],
                      ['month', '过去一月', '30 Days'],
                      ['all', '全部记录', 'All'],
                    ] as const
                  ).map(([id, zh, en]) => (
                    <button
                      key={id}
                      type="button"
                      onClick={() => setRange(id)}
                      className={`cursor-pointer rounded-full border px-3 py-1 text-[11.5px] font-semibold transition ${
                        range === id
                          ? 'border-cyan-400/60 bg-cyan-500/20 text-cyan-700 dark:text-cyan-200'
                          : 'border-current/12 opacity-70 hover:opacity-100'
                      }`}
                    >
                      {lang === 'en' ? en : zh}
                    </button>
                  ))}
                </div>
                {filteredLog.length > 0 && (
                  <GlassButton
                    size="sm"
                    material="tinted"
                    className="!text-white"
                    style={{ backgroundColor: accentHex }}
                    onClick={() => {
                      onPlayTrackId(filteredLog[0].trackId)
                      onClose()
                    }}
                  >
                    {lang === 'en' ? 'Replay Session' : '重现该时段播放'}
                  </GlassButton>
                )}
              </div>

              {topArtist && (
                <div className="flex items-center justify-between rounded-2xl border border-current/10 bg-current/[0.03] px-3.5 py-2 text-[12px]">
                  <span className="opacity-65">{lang === 'en' ? 'Most played artist in range' : '该时期陪伴最多的歌手'}</span>
                  <span className="font-bold">
                    {topArtist[0]} · {topArtist[1]} {lang === 'en' ? 'plays' : '次播放'}
                  </span>
                </div>
              )}

              <div className="max-h-[340px] space-y-1.5 overflow-y-auto pr-1">
                {filteredLog.length === 0 ? (
                  <div className="rounded-2xl border border-dashed border-current/15 py-12 text-center text-[12.5px] opacity-60">
                    {lang === 'en'
                      ? 'No listening records in this range yet. Play tracks to populate your Time Machine.'
                      : '该时段暂无真实播放记录。播放任意歌曲后，时光机将自动为你刻录。'}
                  </div>
                ) : (
                  filteredLog.map((item) => (
                    <button
                      key={item.id}
                      type="button"
                      onClick={() => {
                        onPlayTrackId(item.trackId)
                        onClose()
                      }}
                      className="flex w-full cursor-pointer items-center justify-between gap-3 rounded-2xl border border-current/8 bg-current/[0.03] px-3 py-2 text-left transition hover:border-current/22 hover:bg-current/[0.07]"
                    >
                      <div className="flex min-w-0 items-center gap-3">
                        <div className="size-10 shrink-0 overflow-hidden rounded-xl bg-current/10">
                          {item.artworkUrl && (
                            <img src={item.artworkUrl} alt={item.title} className="h-full w-full object-cover" />
                          )}
                        </div>
                        <div className="min-w-0">
                          <div className="truncate text-[13px] font-semibold">{item.title}</div>
                          <div className="truncate text-[11.5px] opacity-60">
                            {item.artist} · {item.album}
                          </div>
                        </div>
                      </div>
                      <span className="shrink-0 font-mono text-[11px] opacity-55 tabular-nums">
                        {new Date(item.playedAt).toLocaleString(lang === 'en' ? 'en-US' : 'zh-CN', {
                          month: '2-digit',
                          day: '2-digit',
                          hour: '2-digit',
                          minute: '2-digit',
                        })}
                      </span>
                    </button>
                  ))
                )}
              </div>
            </div>
          )}

          {tab === 'memories' && (
            <div className="mt-3.5 space-y-3">
              <div className="rounded-2xl border border-current/10 bg-current/[0.035] p-3">
                <div className="mb-2 text-[11.5px] font-semibold opacity-80">
                  {lang === 'en'
                    ? `Bind a memory to "${currentAlbum.title}"`
                    : `为当前歌曲《${currentAlbum.title}》写下一段音乐记忆`}
                </div>
                <textarea
                  value={memoryNote}
                  onChange={(e) => setMemoryNote(e.target.value)}
                  rows={2}
                  placeholder={lang === 'en' ? 'Where were you when this song played?' : '记录此刻的心情、地点或故事…'}
                  className={`w-full resize-none rounded-xl border px-3 py-2 text-[12.5px] outline-none ${
                    darkMode
                      ? 'border-white/15 bg-black/25 text-white placeholder:text-white/35'
                      : 'border-slate-900/15 bg-white text-slate-900 placeholder:text-slate-400'
                  }`}
                />
                <div className="mt-2 flex flex-wrap items-center justify-between gap-2">
                  <label className="cursor-pointer rounded-full border border-current/15 px-3 py-1 text-[11.5px] font-medium opacity-80 transition hover:opacity-100">
                    {memoryPhoto
                      ? lang === 'en'
                        ? 'Photo Attached ✓'
                        : '已附加照片 ✓'
                      : lang === 'en'
                        ? 'Attach Photo (Optional)'
                        : '附加照片（可选）'}
                    <input
                      type="file"
                      accept="image/*"
                      className="hidden"
                      onChange={(e) => {
                        const file = e.target.files?.[0]
                        if (!file) return
                        const reader = new FileReader()
                        reader.onload = () => {
                          if (typeof reader.result === 'string') setMemoryPhoto(reader.result)
                        }
                        reader.readAsDataURL(file)
                      }}
                    />
                  </label>
                  <GlassButton
                    size="sm"
                    material="tinted"
                    className="!text-white"
                    style={{ backgroundColor: accentHex }}
                    onClick={saveMemory}
                  >
                    {lang === 'en' ? 'Save Memory' : '保存这段记忆'}
                  </GlassButton>
                </div>
              </div>

              <div className="max-h-[260px] space-y-2 overflow-y-auto pr-1">
                {memories.length === 0 ? (
                  <div className="rounded-2xl border border-dashed border-current/15 py-10 text-center text-[12px] opacity-55">
                    {lang === 'en' ? 'No saved music memories yet.' : '还没有保存过音乐记忆。'}
                  </div>
                ) : (
                  memories.map((m) => (
                    <div
                      key={m.id}
                      className="flex items-start justify-between gap-3 rounded-2xl border border-current/10 bg-current/[0.03] p-3"
                    >
                      <div className="flex min-w-0 items-start gap-3">
                        {m.photoDataUrl ? (
                          <img src={m.photoDataUrl} alt="" className="size-14 shrink-0 rounded-xl object-cover" />
                        ) : m.artworkUrl ? (
                          <img src={m.artworkUrl} alt="" className="size-12 shrink-0 rounded-xl object-cover" />
                        ) : null}
                        <div className="min-w-0">
                          <button
                            type="button"
                            onClick={() => {
                              onPlayTrackId(m.trackId)
                              onClose()
                            }}
                            className="cursor-pointer text-[13px] font-bold hover:underline"
                          >
                            {m.title} · {m.artist}
                          </button>
                          <p className="mt-1 text-[12px] leading-relaxed opacity-85">{m.note}</p>
                          <div className="mt-1 text-[10.5px] opacity-50">
                            {new Date(m.createdAt).toLocaleDateString()}
                          </div>
                        </div>
                      </div>
                      <button
                        type="button"
                        onClick={() => {
                          const next = memories.filter((x) => x.id !== m.id)
                          setMemories(next)
                          try { localStorage.setItem(MEMORIES_STORAGE_KEY, JSON.stringify(next)) } catch { /* ignore */ }
                        }}
                        className="shrink-0 cursor-pointer text-[11px] opacity-45 hover:opacity-100"
                      >
                        {lang === 'en' ? 'Delete' : '删除'}
                      </button>
                    </div>
                  ))
                )}
              </div>
            </div>
          )}

          {tab === 'capsules' && (
            <div className="mt-3.5 space-y-3">
              <div className="rounded-2xl border border-current/10 bg-current/[0.035] p-3">
                <div className="mb-2 text-[11.5px] font-semibold opacity-80">
                  {lang === 'en'
                    ? `Seal "${currentAlbum.title}" into a Future Time Capsule`
                    : `将《${currentAlbum.title}》与留言封存进未来时间胶囊`}
                </div>
                <textarea
                  value={capsuleMsg}
                  onChange={(e) => setCapsuleMsg(e.target.value)}
                  rows={2}
                  placeholder={lang === 'en' ? 'Write a message for your future self…' : '写给未来某一天自己的留言…'}
                  className={`w-full resize-none rounded-xl border px-3 py-2 text-[12.5px] outline-none ${
                    darkMode
                      ? 'border-white/15 bg-black/25 text-white placeholder:text-white/35'
                      : 'border-slate-900/15 bg-white text-slate-900 placeholder:text-slate-400'
                  }`}
                />
                <div className="mt-2 flex flex-wrap items-center justify-between gap-2">
                  <div className="flex items-center gap-2 text-[12px]">
                    <span className="opacity-65">{lang === 'en' ? 'Unlock Date:' : '启封日期:'}</span>
                    <input
                      type="date"
                      value={capsuleDate}
                      onChange={(e) => setCapsuleDate(e.target.value)}
                      className={`rounded-xl border px-2.5 py-1 text-[12px] outline-none ${
                        darkMode
                          ? 'border-white/15 bg-black/30 text-white'
                          : 'border-slate-900/15 bg-white text-slate-900'
                      }`}
                    />
                  </div>
                  <GlassButton
                    size="sm"
                    material="tinted"
                    className="!text-white"
                    style={{ backgroundColor: accentHex }}
                    onClick={sealCapsule}
                  >
                    {lang === 'en' ? 'Seal Time Capsule' : '封存时间胶囊'}
                  </GlassButton>
                </div>
              </div>

              <div className="max-h-[260px] space-y-2 overflow-y-auto pr-1">
                {capsules.length === 0 ? (
                  <div className="rounded-2xl border border-dashed border-current/15 py-10 text-center text-[12px] opacity-55">
                    {lang === 'en' ? 'No sealed time capsules yet.' : '还没有封存过时间胶囊。'}
                  </div>
                ) : (
                  capsules.map((c) => {
                    const unlocked = Date.now() >= c.unlockAt
                    return (
                      <div
                        key={c.id}
                        className="flex items-start justify-between gap-3 rounded-2xl border border-current/10 bg-current/[0.03] p-3"
                      >
                        <div className="min-w-0 flex-1">
                          <div className="flex items-center gap-2">
                            <span
                              className={`rounded-full px-2 py-0.5 text-[10px] font-bold ${
                                unlocked
                                  ? 'bg-emerald-500/20 text-emerald-600 dark:text-emerald-300'
                                  : 'bg-amber-500/20 text-amber-600 dark:text-amber-300'
                              }`}
                            >
                              {unlocked ? (lang === 'en' ? 'UNLOCKED' : '已启封') : lang === 'en' ? 'SEALED' : '封存中'}
                            </span>
                            <span className="truncate text-[13px] font-bold">
                              {c.title} · {c.artist}
                            </span>
                          </div>
                          {unlocked ? (
                            <p className="mt-1.5 text-[12.5px] leading-relaxed opacity-90">{c.message}</p>
                          ) : (
                            <p className="mt-1.5 text-[12px] italic opacity-55">
                              {lang === 'en'
                                ? `Locked until ${new Date(c.unlockAt).toLocaleDateString()}`
                                : `将于 ${new Date(c.unlockAt).toLocaleDateString()} 自动启封`}
                            </p>
                          )}
                        </div>
                        {unlocked && (
                          <GlassButton
                            size="sm"
                            material="clear"
                            onClick={() => {
                              onPlayTrackId(c.trackId)
                              onClose()
                            }}
                          >
                            {lang === 'en' ? 'Play' : '播放'}
                          </GlassButton>
                        )}
                      </div>
                    )
                  })
                )}
              </div>
            </div>
          )}
        </GlassCard>
      </div>
    </div>
  )
}
