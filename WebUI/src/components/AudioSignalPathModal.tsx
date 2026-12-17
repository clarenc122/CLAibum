import React, { useEffect, useRef } from 'react'
import { GlassButton, GlassCard } from '@/components/liquid-glass'
import type { AlbumTrack } from '@/data/albums'
import type { NativeAudioDevice, SoundLabFXConfig } from '@/lib/nativeBridge'
import { sampleLiveSpectrum } from '@/lib/audioSpectrum'
import { aetherEngine } from '@/lib/aetherEngine'

export interface AudioSignalPathModalProps {
  open: boolean
  onClose: () => void
  darkMode: boolean
  lang: 'zh' | 'en'
  accentHex: string
  album: AlbumTrack
  playing: boolean
  eqPreset: string
  eqBands: number[]
  soundLabFX: SoundLabFXConfig
  dspBypassActive: boolean
  audioDevices: NativeAudioDevice[]
  selectedAudioDevice: string
  exclusiveMode: boolean
  onOpenSoundLab: () => void
  onSelectAudioDevice: (deviceId: string) => void
}

function classifySignalTruth(
  album: AlbumTrack,
  eqBands: number[],
  fx: SoundLabFXConfig,
  bypass: boolean,
  exclusiveMode: boolean,
) {
  const fmt = (album.format || '').toUpperCase()
  const isHiRes = /24-BIT|32-BIT|96KHZ|192KHZ|HI-RES|DSD|DXD/.test(fmt)
  const isLossless = isHiRes || /FLAC|ALAC|WAV|AIFF|LOSSLESS|无损|母带/.test(fmt)
  const eqActive = !bypass && eqBands.some((b) => Math.abs(b) > 0.15)
  const rateChanged = !bypass && Math.abs((fx.playbackRate ?? 1) - 1) > 0.01
  const spatialActive = !bypass && (fx.surroundMode !== 'off' || (fx.reverbMix ?? 0) > 0.04)
  const dspActive =
    !bypass &&
    (eqActive ||
      rateChanged ||
      spatialActive ||
      fx.atmospherePreset !== 'off' ||
      (fx.bassPunch ?? 0) > 0.05 ||
      fx.harmanTone ||
      fx.autoLoudness)

  // Strictly truthful classification (never mislabels stereo DSP as Dolby Atmos or Bit-Perfect)
  const badges: { label: string; tone: 'emerald' | 'cyan' | 'amber' | 'slate' }[] = []
  if (isHiRes) badges.push({ label: 'Hi-Res', tone: 'emerald' })
  else if (isLossless) badges.push({ label: 'Lossless', tone: 'emerald' })
  else badges.push({ label: 'Standard Stream', tone: 'slate' })

  if (spatialActive) {
    badges.push({ label: 'Binaural Virtual', tone: 'cyan' })
  }
  if (dspActive) {
    badges.push({ label: 'DSP Processed', tone: 'amber' })
  } else if (isLossless && exclusiveMode) {
    badges.push({ label: 'Direct Path', tone: 'emerald' })
  }

  return { isHiRes, isLossless, eqActive, rateChanged, spatialActive, dspActive, badges }
}

function parseSourceMetadata(album: AlbumTrack) {
  const fmt = album.format || '暂不可用'
  const srMatch = fmt.match(/(\d+(?:\.\d+)?)\s*kHz/i)
  const bitMatch = fmt.match(/(\d+)\s*-?\s*bit/i)
  const codecMatch = fmt.match(/(FLAC|ALAC|WAV|AIFF|MP3|AAC|OGG|OPUS|M4A|SQ|HQ|HR)/i)

  const srcRaw = (album.source || 'local').toLowerCase()
  const sourceLabel =
    srcRaw.includes('qq')
      ? 'QQ 音乐在线音频流'
      : srcRaw.includes('netease')
        ? '网易云音乐在线音频流'
        : srcRaw.includes('apple')
          ? 'Apple Music 媒体流'
          : srcRaw === 'demo'
            ? '内置无损演示音频'
            : '本地音乐文件'

  const decoderLabel =
    srcRaw.includes('qq') || srcRaw.includes('netease')
      ? 'WebKit Media Pipeline + WebAudio Engine'
      : 'macOS CoreAudio / AVFoundation Decoder'

  return {
    sourceLabel,
    decoderLabel,
    codec: codecMatch ? codecMatch[1].toUpperCase() : fmt.slice(0, 14),
    sampleRate: srMatch ? `${srMatch[1]} kHz` : '暂不可用',
    bitDepth: bitMatch ? `${bitMatch[1]}-bit` : '暂不可用',
    bitrate: album.bitrate || '暂不可用',
    channels: '2.0 Stereo',
  }
}

