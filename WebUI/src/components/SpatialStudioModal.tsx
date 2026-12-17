import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { GlassButton, GlassCard, GlassTabs } from '@/components/liquid-glass'
import { RangeSlider } from '@/components/liquid-glass/controls/RangeSlider'
import type { AlbumTrack } from '@/data/albums'
import type { NativeAudioDevice, SoundLabFXConfig, SpatialRoomPresetId } from '@/lib/nativeBridge'
import { infinityOrbit, orbitElevation, orbitHz } from '@/lib/spatialOrbit'
import { sampleLiveSpectrum } from '@/lib/audioSpectrum'
import { aetherEngine } from '@/lib/aetherEngine'

export interface SpatialStudioModalProps {
  open: boolean
  onClose: () => void
  darkMode: boolean
  lang: 'zh' | 'en'
  accentHex: string
  album: AlbumTrack
  playing: boolean
  fx: SoundLabFXConfig
  audioDevices: NativeAudioDevice[]
  selectedAudioDevice: string
  onUpdateFX: (patch: Partial<SoundLabFXConfig>, live?: boolean) => void
  onResetOriginal: () => void
}

type CameraMode = '3d' | 'top' | 'side'

interface RoomPresetSpec {
  id: string
  nameZh: string
  nameEn: string
  descZh: string
  descEn: string
  reverbRoom: SpatialRoomPresetId
  roomSize: number
  wallReflection: number
  earlyReflection: number
  reverbMix: number
  stereoWidth: number
  spatialDistance: number
  harmanTone: boolean
}

const SPATIAL_ROOM_PRESETS: RoomPresetSpec[] = [
  {
    id: 'studio',
    nameZh: '录音棚',
    nameEn: 'Recording Studio',
    descZh: '高吸音近场监听 · 精准干声定位',
    descEn: 'Tight absorptive near-field studio',
    reverbRoom: 'studio',
    roomSize: 0.28,
    wallReflection: 0.16,
    earlyReflection: 0.18,
    reverbMix: 0.08,
    stereoWidth: 0.34,
    spatialDistance: 0.24,
    harmanTone: true,
  },
  {
    id: 'smallRoom',
    nameZh: '小型房间',
    nameEn: 'Small Room',
    descZh: '温暖木质墙面 · 自然室内早期反射',
    descEn: 'Warm intimate acoustic lounge',
    reverbRoom: 'smallRoom',
    roomSize: 0.42,
    wallReflection: 0.44,
    earlyReflection: 0.42,
    reverbMix: 0.22,
    stereoWidth: 0.45,
    spatialDistance: 0.36,
    harmanTone: false,
  },
  {
    id: 'hall',
    nameZh: '音乐厅',
    nameEn: 'Concert Hall',
    descZh: '金色交响大厅 · 宏阔丝绒混响',
    descEn: 'Lush golden symphonic hall',
    reverbRoom: 'hall',
    roomSize: 0.78,
    wallReflection: 0.62,
    earlyReflection: 0.54,
    reverbMix: 0.42,
    stereoWidth: 0.68,
    spatialDistance: 0.56,
    harmanTone: true,
  },
  {
    id: 'opera',
    nameZh: '歌剧院',
    nameEn: 'Opera House',
    descZh: '穹顶高挑声场 · 人声华丽泛音',
    descEn: 'Soaring vaulted vocal acoustics',
    reverbRoom: 'opera',
    roomSize: 0.84,
    wallReflection: 0.58,
    earlyReflection: 0.48,
    reverbMix: 0.48,
    stereoWidth: 0.72,
    spatialDistance: 0.62,
    harmanTone: true,
  },
  {
    id: 'stadium',
    nameZh: '体育场',
    nameEn: 'Stadium',
    descZh: '万人场馆巨幅延时 · 震撼大空间',
    descEn: 'Expansive arena scale & tail',
    reverbRoom: 'stadium',
    roomSize: 1.0,
    wallReflection: 0.72,
    earlyReflection: 0.65,
    reverbMix: 0.58,
    stereoWidth: 0.85,
    spatialDistance: 0.78,
    harmanTone: true,
  },
  {
    id: 'cinema',
    nameZh: '电影院',
    nameEn: 'Cinema',
    descZh: '杜比级影厅吸音幕墙 · 深潜环绕包裹',
    descEn: 'Damped cinema surround enclosure',
    reverbRoom: 'cinema',
    roomSize: 0.68,
    wallReflection: 0.32,
    earlyReflection: 0.44,
    reverbMix: 0.28,
    stereoWidth: 0.76,
    spatialDistance: 0.48,
    harmanTone: true,
  },
  {
    id: 'underground',
    nameZh: '地下空间',
    nameEn: 'Underground',
    descZh: '混凝土冷冽高反射 · 鲜明早期回声',
    descEn: 'Reflective concrete acoustic vault',
    reverbRoom: 'underground',
    roomSize: 0.72,
    wallReflection: 0.90,
    earlyReflection: 0.76,
    reverbMix: 0.52,
    stereoWidth: 0.62,
    spatialDistance: 0.54,
    harmanTone: false,
  },
  {
    id: 'plaza',
    nameZh: '开放式广场',
    nameEn: 'Open Plaza',
    descZh: '开阔空气衰减 · 远景建筑微反射',
    descEn: 'Open-air decay with distant walls',
    reverbRoom: 'plaza',
    roomSize: 0.92,
    wallReflection: 0.40,
    earlyReflection: 0.22,
    reverbMix: 0.26,
    stereoWidth: 0.82,
    spatialDistance: 0.70,
    harmanTone: false,
  },
  {
    id: 'custom',
    nameZh: '自定义空间',
    nameEn: 'Custom Room',
    descZh: '自由雕塑声源坐标与墙体材质',
    descEn: 'Freeform 3D acoustics sculpting',
    reverbRoom: 'cosmos',
    roomSize: 0.60,
    wallReflection: 0.55,
    earlyReflection: 0.40,
    reverbMix: 0.32,
    stereoWidth: 0.60,
    spatialDistance: 0.42,
    harmanTone: true,
  },
]

interface QuickSpot {
  id: string
  zh: string
  en: string
  angleDeg: number
  elevation: number
  distance: number
}

const QUICK_SPOTS: QuickSpot[] = [
  { id: 'front', zh: '正前方舞台', en: 'Front Stage', angleDeg: 0, elevation: 0.04, distance: 0.36 },
  { id: 'zenith', zh: '头顶穹顶 +68°', en: 'Overhead +68°', angleDeg: 0, elevation: 0.90, distance: 0.44 },
  { id: 'rear', zh: '脑后环绕 180°', en: 'Behind 180°', angleDeg: 180, elevation: 0.08, distance: 0.46 },
  { id: 'leftClose', zh: '左耳贴近', en: 'Near Left Ear', angleDeg: 278, elevation: 0.0, distance: 0.16 },
  { id: 'rightFar', zh: '右后远场', en: 'Far Rear Right', angleDeg: 128, elevation: 0.32, distance: 0.84 },
]

function hexToRgb(hex: string): [number, number, number] {
  const clean = hex.replace('#', '')
  const n = parseInt(clean.length === 3 ? clean.split('').map((c) => c + c).join('') : clean, 16)
  if (Number.isNaN(n)) return [99, 102, 241]
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255]
}

function clamp(v: number, min: number, max: number) {
  return Math.max(min, Math.min(max, v))
}

/** Convert spherical spatial params to normalized 3D room coordinates (-1..+1) and meters. */
function sphericalToCartesian(angleDeg: number, elevationNorm: number, distanceNorm: number) {
  const az = (angleDeg * Math.PI) / 180
  const el = elevationNorm * (75 * Math.PI / 180)
  const meters = 0.6 + distanceNorm * 11.4 // 0.6m .. 12.0m
  const rNorm = 0.16 + distanceNorm * 0.80 // normalized inside room
  const horiz = rNorm * Math.cos(el)
  // +X = right, +Y = up, +Z = front (towards front wall)
  const x = Math.sin(az) * horiz
  const y = Math.sin(el) * rNorm
  const z = Math.cos(az) * horiz
  return {
    x,
    y,
    z,
    xm: Math.sin(az) * Math.cos(el) * meters,
    ym: Math.sin(el) * meters,
    zm: Math.cos(az) * Math.cos(el) * meters,
    meters,
    elDeg: Math.round(elevationNorm * 75),
  }
}

