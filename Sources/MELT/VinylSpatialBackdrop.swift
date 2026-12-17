import AppKit
import Metal
import MetalKit
import SwiftUI
import simd

// MARK: - 7 Flagship Pure-GPU 40,000-Particle Forms (All Ultra-Dense Stardust)

enum VinylParticleForm: String, CaseIterable, Identifiable {
    case stardust
    case galaxy
    case flow
    case cosmos
    case supernova
    case vortex
    case aurora

    var id: String { rawValue }

    var shaderIndex: Float {
        switch self {
        case .stardust: return 0.0
        case .galaxy: return 1.0
        case .flow: return 2.0
        case .cosmos: return 3.0
        case .supernova: return 4.0
        case .vortex: return 5.0
        case .aurora: return 6.0
        }
    }

    var title: String {
        switch self {
        case .stardust: return tr("专辑星尘", "Album Stardust")
        case .galaxy: return tr("星系旋臂", "Spiral Galaxy")
        case .flow: return tr("流光星瀑", "Starlight Flow")
        case .cosmos: return tr("深空星穹", "Deep Cosmos")
        case .supernova: return tr("超新星环", "Supernova Ring")
        case .vortex: return tr("虫洞漩涡", "Quantum Vortex")
        case .aurora: return tr("极光天幕", "Aurora Curtain")
        }
    }

    var shortTitle: String {
        switch self {
        case .stardust: return tr("星尘", "Stardust")
        case .galaxy: return tr("旋臂", "Galaxy")
        case .flow: return tr("星瀑", "Flow")
        case .cosmos: return tr("星穹", "Cosmos")
        case .supernova: return tr("超新星", "Nova")
        case .vortex: return tr("虫洞", "Vortex")
        case .aurora: return tr("极光", "Aurora")
        }
    }

    var symbol: String {
        switch self {
        case .stardust: return "sparkles"
        case .galaxy: return "hurricane"
        case .flow: return "wind"
        case .cosmos: return "moon.stars.fill"
        case .supernova: return "sun.max.trianglebadge.exclamationmark"
        case .vortex: return "tornado"
        case .aurora: return "waveform.path.ecg"
        }
    }

    func next() -> VinylParticleForm {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .stardust }
        return all[(idx + 1) % all.count]
    }
}

// MARK: - GPU Particle Structs (16-byte aligned for Metal)

private struct MetalStardustParticle {
    var pos0: SIMD2<Float>
    var pos1: SIMD2<Float>
    var col0: SIMD4<Float>
    var col1: SIMD4<Float>
    var params: SIMD4<Float> // x: baseSize, y: phase, z: speed, w: kind (0 = album dust, 1 = pinpoint star)
}

private struct MetalLyricParticle {
    var fromPos: SIMD2<Float>
    var toPos: SIMD2<Float>
    var params: SIMD4<Float> // x: size, y: phase, z: active (0/1), w: edgeGlow
}

private struct MetalBackdropUniforms {
    var time: Float
    var morph: Float
    var lyricMorph: Float
    var lyricOpacity: Float
    var playing: Float
    var intensity: Float
    var scale: Float
    var aspect: Float
    var formFrom: Float
    var formTo: Float
    var formMorph: Float
    var pad0: Float
    var accent: SIMD4<Float>
}

// MARK: - Compiled Metal Shaders (40,000+ Stardust x 4 Forms + 2-Pass Particle Lyrics)

private let vinylMetalShaderSource = #"""
#include <metal_stdlib>
using namespace metal;

struct StardustParticle {
    float2 pos0;
    float2 pos1;
    float4 col0;
    float4 col1;
    float4 params; // x: size, y: phase, z: speed, w: kind
};

struct LyricParticle {
    float2 fromPos;
    float2 toPos;
    float4 params; // x: size, y: phase, z: active, w: edgeGlow
};

struct Uniforms {
    float time;
    float morph;
    float lyricMorph;
    float lyricOpacity;
    float playing;
    float intensity;
    float scale;
    float aspect;
    float formFrom;
    float formTo;
    float formMorph;
    float pad0;
    float4 accent;
};

struct PointOut {
    float4 position [[position]];
    float4 color;
    float pointSize [[point_size]];
    float softness;
};