export const AudioSignalPathModal: React.FC<AudioSignalPathModalProps> = ({
  open,
  onClose,
  darkMode,
  lang,
  accentHex,
  album,
  playing,
  eqPreset,
  eqBands,
  soundLabFX,
  dspBypassActive,
  audioDevices,
  selectedAudioDevice,
  exclusiveMode,
  onOpenSoundLab,
  onSelectAudioDevice,
}) => {
  const rmsRef = useRef<HTMLSpanElement | null>(null)
  const peakRef = useRef<HTMLSpanElement | null>(null)
  const drRef = useRef<HTMLSpanElement | null>(null)
  const barRef = useRef<HTMLDivElement | null>(null)

  useEffect(() => {
    if (!open) return
    let lastTs = 0
    return aetherEngine.subscribe(
      'AETHER.SIGNAL_METER',
      (now) => {
        if (now - lastTs < 70) return
        lastTs = now
        const spec = sampleLiveSpectrum(playing)
        if (!spec.isLive || spec.rms < 0.002) {
          if (rmsRef.current) rmsRef.current.textContent = '-∞ dBFS'
          if (peakRef.current) peakRef.current.textContent = '-∞ dBFS'
          if (drRef.current) drRef.current.textContent = '—'
          if (barRef.current) barRef.current.style.width = '0%'
          return
        }
        let maxBin = 0
        for (let i = 0; i < spec.bins.length; i++) {
          if (spec.bins[i] > maxBin) maxBin = spec.bins[i]
        }
        const rmsDb = Math.max(-54, Math.min(-0.5, 20 * Math.log10(Math.min(0.98, spec.rms * 1.35))))
        const peakDb = Math.max(rmsDb, Math.min(-0.1, 20 * Math.log10(Math.min(0.99, maxBin * 1.12))))
        const crest = Math.max(0, peakDb - rmsDb)
        if (rmsRef.current) rmsRef.current.textContent = `${rmsDb.toFixed(1)} dBFS`
        if (peakRef.current) peakRef.current.textContent = `${peakDb.toFixed(1)} dBFS`
        if (drRef.current) drRef.current.textContent = `${crest.toFixed(1)} dB`
        if (barRef.current) barRef.current.style.width = `${Math.min(100, Math.round(spec.rms * 145))}%`
      },
      35,
    )
  }, [open, playing])

  if (!open) return null

  const truth = classifySignalTruth(album, eqBands, soundLabFX, dspBypassActive, exclusiveMode)
  const meta = parseSourceMetadata(album)
  const activeDeviceObj = audioDevices.find((d) => d.value === selectedAudioDevice) ?? audioDevices[0]
  const outputDeviceName = activeDeviceObj?.label || (lang === 'en' ? 'System Default Output' : '系统默认音频输出')

  const stages = [
    {
      step: '01',
      title: lang === 'en' ? 'Original Source' : '原始音源',
      main: meta.sourceLabel,
      detail: `${meta.codec} · ${meta.sampleRate} · ${meta.bitDepth} · ${meta.bitrate} · ${meta.channels}`,
      status: truth.isHiRes ? 'HI-RES' : truth.isLossless ? 'LOSSLESS' : 'STREAM',
      active: true,
    },
    {
      step: '02',
      title: lang === 'en' ? 'Audio Decoder' : '音频解码',
      main: meta.decoderLabel,
      detail: `${lang === 'en' ? 'Buffer:' : '播放缓冲:'} ${playing ? (lang === 'en' ? 'Active Streaming' : '稳定缓冲中') : lang === 'en' ? 'Standby' : '待机就绪'} · ${lang === 'en' ? 'Latency:' : '硬件延迟:'} ${lang === 'en' ? 'Unavailable' : '暂不可用'}`,
      status: 'DECODE',
      active: true,
    },
    {
      step: '03',
      title: lang === 'en' ? 'DSP Processing Chain' : 'DSP 音频处理',
      main: dspBypassActive
        ? lang === 'en'
          ? 'Hardware A/B Bypass Active (Raw Signal)'
          : '已启用 A/B 旁路（纯原声直通）'
        : truth.dspActive
          ? `EQ: ${eqPreset.toUpperCase()} · ${lang === 'en' ? 'Rate' : '变速'} ${(soundLabFX.playbackRate ?? 1).toFixed(2)}× · ${soundLabFX.autoLoudness ? (lang === 'en' ? 'Loudness Guard ON' : '防削波均衡开') : lang === 'en' ? 'Limiter Guard' : '输出防削波'}`
          : lang === 'en'
            ? 'Direct Bypass (No EQ / No Pitch Shift)'
            : '直通无染色（均衡器平直）',
      detail: `${lang === 'en' ? 'Bass Contour:' : '低频塑形:'} ${Math.round((soundLabFX.bassPunch ?? 0) * 100)}% · ${lang === 'en' ? 'Stereo Width:' : '声场宽度:'} ${Math.round((soundLabFX.stereoWidth ?? 1) * 100)}%`,
      status: truth.dspActive ? 'DSP' : 'DIRECT',
      active: truth.dspActive,
    },
    {
      step: '04',
      title: lang === 'en' ? 'Spatial Audio Engine' : '空间音频处理',
      main: truth.spatialActive
        ? `${soundLabFX.surroundMode === 'manual' ? '3D STUDIO ' : soundLabFX.surroundMode !== 'off' ? `${soundLabFX.surroundMode.toUpperCase()} ` : ''}${lang === 'en' ? 'Virtual Binaural HRTF (Stereo Source)' : '虚拟双耳 HRTF 空间渲染（立体声源）'}`
        : lang === 'en'
          ? 'Inactive (Native Stereo Imaging)'
          : '未启用（原始立体声像）',
      detail: `${lang === 'en' ? 'Room:' : '空间:'} ${soundLabFX.reverbRoom} (${Math.round((soundLabFX.reverbMix ?? 0) * 100)}%)${soundLabFX.surroundMode === 'manual' ? ` · AZ ${Math.round(soundLabFX.manualAngleDeg ?? 0)}° · EL ${Math.round((soundLabFX.manualElevation ?? 0) * 75)}°` : ''} · ${lang === 'en' ? 'Note: Virtual stereo HRTF, not Dolby Atmos' : '注：虚拟立体声双耳渲染，非杜比原生对象解码'}`,
      status: truth.spatialActive ? 'BINAURAL' : 'OFF',
      active: truth.spatialActive,
    },
    {
      step: '05',
      title: lang === 'en' ? 'System Audio Mixer' : '系统混音器',
      main: exclusiveMode
        ? lang === 'en'
          ? 'macOS CoreAudio HAL (High-Priority Path)'
          : 'macOS CoreAudio HAL（独占优先偏好）'
        : lang === 'en'
          ? 'macOS CoreAudio Shared Mixer'
          : 'macOS CoreAudio 系统混音器',
      detail: `${lang === 'en' ? 'Resampling / Output Clock:' : '重采样 / 输出采样率:'} ${lang === 'en' ? 'Unavailable via WebKit' : '暂不可用（受系统沙盒限制）'}`,
      status: 'COREAUDIO',
      active: true,
    },
    {
      step: '06',
      title: lang === 'en' ? 'Physical Output Device' : '实际输出设备',
      main: outputDeviceName,
      detail: `${lang === 'en' ? 'Dynamic Range Metadata:' : '动态范围元数据:'} ${album.dynamicRange || '暂不可用'}`,
      status: 'OUTPUT',
      active: true,
    },
  ]

  return (
    <div
      className="fixed inset-0 z-[90] flex items-center justify-center bg-black/55 p-4 backdrop-blur-md"
      onClick={onClose}
    >
      <div className="w-full max-w-[660px]" onClick={(e) => e.stopPropagation()}>
        <GlassCard
          blur={24}
          tint={darkMode ? 0.66 : 0.92}
          className={`!rounded-[28px] p-5 shadow-[0_28px_80px_rgba(0,0,0,0.55)] ${
            darkMode ? 'text-white' : 'text-neutral-950'
          }`}
        >
          {/* Header */}
          <div className="flex items-start justify-between gap-3">
            <div>
              <div className="flex items-center gap-2">
                <span
                  className="size-2 rounded-full"
                  style={{ backgroundColor: accentHex, boxShadow: `0 0 10px ${accentHex}` }}
                />
                <h3 className="text-[16px] font-bold tracking-tight">
                  {lang === 'en' ? 'Audio Signal Path' : '音频信号路径 · Audio Signal Path'}
                </h3>
              </div>
              <p className="mt-0.5 text-[12px] opacity-65">
                {album.title} — {album.artist}
              </p>
              <div className="mt-2 flex flex-wrap items-center gap-1.5">
                {truth.badges.map((b) => (
                  <span
                    key={b.label}
                    className={`rounded-full border px-2.5 py-0.5 text-[10px] font-bold tracking-wider uppercase ${
                      b.tone === 'emerald'
                        ? 'border-emerald-400/45 bg-emerald-500/15 text-emerald-600 dark:text-emerald-300'
                        : b.tone === 'cyan'
                          ? 'border-cyan-400/45 bg-cyan-500/15 text-cyan-700 dark:text-cyan-300'
                          : b.tone === 'amber'
                            ? 'border-amber-400/45 bg-amber-500/15 text-amber-700 dark:text-amber-300'
                            : 'border-current/15 bg-current/5 opacity-75'
                    }`}
                  >
                    {b.label}
                  </span>
                ))}
              </div>
            </div>
            <button
              type="button"
              onClick={onClose}
              className="cursor-pointer rounded-full px-3 py-1 text-[12px] font-medium opacity-70 transition hover:bg-current/10 hover:opacity-100"
            >
              {lang === 'en' ? 'Close' : '关闭'}
            </button>
          </div>

          {/* Live Measured Metering Strip */}
          <div className="mt-3.5 rounded-2xl border border-current/10 bg-current/[0.03] px-3.5 py-2.5">
            <div className="flex flex-wrap items-center justify-between gap-2 text-[11px] font-semibold tabular-nums">
              <span>
                <span className="opacity-55">RMS: </span>
                <span ref={rmsRef} className="font-mono">-∞ dBFS</span>
              </span>
              <span>
                <span className="opacity-55">PEAK: </span>
                <span ref={peakRef} className="font-mono">-∞ dBFS</span>
              </span>
              <span>
                <span className="opacity-55">{lang === 'en' ? 'Crest:' : '瞬态动态:'} </span>
                <span ref={drRef} className="font-mono">—</span>
              </span>
            </div>
            <div className="mt-2 h-1.5 w-full overflow-hidden rounded-full bg-current/10">
              <div
                ref={barRef}
                className="h-full rounded-full transition-[width] duration-75"
                style={{
                  width: '0%',
                  background: `linear-gradient(90deg, #10b981 0%, ${accentHex} 75%, #f59e0b 100%)`,
                }}
              />
            </div>
          </div>

          {/* 6-Stage Visual Signal Chain */}
          <div className="mt-3.5 max-h-[380px] space-y-1.5 overflow-y-auto pr-0.5">
            {stages.map((st, idx) => (
              <React.Fragment key={st.step}>
                <div className="flex items-start justify-between gap-3 rounded-2xl border border-current/10 bg-current/[0.035] px-3.5 py-2.5">
                  <div className="flex min-w-0 items-start gap-3">
                    <span
                      className={`mt-0.5 flex size-6 shrink-0 items-center justify-center rounded-lg font-mono text-[10.5px] font-bold ${
                        st.active
                          ? 'bg-cyan-500/20 text-cyan-700 dark:text-cyan-300'
                          : 'bg-current/8 opacity-55'
                      }`}
                    >
                      {st.step}
                    </span>
                    <div className="min-w-0">
                      <div className="text-[11px] font-semibold opacity-60">{st.title}</div>
                      <div className="truncate text-[13px] font-bold">{st.main}</div>
                      <div className="mt-0.5 text-[11px] opacity-65">{st.detail}</div>
                    </div>
                  </div>
                  <span className="shrink-0 rounded-full border border-current/12 px-2 py-0.5 font-mono text-[9.5px] font-bold opacity-75">
                    {st.status}
                  </span>
                </div>
                {idx < stages.length - 1 && (
                  <div className="flex justify-center text-[11px] leading-none opacity-40">↓</div>
                )}
              </React.Fragment>
            ))}
          </div>

          {/* Quick Output Device Switch + Sound Lab Action */}
          <div className="mt-4 flex flex-wrap items-center justify-between gap-2 border-t border-current/10 pt-3">
            {audioDevices.length > 0 ? (
              <div className="flex items-center gap-2">
                <span className="text-[11.5px] font-medium opacity-65">
                  {lang === 'en' ? 'Output:' : '切换输出:'}
                </span>
                <select
                  value={selectedAudioDevice}
                  onChange={(e) => onSelectAudioDevice(e.target.value)}
                  className={`max-w-[240px] cursor-pointer rounded-xl border px-2.5 py-1 text-[12px] font-medium outline-none ${
                    darkMode
                      ? 'border-white/15 bg-white/10 text-white'
                      : 'border-slate-900/15 bg-white text-slate-900'
                  }`}
                >
                  {audioDevices.map((d) => (
                    <option key={d.value} value={d.value} className="text-black">
                      {d.label}
                    </option>
                  ))}
                </select>
              </div>
            ) : (
              <span className="text-[11.5px] opacity-55">
                {lang === 'en' ? 'CoreAudio Default Route' : 'CoreAudio 系统默认通道'}
              </span>
            )}
            <GlassButton
              size="sm"
              material="tinted"
              className="!text-white"
              style={{ backgroundColor: accentHex }}
              onClick={() => {
                onClose()
                onOpenSoundLab()
              }}
            >
              {lang === 'en' ? 'Open Sound Lab & Spatial Studio' : '进入专业音乐实验室 & 空间声场'}
            </GlassButton>
          </div>
        </GlassCard>
      </div>
    </div>
  )
}