export const SpatialStudioModal: React.FC<SpatialStudioModalProps> = ({
  open,
  onClose,
  darkMode,
  lang,
  accentHex,
  album,
  playing,
  fx,
  audioDevices,
  selectedAudioDevice,
  onUpdateFX,
  onResetOriginal,
}) => {
  const canvasRef = useRef<HTMLCanvasElement | null>(null)
  const artImgRef = useRef<HTMLImageElement | null>(null)
  const [cameraMode, setCameraMode] = useState<CameraMode>('3d')
  const [abComparing, setAbComparing] = useState(false)
  const abSnapshotRef = useRef<SoundLabFXConfig | null>(null)

  // Smooth local state synced to fx so 60Hz dragging never lags React
  const angleDeg = fx.manualAngleDeg ?? 0
  const elevation = fx.manualElevation ?? 0
  const distance = fx.spatialDistance ?? 0.42
  const roomSize = fx.roomSize ?? 0.55
  const wallReflection = fx.wallReflection ?? 0.50
  const earlyReflection = fx.earlyReflection ?? 0.35
  const reverbMix = fx.reverbMix ?? 0.24
  const stereoWidth = fx.stereoWidth ?? 0.55
  const isManual = fx.surroundMode === 'manual'
  const isAutoOrbit = fx.surroundMode === 'infinity' || fx.surroundMode === '360' || fx.surroundMode === '9d' || fx.surroundMode === '8d'

  const fxRef = useRef(fx)
  fxRef.current = fx
  const cameraModeRef = useRef(cameraMode)
  cameraModeRef.current = cameraMode
  const playingRef = useRef(playing)
  playingRef.current = playing

  // Interactive camera orbit angles for 3D perspective mode
  const camRef = useRef({ yaw: -0.46, pitch: 0.48, dragging: null as null | 'source' | 'elev' | 'orbit', lastX: 0, lastY: 0 })
  // Projected screen coordinates of source orb + elevation handle for hit-testing
  const hitRef = useRef({ orbX: 0, orbY: 0, orbR: 26, elevX: 0, elevY: 0, centerX: 0, centerY: 0, scale: 180 })
  const lastLivePostRef = useRef(0)

  // Load album artwork into image element for orb rendering
  useEffect(() => {
    if (!album.artworkUrl) {
      artImgRef.current = null
      return
    }
    const img = new Image()
    img.crossOrigin = 'anonymous'
    img.onload = () => {
      artImgRef.current = img
    }
    img.src = album.artworkUrl
  }, [album.artworkUrl])

  // Auto-switch to manual 3D spatial mode if user enters studio while surround is 'off'
  const ensureManualMode = useCallback(
    (patch: Partial<SoundLabFXConfig>, live = false) => {
      const nextPatch: Partial<SoundLabFXConfig> = {
        ...patch,
        surroundMode: patch.surroundMode ?? 'manual',
        atmospherePreset: 'custom',
      }
      if (live) {
        const now = performance.now()
        if (now - lastLivePostRef.current < 16) return
        lastLivePostRef.current = now
      }
      onUpdateFX(nextPatch, live)
    },
    [onUpdateFX],
  )

  // Close with Esc
  useEffect(() => {
    if (!open) return
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onClose()
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [open, onClose])

  // Active room preset detection
  const activePresetId = useMemo(() => {
    const matched = SPATIAL_ROOM_PRESETS.find(
      (p) =>
        p.id !== 'custom' &&
        p.reverbRoom === fx.reverbRoom &&
        Math.abs(p.roomSize - roomSize) < 0.08 &&
        Math.abs(p.wallReflection - wallReflection) < 0.08,
    )
    return matched?.id ?? 'custom'
  }, [fx.reverbRoom, roomSize, wallReflection])

  const coords = useMemo(
    () => sphericalToCartesian(angleDeg, elevation, distance),
    [angleDeg, elevation, distance],
  )

  // Calculated binaural ITD (Woodworth spherical-head model) & ILD
  const binaural = useMemo(() => {
    const az = (angleDeg * Math.PI) / 180
    const el = elevation * (75 * Math.PI / 180)
    const sinAz = Math.sin(az) * Math.cos(el)
    // Woodworth ITD ≈ (a / c) * (sin(theta) + theta), head radius a = 0.0875m, c = 343m/s => max ~0.65ms
    const itdMs = sinAz * 0.62
    const ildDb = sinAz * (9.2 - distance * 2.4)
    const leftGain = clamp(0.5 - sinAz * 0.42, 0.12, 1.0)
    const rightGain = clamp(0.5 + sinAz * 0.42, 0.12, 1.0)
    return { itdMs, ildDb, leftGain, rightGain }
  }, [angleDeg, elevation, distance])

  const deviceLabel = useMemo(() => {
    const found = audioDevices.find((d) => d.value === selectedAudioDevice)
    return found?.label || (lang === 'zh' ? '系统默认音频输出' : 'System Default Output')
  }, [audioDevices, selectedAudioDevice, lang])

  // Unified AETHER render loop for the 3D Listening Room Viewport (0 extra rAFs!)
  useEffect(() => {
    if (!open) return
    const [ar, ag, ab] = hexToRgb(accentHex)
    let autoPhase = 0

    return aetherEngine.subscribe(
      'AETHER.SPATIAL_STUDIO_3D',
      (_now, dt) => {
        const canvas = canvasRef.current
        if (!canvas) return
        const rect = canvas.getBoundingClientRect()
        if (rect.width < 20 || rect.height < 20) return
        const dpr = Math.min(window.devicePixelRatio || 1, 2)
        const targetW = Math.round(rect.width * dpr)
        const targetH = Math.round(rect.height * dpr)
        if (canvas.width !== targetW || canvas.height !== targetH) {
          canvas.width = targetW
          canvas.height = targetH
        }
        const ctx = canvas.getContext('2d')
        if (!ctx) return

        ctx.save()
        ctx.scale(dpr, dpr)
        const W = rect.width
        const H = rect.height
        ctx.clearRect(0, 0, W, H)

        const cur = fxRef.current
        const mode = cameraModeRef.current
        const spec = sampleLiveSpectrum(playingRef.current)
        const bass = spec.isLive ? spec.bass : 0
        const rms = spec.isLive ? spec.rms : 0

        // Compute live source position (follows auto-orbit when in 8D/9D/360° mode!)
        let effAngle = cur.manualAngleDeg ?? 0
        let effElev = cur.manualElevation ?? 0
        let effDist = cur.spatialDistance ?? 0.42
        if (cur.surroundMode === 'infinity') {
          autoPhase = (autoPhase + dt * 360 / cur.infinityPeriod) % 360
          const { theta, elevation } = infinityOrbit(autoPhase * Math.PI / 180)
          effAngle = theta * 180 / Math.PI
          effElev = elevation
          effDist = 0.2 + 0.6 * Math.cos(theta) ** 2
        } else if (cur.surroundMode === '8d' || cur.surroundMode === '9d' || cur.surroundMode === '360') {
          const spd = cur.orbitSpeed ?? 0.72
          // The 1.25× elevation cycle repeats after four complete orbits.
          autoPhase = (autoPhase + dt * 360 * orbitHz * spd) % 1440
          effAngle = autoPhase % 360
          if (cur.surroundMode === '9d' || cur.surroundMode === '360') {
            effElev = orbitElevation(autoPhase * Math.PI / 180, cur.elevationDepth)
          } else {
            effElev = 0
          }
        }

        const rSize = cur.roomSize ?? 0.55
        const wRefl = cur.wallReflection ?? 0.50
        const eRefl = cur.earlyReflection ?? 0.35
        const roomHalfW = 0.72 + rSize * 0.56 // physical room half-width in scene units
        const roomHalfD = 0.72 + rSize * 0.56
        const roomHalfH = 0.58 + rSize * 0.44

        const src = sphericalToCartesian(effAngle, effElev, effDist)
        // Clamp visual orb neatly inside room boundary
        const sx = clamp(src.x * 1.05, -roomHalfW * 0.90, roomHalfW * 0.90)
        const sy = clamp(src.y * 0.95, -roomHalfH * 0.85, roomHalfH * 0.88)
        const sz = clamp(src.z * 1.05, -roomHalfD * 0.90, roomHalfD * 0.90)

        const cx = W * 0.5
        const cy = H * 0.53
        const baseScale = Math.min(W, H) * 0.36
        hitRef.current.centerX = cx
        hitRef.current.centerY = cy
        hitRef.current.scale = baseScale

        // Projection helper for 3D / Top-Down / Side views
        const project = (x: number, y: number, z: number): { sx: number; sy: number; depth: number; scale: number } => {
          if (mode === 'top') {
            return {
              sx: cx + x * baseScale * 0.94,
              sy: cy - z * baseScale * 0.94,
              depth: y,
              scale: 1,
            }
          }
          if (mode === 'side') {
            return {
              sx: cx + z * baseScale * 0.94,
              sy: cy - y * baseScale * 0.94,
              depth: x,
              scale: 1,
            }
          }
          // True 3D perspective camera orbiting (0,0,0)
          const yaw = camRef.current.yaw
          const pitch = camRef.current.pitch
          const cyw = Math.cos(yaw)
          const syw = Math.sin(yaw)
          const cp = Math.cos(pitch)
          const sp = Math.sin(pitch)
          // Rotate around Y (yaw)
          const x1 = x * cyw - z * syw
          const z1 = x * syw + z * cyw
          // Rotate around X (pitch)
          const y2 = y * cp - z1 * sp
          const z2 = y * sp + z1 * cp
          const camDist = 3.45
          const persp = camDist / Math.max(0.8, camDist - z2)
          return {
            sx: cx + x1 * baseScale * persp,
            sy: cy - y2 * baseScale * persp,
            depth: z2,
            scale: persp,
          }
        }

        // Subtle atmospheric radial chamber glow
        const bgGrad = ctx.createRadialGradient(cx, cy, 12, cx, cy, Math.max(W, H) * 0.65)
        if (darkMode) {
          bgGrad.addColorStop(0, `rgba(${ar},${ag},${ab},${0.16 + rms * 0.10})`)
          bgGrad.addColorStop(0.55, 'rgba(8, 13, 28, 0.42)')
          bgGrad.addColorStop(1, 'rgba(4, 7, 16, 0.78)')
        } else {
          bgGrad.addColorStop(0, `rgba(${ar},${ag},${ab},${0.12 + rms * 0.08})`)
          bgGrad.addColorStop(0.6, 'rgba(241, 245, 249, 0.48)')
          bgGrad.addColorStop(1, 'rgba(226, 232, 240, 0.72)')
        }
        ctx.fillStyle = bgGrad
        ctx.fillRect(0, 0, W, H)

        const lineCol = darkMode ? '255,255,255' : '15,23,42'

        // Draw Architectural Room Wireframe & Acoustic Walls
        const drawLine3D = (
          a: [number, number, number],
          b: [number, number, number],
          stroke: string,
          width = 1,
          dash: number[] = [],
        ) => {
          const p1 = project(a[0], a[1], a[2])
          const p2 = project(b[0], b[1], b[2])
          ctx.save()
          ctx.beginPath()
          if (dash.length) ctx.setLineDash(dash)
          ctx.moveTo(p1.sx, p1.sy)
          ctx.lineTo(p2.sx, p2.sy)
          ctx.strokeStyle = stroke
          ctx.lineWidth = width
          ctx.stroke()
          ctx.restore()
        }

        const drawQuad3D = (pts: [number, number, number][], fill: string, stroke?: string) => {
          const proj = pts.map(([x, y, z]) => project(x, y, z))
          ctx.beginPath()
          ctx.moveTo(proj[0].sx, proj[0].sy)
          for (let i = 1; i < proj.length; i++) ctx.lineTo(proj[i].sx, proj[i].sy)
          ctx.closePath()
          ctx.fillStyle = fill
          ctx.fill()
          if (stroke) {
            ctx.strokeStyle = stroke
            ctx.lineWidth = 1
            ctx.stroke()
          }
        }

        const wallSheen = (0.025 + wRefl * 0.085) * (darkMode ? 1 : 0.7)
        const wallEdgeAlpha = 0.14 + wRefl * 0.24

        if (mode === '3d') {
          // Translucent floor + back/side acoustic walls
          drawQuad3D(
            [
              [-roomHalfW, -roomHalfH, -roomHalfD],
              [roomHalfW, -roomHalfH, -roomHalfD],
              [roomHalfW, -roomHalfH, roomHalfD],
              [-roomHalfW, -roomHalfH, roomHalfD],
            ],
            `rgba(${ar},${ag},${ab},${darkMode ? 0.06 : 0.05})`,
          )
          // Front wall (+Z)
          drawQuad3D(
            [
              [-roomHalfW, -roomHalfH, roomHalfD],
              [roomHalfW, -roomHalfH, roomHalfD],
              [roomHalfW, roomHalfH, roomHalfD],
              [-roomHalfW, roomHalfH, roomHalfD],
            ],
            `rgba(${lineCol},${wallSheen * 0.6})`,
          )
          // Left & Right acoustic panels
          drawQuad3D(
            [
              [-roomHalfW, -roomHalfH, -roomHalfD],
              [-roomHalfW, -roomHalfH, roomHalfD],
              [-roomHalfW, roomHalfH, roomHalfD],
              [-roomHalfW, roomHalfH, -roomHalfD],
            ],
            `rgba(${lineCol},${wallSheen * 0.45})`,
          )
          drawQuad3D(
            [
              [roomHalfW, -roomHalfH, -roomHalfD],
              [roomHalfW, -roomHalfH, roomHalfD],
              [roomHalfW, roomHalfH, roomHalfD],
              [roomHalfW, roomHalfH, -roomHalfD],
            ],
            `rgba(${lineCol},${wallSheen * 0.45})`,
          )

          // Floor acoustic grid
          const gridSteps = 6
          for (let i = 1; i < gridSteps; i++) {
            const f = -1 + (2 * i) / gridSteps
            drawLine3D(
              [f * roomHalfW, -roomHalfH, -roomHalfD],
              [f * roomHalfW, -roomHalfH, roomHalfD],
              `rgba(${lineCol},0.06)`,
            )
            drawLine3D(
              [-roomHalfW, -roomHalfH, f * roomHalfD],
              [roomHalfW, -roomHalfH, f * roomHalfD],
              `rgba(${lineCol},0.06)`,
            )
          }

          // Room box 12 edges
          const corners: [number, number, number][] = [
            [-roomHalfW, -roomHalfH, -roomHalfD],
            [roomHalfW, -roomHalfH, -roomHalfD],
            [roomHalfW, -roomHalfH, roomHalfD],
            [-roomHalfW, -roomHalfH, roomHalfD],
            [-roomHalfW, roomHalfH, -roomHalfD],
            [roomHalfW, roomHalfH, -roomHalfD],
            [roomHalfW, roomHalfH, roomHalfD],
            [-roomHalfW, roomHalfH, roomHalfD],
          ]
          const edges: [number, number][] = [
            [0, 1], [1, 2], [2, 3], [3, 0],
            [4, 5], [5, 6], [6, 7], [7, 4],
            [0, 4], [1, 5], [2, 6], [3, 7],
          ]
          for (const [a, b] of edges) {
            drawLine3D(corners[a], corners[b], `rgba(${lineCol},${wallEdgeAlpha})`, 1.1)
          }
        } else if (mode === 'top') {
          drawQuad3D(
            [
              [-roomHalfW, 0, -roomHalfD],
              [roomHalfW, 0, -roomHalfD],
              [roomHalfW, 0, roomHalfD],
              [-roomHalfW, 0, roomHalfD],
            ],
            `rgba(${lineCol},${wallSheen * 0.45})`,
            `rgba(${lineCol},${wallEdgeAlpha + 0.08})`,
          )
        } else {
          // Side view (Z horizontal, Y vertical)
          drawQuad3D(
            [
              [0, -roomHalfH, -roomHalfD],
              [0, -roomHalfH, roomHalfD],
              [0, roomHalfH, roomHalfD],
              [0, roomHalfH, -roomHalfD],
            ],
            `rgba(${lineCol},${wallSheen * 0.45})`,
            `rgba(${lineCol},${wallEdgeAlpha + 0.08})`,
          )
        }

        // Polar distance rings & listener horizon plane (Y = 0)
        if (mode === '3d' || mode === 'top') {
          for (const rr of [0.32, 0.62, 0.92]) {
            const rad = rr * Math.min(roomHalfW, roomHalfD) * 0.92
            ctx.beginPath()
            for (let s = 0; s <= 64; s++) {
              const a = (s / 64) * Math.PI * 2
              const p = project(Math.sin(a) * rad, 0, Math.cos(a) * rad)
              if (s === 0) ctx.moveTo(p.sx, p.sy)
              else ctx.lineTo(p.sx, p.sy)
            }
            ctx.strokeStyle = rr === 0.62 ? `rgba(${ar},${ag},${ab},0.22)` : `rgba(${lineCol},0.09)`
            ctx.lineWidth = rr === 0.62 ? 1.15 : 0.85
            ctx.stroke()
          }
          // Cardinal orientation labels
          const cardinals: [string, number, number][] = [
            [lang === 'zh' ? '前 0°' : 'FRONT 0°', 0, roomHalfD * 0.96],
            [lang === 'zh' ? '后 180°' : 'REAR 180°', 0, -roomHalfD * 0.96],
            [lang === 'zh' ? '左 270°' : 'L 270°', -roomHalfW * 0.95, 0],
            [lang === 'zh' ? '右 90°' : 'R 90°', roomHalfW * 0.95, 0],
          ]
          ctx.font = '600 10px -apple-system, BlinkMacSystemFont, sans-serif'
          ctx.textAlign = 'center'
          ctx.textBaseline = 'middle'
          ctx.fillStyle = `rgba(${lineCol},0.46)`
          for (const [label, x, z] of cardinals) {
            const p = project(x, 0, z)
            ctx.fillText(label, p.sx, p.sy)
          }
        } else {
          // Side view elevation arcs
          for (const rr of [0.35, 0.68, 0.92]) {
            const rad = rr * Math.min(roomHalfD, roomHalfH) * 0.94
            ctx.beginPath()
            for (let s = 0; s <= 64; s++) {
              const a = (s / 64) * Math.PI * 2
              const p = project(0, Math.sin(a) * rad, Math.cos(a) * rad)
              if (s === 0) ctx.moveTo(p.sx, p.sy)
              else ctx.lineTo(p.sx, p.sy)
            }
            ctx.strokeStyle = `rgba(${lineCol},0.10)`
            ctx.lineWidth = 0.9
            ctx.stroke()
          }
          const sideLabels: [string, number, number][] = [
            [lang === 'zh' ? '正上方 +75°' : 'ZENITH +75°', roomHalfH * 0.92, 0],
            [lang === 'zh' ? '正下方 -75°' : 'BELOW -75°', -roomHalfH * 0.92, 0],
            [lang === 'zh' ? '前方' : 'FRONT', 0, roomHalfD * 0.94],
            [lang === 'zh' ? '脑后' : 'REAR', 0, -roomHalfD * 0.94],
          ]
          ctx.font = '600 10px -apple-system, BlinkMacSystemFont, sans-serif'
          ctx.textAlign = 'center'
          ctx.textBaseline = 'middle'
          ctx.fillStyle = `rgba(${lineCol},0.48)`
          for (const [label, y, z] of sideLabels) {
            const p = project(0, y, z)
            ctx.fillText(label, p.sx, p.sy)
          }
        }

        // First-order specular acoustic reflection rays off walls (physically mirror-reflected!)
        const reflVis = clamp(eRefl * 0.65 + wRefl * 0.35, 0.08, 1.0)
        const wallBouncePoints: [number, number, number][] = [
          // Left wall reflection point (-roomHalfW)
          [-roomHalfW, sy * 0.5, sz * (roomHalfW / Math.max(0.2, roomHalfW + Math.abs(sx)))],
          // Right wall reflection point (+roomHalfW)
          [roomHalfW, sy * 0.5, sz * (roomHalfW / Math.max(0.2, roomHalfW + Math.abs(sx)))],
          // Front wall (+roomHalfD)
          [sx * (roomHalfD / Math.max(0.2, roomHalfD + Math.abs(sz))), sy * 0.5, roomHalfD],
          // Ceiling (+roomHalfH)
          [sx * 0.5, roomHalfH, sz * 0.5],
        ]
        for (const bp of wallBouncePoints) {
          const rayAlpha = reflVis * (0.20 + rms * 0.22)
          drawLine3D([sx, sy, sz], bp, `rgba(${ar},${ag},${ab},${rayAlpha})`, 1, [3, 4])
          drawLine3D(bp, [0, 0, 0], `rgba(${ar},${ag},${ab},${rayAlpha * 0.72})`, 0.9, [2, 4])
          const pb = project(bp[0], bp[1], bp[2])
          ctx.beginPath()
          ctx.arc(pb.sx, pb.sy, 2.4 + rms * 1.5, 0, Math.PI * 2)
          ctx.fillStyle = `rgba(${ar},${ag},${ab},${rayAlpha * 1.6})`
          ctx.fill()
        }

        // Floor projection drop-shadow & elevation stem in 3D view
        if (mode === '3d') {
          const pFloor = project(sx, -roomHalfH, sz)
          const pHoriz = project(sx, 0, sz)
          const pSrc = project(sx, sy, sz)
          drawLine3D([sx, -roomHalfH, sz], [sx, sy, sz], `rgba(${ar},${ag},${ab},0.42)`, 1.2, [3, 3])
          ctx.beginPath()
          ctx.ellipse(pFloor.sx, pFloor.sy, 11 * pFloor.scale, 5.5 * pFloor.scale, 0, 0, Math.PI * 2)
          ctx.fillStyle = `rgba(${ar},${ag},${ab},0.22)`
          ctx.fill()
          // Subtle tick at horizon plane Y=0
          ctx.beginPath()
          ctx.arc(pHoriz.sx, pHoriz.sy, 2.5, 0, Math.PI * 2)
          ctx.fillStyle = `rgba(${lineCol},0.35)`
          ctx.fill()
          // Elevation grab ring just above the orb
          hitRef.current.elevX = pSrc.sx
          hitRef.current.elevY = pSrc.sy - 30 * pSrc.scale
        }

        // Direct primary acoustic ray from Sound Source -> Listener
        const pCenter = project(0, 0, 0)
        const pOrb = project(sx, sy, sz)
        const rayGrad = ctx.createLinearGradient(pOrb.sx, pOrb.sy, pCenter.sx, pCenter.sy)
        rayGrad.addColorStop(0, `rgba(${ar},${ag},${ab},0.88)`)
        rayGrad.addColorStop(1, `rgba(${ar},${ag},${ab},0.22)`)
        ctx.beginPath()
        ctx.moveTo(pOrb.sx, pOrb.sy)
        ctx.lineTo(pCenter.sx, pCenter.sy)
        ctx.strokeStyle = rayGrad
        ctx.lineWidth = 2 + bass * 1.6
        ctx.stroke()

        // Draw Central Listener Head (sculpted acoustic head + L/R ear telemetry markers + front gaze chevron)
        const headR = 16 * pCenter.scale
        const headGrad = ctx.createRadialGradient(pCenter.sx - 4, pCenter.sy - 4, 2, pCenter.sx, pCenter.sy, headR * 1.4)
        headGrad.addColorStop(0, darkMode ? 'rgba(241,245,249,0.92)' : 'rgba(30,41,59,0.90)')
        headGrad.addColorStop(1, darkMode ? 'rgba(148,163,184,0.36)' : 'rgba(15,23,42,0.45)')
        ctx.beginPath()
        ctx.arc(pCenter.sx, pCenter.sy, headR, 0, Math.PI * 2)
        ctx.fillStyle = headGrad
        ctx.fill()
        ctx.strokeStyle = darkMode ? 'rgba(255,255,255,0.45)' : 'rgba(15,23,42,0.35)'
        ctx.lineWidth = 1.4
        ctx.stroke()

        // Gaze direction arrow (+Z)
        const pNose = project(0, 0, 0.24)
        ctx.beginPath()
        ctx.moveTo(pCenter.sx, pCenter.sy)
        ctx.lineTo(pNose.sx, pNose.sy)
        ctx.strokeStyle = darkMode ? 'rgba(255,255,255,0.75)' : 'rgba(15,23,42,0.75)'
        ctx.lineWidth = 2
        ctx.stroke()
        ctx.beginPath()
        ctx.arc(pNose.sx, pNose.sy, 3, 0, Math.PI * 2)
        ctx.fillStyle = `rgb(${ar},${ag},${ab})`
        ctx.fill()

        // Left & Right ear capsules on listener head
        const pEarL = project(-0.15, 0, 0)
        const pEarR = project(0.15, 0, 0)
        ctx.beginPath()
        ctx.arc(pEarL.sx, pEarL.sy, 4.2, 0, Math.PI * 2)
        ctx.fillStyle = `rgba(56,189,248,${0.35 + binaural.leftGain * 0.65})`
        ctx.fill()
        ctx.beginPath()
        ctx.arc(pEarR.sx, pEarR.sy, 4.2, 0, Math.PI * 2)
        ctx.fillStyle = `rgba(244,114,182,${0.35 + binaural.rightGain * 0.65})`
        ctx.fill()

        // Draw Acoustic Wavefront Pulses radiating from the Sound Source Orb
        const orbR = (20 + bass * 4.5) * pOrb.scale
        hitRef.current.orbX = pOrb.sx
        hitRef.current.orbY = pOrb.sy
        hitRef.current.orbR = Math.max(24, orbR + 10)

        const tSec = performance.now() * 0.001
        for (let ring = 0; ring < 3; ring++) {
          const phase = (tSec * (playingRef.current ? 0.65 : 0.22) + ring / 3) % 1
          const rad = orbR * (1.05 + phase * (1.7 + rms * 1.1))
          const alpha = (1 - phase) * (playingRef.current ? 0.36 + rms * 0.28 : 0.14)
          ctx.beginPath()
          ctx.arc(pOrb.sx, pOrb.sy, rad, 0, Math.PI * 2)
          ctx.strokeStyle = `rgba(${ar},${ag},${ab},${alpha})`
          ctx.lineWidth = 1.4
          ctx.stroke()
        }

        // Outer soft halo around Sound Source Orb
        const halo = ctx.createRadialGradient(pOrb.sx, pOrb.sy, orbR * 0.3, pOrb.sx, pOrb.sy, orbR * 2.2)
        halo.addColorStop(0, `rgba(${ar},${ag},${ab},0.55)`)
        halo.addColorStop(1, `rgba(${ar},${ag},${ab},0)`)
        ctx.fillStyle = halo
        ctx.beginPath()
        ctx.arc(pOrb.sx, pOrb.sy, orbR * 2.2, 0, Math.PI * 2)
        ctx.fill()

        // Circular Album Cover inside the Sound Source Orb
        ctx.save()
        ctx.beginPath()
        ctx.arc(pOrb.sx, pOrb.sy, orbR, 0, Math.PI * 2)
        ctx.clip()
        if (artImgRef.current && artImgRef.current.complete && artImgRef.current.naturalWidth > 0) {
          ctx.drawImage(artImgRef.current, pOrb.sx - orbR, pOrb.sy - orbR, orbR * 2, orbR * 2)
        } else {
          const fg = ctx.createLinearGradient(pOrb.sx - orbR, pOrb.sy - orbR, pOrb.sx + orbR, pOrb.sy + orbR)
          fg.addColorStop(0, `rgb(${ar},${ag},${ab})`)
          fg.addColorStop(1, '#0f172a')
          ctx.fillStyle = fg
          ctx.fillRect(pOrb.sx - orbR, pOrb.sy - orbR, orbR * 2, orbR * 2)
        }
        ctx.restore()

        // Refractive rim on Sound Source Orb
        ctx.beginPath()
        ctx.arc(pOrb.sx, pOrb.sy, orbR, 0, Math.PI * 2)
        ctx.strokeStyle = 'rgba(255,255,255,0.88)'
        ctx.lineWidth = 2
        ctx.stroke()

        // Subtle elevation drag pill above orb in 3D mode
        if (mode === '3d') {
          const ex = hitRef.current.elevX
          const ey = hitRef.current.elevY
          ctx.beginPath()
          ctx.moveTo(pOrb.sx, pOrb.sy - orbR)
          ctx.lineTo(ex, ey + 6)
          ctx.strokeStyle = 'rgba(255,255,255,0.45)'
          ctx.lineWidth = 1.2
          ctx.stroke()
          ctx.beginPath()
          ctx.arc(ex, ey, 6, 0, Math.PI * 2)
          ctx.fillStyle = `rgb(${ar},${ag},${ab})`
          ctx.fill()
          ctx.strokeStyle = '#ffffff'
          ctx.lineWidth = 1.5
          ctx.stroke()
        }

        ctx.restore()
      },
      26,
    )
  }, [open, accentHex, darkMode, lang, binaural.leftGain, binaural.rightGain])

  // Pointer interaction on the 3D Room Canvas
  const updatePositionFromPointer = useCallback(
    (clientX: number, clientY: number, dragKind: 'source' | 'elev', shiftHeld: boolean, live: boolean) => {
      const canvas = canvasRef.current
      if (!canvas) return
      const rect = canvas.getBoundingClientRect()
      const px = clientX - rect.left
      const py = clientY - rect.top
      const { centerX, centerY, scale } = hitRef.current
      const mode = cameraModeRef.current
      const cur = fxRef.current

      if (dragKind === 'elev' || (mode === '3d' && shiftHeld)) {
        const dy = (centerY - py) / (scale * 0.85)
        const nextElev = clamp(dy, -1, 1)
        ensureManualMode({ manualElevation: Number(nextElev.toFixed(3)) }, live)
        return
      }

      if (mode === 'top') {
        const nx = (px - centerX) / (scale * 0.94)
        const nz = (centerY - py) / (scale * 0.94)
        const r = Math.hypot(nx, nz)
        const deg = ((Math.atan2(nx, nz) * 180) / Math.PI + 360) % 360
        const distNorm = clamp((r - 0.14) / 0.82, 0.12, 1.0)
        ensureManualMode(
          {
            manualAngleDeg: Math.round(deg),
            spatialDistance: Number(distNorm.toFixed(3)),
          },
          live,
        )
        return
      }

      if (mode === 'side') {
        const nz = (px - centerX) / (scale * 0.94)
        const ny = (centerY - py) / (scale * 0.94)
        const r = Math.hypot(nz, ny)
        const elRad = Math.atan2(ny, Math.max(0.08, Math.abs(nz)))
        const nextElev = clamp(elRad / (75 * Math.PI / 180), -1, 1)
        const distNorm = clamp((r - 0.14) / 0.82, 0.12, 1.0)
        // Flip front/back cleanly when crossing center Z axis
        const curAz = cur.manualAngleDeg ?? 0
        const isFront = nz >= 0
        let nextAz = curAz
        if (isFront && curAz > 90 && curAz < 270) nextAz = (360 - ((curAz - 180 + 360) % 360)) % 360
        if (!isFront && (curAz < 90 || curAz > 270)) nextAz = (180 - curAz + 360) % 360
        ensureManualMode(
          {
            manualAngleDeg: Math.round(nextAz),
            manualElevation: Number(nextElev.toFixed(3)),
            spatialDistance: Number(distNorm.toFixed(3)),
          },
          live,
        )
        return
      }

      // 3D Perspective mode: unproject onto horizontal Y = current elevation plane using inverse yaw/pitch
      const dx = (px - centerX) / (scale * 0.92)
      const dy = (centerY - py) / (scale * 0.92)
      const yaw = camRef.current.yaw
      const pitch = Math.max(0.22, Math.abs(camRef.current.pitch))
      const planeZ1 = -dy / Math.sin(pitch)
      const planeX1 = dx
      const cyw = Math.cos(-yaw)
      const syw = Math.sin(-yaw)
      const wx = planeX1 * cyw - planeZ1 * syw
      const wz = planeX1 * syw + planeZ1 * cyw
      const deg = ((Math.atan2(wx, wz) * 180) / Math.PI + 360) % 360
      const distNorm = clamp((Math.hypot(wx, wz) - 0.12) / 0.88, 0.12, 1.0)
      ensureManualMode(
        {
          manualAngleDeg: Math.round(deg),
          spatialDistance: Number(distNorm.toFixed(3)),
        },
        live,
      )
    },
    [ensureManualMode],
  )

  const handlePointerDown = (e: React.PointerEvent<HTMLCanvasElement>) => {
    const canvas = canvasRef.current
    if (!canvas) return
    canvas.setPointerCapture(e.pointerId)
    const rect = canvas.getBoundingClientRect()
    const px = e.clientX - rect.left
    const py = e.clientY - rect.top
    const { orbX, orbY, orbR, elevX, elevY } = hitRef.current

    if (cameraMode === '3d' && Math.hypot(px - elevX, py - elevY) <= 14) {
      camRef.current.dragging = 'elev'
      updatePositionFromPointer(e.clientX, e.clientY, 'elev', true, true)
      return
    }
    if (cameraMode !== '3d' || Math.hypot(px - orbX, py - orbY) <= orbR + 14 || e.shiftKey) {
      camRef.current.dragging = 'source'
      updatePositionFromPointer(e.clientX, e.clientY, 'source', e.shiftKey, true)
      return
    }
    camRef.current.dragging = 'orbit'
    camRef.current.lastX = e.clientX
    camRef.current.lastY = e.clientY
  }

  const handlePointerMove = (e: React.PointerEvent<HTMLCanvasElement>) => {
    const mode = camRef.current.dragging
    if (!mode) return
    if (mode === 'orbit') {
      const dx = e.clientX - camRef.current.lastX
      const dy = e.clientY - camRef.current.lastY
      camRef.current.lastX = e.clientX
      camRef.current.lastY = e.clientY
      camRef.current.yaw += dx * 0.0085
      camRef.current.pitch = clamp(camRef.current.pitch + dy * 0.0075, 0.12, 1.32)
      return
    }
    updatePositionFromPointer(e.clientX, e.clientY, mode, e.shiftKey, true)
  }

  const handlePointerUp = (e: React.PointerEvent<HTMLCanvasElement>) => {
    const mode = camRef.current.dragging
    camRef.current.dragging = null
    if (mode === 'source' || mode === 'elev') {
      // Commit final state cleanly
      updatePositionFromPointer(e.clientX, e.clientY, mode, e.shiftKey, false)
    }
  }

  const startABCompare = () => {
    if (abComparing) return
    abSnapshotRef.current = { ...fx }
    setAbComparing(true)
    onUpdateFX(
      {
        atmospherePreset: 'off',
        surroundMode: 'off',
        reverbMix: 0,
        stereoWidth: 0,
        earlyReflection: 0,
        harmanTone: false,
      },
      false,
    )
  }

  const endABCompare = () => {
    if (!abComparing || !abSnapshotRef.current) return
    const snap = abSnapshotRef.current
    abSnapshotRef.current = null
    setAbComparing(false)
    onUpdateFX(snap, false)
  }

  if (!open) return null

  const cardSurface = darkMode ? 'border-white/10 bg-white/[0.04]' : 'border-slate-900/10 bg-white/75'
  const mutedText = darkMode ? 'text-white/60' : 'text-neutral-600'

  return (
    <div
      className={`fixed inset-0 z-[118] flex items-center justify-center p-4 backdrop-blur-md ${
        darkMode ? 'bg-black/58' : 'bg-slate-900/24'
      }`}
      onClick={onClose}
    >
      <GlassCard
        blur={22}
        tint={darkMode ? 0.44 : 0.52}
        optics={{
          dispersion: 0.24,
          refraction: 1.15,
          rim: 1.38,
          saturation: 1.42,
          borderColor: accentHex,
          borderAlpha: darkMode ? 0.36 : 0.24,
        }}
        className={`sound-shell sound-studio relative flex max-h-[92vh] w-full max-w-[1080px] flex-col overflow-hidden !rounded-[30px] shadow-2xl ${
          darkMode ? 'text-white' : 'text-neutral-950'
        }`}
        onClick={(e) => e.stopPropagation()}
      >
        {/* Header */}
        <div className="flex flex-wrap items-center justify-between gap-3 border-b border-current/10 px-6 py-4">
          <div className="flex items-center gap-3">
            <div
              className="flex size-9 items-center justify-center rounded-2xl border border-white/15"
              style={{
                background: `linear-gradient(135deg, ${accentHex}44, ${accentHex}14)`,
              }}
            >
              <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8">
                <circle cx="12" cy="12" r="9" opacity="0.45" />
                <ellipse cx="12" cy="12" rx="9" ry="3.8" />
                <ellipse cx="12" cy="12" rx="3.8" ry="9" opacity="0.6" />
                <circle cx="16.5" cy="8.5" r="2.2" fill="currentColor" />
              </svg>
            </div>
            <div>
              <div className="flex items-center gap-2">
                <h3 className="text-[16px] font-bold tracking-tight">
                  {lang === 'zh' ? '3D 空间工作台' : 'ULTRA 3D Spatial Studio'}
                </h3>
                <span
                  className="rounded-full px-2 py-0.5 text-[10px] font-bold uppercase tracking-[0.12em] text-white"
                  style={{ background: accentHex }}
                >
                  HRTF 3D
                </span>
              </div>
              <p className={`mt-0.5 text-[11.5px] ${mutedText}`}>
                {lang === 'zh'
                  ? '拖动声源调整方位和距离，按住 Shift 调节高度。'
                  : 'Drag the glowing acoustic orb in 3D space to control live HRTF azimuth, elevation, distance & room reflections'}
              </p>
            </div>
          </div>

          <div className="flex flex-wrap items-center gap-2">
            <GlassTabs
              size="sm"
              value={cameraMode}
              onValueChange={(v) => setCameraMode(v as CameraMode)}
              aria-label="Spatial Camera View"
              options={[
                { value: '3d', label: lang === 'zh' ? '3D 透视' : '3D Orbit' },
                { value: 'top', label: lang === 'zh' ? '俯视平面' : 'Top X/Z' },
                { value: 'side', label: lang === 'zh' ? '侧视仰角' : 'Side Y/Z' },
              ]}
            />
            <GlassButton
              size="sm"
              material="clear"
              onPointerDown={startABCompare}
              onPointerUp={endABCompare}
              onPointerLeave={endABCompare}
              onPointerCancel={endABCompare}
              className={abComparing ? '!text-amber-400' : ''}
            >
              {abComparing
                ? lang === 'zh' ? '原声对比中…' : 'Bypassing…'
                : lang === 'zh' ? '按住 A/B 原声' : 'Hold A/B Pure'}
            </GlassButton>
            <GlassButton size="sm" material="clear" onClick={onClose}>
              {lang === 'zh' ? '完成' : 'Done'}
            </GlassButton>
          </div>
        </div>

        {/* Main 2-Column Studio Body */}
        <div className="grid min-h-0 flex-1 grid-cols-1 gap-4 overflow-y-auto p-5 lg:grid-cols-[1.35fr_1fr]">
          {/* Left: Interactive 3D Listening Room */}
          <div className="flex flex-col gap-3">
            <div
              className={`relative h-[390px] w-full overflow-hidden rounded-[22px] border lg:h-[450px] ${cardSurface}`}
            >
              <canvas
                ref={canvasRef}
                onPointerDown={handlePointerDown}
                onPointerMove={handlePointerMove}
                onPointerUp={handlePointerUp}
                onPointerCancel={handlePointerUp}
                className="h-full w-full cursor-grab touch-none active:cursor-grabbing"
              />

              {/* Top-left 3D Coordinate Readout */}
              <div
                className={`pointer-events-none absolute top-3 left-3 rounded-2xl border px-3 py-2 font-mono text-[10.5px] backdrop-blur-md ${
                  darkMode ? 'border-white/12 bg-black/48 text-white/88' : 'border-slate-900/12 bg-white/82 text-slate-900'
                }`}
              >
                <div className="flex items-center gap-2.5">
                  <span>X {coords.xm >= 0 ? '+' : ''}{coords.xm.toFixed(1)}m</span>
                  <span>Y {coords.ym >= 0 ? '+' : ''}{coords.ym.toFixed(1)}m</span>
                  <span>Z {coords.zm >= 0 ? '+' : ''}{coords.zm.toFixed(1)}m</span>
                </div>
                <div className={`mt-0.5 flex items-center gap-2.5 text-[10px] ${mutedText}`}>
                  <span>{lang === 'zh' ? '方位' : 'AZ'} {Math.round(angleDeg)}°</span>
                  <span>{lang === 'zh' ? '仰角' : 'EL'} {coords.elDeg >= 0 ? '+' : ''}{coords.elDeg}°</span>
                  <span>{lang === 'zh' ? '距离' : 'DIST'} {coords.meters.toFixed(1)}m</span>
                </div>
              </div>

              {/* Top-right Live Binaural Ear Telemetry */}
              <div
                className={`pointer-events-none absolute top-3 right-3 rounded-2xl border px-3 py-2 font-mono text-[10.5px] backdrop-blur-md ${
                  darkMode ? 'border-white/12 bg-black/48 text-white/88' : 'border-slate-900/12 bg-white/82 text-slate-900'
                }`}
              >
                <div className="flex items-center justify-between gap-3">
                  <span className="text-sky-400">L {Math.round(binaural.leftGain * 100)}%</span>
                  <span className="opacity-40">|</span>
                  <span className="text-pink-400">R {Math.round(binaural.rightGain * 100)}%</span>
                </div>
                <div className={`mt-0.5 text-[10px] ${mutedText}`}>
                  ITD {binaural.itdMs >= 0 ? '+' : ''}{binaural.itdMs.toFixed(2)}ms · ILD {binaural.ildDb >= 0 ? '+' : ''}{binaural.ildDb.toFixed(1)}dB
                </div>
              </div>

              {/* Bottom-left Quick Mode Switch & Gesture Hint */}
              <div className="absolute right-3 bottom-3 left-3 flex flex-wrap items-center justify-between gap-2">
                <div className="flex flex-wrap items-center gap-2">
                  <button data-lab-control=""
                    type="button"
                    onClick={() => ensureManualMode({ surroundMode: 'manual' }, false)}
                    className={`cursor-pointer rounded-full border px-2.5 py-1 text-[10.5px] font-semibold backdrop-blur-md transition ${
                      isManual
                        ? 'border-white/30 text-white shadow-sm'
                        : darkMode
                          ? 'border-white/12 bg-black/45 text-white/75 hover:bg-white/10'
                          : 'border-slate-900/12 bg-white/80 text-slate-800 hover:bg-white'
                    }`}
                    aria-pressed={isManual} style={isManual ? { background: accentHex } : undefined}
                  >
                    {lang === 'zh' ? '手动 3D 定点' : 'Manual 3D Pin'}
                  </button>
                  <button data-lab-control=""
                    type="button"
                    onClick={() =>
                      onUpdateFX(
                        {
                          surroundMode: '360',
                          atmospherePreset: 'sovereign360',
                          orbitSpeed: fx.orbitSpeed || 0.65,
                          orbitRadius: fx.orbitRadius || 0.78,
                          elevationDepth: fx.elevationDepth || 0.80,
                        },
                        false,
                      )
                    }
                    className={`cursor-pointer rounded-full border px-2.5 py-1 text-[10.5px] font-semibold backdrop-blur-md transition ${
                      isAutoOrbit
                        ? 'border-white/30 text-white shadow-sm'
                        : darkMode
                          ? 'border-white/12 bg-black/45 text-white/75 hover:bg-white/10'
                          : 'border-slate-900/12 bg-white/80 text-slate-800 hover:bg-white'
                    }`}
                    aria-pressed={isAutoOrbit} style={isAutoOrbit ? { background: accentHex } : undefined}
                  >
                    {lang === 'zh' ? '360° 自动环绕' : '360° Auto Orbit'}
                  </button>
                </div>

                <span
                  className={`rounded-full border px-2.5 py-1 text-[10px] backdrop-blur-md ${
                    darkMode ? 'border-white/10 bg-black/45 text-white/60' : 'border-slate-900/10 bg-white/80 text-slate-600'
                  }`}
                >
                  {cameraMode === '3d'
                    ? lang === 'zh'
                      ? '拖球体=水平移动 · 拖上方圆点/Shift=调头顶高度 · 拖空白=转视角'
                      : 'Drag orb=X/Z · Top handle/Shift=Height · Drag empty=Orbit'
                    : cameraMode === 'top'
                      ? lang === 'zh'
                        ? '点击或拖拽任意位置即时定位前后左右与距离'
                        : 'Click or drag anywhere for exact azimuth & distance'
                      : lang === 'zh'
                        ? '上下拖拽把声源拉到头顶苍穹或耳垂下方'
                        : 'Drag vertically to lift sound overhead or below'}
                </span>
              </div>
            </div>

            {/* Quick Position Hotspots */}
            <div className={`flex flex-wrap items-center gap-2 rounded-[18px] border px-3.5 py-2.5 ${cardSurface}`}>
              <span className={`mr-1 text-[11px] font-semibold ${mutedText}`}>
                {lang === 'zh' ? '一键试听点位' : 'Quick Spots'}
              </span>
              {QUICK_SPOTS.map((spot) => (
                <button data-lab-control=""
                  key={spot.id}
                  type="button"
                  onClick={() =>
                    ensureManualMode(
                      {
                        manualAngleDeg: spot.angleDeg,
                        manualElevation: spot.elevation,
                        spatialDistance: spot.distance,
                      },
                      false,
                    )
                  }
                  className={`cursor-pointer rounded-full border px-2.5 py-1 text-[11px] font-medium transition ${
                    darkMode
                      ? 'border-white/12 bg-white/[0.05] text-white/85 hover:bg-white/12'
                      : 'border-slate-900/12 bg-slate-900/[0.04] text-slate-800 hover:bg-slate-900/[0.10]'
                  }`}
                >
                  {lang === 'zh' ? spot.zh : spot.en}
                </button>
              ))}
            </div>
          </div>

          {/* Right: 9 Acoustic Space Presets + Fine Sliders */}
          <div className="flex flex-col gap-3">
            {/* 9 Space Presets */}
            <div className={`rounded-[20px] border p-3.5 ${cardSurface}`}>
              <div className="mb-2.5 flex items-center justify-between">
                <span className="text-[12px] font-bold">
                  {lang === 'zh' ? '房间预设' : '9 Acoustic Space Presets'}
                </span>
                <span className={`text-[10.5px] ${mutedText}`}>
                  {lang === 'zh' ? '实时重算房间混响与墙面反射' : 'Live room & wall acoustics'}
                </span>
              </div>
              <div className="grid grid-cols-3 gap-2">
                {SPATIAL_ROOM_PRESETS.map((preset) => {
                  const active = activePresetId === preset.id
                  return (
                    <button data-lab-control=""
                      key={preset.id}
                      type="button"
                      title={lang === 'zh' ? preset.descZh : preset.descEn}
                      onClick={() =>
                        ensureManualMode(
                          {
                            surroundMode: 'manual',
                            reverbRoom: preset.reverbRoom,
                            roomSize: preset.roomSize,
                            wallReflection: preset.wallReflection,
                            earlyReflection: preset.earlyReflection,
                            reverbMix: preset.reverbMix,
                            stereoWidth: preset.stereoWidth,
                            spatialDistance: preset.spatialDistance,
                            harmanTone: preset.harmanTone,
                          },
                          false,
                        )
                      }
                      aria-pressed={active} className={`!h-auto !px-1 cursor-pointer rounded-[14px] border py-2 text-center transition ${
                        active
                          ? 'border-white/30 text-white shadow-sm'
                          : darkMode
                            ? 'border-white/10 bg-white/[0.03] text-white/80 hover:bg-white/[0.08]'
                            : 'border-slate-900/10 bg-slate-900/[0.03] text-slate-800 hover:bg-slate-900/[0.07]'
                      }`}
                      style={
                        active
                          ? { background: `linear-gradient(135deg, ${accentHex}, ${accentHex}bb)` }
                          : undefined
                      }
                    >
                      <span className="block"><span className="block truncate text-[11.5px] font-semibold">
                        {lang === 'zh' ? preset.nameZh : preset.nameEn}
                      </span>
                      <span className={`block mt-0.5 truncate text-[9.5px] ${active ? 'text-white/80' : mutedText}`}>
                        {Math.round(preset.roomSize * 100)}% · {Math.round(preset.wallReflection * 100)}%
                      </span></span>
                    </button>
                  )
                })}
              </div>
            </div>

            {/* Precision Sliders */}
            <div className={`space-y-3 rounded-[20px] border p-3.5 ${cardSurface}`}>
              <div className="flex items-center justify-between">
                <span className="text-[12px] font-bold">
                  {lang === 'zh' ? '声源三维坐标 & 房间声学精调' : '3D Position & Room Acoustics'}
                </span>
                <button data-lab-control=""
                  type="button"
                  onClick={onResetOriginal}
                  className={`cursor-pointer text-[11px] font-semibold underline-offset-2 hover:underline ${mutedText}`}
                >
                  {lang === 'zh' ? '恢复纯净原声' : 'Reset Pure'}
                </button>
              </div>

              {[
                {
                  label: lang === 'zh' ? '水平方位角 (Azimuth)' : 'Azimuth',
                  value: Math.round(angleDeg),
                  min: 0,
                  max: 359,
                  step: 1,
                  display: `${Math.round(angleDeg)}°`,
                  onChange: (v: number) => ensureManualMode({ manualAngleDeg: v }, true),
                },
                {
                  label: lang === 'zh' ? '垂直仰角 (Elevation)' : 'Elevation',
                  value: Math.round(elevation * 75),
                  min: -75,
                  max: 75,
                  step: 1,
                  display: `${coords.elDeg >= 0 ? '+' : ''}${coords.elDeg}°`,
                  onChange: (v: number) => ensureManualMode({ manualElevation: Number((v / 75).toFixed(3)) }, true),
                },
                {
                  label: lang === 'zh' ? '声源距离与空气衰减' : 'Source Distance',
                  value: Math.round(distance * 100),
                  min: 12,
                  max: 100,
                  step: 1,
                  display: `${coords.meters.toFixed(1)} m`,
                  onChange: (v: number) => ensureManualMode({ spatialDistance: v / 100 }, true),
                },
                {
                  label: lang === 'zh' ? '房间物理尺寸' : 'Room Size',
                  value: Math.round(roomSize * 100),
                  min: 15,
                  max: 100,
                  step: 1,
                  display: `${Math.round(roomSize * 100)}%`,
                  onChange: (v: number) => ensureManualMode({ roomSize: v / 100 }, true),
                },
                {
                  label: lang === 'zh' ? '墙面材质反射率' : 'Wall Reflection',
                  value: Math.round(wallReflection * 100),
                  min: 0,
                  max: 100,
                  step: 1,
                  display: `${Math.round(wallReflection * 100)}%`,
                  onChange: (v: number) => ensureManualMode({ wallReflection: v / 100 }, true),
                },
                {
                  label: lang === 'zh' ? '早期墙面反射强度' : 'Early Reflections',
                  value: Math.round(earlyReflection * 100),
                  min: 0,
                  max: 100,
                  step: 1,
                  display: `${Math.round(earlyReflection * 100)}%`,
                  onChange: (v: number) => ensureManualMode({ earlyReflection: v / 100 }, true),
                },
                {
                  label: lang === 'zh' ? '空间混响干湿比 (Wet/Dry)' : 'Reverb Wet/Dry',
                  value: Math.round(reverbMix * 100),
                  min: 0,
                  max: 90,
                  step: 1,
                  display: `${Math.round(reverbMix * 100)}%`,
                  onChange: (v: number) => ensureManualMode({ reverbMix: v / 100 }, true),
                },
                {
                  label: lang === 'zh' ? '空间声场展开宽度' : 'Stage Width',
                  value: Math.round(stereoWidth * 100),
                  min: 0,
                  max: 100,
                  step: 1,
                  display: `${Math.round(stereoWidth * 100)}%`,
                  onChange: (v: number) => ensureManualMode({ stereoWidth: v / 100 }, true),
                },
              ].map((ctrl) => (
                <div key={ctrl.label} className="space-y-1">
                  <div className="flex items-center justify-between text-[11px]">
                    <span className="font-medium opacity-85">{ctrl.label}</span>
                    <span className="font-mono text-[10.5px] opacity-75">{ctrl.display}</span>
                  </div>
                  <RangeSlider
                    label=""
                    showValue={false}
                    size="sm"
                    min={ctrl.min}
                    max={ctrl.max}
                    step={ctrl.step}
                    value={ctrl.value}
                    onChange={ctrl.onChange}
                    theme={darkMode ? 'dark' : 'light'}
                    color={accentHex}
                  />
                </div>
              ))}
            </div>
          </div>
        </div>

        {/* Truthful Audio Device & Rendering Disclosure Footer */}
        <div
          className={`flex flex-wrap items-center justify-between gap-2 border-t border-current/10 px-6 py-2.5 text-[11px] ${mutedText}`}
        >
          <div className="flex flex-wrap items-center gap-2">
            <span className="inline-block size-1.5 rounded-full bg-emerald-400" />
            <span>
              {lang === 'zh' ? '当前输出设备：' : 'Output Device: '}
              <strong className={darkMode ? 'text-white/90' : 'text-slate-900'}>{deviceLabel}</strong>
            </span>
          </div>
          <span>
            {lang === 'zh'
              ? '虚拟双耳 HRTF 3D 渲染（立体声源）· 建议佩戴耳机获得完整头顶/脑后定位体验'
              : 'Virtual Binaural HRTF 3D Rendering (Stereo Source) · Headphones recommended'}
          </span>
        </div>
      </GlassCard>
    </div>
  )
}