static inline float smoothstep01(float x) {
    float t = clamp(x, 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

static inline float2 evalParticleForm(
    float formId,
    float2 albumPos,
    float4 params,
    uint vid,
    constant Uniforms &u
) {
    float rate = mix(0.28, 0.74, u.playing) * params.z;
    float t = u.time * rate + params.y * 12.56637;

    // Form 0: Album Stardust (faithful ultra-dense album cover stardust field)
    if (formId < 0.5) {
        float driftAmp = params.w > 0.5 ? 0.012 : 0.0085;
        float2 drift = float2(
            sin(t * 0.71 + albumPos.y * 2.8) * 0.65 + cos(t * 1.13 - albumPos.x * 2.1) * 0.35,
            cos(t * 0.63 + albumPos.x * 2.5) * 0.65 + sin(t * 0.97 + albumPos.y * 1.9) * 0.35
        ) * driftAmp;
        return albumPos + drift;
    }

    // Form 1: Spiral Galaxy (40,000 album-tinted particles in a tilted 3D logarithmic spiral)
    if (formId < 1.5) {
        float arm = float(vid % 4) * 1.5707963;
        float rNorm = fract(params.y * 3.17 + float(vid % 997) / 997.0);
        float radius = 0.06 + pow(rNorm, 0.78) * 1.18;
        float spin = u.time * mix(0.08, 0.22, u.playing) * (1.35 - radius * 0.55);
        float spread = (params.z - 0.95) * (0.28 + radius * 0.42);
        float theta = arm + radius * 4.4 - spin + spread;
        float gx = cos(theta) * radius;
        float gy = sin(theta) * radius * 0.64; // tilted galactic disc
        float tilt = 0.28;
        float rx = gx * cos(tilt) - gy * sin(tilt);
        float ry = gx * sin(tilt) + gy * cos(tilt);
        float2 shimmer = float2(sin(t * 0.9), cos(t * 0.8)) * 0.010;
        return float2(rx, ry) + shimmer;
    }

    // Form 2: Starlight Flow (40,000 album particles streaming along silky curl currents)
    if (formId < 2.5) {
        float flowSpeed = mix(0.05, 0.14, u.playing) * (0.55 + params.z * 0.55);
        float fx = fract((albumPos.x * 0.5 + 0.5) + u.time * flowSpeed) * 2.16 - 1.08;
        float waveA = sin(fx * 2.6 + u.time * 0.45 + params.y * 6.2831) * 0.22;
        float waveB = cos(fx * 4.2 - u.time * 0.32 + albumPos.y * 2.4) * 0.11;
        float fy = clamp(albumPos.y * 0.82 + waveA + waveB, -1.06, 1.06);
        return float2(fx, fy);
    }

    // Form 3: Deep Cosmos (40,000 particles in 3D perspective warp starfield)
    if (formId < 3.5) {
        float warpRate = mix(0.04, 0.13, u.playing) * (0.5 + params.z * 0.7);
        float z = fract(params.y + float(vid % 521) / 521.0 - u.time * warpRate);
        float depth = max(0.14, z);
        float2 dir = albumPos / max(0.18, length(albumPos) * 0.35 + 0.65);
        float2 proj = dir * (0.34 / depth);
        float2 swirl = float2(
            sin(u.time * 0.25 + params.y * 6.2831),
            cos(u.time * 0.21 + params.y * 6.2831)
        ) * 0.014;
        return clamp(proj + swirl, float2(-1.15), float2(1.15));
    }

    // Form 4: Supernova Ring (expanding relativistic shockwave shell & radial filaments)
    if (formId < 4.5) {
        float theta = params.y * 6.2831853 + float(vid % 19) * 0.3307;
        float shellCycle = fract(float(vid % 733) / 733.0 + u.time * mix(0.03, 0.095, u.playing));
        float isFilament = step(0.62, fract(params.z * 2.71));
        float rRing = 0.28 + pow(max(0.0001, shellCycle), 0.72) * 0.84;
        float rBurst = mix(rRing, 0.14 + shellCycle * 1.05, isFilament);
        float ripple = sin(theta * 9.0 - u.time * 1.4 + params.y * 12.0) * 0.042;
        float ang = theta + u.time * mix(0.06, 0.16, u.playing) * (isFilament > 0.5 ? 0.45 : -0.32);
        float2 pos = float2(cos(ang), sin(ang) * 0.86) * (rBurst + ripple);
        return clamp(pos, float2(-1.15), float2(1.15));
    }

    // Form 5: Quantum Vortex (hyperbolic double-helix wormhole pulling stardust in depth)
    if (formId < 5.5) {
        float strand = float(vid % 3) * 2.0943951;
        float depthFrac = fract(params.y * 1.93 + float(vid % 641) / 641.0 + u.time * mix(0.05, 0.15, u.playing));
        float zDepth = max(0.16, 1.08 - depthFrac * 0.92);
        float twist = strand + (1.0 / zDepth) * 1.45 - u.time * mix(0.18, 0.48, u.playing);
        float ringR = (0.14 + 0.26 * (1.0 - depthFrac)) / zDepth;
        float spread = (params.z - 0.9) * 0.12;
        float2 vx = float2(cos(twist) * (ringR + spread), sin(twist) * (ringR + spread) * 0.72);
        return clamp(vx, float2(-1.15), float2(1.15));
    }

    // Form 6: Aurora Curtain (sweeping vertical folded northern-lights ribbons)
    float ribbon = float(vid % 4);
    float ribbonShift = (ribbon - 1.5) * 0.28;
    float x = fract((albumPos.x * 0.5 + 0.5) + u.time * mix(0.016, 0.048, u.playing) * (0.6 + ribbon * 0.22)) * 2.16 - 1.08;
    float fold = sin(x * 3.1 + u.time * 0.62 + ribbon * 1.4) * 0.20 + cos(x * 5.6 - u.time * 0.45 + ribbon) * 0.08;
    float curtainH = (fract(params.y * 4.37 + float(vid % 317) / 317.0) - 0.5) * (0.42 + 0.22 * u.playing);
    float y = clamp(ribbonShift + fold + curtainH, -1.08, 1.08);
    return float2(x, y);
}

struct NebulaOut {
    float4 position [[position]];
    float2 uv;
};

static inline float mHash21(float2 p) {
    p = fract(p * float2(234.34, 435.345));
    p += dot(p, p + 34.23);
    return fract(p.x * p.y);
}

static inline float mNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    float a = mHash21(i);
    float b = mHash21(i + float2(1.0, 0.0));
    float c = mHash21(i + float2(0.0, 1.0));
    float d = mHash21(i + float2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

static inline float mFbm(float2 p) {
    float v = 0.0;
    float a = 0.52;
    float2x2 rot = float2x2(0.80, -0.60, 0.60, 0.80);
    for (int i = 0; i < 4; i++) {
        v += a * mNoise(p);
        p = rot * p * 2.04 + float2(11.3, 19.7);
        a *= 0.50;
    }
    return v;
}

// Pass 0: Monumental Full-Screen Volumetric Cosmic Nebula & Gravitational Accretion Halo
vertex NebulaOut nebulaVertex(uint vid [[vertex_id]]) {
    float2 pos[3] = { float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0) };
    NebulaOut out;
    out.position = float4(pos[vid], 0.0, 1.0);
    out.uv = pos[vid] * 0.5 + 0.5;
    return out;
}

fragment float4 nebulaFragment(
    NebulaOut in [[stage_in]],
    constant Uniforms &u [[buffer(0)]]
) {
    float2 p = (in.uv - 0.5) * float2(max(1.0, u.aspect), 1.0);
    float t = u.time * mix(0.28, 0.58, u.playing);

    // Tilt galactic dust nebula behind the 3D vinyl record
    float ang = -0.26;
    float2 g = float2(p.x * cos(ang) - p.y * sin(ang), p.x * sin(ang) + p.y * cos(ang));
    float2 q = float2(
        mFbm(g * 1.55 + float2(t * 0.04, -t * 0.03)),
        mFbm(g * 1.55 + float2(-t * 0.03, t * 0.04) + float2(4.1, 2.7))
    );
    float neb = mFbm(g * 2.0 + q * 1.45);
    float band = exp(-abs(g.y + (q.x - 0.5) * 0.32) * 2.8);

    // Colossal subtle Interstellar gravitational accretion ring framing the vinyl stage
    float r = length(p * float2(0.95, 1.05));
    float ring = exp(-abs(r - 0.39) * 24.0) * (0.24 + 0.16 * u.playing);
    float core = exp(-r * 2.8) * (0.34 + 0.18 * u.playing);

    float3 deepCol = mix(float3(0.05, 0.09, 0.24), u.accent.rgb * 0.55, 0.45);
    float3 brightCol = mix(u.accent.rgb, float3(0.55, 0.80, 1.0), 0.35);

    float3 col = deepCol * pow(max(0.0001, neb), 1.65) * (0.45 + 0.85 * band);
    col += brightCol * (core * (0.55 + 0.55 * neb) + ring * (0.65 + 0.35 * sin(t * 1.4 + p.x * 4.0)));
    col *= clamp(u.intensity, 0.55, 1.35) * 0.72;

    float alpha = clamp(length(col) * 1.15, 0.0, 0.78);
    return float4(col * alpha, alpha);
}

// Pass 1: 40,000+ Ultra-Fine Album-Reactive Stardust Micro-Particles
vertex PointOut stardustVertex(
    const device StardustParticle *particles [[buffer(0)]],
    constant Uniforms &u [[buffer(1)]],
    uint vid [[vertex_id]]
) {
    StardustParticle p = particles[vid];
    float m = smoothstep01(u.morph);
    float2 basePos = mix(p.pos0, p.pos1, m);
    float4 col = mix(p.col0, p.col1, m);

    // Subtle swirl arc during album transition
    float swirlAmt = sin(m * 3.14159265) * 0.045;
    float ang = p.params.y * 6.2831853 + u.time * 0.25;
    basePos += float2(cos(ang), sin(ang)) * swirlAmt;

    // Smoothly morph between the 4 GPU particle forms
    float fm = smoothstep01(u.formMorph);
    float2 posA = evalParticleForm(u.formFrom, basePos, p.params, vid, u);
    float2 posB = (abs(u.formFrom - u.formTo) < 0.01)
        ? posA
        : evalParticleForm(u.formTo, basePos, p.params, vid, u);
    float2 pos = mix(posA, posB, fm);

    // Gentle twinkle & pinpoint starlight glints
    float twinkle = 0.72 + 0.28 * sin(u.time * (1.4 + p.params.z * 1.8) + p.params.y * 25.13);
    if (p.params.w > 0.5) {
        float glint = pow(max(0.0, 0.5 + 0.5 * sin(u.time * (2.2 + p.params.z * 2.0) + p.params.y * 37.7)), 6.0);
        twinkle = 0.45 + 0.95 * glint;
    }

    PointOut out;
    out.position = float4(pos, 0.0, 1.0);
    float alpha = min(1.0, col.a * twinkle * clamp(u.intensity, 0.55, 1.55));
    out.color = float4(col.rgb * alpha, alpha);
    out.pointSize = max(1.2, p.params.x * u.scale * (p.params.w > 0.5 ? (0.85 + 0.45 * twinkle) : 1.0));
    out.softness = p.params.w > 0.5 ? 3.8 : 3.2;
    return out;
}

fragment float4 stardustFragment(
    PointOut in [[stage_in]],
    float2 pointCoord [[point_coord]]
) {
    float2 d = pointCoord - float2(0.5);
    float r2 = dot(d, d);
    if (r2 > 0.25) discard_fragment();
    float core = exp(-r2 * in.softness * 4.0);
    return float4(in.color.rgb * core, in.color.a * core);
}

// Pass 2A: Neon Album-Tinted Halo Bloom behind Particle-Formed Lyrics
vertex PointOut lyricHaloVertex(
    const device LyricParticle *particles [[buffer(0)]],
    constant Uniforms &u [[buffer(1)]],
    uint vid [[vertex_id]]
) {
    LyricParticle p = particles[vid];
    PointOut out;
    if (p.params.z < 0.5 || u.lyricOpacity <= 0.005 || (vid % 3 != 0)) {
        out.position = float4(2.5, 2.5, 0.0, 1.0);
        out.color = float4(0.0);
        out.pointSize = 1.0;
        out.softness = 3.0;
        return out;
    }

    float m = smoothstep01(u.lyricMorph);
    float2 pos = mix(p.fromPos, p.toPos, m);
    float burst = sin(m * 3.14159265);
    float swirlA = p.params.y * 6.2831853 + m * 2.2;
    pos += float2(cos(swirlA), sin(swirlA)) * (burst * 0.065);

    float micro = 0.0022;
    pos.x += sin(u.time * 2.4 + p.params.y * 19.0) * micro;
    pos.y += cos(u.time * 2.0 + p.params.y * 15.0) * micro;

    float alpha = 0.165 * u.lyricOpacity * clamp(u.intensity, 0.60, 1.40);
    float3 haloCol = mix(u.accent.rgb, float3(1.0, 0.92, 0.96), 0.14);

    out.position = float4(pos, 0.0, 1.0);
    out.color = float4(haloCol * alpha, alpha);
    out.pointSize = (9.5 + p.params.x * 2.0) * u.scale;
    out.softness = 3.0;
    return out;
}

// Pass 2B: 10,000 Ultra-Fine Luminous Micro-Stardust Lyric Grains
vertex PointOut lyricCoreVertex(
    const device LyricParticle *particles [[buffer(0)]],
    constant Uniforms &u [[buffer(1)]],
    uint vid [[vertex_id]]
) {
    LyricParticle p = particles[vid];
    PointOut out;
    if (p.params.z < 0.5 || u.lyricOpacity <= 0.005) {
        out.position = float4(2.5, 2.5, 0.0, 1.0);
        out.color = float4(0.0);
        out.pointSize = 1.0;
        out.softness = 5.0;
        return out;
    }

    float m = smoothstep01(u.lyricMorph);
    float2 pos = mix(p.fromPos, p.toPos, m);
    float burst = sin(m * 3.14159265);
    float swirlA = p.params.y * 6.2831853 + m * 2.6;
    pos += float2(cos(swirlA), sin(swirlA)) * (burst * 0.075);

    float t = u.time * 2.6 + p.params.y * 31.4159;
    pos.x += sin(t) * 0.0014;
    pos.y += cos(t * 0.87) * 0.0014;

    float sparkle = 0.72 + 0.28 * sin(u.time * 4.5 + p.params.y * 43.0);
    float brightFlash = pow(max(0.0, 0.5 + 0.5 * sin(u.time * 3.2 + p.params.y * 67.0)), 7.0);

    float3 tint = mix(u.accent.rgb, float3(1.0, 0.96, 0.99), 0.44 + 0.42 * brightFlash);
    float alpha = (0.82 + 0.18 * sparkle) * u.lyricOpacity;

    out.position = float4(pos, 0.0, 1.0);
    out.color = float4(tint * alpha, alpha);
    out.pointSize = max(1.3, (1.35 + p.params.x * 1.05 + brightFlash * 0.85) * u.scale);
    out.softness = 5.2;
    return out;
}

fragment float4 lyricFragment(
    PointOut in [[stage_in]],
    float2 pointCoord [[point_coord]]
) {
    float2 d = pointCoord - float2(0.5);
    float r2 = dot(d, d);
    if (r2 > 0.25) discard_fragment();
    float w = exp(-r2 * in.softness * 4.0);
    return float4(in.color.rgb * w, in.color.a * w);
}
"""#

// MARK: - Non-Interactive Transparent MTKView

private final class VinylMetalMTKView: MTKView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override var isOpaque: Bool { false }
}

// MARK: - Metal Renderer (60fps GPU Stardust + 4 Forms + Particle Lyrics)

@MainActor
private final class VinylMetalParticleRenderer: NSObject, MTKViewDelegate {
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let nebulaPipeline: MTLRenderPipelineState
    private let stardustPipeline: MTLRenderPipelineState
    private let lyricHaloPipeline: MTLRenderPipelineState
    private let lyricCorePipeline: MTLRenderPipelineState

    private let maxStardustCount: Int
    private let maxLyricCount: Int
    private var stardustBuffer: MTLBuffer
    private var lyricBuffer: MTLBuffer

    private var stardustParticles: [MetalStardustParticle]
    private var lyricParticles: [MetalLyricParticle]

    private var startTime: CFTimeInterval = CACurrentMediaTime()
    private var albumMorphStart: CFTimeInterval = 0
    private var lyricMorphStart: CFTimeInterval = 0
    private var formMorphStart: CFTimeInterval = 0

    private var currentForm: VinylParticleForm = .stardust
    private var previousForm: VinylParticleForm = .stardust

    private var currentAlbumKey: String = ""
    private var currentHasArtwork: Bool = false
    private var currentArtworkToken: ObjectIdentifier?
    private var currentLyricText: String = ""
    private var accentColor: SIMD4<Float> = SIMD4<Float>(0.92, 0.42, 0.56, 1.0)
    private var targetAccentColor: SIMD4<Float> = SIMD4<Float>(0.92, 0.42, 0.56, 1.0)

    var isPlaying: Bool = false
    var showLyrics: Bool = false
    var intensity: Float = 1.0

    private var currentLyricOpacity: Float = 0.0
    private var albumSampleTask: Task<Void, Never>?
    private var lyricSampleTask: Task<Void, Never>?

    init?(mtkView: MTKView) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else { return nil }
        self.device = device
        self.commandQueue = queue

        let simplified = LegacyMacPerf.isSimplifiedActive
        self.maxStardustCount = simplified ? 10_000 : 40_000
        self.maxLyricCount = simplified ? 3_200 : 10_000

        mtkView.device = device
        mtkView.colorPixelFormat = .bgra8Unorm
        mtkView.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        mtkView.framebufferOnly = true
        mtkView.preferredFramesPerSecond = simplified ? 30 : 60
        mtkView.layer?.isOpaque = false
        mtkView.layer?.backgroundColor = NSColor.clear.cgColor

        do {
            let library = try device.makeLibrary(source: vinylMetalShaderSource, options: nil)
            func makePipeline(vertex: String, fragment: String) throws -> MTLRenderPipelineState {
                let desc = MTLRenderPipelineDescriptor()
                desc.vertexFunction = library.makeFunction(name: vertex)
                desc.fragmentFunction = library.makeFunction(name: fragment)
                desc.colorAttachments[0].pixelFormat = mtkView.colorPixelFormat
                desc.colorAttachments[0].isBlendingEnabled = true
                desc.colorAttachments[0].rgbBlendOperation = .add
                desc.colorAttachments[0].alphaBlendOperation = .add
                desc.colorAttachments[0].sourceRGBBlendFactor = .one
                desc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
                desc.colorAttachments[0].sourceAlphaBlendFactor = .one
                desc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
                return try device.makeRenderPipelineState(descriptor: desc)
            }
            self.nebulaPipeline = try makePipeline(vertex: "nebulaVertex", fragment: "nebulaFragment")
            self.stardustPipeline = try makePipeline(vertex: "stardustVertex", fragment: "stardustFragment")

            func makeAdditivePipeline(vertex: String, fragment: String) throws -> MTLRenderPipelineState {
                let desc = MTLRenderPipelineDescriptor()
                desc.vertexFunction = library.makeFunction(name: vertex)
                desc.fragmentFunction = library.makeFunction(name: fragment)
                desc.colorAttachments[0].pixelFormat = mtkView.colorPixelFormat
                desc.colorAttachments[0].isBlendingEnabled = true
                desc.colorAttachments[0].rgbBlendOperation = .add
                desc.colorAttachments[0].alphaBlendOperation = .add
                desc.colorAttachments[0].sourceRGBBlendFactor = .one
                desc.colorAttachments[0].destinationRGBBlendFactor = .one
                desc.colorAttachments[0].sourceAlphaBlendFactor = .one
                desc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
                return try device.makeRenderPipelineState(descriptor: desc)
            }
            self.lyricHaloPipeline = try makeAdditivePipeline(vertex: "lyricHaloVertex", fragment: "lyricFragment")
            self.lyricCorePipeline = try makePipeline(vertex: "lyricCoreVertex", fragment: "lyricFragment")
        } catch {
            return nil
        }

        self.stardustParticles = Self.makeInitialCosmicStardust(count: maxStardustCount)
        self.lyricParticles = (0..<maxLyricCount).map { i in
            let a = Float(i) * 2.3999632
            let r = 0.25 + Float((i * 37) % 100) * 0.006
            let p = SIMD2<Float>(cos(a) * r, sin(a) * r * 0.45)
            return MetalLyricParticle(
                fromPos: p,
                toPos: p,
                params: SIMD4<Float>(0.5 + Float(i % 7) * 0.14, Float((i * 53) % 1000) / 1000.0, 0.0, 0.0)
            )
        }

        guard let sBuf = device.makeBuffer(
                bytes: stardustParticles,
                length: MemoryLayout<MetalStardustParticle>.stride * maxStardustCount,
                options: .storageModeShared
              ),
              let lBuf = device.makeBuffer(
                bytes: lyricParticles,
                length: MemoryLayout<MetalLyricParticle>.stride * maxLyricCount,
                options: .storageModeShared
              ) else { return nil }
        self.stardustBuffer = sBuf
        self.lyricBuffer = lBuf

        super.init()
        mtkView.delegate = self
    }

    func updateForm(_ next: VinylParticleForm) {
        guard next != currentForm else { return }
        previousForm = currentForm
        currentForm = next
        formMorphStart = CACurrentMediaTime()
    }

    func updateAlbum(artwork: NSImage?, albumKey: String) {
        let hasArt = artwork != nil
        let token = artwork.map(ObjectIdentifier.init)
        // If album switched and new cover is still fetching (artwork == nil), wait briefly instead of
        // freezing on stale/cosmic particles; the moment the real NSImage arrives, token changes and resamples!
        if albumKey != currentAlbumKey && !hasArt {
            currentAlbumKey = albumKey
            currentHasArtwork = false
            currentArtworkToken = nil
            return
        }
        guard albumKey != currentAlbumKey || token != currentArtworkToken || (hasArt && !currentHasArtwork) else { return }
        currentAlbumKey = albumKey
        currentHasArtwork = hasArt
        currentArtworkToken = token

        let cgImage: CGImage?
        if let artwork {
            var rect = NSRect(origin: .zero, size: artwork.size)
            cgImage = artwork.cgImage(forProposedRect: &rect, context: nil, hints: nil)
        } else {
            cgImage = nil
        }

        let targetCount = maxStardustCount
        albumSampleTask?.cancel()
        albumSampleTask = Task.detached(priority: .userInitiated) { [weak self] in
            let sampled = Self.sampleAlbumStardust(cgImage: cgImage, totalCount: targetCount)
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.applySampledStardust(sampled.points, accent: sampled.accent)
            }
        }
    }

    func updateLyrics(text: String, enabled: Bool) {
        showLyrics = enabled
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard enabled else { return }
        guard trimmed != currentLyricText else { return }
        currentLyricText = trimmed

        let targetCount = maxLyricCount
        lyricSampleTask?.cancel()
        if trimmed.isEmpty {
            applySampledLyrics([])
            return
        }
        lyricSampleTask = Task.detached(priority: .userInitiated) { [weak self] in
            let points = Self.rasterizeLyricParticles(text: trimmed, maxCount: targetCount)
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.applySampledLyrics(points)
            }
        }
    }

    private func applySampledStardust(_ next: [(pos: SIMD2<Float>, col: SIMD4<Float>, size: Float, kind: Float)], accent: SIMD4<Float>) {
        let now = CACurrentMediaTime()
        let prevMorph = min(1.0, max(0.0, Float((now - albumMorphStart) / 1.05)))
        let smoothPrev = prevMorph * prevMorph * (3.0 - 2.0 * prevMorph)

        let count = min(stardustParticles.count, next.count)
        for i in 0..<count {
            let old = stardustParticles[i]
            let curPos = simd_mix(old.pos0, old.pos1, SIMD2<Float>(repeating: smoothPrev))
            let curCol = simd_mix(old.col0, old.col1, SIMD4<Float>(repeating: smoothPrev))
            let n = next[i]
            stardustParticles[i] = MetalStardustParticle(
                pos0: curPos,
                pos1: n.pos,
                col0: curCol,
                col1: n.col,
                params: SIMD4<Float>(n.size, old.params.y, old.params.z, n.kind)
            )
        }
        stardustParticles.withUnsafeBytes { raw in
            if let base = raw.baseAddress {
                memcpy(stardustBuffer.contents(), base, raw.count)
            }
        }
        targetAccentColor = accent
        albumMorphStart = now
    }

    private func applySampledLyrics(_ points: [SIMD2<Float>]) {
        let now = CACurrentMediaTime()
        let prevMorph = min(1.0, max(0.0, Float((now - lyricMorphStart) / 0.72)))
        let smoothPrev = prevMorph * prevMorph * (3.0 - 2.0 * prevMorph)

        for i in 0..<lyricParticles.count {
            let old = lyricParticles[i]
            let curPos = simd_mix(old.fromPos, old.toPos, SIMD2<Float>(repeating: smoothPrev))
            if i < points.count {
                let target = points[i]
                let startPos: SIMD2<Float> = old.params.z > 0.5
                    ? curPos
                    : SIMD2<Float>(
                        target.x + cos(old.params.y * 6.28318) * 0.14,
                        target.y + sin(old.params.y * 6.28318) * 0.08
                    )
                lyricParticles[i] = MetalLyricParticle(
                    fromPos: startPos,
                    toPos: target,
                    params: SIMD4<Float>(old.params.x, old.params.y, 1.0, 1.0)
                )
            } else {
                lyricParticles[i] = MetalLyricParticle(
                    fromPos: curPos,
                    toPos: curPos,
                    params: SIMD4<Float>(old.params.x, old.params.y, 0.0, 0.0)
                )
            }
        }
        lyricParticles.withUnsafeBytes { raw in
            if let base = raw.baseAddress {
                memcpy(lyricBuffer.contents(), base, raw.count)
            }
        }
        lyricMorphStart = now
    }

    // MARK: MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let drawable = view.currentDrawable,
              let rpd = view.currentRenderPassDescriptor,
              let cmd = commandQueue.makeCommandBuffer(),
              let encoder = cmd.makeRenderCommandEncoder(descriptor: rpd) else { return }

        let now = CACurrentMediaTime()
        let elapsed = Float(now - startTime)
        let morph = albumMorphStart > 0 ? min(1.0, max(0.0, Float((now - albumMorphStart) / 1.05))) : 1.0
        let lyricMorph = lyricMorphStart > 0 ? min(1.0, max(0.0, Float((now - lyricMorphStart) / 0.72))) : 1.0
        let formMorph = formMorphStart > 0 ? min(1.0, max(0.0, Float((now - formMorphStart) / 0.95))) : 1.0

        let targetOp: Float = (showLyrics && !currentLyricText.isEmpty) ? 1.0 : 0.0
        currentLyricOpacity += (targetOp - currentLyricOpacity) * 0.12
        accentColor = simd_mix(accentColor, targetAccentColor, SIMD4<Float>(repeating: 0.06))

        let scale = Float(view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0)
        let aspect = Float(max(1.0, view.drawableSize.width) / max(1.0, view.drawableSize.height))

        var uniforms = MetalBackdropUniforms(
            time: elapsed,
            morph: morph,
            lyricMorph: lyricMorph,
            lyricOpacity: currentLyricOpacity,
            playing: isPlaying ? 1.0 : 0.0,
            intensity: intensity,
            scale: scale,
            aspect: aspect,
            formFrom: previousForm.shaderIndex,
            formTo: currentForm.shaderIndex,
            formMorph: formMorph,
            pad0: 0,
            accent: accentColor
        )

        // 0. Draw Monumental Volumetric Cosmic Nebula & Gravitational Accretion Ring
        encoder.setRenderPipelineState(nebulaPipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<MetalBackdropUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        // 1. Draw 40,000 Ultra-Fine Album Stardust Micro-Particles
        encoder.setRenderPipelineState(stardustPipeline)
        encoder.setVertexBuffer(stardustBuffer, offset: 0, index: 0)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<MetalBackdropUniforms>.stride, index: 1)
        encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: maxStardustCount)

        // 2. Draw Particle-Formed Glowing Lyrics (2-Pass Halo + Crisp Stardust Core)
        if currentLyricOpacity > 0.008 {
            encoder.setRenderPipelineState(lyricHaloPipeline)
            encoder.setVertexBuffer(lyricBuffer, offset: 0, index: 0)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<MetalBackdropUniforms>.stride, index: 1)
            encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: maxLyricCount)

            encoder.setRenderPipelineState(lyricCorePipeline)
            encoder.setVertexBuffer(lyricBuffer, offset: 0, index: 0)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<MetalBackdropUniforms>.stride, index: 1)
            encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: maxLyricCount)
        }

        encoder.endEncoding()
        cmd.present(drawable)
        cmd.commit()
    }

    // MARK: High-Density Album Cover & Lyric Samplers (Off-Main-Thread)

    private nonisolated static func hash01(_ seed: UInt32) -> Float {
        var x = seed &* 747796405 &+ 2891336453
        x = ((x >> ((x >> 28) &+ 4)) ^ x) &* 277803737
        x = (x >> 22) ^ x
        return Float(x & 0x00FFFFFF) / Float(0x01000000)
    }

    private static func makeInitialCosmicStardust(count: Int) -> [MetalStardustParticle] {
        var out: [MetalStardustParticle] = []
        out.reserveCapacity(count)
        for i in 0..<count {
            let s = UInt32(i &+ 1)
            let x = hash01(s &* 13) * 2.16 - 1.08
            let y = hash01(s &* 29) * 2.16 - 1.08
            let isStar: Float = (i % 10 == 0) ? 1.0 : 0.0
            let lum: Float = isStar > 0.5 ? (0.55 + hash01(s &* 41) * 0.40) : (0.10 + hash01(s &* 41) * 0.25)
            let col = SIMD4<Float>(lum * 0.78, lum * 0.85, lum * 1.0, lum * (isStar > 0.5 ? 0.80 : 0.42))
            let size: Float = isStar > 0.5 ? (1.6 + hash01(s &* 59) * 1.4) : (0.9 + hash01(s &* 59) * 0.9)
            out.append(MetalStardustParticle(
                pos0: SIMD2<Float>(x, y),
                pos1: SIMD2<Float>(x, y),
                col0: col,
                col1: col,
                params: SIMD4<Float>(size, hash01(s &* 71), 0.5 + hash01(s &* 83) * 0.9, isStar)
            ))
        }
        return out
    }

    private nonisolated static func sampleAlbumStardust(
        cgImage: CGImage?,
        totalCount: Int
    ) -> (points: [(pos: SIMD2<Float>, col: SIMD4<Float>, size: Float, kind: Float)], accent: SIMD4<Float>) {
        let starCount = max(800, totalCount / 10)
        let dustCount = totalCount - starCount

        var result: [(pos: SIMD2<Float>, col: SIMD4<Float>, size: Float, kind: Float)] = []
        result.reserveCapacity(totalCount)

        var accent = SIMD4<Float>(0.90, 0.42, 0.58, 1.0)

        if let cgImage {
            let aspect: Float = 16.0 / 10.0
            let cols = max(60, Int(sqrt(Float(dustCount) * aspect)))
            let rows = max(40, dustCount / cols)
            var pixels = [UInt8](repeating: 0, count: cols * rows * 4)

            if let ctx = CGContext(
                data: &pixels,
                width: cols,
                height: rows,
                bitsPerComponent: 8,
                bytesPerRow: cols * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) {
                ctx.interpolationQuality = .medium
                let iw = CGFloat(cgImage.width)
                let ih = CGFloat(cgImage.height)
                let minScale = min(CGFloat(cols) / max(1, iw), CGFloat(rows) / max(1, ih))
                let maxScale = max(CGFloat(cols) / max(1, iw), CGFloat(rows) / max(1, ih))
                let scale = minScale + (maxScale - minScale) * 0.45
                let dw = iw * scale
                let dh = ih * scale
                let drawRect = CGRect(x: (CGFloat(cols) - dw) * 0.5, y: (CGFloat(rows) - dh) * 0.5, width: dw, height: dh)
                ctx.draw(cgImage, in: drawRect)
            }

            // Weighted dominant saturated album color (never fooled by a single outlier pixel)
            var sumR: Float = 0, sumG: Float = 0, sumB: Float = 0, weightSum: Float = 0

            let cellW = 2.16 / Float(cols)
            let cellH = 2.16 / Float(rows)

            var idx = 0
            for r in 0..<rows {
                for c in 0..<cols {
                    guard idx < dustCount else { break }
                    let pOff = (r * cols + c) * 4
                    let rr = Float(pixels[pOff]) / 255.0
                    let gg = Float(pixels[pOff + 1]) / 255.0
                    let bb = Float(pixels[pOff + 2]) / 255.0

                    let maxC = max(rr, max(gg, bb))
                    let minC = min(rr, min(gg, bb))
                    let sat = maxC > 0.001 ? (maxC - minC) / maxC : 0
                    let lum = 0.299 * rr + 0.587 * gg + 0.114 * bb

                    if maxC > 0.12 {
                        let w = (sat * sat * 2.4 + 0.12) * (0.25 + lum)
                        sumR += rr * w
                        sumG += gg * w
                        sumB += bb * w
                        weightSum += w
                    }

                    let seed = UInt32(idx &* 17 &+ 31)
                    let jx = (hash01(seed &* 13) - 0.5) * cellW * 1.55
                    let jy = (hash01(seed &* 29) - 0.5) * cellH * 1.55
                    let nx = -1.08 + (Float(c) + 0.5) * cellW + jx
                    let ny = 1.08 - (Float(r) + 0.5) * cellH + jy

                    // Vivid album-color saturation boost so the stardust cloud feels rich & heavy
                    let satBoost: Float = 1.38
                    let boostR = min(1.0, max(0.0, lum + (rr - lum) * satBoost) * 1.24 + 0.04)
                    let boostG = min(1.0, max(0.0, lum + (gg - lum) * satBoost) * 1.24 + 0.04)
                    let boostB = min(1.0, max(0.0, lum + (bb - lum) * satBoost) * 1.24 + 0.04)

                    let radialDist = hypot(nx * 0.85, ny * 0.95)
                    let vignette = max(0.32, 1.0 - max(0.0, radialDist - 0.42) * 0.52)
                    let alpha = min(0.95, (0.26 + pow(lum, 0.62) * 0.86) * vignette)
                    let grainSize: Float = 1.45 + pow(lum, 0.85) * 2.15 + hash01(seed &* 43) * 0.75

                    result.append((
                        pos: SIMD2<Float>(nx, ny),
                        col: SIMD4<Float>(boostR, boostG, boostB, alpha),
                        size: grainSize,
                        kind: 0.0
                    ))
                    idx += 1
                }
            }

            if weightSum > 0.001 {
                let avgR = sumR / weightSum
                let avgG = sumG / weightSum
                let avgB = sumB / weightSum
                let avgLum = 0.299 * avgR + 0.587 * avgG + 0.114 * avgB
                let vividR = max(0.0, avgLum + (avgR - avgLum) * 1.45)
                let vividG = max(0.0, avgLum + (avgG - avgLum) * 1.45)
                let vividB = max(0.0, avgLum + (avgB - avgLum) * 1.45)
                let peak = max(0.35, max(vividR, max(vividG, vividB)))
                let scale = 0.96 / peak
                accent = SIMD4<Float>(
                    min(1.0, vividR * scale + 0.06),
                    min(1.0, vividG * scale + 0.04),
                    min(1.0, vividB * scale + 0.06),
                    1.0
                )
            }
        }

        while result.count < totalCount {
            let i = result.count
            let seed = UInt32(i &* 37 &+ 101)
            let isPinpointStar: Float = i >= dustCount ? 1.0 : 0.0
            let nx = hash01(seed &* 13) * 2.12 - 1.06
            let ny = hash01(seed &* 29) * 2.12 - 1.06
            if isPinpointStar > 0.5 {
                let mixAmt = hash01(seed &* 47) * 0.35
                let r = accent.x * mixAmt + (1.0 - mixAmt) * (0.86 + hash01(seed &* 53) * 0.14)
                let g = accent.y * mixAmt + (1.0 - mixAmt) * (0.91 + hash01(seed &* 59) * 0.09)
                let b = accent.z * mixAmt + (1.0 - mixAmt) * 1.0
                let bright = hash01(seed &* 67)
                let isHeroStar = bright > 0.92
                let size: Float = isHeroStar ? (2.2 + bright * 1.3) : (1.0 + bright * 1.1)
                let alpha: Float = isHeroStar ? 0.92 : (0.35 + bright * 0.45)
                result.append((
                    pos: SIMD2<Float>(nx, ny),
                    col: SIMD4<Float>(r, g, b, alpha),
                    size: size,
                    kind: 1.0
                ))
            } else {
                result.append((
                    pos: SIMD2<Float>(nx, ny),
                    col: SIMD4<Float>(accent.x * 0.5, accent.y * 0.5, accent.z * 0.5, 0.14),
                    size: 1.0,
                    kind: 0.0
                ))
            }
        }

        return (result, accent)
    }

    private nonisolated static func rasterizeLyricParticles(text: String, maxCount: Int) -> [SIMD2<Float>] {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return [] }

        let display = formatTwoLines(cleaned)

        let width = 1120
        let height = 320
        var alphaPixels = [UInt8](repeating: 0, count: width * height)

        guard let ctx = CGContext(
            data: &alphaPixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return [] }

        ctx.setFillColor(gray: 0, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        let lineCount = display.components(separatedBy: "\n").count
        let maxLineChars = display.components(separatedBy: "\n").map(\.count).max() ?? display.count
        let fontSize: CGFloat
        if maxLineChars <= 10 {
            fontSize = lineCount > 1 ? 82 : 96
        } else if maxLineChars <= 18 {
            fontSize = lineCount > 1 ? 74 : 84
        } else if maxLineChars <= 26 {
            fontSize = lineCount > 1 ? 62 : 70
        } else {
            fontSize = 50
        }

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineSpacing = 14
        paragraph.lineBreakMode = .byWordWrapping

        let font = NSFont.systemFont(ofSize: fontSize, weight: .heavy)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white,
            .paragraphStyle: paragraph,
            .kern: 1.2
        ]

        let attrStr = NSAttributedString(string: display, attributes: attrs)
        let bounds = attrStr.boundingRect(
            with: NSSize(width: CGFloat(width - 80), height: CGFloat(height - 20)),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )
        let drawRect = CGRect(
            x: 40,
            y: max(10, (CGFloat(height) - bounds.height) * 0.5),
            width: CGFloat(width - 80),
            height: min(CGFloat(height - 20), bounds.height + 16)
        )

        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx
        attrStr.draw(with: drawRect, options: [.usesLineFragmentOrigin, .usesFontLeading])
        NSGraphicsContext.restoreGraphicsState()

        var rawPoints: [SIMD2<Float>] = []
        rawPoints.reserveCapacity(maxCount * 2)
        for y in stride(from: 2, to: height - 2, by: 2) {
            let rowOff = y * width
            for x in stride(from: 2, to: width - 2, by: 2) {
                if alphaPixels[rowOff + x] > 70 {
                    let seed = UInt32((y &* width &+ x) &* 13 &+ 7)
                    let jx = (hash01(seed) - 0.5) * 1.8
                    let jy = (hash01(seed &* 19) - 0.5) * 1.8
                    let nx = ((Float(x) + jx) / Float(width) - 0.5) * 1.24
                    // Row 0 of CGContext memory is the TOP of the glyph; negate Y for Metal NDC (+1 = top).
                    // Place cleanly in the upper open sky band (ny ≈ 0.44...0.82) above the 3D vinyl & magic circle.
                    let ny = 0.63 - ((Float(y) + jy) / Float(height) - 0.5) * 0.38
                    rawPoints.append(SIMD2<Float>(nx, ny))
                }
            }
        }

        guard !rawPoints.isEmpty else { return [] }
        if rawPoints.count <= maxCount { return rawPoints }

        var sampled: [SIMD2<Float>] = []
        sampled.reserveCapacity(maxCount)
        let step = Double(rawPoints.count) / Double(maxCount)
        for i in 0..<maxCount {
            let idx = min(rawPoints.count - 1, Int(Double(i) * step))
            sampled.append(rawPoints[idx])
        }
        return sampled
    }

    private nonisolated static func formatTwoLines(_ text: String) -> String {
        if text.contains("\n") { return text }
        let words = text.split(separator: " ")
        if words.count >= 4 {
            let mid = words.count / 2
            let first = words[..<mid].joined(separator: " ")
            let second = words[mid...].joined(separator: " ")
            return "\(first)\n\(second)"
        }
        if text.count > 14 && words.count == 1 {
            let mid = text.index(text.startIndex, offsetBy: text.count / 2)
            return "\(text[..<mid])\n\(text[mid...])"
        }
        return text
    }
}

// MARK: - SwiftUI Bridge

private struct VinylMetalParticleView: NSViewRepresentable {
    let artwork: NSImage?
    let albumKey: String
    let form: VinylParticleForm
    let isPlaying: Bool
    let showLyrics: Bool
    let lyricText: String
    let intensity: Double

    final class Coordinator {
        var renderer: VinylMetalParticleRenderer?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> MTKView {
        let view = VinylMetalMTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.wantsLayer = true
        view.layer?.isOpaque = false
        view.layer?.backgroundColor = NSColor.clear.cgColor
        if let renderer = VinylMetalParticleRenderer(mtkView: view) {
            context.coordinator.renderer = renderer
            renderer.isPlaying = isPlaying
            renderer.intensity = Float(intensity)
            renderer.updateForm(form)
            renderer.updateAlbum(artwork: artwork, albumKey: albumKey)
            renderer.updateLyrics(text: lyricText, enabled: showLyrics)
        }
        return view
    }

    func updateNSView(_ nsView: MTKView, context: Context) {
        guard let renderer = context.coordinator.renderer else { return }
        renderer.isPlaying = isPlaying
        renderer.intensity = Float(intensity)
        renderer.updateForm(form)
        renderer.updateAlbum(artwork: artwork, albumKey: albumKey)
        renderer.updateLyrics(text: lyricText, enabled: showLyrics)
    }
}

// MARK: - Public Flagship Spatial Particle Backdrop

struct VinylSpatialBackdropView: View {
    let artwork: NSImage?
    let albumKey: String
    let form: VinylParticleForm
    let isPlaying: Bool
    let isPlaybackStage: Bool
    let showParticleLyrics: Bool
    let lyricText: String
    let intensity: Double

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color(red: 0.018, green: 0.020, blue: 0.032)

                if let artwork {
                    Image(nsImage: artwork)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .scaleEffect(1.18)
                        .clipped()
                        .blur(radius: LegacyMacPerf.isSimplifiedActive ? 34 : 68)
                        .saturation(1.22)
                        .opacity(min(0.42, max(0.18, 0.28 * intensity)))
                        .animation(.easeInOut(duration: 0.9), value: albumKey)
                }

                RadialGradient(
                    colors: [
                        Color.clear,
                        Color.black.opacity(0.32),
                        Color.black.opacity(0.76)
                    ],
                    center: .center,
                    startRadius: 120,
                    endRadius: max(geo.size.width, geo.size.height) * 0.72
                )

                VinylMetalParticleView(
                    artwork: artwork,
                    albumKey: albumKey,
                    form: form,
                    isPlaying: isPlaying,
                    showLyrics: showParticleLyrics && isPlaybackStage,
                    lyricText: lyricText,
                    intensity: intensity
                )
                .frame(width: geo.size.width, height: geo.size.height)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}
