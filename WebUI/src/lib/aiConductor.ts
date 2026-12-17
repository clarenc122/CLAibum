// 14. AI CONDUCTOR — Local Natural-Language Music Command Engine
// Runs 100% locally against the user's real music library & player controls.
// Never uploads audio, paths, voice transcripts, or listening history.

import type { AlbumTrack } from '@/data/albums'
import type { SoundLabFXConfig } from '@/lib/nativeBridge'
import type { ListeningStatsStore } from '@/components/ListeningInsightsModal'

export type CinematicSceneId =
  | 'deepSpace'
  | 'aurora'
  | 'infiniteOcean'
  | 'rainyWindow'
  | 'cloudSea'
  | 'blackHole'
  | 'crystalWorld'
  | 'dreamForest'
  | 'liquidMetal'
  | 'bioluminescence'
  | 'emptyAirport'
  | 'melbourneNight'

export type ConductorAction =
  | { type: 'playTrack'; trackId: string; messageZh: string; messageEn: string }
  | { type: 'setAtmosphere'; preset: SoundLabFXConfig['atmospherePreset']; messageZh: string; messageEn: string }
  | { type: 'openTheaterScene'; scene: CinematicSceneId; messageZh: string; messageEn: string }
  | { type: 'openUniverse'; messageZh: string; messageEn: string }
  | { type: 'openSpatialStudio'; messageZh: string; messageEn: string }
  | { type: 'openAIDJ'; messageZh: string; messageEn: string }
  | { type: 'openSmartLibrary'; filter: 'duplicates' | 'missingArt'; messageZh: string; messageEn: string }
  | { type: 'reduceVisuals'; messageZh: string; messageEn: string }
  | { type: 'openTimeMachine'; messageZh: string; messageEn: string }
  | { type: 'openWeather'; messageZh: string; messageEn: string }
  | { type: 'openMiniPlayer'; messageZh: string; messageEn: string }
  | { type: 'info'; messageZh: string; messageEn: string }

export function parseConductorCommand(
  rawQuery: string,
  albums: AlbumTrack[],
  currentAlbum: AlbumTrack,
  stats: ListeningStatsStore,
): ConductorAction | null {
  const q = rawQuery.trim().toLowerCase()
  if (!q || q.length < 2) return null

  // 1. Cinematic scenes, Universe, Spatial Studio & AI DJ triggers
  if (/空间声场|3d.*声场|spatial\s*studio|声场工作台|摆.*声源|听音室/.test(q)) {
    return {
      type: 'openSpatialStudio',
      messageZh: '已为你打开 ULTRA 3D 空间声场工作台',
      messageEn: 'Opening ULTRA 3D Spatial Studio',
    }
  }
  if (/ai\s*dj|自动混音|双盘|混音台|auto\s*mix|beat\s*match/.test(q)) {
    return {
      type: 'openAIDJ',
      messageZh: '已为你启动 ULTRA 智能双盘 AI DJ 混音台',
      messageEn: 'Opening ULTRA Dual-Deck AI DJ Console',
    }
  }
  if (/音乐宇宙|宇宙|星系|galaxy|universe/.test(q)) {
    return {
      type: 'openUniverse',
      messageZh: '已为你开启 AETHER UNIVERSE · 音乐宇宙',
      messageEn: 'Launching AETHER UNIVERSE',
    }
  }
  const sceneMap: [RegExp, CinematicSceneId, string, string][] = [
    [/极光|aurora/, 'aurora', '极光沉浸场景', 'Aurora Cinematic Scene'],
    [/黑洞|black\s*hole/, 'blackHole', '黑洞吸积盘场景', 'Black Hole Scene'],
    [/无人机场|机场|airport/, 'emptyAirport', '无人国际机场场景', 'Empty Airport Scene'],
    [/墨尔本|melbourne|电车/, 'melbourneNight', '墨尔本雨夜场景', 'Melbourne Night Scene'],
    [/雨窗|下雨场景|rainy\s*window/, 'rainyWindow', '雨滴玻璃窗场景', 'Rainy Window Scene'],
    [/海洋|大海|ocean/, 'infiniteOcean', '无尽海洋场景', 'Infinite Ocean Scene'],
    [/云海|日落|cloud\s*sea/, 'cloudSea', '日落云海场景', 'Cloud Sea Scene'],
    [/水晶|crystal/, 'crystalWorld', '水晶折射世界', 'Crystal World Scene'],
    [/森林|萤火虫|forest/, 'dreamForest', '梦境萤火森林', 'Dream Forest Scene'],
    [/液态金属|金属|liquid\s*metal/, 'liquidMetal', '液态金属空间', 'Liquid Metal Scene'],
    [/深海|水母|荧光|bio/, 'bioluminescence', '深海荧光水母场景', 'Bioluminescence Scene'],
    [/深空|deep\s*space/, 'deepSpace', '深空星云场景', 'Deep Space Scene'],
  ]
  for (const [re, scene, zh, en] of sceneMap) {
    if (re.test(q) && /开启|打开|切换|进入|场景|沉浸|模式|open|show|scene/.test(q)) {
      return {
        type: 'openTheaterScene',
        scene,
        messageZh: `已切换至「${zh}」`,
        messageEn: `Switched to ${en}`,
      }
    }
  }

  // 2. Acoustic / Sound Stage switching
  if (/音乐厅|hall|360|全景|环绕/.test(q) && /切换|开启|模式|音效|声场|switch|enable/.test(q)) {
    return {
      type: 'setAtmosphere',
      preset: /360/.test(q) ? 'sovereign360' : 'harman',
      messageZh: '已切换至音乐厅 / 沉浸空间声场',
      messageEn: 'Switched to Concert Hall / Spatial Stage',
    }
  }
  if (/slowed|降速|空灵/.test(q) && /切换|开启|模式|音效/.test(q)) {
    return {
      type: 'setAtmosphere',
      preset: 'slowedReverb',
      messageZh: '已开启 Slowed + Reverb 氛围声场',
      messageEn: 'Enabled Slowed + Reverb stage',
    }
  }
  if (/原声|关闭音效|纯净|pure|reset\s*audio/.test(q)) {
    return {
      type: 'setAtmosphere',
      preset: 'off',
      messageZh: '已恢复纯净原声输出',
      messageEn: 'Restored Pure Original audio',
    }
  }

  // 3. System / Performance / Mini Player / Weather / Time Machine
  if (/降低.*动画|节能|省电|性能|reduce\s*motion|lower\s*quality/.test(q)) {
    return {
      type: 'reduceVisuals',
      messageZh: '已将 AETHER 视觉引擎调整为轻盈节能档位 (Tier 1)',
      messageEn: 'Lowered AETHER Engine to Tier 1 Essential mode',
    }
  }
  if (/迷你播放器|mini\s*player/.test(q)) {
    return {
      type: 'openMiniPlayer',
      messageZh: '正在切换迷你播放器',
      messageEn: 'Toggling Mini Player',
    }
  }
  if (/时光机|历史记录|time\s*machine/.test(q)) {
    return {
      type: 'openTimeMachine',
      messageZh: '已打开音乐时光机',
      messageEn: 'Opened Music Time Machine',
    }
  }
  if (/天气|weather/.test(q) && /音乐|打开|切换|查看|open/.test(q)) {
    return {
      type: 'openWeather',
      messageZh: '已打开音乐天气环境面板',
      messageEn: 'Opened Music Weather panel',
    }
  }

  // 4. Smart Library Diagnostics
  if (/重复歌曲|重复音乐|duplicate/.test(q)) {
    return {
      type: 'openSmartLibrary',
      filter: 'duplicates',
      messageZh: '已在智能资料库中筛选出重复曲目',
      messageEn: 'Filtered Smart Library to duplicate tracks',
    }
  }
  if (/缺失.*封面|没有封面|missing\s*art|missing\s*cover/.test(q)) {
    return {
      type: 'openSmartLibrary',
      filter: 'missingArt',
      messageZh: '已在智能资料库中定位缺失封面的歌曲',
      messageEn: 'Filtered Smart Library to tracks missing artwork',
    }
  }

  // 5. Intelligent Local Music Selection (Rainy / Focus / Similar / Neglected / Top Artist)
  if (/最多.*艺术家|最喜欢.*歌手|top\s*artist/.test(q)) {
    const counts = new Map<string, number>()
    for (const a of albums) {
      const plays = Math.max(1, stats.tracks[a.id]?.plays ?? 0)
      counts.set(a.artist, (counts.get(a.artist) ?? 0) + plays)
    }
    const top = Array.from(counts.entries()).sort((a, b) => b[1] - a[1])[0]
    if (top) {
      const target = albums.find((a) => a.artist === top[0])
      if (target) {
        return {
          type: 'playTrack',
          trackId: target.id,
          messageZh: `你最常听/收藏的艺术家是「${top[0]}」，已定位代表曲《${target.title}》`,
          messageEn: `Your top artist is ${top[0]} — playing ${target.title}`,
        }
      }
    }
  }

  if (/下雨|雨天|rainy|rain/.test(q) && /播放|听|歌|music|play/.test(q)) {
    const match =
      albums.find((a) => /slowed|rain|night|sleep|dream|sad|cry|blue|雨|夜|孤/.test(`${a.title} ${a.album}`.toLowerCase())) ??
      albums[0]
    if (match) {
      return {
        type: 'playTrack',
        trackId: match.id,
        messageZh: `已为你挑选雨天氛围曲《${match.title}》`,
        messageEn: `Selected rainy-day track: ${match.title}`,
      }
    }
  }

  if (/专注|学习|90分钟|focus|study/.test(q) && /播放|生成|歌单|playlist|play/.test(q)) {
    const candidates = albums.filter((a) =>
      /ambient|piano|slowed|lofi|sleep|chill|night|轻|钢琴|梦/.test(`${a.title} ${a.album} ${a.artist}`.toLowerCase()),
    )
    const pick = candidates[0] ?? albums[0]
    if (pick) {
      const totalMins = Math.min(90, Math.round(albums.slice(0, 26).reduce((s, t) => s + (t.durationSec || 210), 0) / 60))
      return {
        type: 'playTrack',
        trackId: pick.id,
        messageZh: `已按专注队列编排（约 ${totalMins} 分钟），开始播放《${pick.title}》`,
        messageEn: `Curated focus session (~${totalMins}m) — starting ${pick.title}`,
      }
    }
  }

  if (/相似|similar/.test(q) && /播放|歌|曲|play|track/.test(q)) {
    const match =
      albums.find((a) => a.id !== currentAlbum.id && a.artist === currentAlbum.artist) ??
      albums.find((a) => a.id !== currentAlbum.id && a.album === currentAlbum.album) ??
      albums.find((a) => a.id !== currentAlbum.id)
    if (match) {
      return {
        type: 'playTrack',
        trackId: match.id,
        messageZh: `已匹配与《${currentAlbum.title}》风格相近的《${match.title}》`,
        messageEn: `Matched similar track: ${match.title}`,
      }
    }
  }

  if (/没听过|久未|重新发现|unplayed|neglected/.test(q)) {
    const unplayed = albums.find((a) => (stats.tracks[a.id]?.plays ?? 0) === 0 && a.id !== currentAlbum.id)
    if (unplayed) {
      return {
        type: 'playTrack',
        trackId: unplayed.id,
        messageZh: `为你重新发掘久未播放的《${unplayed.title}》`,
        messageEn: `Rediscovered unplayed track: ${unplayed.title}`,
      }
    }
  }

  return null
}
