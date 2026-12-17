// GPU WebGL2 (GLSL ES 3.00) Monumental Volumetric Space & 3D Perspective Particle Shaders
// Pass 1: Full-screen Volumetric Raymarched / Domain-Warped FBM Monumental Environment
// Pass 2: 4,500+ True 3D Perspective GPU Particle Cloud (zero CPU per-particle loops)

export const FULLSCREEN_VERT = `#version 300 es
precision highp float;
const vec2 POS[3] = vec2[3](
  vec2(-1.0, -1.0),
  vec2( 3.0, -1.0),
  vec2(-1.0,  3.0)
);
out vec2 vUv;
void main() {
  vec2 p = POS[gl_VertexID];
  vUv = p * 0.5 + 0.5;
  gl_Position = vec4(p, 0.0, 1.0);
}
`

export const VOLUMETRIC_FRAG = `#version 300 es
precision highp float;

in vec2 vUv;
out vec4 fragColor;

uniform vec2  uRes;
uniform float uTime;
uniform int   uStyle;      // 0: starlight, 1: sakura, 2: prism, 3: aurora, 4: sparks
uniform float uEnergy;     // 0..1 smooth audio-reactive energy
uniform float uPulse;      // 0..1 rhythmic music swell
uniform float uDensity;    // 0.1..1.0
uniform vec2  uMouse;      // -1..1 smooth camera parallax
uniform vec3  uAccent;     // 0..1 RGB theme accent
uniform float uDark;       // 1.0 dark mode, 0.0 light mode
uniform float uBass;       // 0..1 live FFT bass energy
uniform float uMid;        // 0..1 live FFT mid energy
uniform float uTreble;     // 0..1 live FFT treble energy
uniform float uBeat;       // 0..1 live kick transient impulse

// --- Fast, smooth procedural value noise & FBM ---
float hash21(vec2 p) {
  p = fract(p * vec2(234.34, 435.345));
  p += dot(p, p + 34.23);
  return fract(p.x * p.y);
}

float vnoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  float a = hash21(i);
  float b = hash21(i + vec2(1.0, 0.0));
  float c = hash21(i + vec2(0.0, 1.0));
  float d = hash21(i + vec2(1.0, 1.0));
  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

const mat2 ROT = mat2(0.80, -0.60, 0.60, 0.80);

float fbm(vec2 p) {
  float v = 0.0;
  float a = 0.52;
  for (int i = 0; i < 5; i++) {
    v += a * vnoise(p);
    p = ROT * p * 2.04 + vec2(17.1, 31.7);
    a *= 0.50;
  }
  return v;
}

float fbmFast(vec2 p) {
  float v = 0.0;
  float a = 0.54;
  for (int i = 0; i < 4; i++) {
    v += a * vnoise(p);
    p = ROT * p * 2.08 + vec2(9.2, 13.4);
    a *= 0.49;
  }
  return v;
}

// Filmic ACES tonemapper for cinematic dynamic range (never washes out into flat neon)
vec3 aces(vec3 x) {
  const float a = 2.51;
  const float b = 0.03;
  const float c = 2.43;
  const float d = 0.59;
  const float e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

// ============================================================================
// STYLE 0: GALACTIC COSMOS — Colossal Interstellar Milky Way + Planetary Limb
// ============================================================================
vec4 renderGalacticCosmos(vec2 uv, vec2 p, float t, float energy) {
  // Subtle observatory camera parallax
  vec2 cam = p + uMouse * vec2(-0.08, -0.05);

  // Tilt the colossal Milky Way galactic plane diagonally across the viewport
  float ang = -0.34;
  mat2 tilt = mat2(cos(ang), -sin(ang), sin(ang), cos(ang));
  vec2 g = tilt * (cam - vec2(0.04, 0.06));

  // Domain-warped cosmic nebula clouds stretching along the galactic plane
  vec2 q = vec2(
    fbmFast(g * 1.45 + vec2(t * 0.025, -t * 0.015)),
    fbmFast(g * 1.45 + vec2(-t * 0.018, t * 0.022) + vec2(5.2, 1.3))
  );
  float neb = fbm(g * 1.9 + q * 1.65 + vec2(t * 0.016, 0.0));
  float nebFine = fbmFast(g * 4.2 - q * 1.1 + vec2(0.0, -t * 0.02));

  // Galactic plane band & monumental core singularity
  float band = exp(-abs(g.y + (q.x - 0.5) * 0.34) * 3.1);
  float coreDist = length(g * vec2(0.72, 1.65));
  float coreGlow = exp(-coreDist * 2.55) * (1.15 + 0.35 * energy);
  float coreBlaze = exp(-coreDist * 7.5) * (1.3 + 0.5 * uPulse);

  // Dark interstellar dust absorption lane cutting dramatically across the bright core
  float dustNoise = fbmFast(g * 3.6 + q * 1.3 + vec2(2.4, -t * 0.01));
  float dustLane = exp(-abs(g.y + (dustNoise - 0.5) * 0.18) * 10.5) * smoothstep(0.32, 0.72, dustNoise);

  // Subtle monumental gravitational lensing arc circling the core
  float lensR = abs(length(g * vec2(0.86, 1.32)) - 0.34);
  float lensHalo = exp(-lensR * 32.0) * (0.28 + 0.22 * energy) * smoothstep(0.2, 0.9, neb);

  // Colossal curved planetary horizon limb glowing softly along the bottom abyss
  vec2 planetCenter = vec2(0.06 - uMouse.x * 0.05, -2.18 - uMouse.y * 0.04);
  float planetR = 1.62;
  float dPlanet = length(p - planetCenter) - planetR;
  float atmo = exp(-max(0.0, dPlanet) * 14.5) * smoothstep(-0.08, 0.0, dPlanet);
  float limbLine = exp(-abs(dPlanet) * 135.0) * 0.75;
  float planetMask = smoothstep(0.012, -0.018, dPlanet);

  // Color palette: deep astral indigo, cosmic sapphire, ionized accent violet, warm galactic core gold
  vec3 deepTint = mix(vec3(0.09, 0.16, 0.42), uAccent * 0.85, 0.42);
  vec3 ionized  = mix(vec3(0.24, 0.58, 0.98), uAccent * 1.25, 0.48);
  vec3 coreCol  = mix(vec3(1.00, 0.88, 0.72), vec3(0.82, 0.88, 1.00), 0.38);
  vec3 horizonC = mix(vec3(0.26, 0.72, 1.00), uAccent, 0.30);

  vec3 col = vec3(0.0);
  // Vast background nebula gas
  col += deepTint * pow(max(0.0001, neb), 1.7) * (0.58 + 0.85 * band);
  col += ionized * pow(max(0.0001, neb * nebFine), 1.35) * band * (1.25 + 0.35 * energy);
  // Luminous galactic core
  col += mix(ionized, coreCol, 0.65) * coreGlow * (0.65 + 0.55 * neb);
  col += coreCol * coreBlaze * 0.85;
  col += mix(vec3(0.75, 0.88, 1.0), uAccent, 0.35) * lensHalo;
  // Carve dramatic dark dust rifts
  col *= (1.0 - 0.62 * dustLane * band);
  // Occlude slightly over the dark planet silhouette & ignite its Rayleigh atmospheric arc
  col *= (1.0 - 0.72 * planetMask);
  col += horizonC * atmo * (0.72 + 0.28 * energy);
  col += mix(vec3(0.86, 0.95, 1.0), horizonC, 0.35) * limbLine * (0.65 + 0.35 * uPulse);

  float densityBoost = 0.65 + 0.55 * uDensity;
  col *= densityBoost;

  if (uDark < 0.5) {
    // Rich sunlit sapphire-cobalt Milky Way & crisp glacial planetary horizon in Daylight Mode
    vec3 dayDeep = mix(vec3(0.14, 0.28, 0.68), uAccent * 0.85, 0.40);
    vec3 dayMid  = mix(vec3(0.22, 0.48, 0.92), uAccent, 0.35);
    vec3 dayCore = mix(vec3(0.42, 0.30, 0.86), vec3(0.18, 0.54, 0.95), 0.5);
    vec3 dayCol  = mix(dayDeep, dayMid, clamp(band * 0.7 + neb * 0.5, 0.0, 1.0));
    dayCol = mix(dayCol, dayCore, clamp(coreGlow * 0.65, 0.0, 1.0));
    dayCol = mix(dayCol, vec3(0.10, 0.45, 0.88), clamp(atmo + limbLine, 0.0, 1.0));
    float lum = clamp(dot(col, vec3(0.32, 0.50, 0.28)) * 1.45 + atmo * 0.55 + limbLine * 0.45, 0.0, 1.0);
    return vec4(dayCol, clamp(lum * 0.66, 0.0, 0.68));
  }

  col = aces(col * 0.92);
  float alpha = clamp(length(col) * 1.15, 0.0, 0.92);
  return vec4(col, alpha);
}

// ============================================================================
// STYLE 3: POLAR MAGNETOSPHERE AURORA — True 16-Step Raymarched 3D Curtains
// ============================================================================
vec4 renderMonumentalAurora(vec2 uv, vec2 p, float t, float energy) {
  vec2 cam = p + uMouse * vec2(-0.07, -0.04);

  // True 3D camera ray looking up into a vast 200 km tall Arctic magnetosphere sky
  vec3 ro = vec3(uMouse.x * 0.35, -0.35, -2.4);
  vec3 rd = normalize(vec3(cam.x * 1.05, cam.y * 0.88 + 0.24, 1.35));

  vec3 accum = vec3(0.0);
  float stepFade = 0.0;

  // Only march upward sky hemisphere cleanly above lower horizon
  float skyMask = smoothstep(-0.34, 0.12, rd.y);
  if (skyMask > 0.001) {
    // 16 volumetric slices marching outward through undulating 3D magnetic field curtains
    for (int i = 0; i < 16; i++) {
      float fi = float(i);
      float planeY = 0.55 + fi * 0.18;
      float dist = planeY / max(0.11, rd.y + 0.22);
      vec3 hit = ro + rd * dist;

      // Project onto immense horizontal magnetosphere sheet
      vec2 sp = hit.xz * 0.34;
      float wave1 = sin(sp.x * 1.35 + t * 0.22 + sin(sp.y * 0.9 - t * 0.14) * 1.4);
      float wave2 = cos(sp.x * 0.85 - sp.y * 1.25 + t * 0.16);
      float fold = sp.y * 0.72 + wave1 * 0.58 + wave2 * 0.36;

      // Crisp ribbon wall concentrated along magnetic fold curves
      float ribbon = exp(-abs(fold) * 2.45) + 0.65 * exp(-abs(fold - 1.55) * 2.8);

      // Fine vertical ionized curtain rays (dancing columns along the ribbon!)
      float rayNoise = fbmFast(vec2(sp.x * 4.8 + t * 0.28, sp.y * 1.2 - t * 0.10));
      float rays = smoothstep(0.24, 0.86, rayNoise);
      float shimmer = 0.65 + 0.35 * sin(sp.x * 9.5 + t * 1.4 + fi * 0.4);

      float alt = fi / 15.0; // 0 = bright lower oxygen crest, 1 = high magenta/violet crown
      float verticalEnv = smoothstep(0.0, 0.16, alt) * pow(max(0.0001, 1.0 - alt), 0.75);
      float distAtten = exp(-dist * 0.115);

      // Authentic atmospheric emission spectrum:
      // 557.7 nm vibrant emerald green -> electric polar cyan -> 630 nm upper violet-crimson
      vec3 cLow  = vec3(0.10, 0.96, 0.62);
      vec3 cMid  = mix(vec3(0.12, 0.76, 0.98), uAccent, 0.28);
      vec3 cHigh = mix(vec3(0.62, 0.24, 0.98), vec3(0.92, 0.30, 0.68), 0.35);
      vec3 emission = alt < 0.45
        ? mix(cLow, cMid, alt / 0.45)
        : mix(cMid, cHigh, (alt - 0.45) / 0.55);

      float weight = ribbon * rays * shimmer * verticalEnv * distAtten * 0.22;
      accum += emission * weight;
      stepFade += weight;
    }
  }

  // Distant arctic ice-field horizon reflection glow below the curtains
  float horizonBand = exp(-abs(cam.y + 0.44) * 7.5);
  vec3 iceReflect = mix(vec3(0.08, 0.52, 0.58), uAccent, 0.32) * horizonBand * (0.35 + 0.25 * energy);

  vec3 col = accum * skyMask * (1.05 + 0.48 * energy + 0.18 * uPulse) + iceReflect;
  col *= (0.68 + 0.52 * uDensity);

  if (uDark < 0.5) {
    // Vivid emerald-teal -> royal sapphire -> amethyst polar curtains readable in bright daylight
    vec3 dLow  = vec3(0.02, 0.64, 0.54);
    vec3 dMid  = mix(vec3(0.08, 0.48, 0.88), uAccent, 0.30);
    vec3 dHigh = mix(vec3(0.46, 0.22, 0.86), vec3(0.80, 0.24, 0.62), 0.35);
    vec3 dayAur = uv.y < 0.52
      ? mix(dLow, dMid, uv.y / 0.52)
      : mix(dMid, dHigh, (uv.y - 0.52) / 0.48);
    float strength = clamp(length(col) * 0.82, 0.0, 0.72);
    return vec4(dayAur, strength);
  }

  col = aces(col * 0.95);
  float alpha = clamp(length(col) * 1.12, 0.0, 0.90);
  return vec4(col, alpha);
}

// ============================================================================
// STYLE 2: CATHEDRAL PRISM MONOLITHS — Volumetric God-Rays & Optical Caustics
// ============================================================================
vec4 renderCathedralPrism(vec2 uv, vec2 p, float t, float energy) {
  vec2 cam = p + uMouse * vec2(-0.08, -0.05);

  // Colossal overhead diagonal light source descending into an immense crystal hall
  vec2 lightSrc = vec2(-0.55 + sin(t * 0.14) * 0.22 - uMouse.x * 0.10, 0.92);
  vec2 toP = cam - lightSrc;
  float ang = atan(toP.y, toP.x);
  float dist = length(toP);

  // Volumetric crepuscular god-rays fanning across the entire architectural space
  float rayA = fbmFast(vec2(ang * 7.5 + t * 0.08, dist * 0.65 - t * 0.06));
  float rayB = fbmFast(vec2(ang * 14.0 - t * 0.05, dist * 0.9));
  float godRays = pow(max(0.0001, clamp(rayA * 0.72 + rayB * 0.45, 0.0, 1.0)), 2.15) * exp(-dist * 0.52);

  // Giant slowly rotating refractive optical caustics (diamond-cut light dispersion)
  vec2 cUv = cam * 1.65;
  float cRot = t * 0.07;
  mat2 rm = mat2(cos(cRot), -sin(cRot), sin(cRot), cos(cRot));
  vec2 rp = rm * cUv;
  float w1 = sin(rp.x * 3.1 + sin(rp.y * 2.4 + t * 0.26) * 1.6);
  float w2 = cos(rp.y * 2.9 - cos(rp.x * 2.2 - t * 0.22) * 1.5);
  float caustic = pow(max(0.0001, 1.0 - abs(w1 + w2) * 0.68), 3.4);

  // Chromatic dispersion channels (subtle sapphire, pearl-white, amethyst prism split)
  float cR = pow(max(0.0001, 1.0 - abs(sin((rp.x + 0.03) * 3.1 + sin(rp.y * 2.4 + t * 0.26) * 1.6) + w2) * 0.68), 3.6);
  float cB = pow(max(0.0001, 1.0 - abs(sin((rp.x - 0.03) * 3.1 + sin(rp.y * 2.4 + t * 0.26) * 1.6) + w2) * 0.68), 3.6);
  vec3 prismLight = vec3(cR * 0.85, caustic * 0.92, cB * 1.12);

  // Monumental faint hexagonal crystal vault rings framing deep space
  vec2 hp = cam * vec2(1.0, 1.0) - vec2(0.0, -0.02);
  float hexD = max(abs(hp.x) * 0.866025 + abs(hp.y) * 0.5, abs(hp.y));
  float vault1 = exp(-abs(hexD - (0.58 + 0.03 * sin(t * 0.35))) * 52.0);
  float vault2 = exp(-abs(hexD - (0.86 + 0.02 * cos(t * 0.25))) * 46.0);
  float vaults = (vault1 * 0.45 + vault2 * 0.28) * (0.65 + 0.45 * godRays);

  vec3 shaftCol = mix(vec3(0.44, 0.72, 1.00), uAccent * 1.15, 0.48);
  vec3 causticCol = mix(vec3(0.86, 0.94, 1.00), uAccent, 0.34);

  vec3 col = vec3(0.0);
  col += shaftCol * godRays * (1.28 + 0.45 * energy + 0.20 * uPulse);
  col += prismLight * causticCol * (0.48 + 0.35 * godRays) * (0.9 + 0.35 * energy);
  col += mix(vec3(0.80, 0.92, 1.0), uAccent, 0.4) * vaults;

  col *= (0.66 + 0.52 * uDensity);

  if (uDark < 0.5) {
    // Sunlit architectural stained-glass cathedral shafts & jewel caustics in Daylight Mode
    vec3 dShaft = mix(vec3(0.16, 0.42, 0.88), uAccent, 0.48);
    vec3 dVault = mix(vec3(0.32, 0.24, 0.78), vec3(0.08, 0.52, 0.88), 0.5);
    vec3 dayPrism = mix(dShaft, dVault, clamp(caustic * 0.6 + vaults * 0.8, 0.0, 1.0));
    float a = clamp((godRays * 0.68 + caustic * 0.45 + vaults * 0.58) * (0.68 + 0.45 * uDensity), 0.0, 0.68);
    return vec4(dayPrism, a);
  }

  col = aces(col * 0.92);
  float alpha = clamp(length(col) * 1.08, 0.0, 0.88);
  return vec4(col, alpha);
}

// ============================================================================
// STYLE 5: MIND WONDERLAND — Serene Obsidian Sky-Mirror & Whisper Aurora
// ============================================================================
vec3 opalColor(float phase) {
  // Restrained, high-luxury deep-ocean & moonlit prism palette (zero loud cotton-candy pink)
  vec3 cSapphire = vec3(0.14, 0.44, 0.82);
  vec3 cTeal     = vec3(0.10, 0.64, 0.72);
  vec3 cIndigo   = vec3(0.34, 0.28, 0.78);
  float s = fract(phase);
  vec3 c = s < 0.5
    ? mix(cSapphire, cTeal, s * 2.0)
    : mix(cTeal, cIndigo, (s - 0.5) * 2.0);
  return mix(c, uAccent * 0.72, 0.22);
}

vec3 sampleWonderlandSky(vec2 sp, float t, float energy) {
  vec2 cam = sp + uMouse * vec2(-0.04, -0.025);
  vec2 w0 = vec2(
    fbmFast(cam * 1.10 + vec2(t * 0.015, -t * 0.008)),
    fbmFast(cam * 1.10 + vec2(-t * 0.012, t * 0.012) + vec2(4.1, 7.3))
  );
  // Calm horizontal silk mist — zero diagonal streaks, zero harsh slant
  float ribbonA = sin(cam.x * 1.45 + w0.x * 1.8 + t * 0.07);
  float curtainA = exp(-abs(cam.y - 0.16 - ribbonA * 0.10) * (4.4 - 0.5 * uMid)) * smoothstep(0.28, 0.88, w0.y);

  float ribbonB = cos(cam.x * 1.15 - w0.y * 1.5 - t * 0.05);
  float curtainB = exp(-abs(cam.y - 0.34 - ribbonB * 0.10) * 5.6) * smoothstep(0.32, 0.88, w0.x);

  vec3 colA = opalColor(0.22 + w0.x * 0.24 + t * 0.006);
  vec3 colB = opalColor(0.68 + w0.y * 0.22 - t * 0.005);

  vec3 sky = colA * curtainA * (0.52 + 0.24 * uMid + 0.18 * uBass);
  sky += colB * curtainB * (0.36 + 0.18 * uTreble + 0.12 * energy);
  return sky;
}

vec4 renderMindWonderland(vec2 uv, vec2 p, float t, float energy) {
  float aspect = uRes.x / max(1.0, uRes.y);
  float horizonY = 0.265 + uMouse.y * 0.016;

  vec3 col = vec3(0.0);
  if (uv.y >= horizonY) {
    col = sampleWonderlandSky(p, t, energy);
    float hGlow = exp(-abs(uv.y - horizonY) * 14.0);
    col += opalColor(0.35 + p.x * 0.08) * hGlow * (0.18 + 0.14 * uBass);
  } else {
    // Calm dark obsidian mirror lake with whisper-fine ripples & subtle reflections
    float depth = max(0.005, horizonY - uv.y);
    float rip1 = fbmFast(vec2(p.x * 3.8 + t * 0.10, log(depth + 0.025) * 3.0 - t * 0.30)) - 0.5;
    float rip2 = sin(p.x * 14.0 + depth * 44.0 - t * 1.1) * 0.008;
    vec2 mirrorUv = vec2(uv.x + rip1 * (0.032 + 0.02 * uBass) + rip2, horizonY + depth * 1.12 + rip1 * 0.018);
    vec2 mirrorP = (mirrorUv - 0.5) * vec2(aspect, 1.0);
    vec3 refl = sampleWonderlandSky(mirrorP, t, energy);

    vec2 wUv = vec2(p.x * (1.6 + depth * 2.5), depth * 12.0 - t * 0.42);
    float cWave = pow(max(0.0001, 1.0 - abs(sin(wUv.x * 2.8 + sin(wUv.y * 1.6) * 1.2) + cos(wUv.y * 2.0 - t * 0.55)) * 0.66), 3.6);
    float fresnelLake = exp(-depth * 5.2);
    col = refl * (0.30 + 0.34 * fresnelLake) + opalColor(0.45 + depth) * cWave * (0.10 + 0.20 * uBass + 0.22 * uBeat) * (0.25 + 0.75 * fresnelLake);
  }

  // Whisper-thin dark-glass horizon shimmer (never a blinding white bar)
  float horizLine = exp(-abs(uv.y - horizonY) * 125.0) * (0.18 + 0.14 * uBass + 0.16 * uBeat);
  col += vec3(0.48, 0.78, 0.96) * horizLine;

  if (uDark < 0.5) {
    // Luminous Daylight Sky-Mirror Sanctuary (Light Mode):
    // Clearly visible silk aurora ribbons, crisp horizon water-line, and reflective glacier mirror lake
    // while preserving high-contrast readability for dark text across every view.
    float lum = clamp(length(col), 0.0, 1.4);
    vec3 skyBase = mix(vec3(0.84, 0.90, 0.98), vec3(0.75, 0.83, 0.96), clamp((uv.y - horizonY) / max(0.01, 1.0 - horizonY), 0.0, 1.0));
    vec3 lakeBase = mix(vec3(0.68, 0.78, 0.93), vec3(0.79, 0.86, 0.96), clamp((horizonY - uv.y) / max(0.01, horizonY), 0.0, 1.0));
    vec3 envBase = uv.y >= horizonY ? skyBase : lakeBase;

    // Rich daylight chromatic ribbon palette (glacier cerulean, aquamarine teal, luminous iris-violet + accent)
    float huePhase = fract(0.18 + uv.x * 0.42 + uv.y * 0.25 + t * 0.014);
    vec3 dayRibbon = huePhase < 0.5
      ? mix(vec3(0.14, 0.46, 0.92), vec3(0.06, 0.66, 0.78), huePhase * 2.0)
      : mix(vec3(0.06, 0.66, 0.78), vec3(0.46, 0.34, 0.88), (huePhase - 0.5) * 2.0);
    dayRibbon = mix(dayRibbon, mix(uAccent, vec3(0.24, 0.54, 0.96), 0.35), 0.32);

    // Preserve spatial structure of the sky curtains & mirrored lake reflections vividly
    float ribbonStrength = clamp(pow(lum, 0.78) * (0.68 + 0.26 * uDensity), 0.0, 0.72);
    vec3 dayCol = mix(envBase, dayRibbon, ribbonStrength * (uv.y >= horizonY ? 0.62 : 0.54));

    // Crisp luminous pearl-sapphire horizon reflection line & subtle sunlit lake sheen
    float dayHoriz = exp(-abs(uv.y - horizonY) * 85.0) * (0.52 + 0.22 * uBass + 0.18 * uBeat);
    float dayHorizGlow = exp(-abs(uv.y - horizonY) * 14.0) * (0.28 + 0.14 * uBass);
    dayCol = mix(dayCol, vec3(0.95, 0.98, 1.00), clamp(dayHoriz * 0.75, 0.0, 0.75));
    dayCol = mix(dayCol, mix(vec3(0.22, 0.58, 0.95), uAccent, 0.35), clamp(dayHorizGlow * 0.48, 0.0, 0.45));

    float dayAlpha = clamp(0.84 + ribbonStrength * 0.14, 0.84, 0.96);
    return vec4(dayCol, dayAlpha);
  }

  // Deep Velvet Obsidian-Sapphire Night Sanctuary (Dark Mode)
  vec3 deepBase = mix(vec3(0.016, 0.022, 0.052), vec3(0.024, 0.032, 0.074), clamp(uv.y, 0.0, 1.0));
  col = deepBase + col * (0.76 + 0.24 * uDensity);
  col = aces(col * 0.92);
  float alpha = clamp(0.90 + length(col) * 0.08, 0.90, 0.98);
  return vec4(col, alpha);
}

// ============================================================================
// STYLE 1: MONUMENTAL SAKURA SKY VALLEY — Moonlit Mountain Mist & Blossom Sea
// ============================================================================
vec4 renderSakuraValley(vec2 uv, vec2 p, float t, float energy) {
  vec2 cam = p + uMouse * vec2(-0.06, -0.04);

  // Luminous full celestial moon / twilight halo high in the upper-right sky
  vec2 moonPos = vec2(0.46 - uMouse.x * 0.05, 0.34 - uMouse.y * 0.04);
  float dMoon = length(cam - moonPos);
  float moonDisc = smoothstep(0.115, 0.088, dMoon);
  float moonHalo = exp(-dMoon * 3.1) * (0.95 + 0.28 * energy);
  float moonCorona = exp(-dMoon * 9.5) * (0.75 + 0.25 * uPulse);

  // Rolling atmospheric mountain clouds in 3 grand parallax depth layers
  float cloud1 = fbm(vec2(cam.x * 1.35 + t * 0.025, cam.y * 2.1 + 1.2));
  float cloud2 = fbmFast(vec2(cam.x * 2.4 - t * 0.032, cam.y * 2.8 + 4.7));

  // Distant monumental Kyoto mountain ridges layered along the lower third
  float ridgeFar  = -0.20 + 0.14 * sin(cam.x * 1.45 + 0.4) + 0.07 * fbmFast(vec2(cam.x * 2.5 + 1.0, 0.5));
  float ridgeNear = -0.34 + 0.11 * cos(cam.x * 2.05 - 0.9) + 0.06 * fbmFast(vec2(cam.x * 3.8 + 3.2, 1.5));
  float mFar  = smoothstep(ridgeFar + 0.03, ridgeFar - 0.02, cam.y);
  float mNear = smoothstep(ridgeNear + 0.025, ridgeNear - 0.02, cam.y);

  // Rolling luminous blossom-mist river flowing through the valley between ridges
  float valleyMist = exp(-abs(cam.y - (ridgeFar - 0.06)) * 5.8) * (0.45 + 0.75 * cloud2);

  vec3 skyDeep   = vec3(0.14, 0.10, 0.28);
  vec3 blossomPk = vec3(0.98, 0.58, 0.76);
  vec3 peachGlow = vec3(1.00, 0.80, 0.86);

  vec3 col = vec3(0.0);
  // Twilight atmospheric sky wash + clouds catching moonlight
  col += mix(skyDeep, blossomPk * 0.55, clamp(uv.y * 0.7 + 0.2, 0.0, 1.0)) * (0.45 + 0.65 * cloud1);
  col += mix(blossomPk, peachGlow, 0.55) * moonHalo * (0.58 + 0.48 * cloud1);
  col += vec3(1.0, 0.94, 0.96) * (moonDisc * 0.85 + moonCorona * 0.70);

  // Distant misty mountain silhouettes bathed in sakura haze
  col = mix(col, vec3(0.10, 0.07, 0.19) + blossomPk * 0.12 * moonHalo, mFar * 0.62);
  col += mix(blossomPk, peachGlow, 0.5) * valleyMist * (0.52 + 0.22 * energy);
  col = mix(col, vec3(0.06, 0.04, 0.13) + blossomPk * 0.06, mNear * 0.75);

  col *= (0.68 + 0.48 * uDensity);

  if (uDark < 0.5) {
    // Japanese Kyoto ink-wash indigo mountain ridges + vivid rose blossom valley mist in Daylight
    vec3 ridgeInk = vec3(0.28, 0.30, 0.52);
    vec3 roseMist = mix(vec3(0.92, 0.38, 0.64), vec3(0.98, 0.62, 0.78), cloud1);
    vec3 sunOrb   = vec3(0.98, 0.72, 0.80);
    vec3 dayCol = roseMist;
    dayCol = mix(dayCol, sunOrb, clamp(moonDisc + moonCorona * 0.6, 0.0, 1.0));
    dayCol = mix(dayCol, ridgeInk, clamp(mFar * 0.55 + mNear * 0.75, 0.0, 0.85));
    float a = clamp(
      (moonHalo * 0.48 + moonDisc * 0.65 + valleyMist * 0.62 + mFar * 0.44 + mNear * 0.56) * (0.72 + 0.35 * uDensity),
      0.0,
      0.72
    );
    return vec4(dayCol, a);
  }

  col = aces(col * 0.92);
  float alpha = clamp(length(col) * 1.15, 0.0, 0.88);
  return vec4(col, alpha);
}

// ============================================================================
// STYLE 4: SOLAR CORONA & EMBER STORM — Colossal Star-Forge Plasma Horizon
// ============================================================================
vec4 renderSolarFurnace(vec2 uv, vec2 p, float t, float energy) {
  vec2 cam = p + uMouse * vec2(-0.07, -0.04);

  // Immense rising convection plasma plumes churning upward from below
  vec2 flow = vec2(cam.x * 1.65, cam.y * 1.35 - t * 0.24);
  vec2 warp = vec2(
    fbmFast(flow + vec2(0.0, -t * 0.18)),
    fbmFast(flow * 1.4 + vec2(4.2, -t * 0.26))
  );
  float plume = fbm(flow * 1.55 + warp * 1.45);

  // Colossal curved solar horizon boiling along the bottom edge
  float horizonH = max(0.0, 1.0 - (uv.y * 1.28 + (warp.x - 0.5) * 0.18));
  float furnace = pow(max(0.0001, horizonH), 1.85) * (0.55 + 1.05 * plume);
  float coreFlare = exp(-length(vec2(cam.x * 0.65, uv.y + 0.08)) * 3.4) * (0.95 + 0.45 * energy + 0.25 * uPulse);

  // Upward volumetric heat-shafts radiating from the burning horizon
  float shafts = pow(max(0.0001, fbmFast(vec2(cam.x * 5.2 + warp.y * 0.8, uv.y * 1.1 - t * 0.32))), 2.2) * (1.0 - uv.y * 0.85);

  // Realistic blackbody thermal ramp: deep crimson -> molten orange -> incandescent gold-white
  vec3 cCrimson = vec3(0.72, 0.10, 0.08);
  vec3 cAmber   = vec3(1.00, 0.42, 0.08);
  vec3 cGold    = vec3(1.00, 0.84, 0.48);

  vec3 col = vec3(0.0);
  col += mix(cCrimson, cAmber, clamp(furnace * 1.1, 0.0, 1.0)) * furnace * 1.25;
  col += mix(cAmber, cGold, 0.65) * coreFlare * (0.75 + 0.45 * plume);
  col += mix(cCrimson, cAmber, 0.55) * shafts * (0.65 + 0.40 * energy);

  col *= (0.68 + 0.52 * uDensity);

  if (uDark < 0.5) {
    // Rich sunlit vermilion-amber solar furnace plumes & glowing horizon in Daylight Mode
    vec3 warmSun = mix(vec3(0.86, 0.24, 0.16), vec3(0.96, 0.52, 0.12), clamp(plume * 1.1, 0.0, 1.0));
    warmSun = mix(warmSun, vec3(0.98, 0.72, 0.20), clamp(coreFlare * 0.6, 0.0, 1.0));
    float a = clamp((furnace * 0.62 + coreFlare * 0.48 + shafts * 0.42) * (0.72 + 0.38 * uDensity), 0.0, 0.70);
    return vec4(warmSun, a);
  }

  col = aces(col * 0.92);
  float alpha = clamp(length(col) * 1.12, 0.0, 0.90);
  return vec4(col, alpha);
}

void main() {
  vec2 uv = vUv;
  float aspect = uRes.x / max(1.0, uRes.y);
  vec2 p = (uv - 0.5) * vec2(aspect, 1.0);

  vec4 outCol = vec4(0.0);
  if (uStyle == 0) {
    outCol = renderGalacticCosmos(uv, p, uTime, uEnergy);
  } else if (uStyle == 1) {
    outCol = renderSakuraValley(uv, p, uTime, uEnergy);
  } else if (uStyle == 2) {
    outCol = renderCathedralPrism(uv, p, uTime, uEnergy);
  } else if (uStyle == 3) {
    outCol = renderMonumentalAurora(uv, p, uTime, uEnergy);
  } else if (uStyle == 4) {
    outCol = renderSolarFurnace(uv, p, uTime, uEnergy);
  } else {
    outCol = renderMindWonderland(uv, p, uTime, uEnergy);
  }

  // Gentle cinematic vignette framing the outer corners (premultiplied alpha output)
  float vig = smoothstep(1.38, 0.22, length((uv - 0.5) * vec2(1.15, 1.0)));
  outCol.rgb *= (0.68 + 0.32 * vig);
  outCol.a = clamp(outCol.a, 0.0, 1.0);
  fragColor = vec4(outCol.rgb * outCol.a, outCol.a);
}
`

// ============================================================================
// PASS 2: 4,500+ TRUE 3D PERSPECTIVE GPU PARTICLE CLOUD
// Every particle's 3D motion, projection, bokeh, and shape runs 100% on GPU!
// ============================================================================
export const PARTICLE_VERT = `#version 300 es
precision highp float;

layout(location = 0) in vec4 aSeed0; // x: idNorm, y: randA, z: randB, w: randC
layout(location = 1) in vec4 aSeed1; // x: randD, y: randE, z: sizeBase, w: layerKind

uniform vec2  uRes;
uniform float uDpr;
uniform float uTime;
uniform int   uStyle;      // 0: starlight, 1: sakura, 2: prism, 3: aurora, 4: sparks
uniform float uEnergy;
uniform float uPulse;
uniform float uDensity;    // controls active fraction of the 4,500 GPU pool
uniform vec2  uMouse;      // -1..1
uniform vec3  uAccent;
uniform float uDark;
uniform float uBass;
uniform float uMid;
uniform float uTreble;
uniform float uBeat;

out vec4  vColor;
out float vShape;   // 0: star/bokeh, 1: 4-pt flare star, 2: notched sakura petal, 3: crystal shard, 4: flame ember
out float vRot;
out float vTilt;
out float vSoft;

const float PI = 3.14159265;
const float TAU = 6.28318530;

vec3 project3D(vec3 pos, float aspect) {
  // Subtle monumental camera pan/tilt from smooth cursor parallax
  float yaw = uMouse.x * 0.14;
  float pitch = uMouse.y * 0.09;
  float cy = cos(yaw), sy = sin(yaw);
  float cp = cos(pitch), sp = sin(pitch);

  vec3 r = pos;
  r.xz = mat2(cy, -sy, sy, cy) * r.xz;
  r.yz = mat2(cp, -sp, sp, cp) * r.yz;

  float camZ = r.z + 2.65;
  float invZ = 1.65 / max(0.22, camZ);
  return vec3(r.x * invZ / aspect, r.y * invZ, invZ);
}

void main() {
  // Density slider dynamically activates 18% -> 100% of the 4,500 GPU particle pool
  float activeFrac = 0.18 + 0.82 * clamp(uDensity, 0.0, 1.0);
  if (aSeed0.x > activeFrac) {
    gl_Position = vec4(2.5, 2.5, 0.0, 1.0);
    gl_PointSize = 0.0;
    vColor = vec4(0.0);
    vShape = 0.0;
    vRot = 0.0;
    vTilt = 1.0;
    vSoft = 1.0;
    return;
  }

  float aspect = uRes.x / max(1.0, uRes.y);
  float rA = aSeed0.y;
  float rB = aSeed0.z;
  float rC = aSeed0.w;
  float rD = aSeed1.x;
  float rE = aSeed1.y;
  float sizeBase = aSeed1.z;
  float kind = aSeed1.w;

  float t = uTime;
  vec3 pos = vec3(0.0);
  vec3 col = vec3(1.0);
  float alpha = 1.0;
  float pSize = 4.0;
  vShape = 0.0;
  vRot = rD * TAU;
  vTilt = 1.0;
  vSoft = 0.55;

  if (uStyle == 0) {
    // --- STYLE 0: GALACTIC COSMOS (Spiral Galaxy + Deep 3D Warp Stars + Anamorphic Supergiants) ---
    if (kind < 0.62) {
      // 3D Tilted 4-Arm Logarithmic Spiral Galaxy rotating around the galactic nucleus
      float armIdx = floor(rA * 4.0);
      float armAngle = armIdx * (TAU * 0.25);
      float rad = 0.08 + pow(max(0.0001, rB), 0.72) * 2.15;
      // Keplerian differential rotation: inner stars orbit faster than outer rim
      float angularVel = (0.045 + 0.065 * uEnergy) / (0.35 + rad * 0.65);
      float theta = armAngle + rad * 3.35 - t * angularVel + (rC - 0.5) * (0.42 + rad * 0.34);

      float gx = cos(theta) * rad;
      float gz = sin(theta) * rad;
      float gy = (rD - 0.5) * 0.26 * exp(-rad * 0.65);

      // Tilt galaxy plane in true 3D perspective
      float tiltX = 1.02;
      float tiltZ = -0.34;
      vec3 g3 = vec3(gx, gy, gz);
      g3.yz = mat2(cos(tiltX), -sin(tiltX), sin(tiltX), cos(tiltX)) * g3.yz;
      g3.xy = mat2(cos(tiltZ), -sin(tiltZ), sin(tiltZ), cos(tiltZ)) * g3.xy;
      pos = g3 + vec3(0.06, 0.08, 0.45);

      // Temperature color: hot golden-white near core -> electric blue/accent in spiral arms
      float coreHot = exp(-rad * 1.45);
      vec3 cCore = vec3(1.00, 0.91, 0.78);
      vec3 cArm  = mix(vec3(0.54, 0.80, 1.00), uAccent * 1.35, rE * 0.65);
      col = mix(cArm, cCore, coreHot);

      float tw = 0.62 + 0.38 * sin(t * (1.8 + rE * 2.6) + rA * 40.0);
      alpha = (0.38 + 0.52 * coreHot + 0.18 * uPulse) * tw;
      pSize = (1.6 + sizeBase * 3.4) * (1.0 + 0.45 * coreHot);
      vShape = (rE > 0.94 && rad < 1.35) ? 1.0 : 0.0;
      if (vShape > 0.5) pSize *= 3.2;
    } else {
      // Immense Deep-Field 3D Drifting Starfield + Foreground Optical Lens Bokeh
      float zFlow = fract(rC - t * (0.018 + 0.028 * uEnergy) * (0.5 + rD * 0.8));
      float z3 = mix(-1.85, 2.20, zFlow);
      pos = vec3((rA - 0.5) * 5.2, (rB - 0.5) * 3.2, z3);
      float depthFade = smoothstep(-1.85, -1.1, z3) * smoothstep(2.20, 1.2, z3);
      float tw = 0.55 + 0.45 * sin(t * (1.5 + rE * 3.2) + rB * 50.0);
      col = mix(vec3(0.84, 0.92, 1.00), mix(uAccent * 1.25, vec3(1.0, 0.88, 0.74), rD), 0.38);
      alpha = (0.35 + 0.55 * tw) * depthFade;
      pSize = 1.4 + sizeBase * 4.2;
      if (rE > 0.95) {
        vShape = 1.0; // crisp 4-point anamorphic supergiant flare
        pSize *= 3.6;
      } else if (z3 < -0.95) {
        vSoft = 0.92; // creamy near-camera bokeh disc
        pSize *= 2.4;
        alpha *= 0.42;
      }
    }
  } else if (uStyle == 1) {
    // --- STYLE 1: MONUMENTAL SAKURA SKY VALLEY (3D Helical Valley Blossom Currents) ---
    if (kind < 0.72) {
      // Sweeping 3D cherry-blossom air rivers gliding across the mountain valley
      float driftSpeed = (0.045 + 0.045 * uEnergy) * (0.55 + rD * 0.75);
      float xFlow = fract(rA + t * driftSpeed) * 5.4 - 2.7;
      float yFlow = fract(rB - t * driftSpeed * 0.58) * 3.4 - 1.7;
      float swirl = sin(xFlow * 1.4 + t * 0.48 + rE * TAU) * 0.34;
      float z3 = mix(-1.65, 2.35, rC) + cos(xFlow * 1.1 - t * 0.35 + rD * TAU) * 0.25;
      pos = vec3(xFlow, yFlow + swirl, z3);

      float nearCam = smoothstep(0.6, -1.5, z3);
      vShape = 2.0; // authentic GLSL SDF notched Kyoto sakura petal!
      vRot = rD * TAU + t * (0.7 + rE * 1.1) * (rA > 0.5 ? 1.0 : -1.0);
      vTilt = 0.36 + 0.64 * abs(cos(t * (1.1 + rB * 1.2) + rE * TAU));
      vSoft = mix(0.28, 0.85, nearCam); // distant crisp -> foreground cinema bokeh

      vec3 p0 = vec3(1.00, 0.89, 0.94);
      vec3 p1 = vec3(1.00, 0.72, 0.84);
      vec3 p2 = vec3(0.98, 0.58, 0.76);
      col = rE < 0.4 ? p0 : (rE < 0.78 ? p1 : p2);
      float edgeFade = smoothstep(-2.7, -2.0, xFlow) * smoothstep(2.7, 2.0, xFlow);
      alpha = (0.48 + 0.46 * (1.0 - nearCam * 0.38)) * edgeFade;
      pSize = mix(4.2, 16.5, sizeBase) * (0.85 + 0.55 * nearCam);
    } else {
      // Moonlit golden-rose valley mist motes & pollen sparkles
      float z3 = mix(-1.2, 2.0, rC);
      pos = vec3(
        (rA - 0.5) * 4.8 + sin(t * 0.25 + rB * 20.0) * 0.25,
        (rB - 0.5) * 2.8 + cos(t * 0.22 + rA * 18.0) * 0.20,
        z3
      );
      float tw = 0.45 + 0.55 * sin(t * (1.6 + rE * 2.0) + rD * 30.0);
      col = mix(vec3(1.0, 0.86, 0.92), vec3(1.0, 0.92, 0.74), rD * 0.45);
      alpha = 0.28 * tw;
      pSize = 2.2 + sizeBase * 4.5;
      vSoft = 0.85;
    }
  } else if (uStyle == 2) {
    // --- STYLE 2: CATHEDRAL PRISM MONOLITHS (Orbiting 3D Crystal Shards & Light Dust) ---
    if (kind < 0.42) {
      // Monumental slow-orbiting 3D faceted crystal shards suspended in the cathedral shafts
      float orbitR = 0.55 + rB * 1.95;
      float ang = rA * TAU + t * (0.04 + 0.04 * uEnergy) * (rD > 0.5 ? 1.0 : -1.0) / (0.6 + orbitR * 0.4);
      float yPos = (rC - 0.5) * 2.35 + sin(t * 0.35 + rE * TAU) * 0.16;
      pos = vec3(cos(ang) * orbitR * 1.35, yPos, sin(ang) * orbitR + 0.25);

      vShape = 3.0; // faceted diamond-cut crystal shard
      vRot = rE * TAU + t * (0.32 + rD * 0.45) * (rA > 0.5 ? 1.0 : -1.0);
      vTilt = 0.42 + 0.58 * abs(sin(t * 0.65 + rB * 15.0));

      float glint = pow(max(0.0001, sin(t * (1.6 + rE * 2.2) + rA * 25.0)), 8.0);
      col = mix(mix(vec3(0.56, 0.84, 1.0), uAccent * 1.25, rD), vec3(1.0), 0.35 + 0.65 * glint);
      alpha = 0.42 + 0.52 * glint + 0.14 * uPulse;
      pSize = 5.5 + sizeBase * 13.5 + glint * 5.0;
    } else {
      // Fine architectural dust drifting lazily inside the volumetric god-rays
      float z3 = mix(-1.4, 2.2, rC);
      float driftX = fract(rA + t * 0.012 * (0.5 + rD)) * 5.2 - 2.6;
      float driftY = fract(rB - t * 0.010 * (0.4 + rE)) * 3.0 - 1.5;
      pos = vec3(driftX, driftY, z3);
      float glint = pow(max(0.0001, sin(t * 2.2 + rA * 40.0 + rB * 20.0)), 6.0);
      col = mix(vec3(0.80, 0.92, 1.0), uAccent * 1.3, 0.38);
      alpha = 0.22 + 0.55 * glint;
      pSize = 1.6 + sizeBase * 3.6;
      if (rE > 0.94) { vShape = 1.0; pSize *= 3.0; }
    }
  } else if (uStyle == 3) {
    // --- STYLE 3: POLAR MAGNETOSPHERE AURORA (Arctic Zenith Stars + Ionized Diamond Dust) ---
    if (kind < 0.55) {
      // Crisp sub-arctic zenith starfield shimmering far behind the 200km aurora curtains
      float z3 = mix(0.6, 2.6, rC);
      pos = vec3((rA - 0.5) * 6.2, (rB - 0.35) * 3.4, z3);
      float tw = 0.48 + 0.52 * sin(t * (1.8 + rE * 3.0) + rA * 60.0);
      col = mix(vec3(0.84, 0.96, 1.0), vec3(0.70, 1.0, 0.88), rD * 0.35);
      alpha = 0.32 + 0.56 * tw;
      pSize = 1.3 + sizeBase * 2.8;
      if (rE > 0.95) { vShape = 1.0; pSize *= 3.0; }
    } else {
      // High-altitude diamond-dust ice crystals floating in undulating polar air
      float drift = (0.022 + 0.028 * uEnergy) * (0.5 + rD * 0.8);
      float x3 = fract(rA + t * drift) * 5.2 - 2.6;
      float y3 = (rB - 0.5) * 2.8 + sin(x3 * 1.5 + t * 0.4 + rE * TAU) * 0.26;
      float z3 = mix(-1.45, 1.8, rC);
      pos = vec3(x3, y3, z3);
      float gl = 0.45 + 0.55 * sin(t * (2.4 + rE * 2.2) + rB * 35.0);
      vec3 cE = vec3(0.24, 0.98, 0.72);
      vec3 cV = mix(vec3(0.56, 0.44, 1.0), uAccent * 1.25, 0.5);
      col = mix(cE, cV, smoothstep(-0.7, 0.9, y3));
      alpha = (0.28 + 0.46 * gl) * smoothstep(-2.6, -1.9, x3) * smoothstep(2.6, 1.9, x3);
      pSize = 2.0 + sizeBase * 4.8;
      vSoft = 0.78;
    }
  } else if (uStyle == 4) {
    // --- STYLE 4: SOLAR CORONA & EMBER STORM (Towering Blackbody Convection Embers) ---
    float climbSpeed = (0.08 + 0.11 * uEnergy) * (0.45 + rD * 0.95);
    float life = fract(rB + t * climbSpeed);
    float y3 = mix(-1.65, 1.75, life);
    // Spiraling turbulent thermal updraft columns
    float turbX = sin(y3 * 2.4 + t * 0.9 + rE * TAU) * (0.24 + life * 0.36)
                + cos(y3 * 4.5 - t * 1.3 + rA * TAU) * 0.10;
    float turbZ = cos(y3 * 2.1 + t * 0.8 + rD * TAU) * 0.32;
    float x3 = (rA - 0.5) * 4.6 + turbX;
    float z3 = mix(-1.4, 2.0, rC) + turbZ;
    pos = vec3(x3, y3, z3);

    // Realistic blackbody temperature cooling as embers rise from the burning horizon
    float temp = clamp(1.0 - life * 0.92 + 0.22 * uPulse, 0.0, 1.0);
    vec3 cWhite = vec3(1.00, 0.96, 0.80);
    vec3 cGold  = vec3(1.00, 0.62, 0.16);
    vec3 cRed   = vec3(0.92, 0.16, 0.08);
    col = temp > 0.55
      ? mix(cGold, cWhite, (temp - 0.55) / 0.45)
      : mix(cRed, cGold, temp / 0.55);

    float fade = smoothstep(0.0, 0.10, life) * smoothstep(1.0, 0.58, life);
    float flicker = 0.70 + 0.30 * sin(t * (5.5 + rE * 6.0) + rA * 40.0);
    alpha = (0.42 + 0.55 * temp) * fade * flicker;
    vShape = 4.0; // velocity-aligned luminous flame spark
    vRot = atan(0.28 * cos(y3 * 2.4 + t * 0.9 + rE * TAU), 1.0);
    pSize = (2.6 + sizeBase * 6.2) * (0.7 + 0.5 * temp);
  } else {
    // --- STYLE 5: MIND WONDERLAND (Ultra-Fine Serene Moonlight Dust & Sparse Outer Fireflies) ---
    if (kind < 0.72) {
      // Fine quiet deep-space starlight dust (keeps center stage clean & legible)
      float z3 = mix(0.65, 2.75, rC);
      pos = vec3((rA - 0.5) * 6.2, (rB - 0.42) * 3.4, z3);
      float tw = 0.35 + 0.65 * sin(t * (1.4 + rE * 2.2) + rA * 52.0);
      vec3 cIce = vec3(0.62, 0.86, 1.00);
      vec3 cMist = vec3(0.84, 0.88, 1.00);
      col = mix(cIce, cMist, rD);
      alpha = (0.18 + 0.36 * tw + 0.16 * uTreble);
      pSize = 1.1 + sizeBase * 2.1;
      if (rE > 0.975) { vShape = 1.0; pSize *= 2.4; }
    } else if (kind < 0.96) {
      // Sparse gentle bioluminescent fireflies rising quietly along outer currents
      float riseSpd = (0.015 + 0.022 * uEnergy + 0.015 * uTreble) * (0.45 + rD * 0.75);
      float life = fract(rB + t * riseSpd);
      float y3 = mix(-1.40, 1.50, life);
      float driftX = (rA - 0.5) * 5.4 + sin(y3 * 1.5 + t * 0.40 + rE * TAU) * 0.28;
      float z3 = mix(-0.85, 1.95, rC) + cos(y3 * 1.2 - t * 0.32 + rD * TAU) * 0.22;
      pos = vec3(driftX, y3, z3);

      vec3 cOpal0 = vec3(0.28, 0.82, 0.96); // Glacier cyan
      vec3 cOpal1 = vec3(0.56, 0.52, 0.98); // Moonlit indigo
      col = mix(cOpal0, cOpal1, rE);
      float pulseFirefly = 0.45 + 0.55 * sin(t * (1.8 + rD * 2.0) + rA * 38.0);
      float lifeFade = smoothstep(0.0, 0.16, life) * smoothstep(1.0, 0.70, life);
      // Keep center album cover uncluttered
      float centerCalm = smoothstep(0.25, 0.95, length(vec2(driftX * 0.55, y3 * 0.75)));
      alpha = (0.16 + 0.34 * pulseFirefly + 0.22 * uBeat) * lifeFade * (0.35 + 0.65 * centerCalm);
      pSize = (1.8 + sizeBase * 3.4) * (0.9 + 0.25 * uBeat);
      vSoft = 0.75;
    } else {
      // Rare whisper-soft outer bokeh orbs (only 4% of pool, never cluttering the album)
      float z3 = mix(-1.15, -0.45, rC);
      float side = rA > 0.5 ? 1.0 : -1.0;
      float ox = side * (1.15 + fract(rA * 7.3) * 1.35) + sin(t * 0.18 + rE * TAU) * 0.22;
      float oy = (rB - 0.5) * 2.4 + cos(t * 0.16 + rD * TAU) * 0.18;
      pos = vec3(ox, oy, z3);
      col = mix(vec3(0.28, 0.76, 0.96), vec3(0.56, 0.48, 0.96), rD);
      alpha = (0.06 + 0.06 * uBass + 0.05 * uBeat);
      pSize = 7.5 + sizeBase * 10.5;
      vSoft = 0.94;
    }
  }

  vec3 proj = project3D(pos, aspect);
  // Clip particles behind camera
  if (proj.z <= 0.15) {
    gl_Position = vec4(2.5, 2.5, 0.0, 1.0);
    gl_PointSize = 0.0;
    vColor = vec4(0.0);
    return;
  }

  gl_Position = vec4(proj.xy, 0.0, 1.0);
  gl_PointSize = clamp(pSize * proj.z * uDpr, 1.0, 56.0 * uDpr);

  // Daylight Mode: transform pale sky-toned particles into rich jewel-toned pigments with high clarity
  if (uDark < 0.5) {
    if (uStyle == 0) {
      // Deep sapphire, royal violet & crisp cobalt stars clearly visible in bright sky
      col = mix(vec3(0.14, 0.30, 0.78), uAccent * 0.82, 0.42 + 0.35 * rE);
      alpha = clamp(alpha * 0.92, 0.0, 0.95);
      gl_PointSize = clamp(gl_PointSize * 1.18, 1.4, 58.0 * uDpr);
    } else if (uStyle == 1) {
      // Saturated Kyoto rose-cherry petals popping vividly over bright daylight glass
      vec3 dP0 = vec3(0.94, 0.32, 0.58);
      vec3 dP1 = vec3(0.86, 0.18, 0.48);
      vec3 dP2 = vec3(0.98, 0.48, 0.68);
      col = rE < 0.4 ? dP0 : (rE < 0.78 ? dP1 : dP2);
      alpha = clamp(alpha * 0.98, 0.0, 0.96);
    } else if (uStyle == 2) {
      // Jewel-cut sapphire & amethyst cathedral shards
      col = mix(vec3(0.14, 0.38, 0.86), uAccent * 0.80, rD);
      alpha = clamp(alpha * 0.92, 0.0, 0.94);
    } else if (uStyle == 3) {
      // Vibrant emerald-teal & royal indigo arctic ice crystals
      col = mix(vec3(0.02, 0.62, 0.54), vec3(0.32, 0.26, 0.86), rD);
      alpha = clamp(alpha * 0.88, 0.0, 0.92);
    } else if (uStyle == 4) {
      // Fierce crimson-vermilion & molten amber solar sparks
      col = mix(vec3(0.86, 0.18, 0.10), vec3(0.96, 0.46, 0.06), rD);
      alpha = clamp(alpha * 0.94, 0.0, 0.96);
    } else {
      // Mind Wonderland Daylight: vivid jewel-cut sapphire, royal iris, glacier teal & rose-prism motes
      vec3 dW0 = vec3(0.08, 0.48, 0.90);
      vec3 dW1 = vec3(0.42, 0.26, 0.88);
      vec3 dW2 = vec3(0.06, 0.64, 0.76);
      col = rE < 0.42 ? dW0 : (rE < 0.76 ? dW1 : dW2);
      alpha = clamp(alpha * 1.55, 0.0, 0.94);
      gl_PointSize = clamp(gl_PointSize * 1.28, 1.8, 56.0 * uDpr);
    }
  }

  vColor = vec4(col, clamp(alpha, 0.0, 1.0));
}
`

export const PARTICLE_FRAG = `#version 300 es
precision highp float;

in vec4  vColor;
in float vShape;
in float vRot;
in float vTilt;
in float vSoft;

out vec4 fragColor;

void main() {
  if (vColor.a <= 0.004) discard;
  vec2 uv = gl_PointCoord * 2.0 - 1.0;

  // Rotate sprite coordinates
  float c = cos(vRot);
  float s = sin(vRot);
  vec2 r = mat2(c, -s, s, c) * uv;

  float mask = 0.0;
  vec3 tint = vColor.rgb;

  if (vShape < 0.5) {
    // 0: Optical star & creamy camera-lens bokeh disc
    float d = length(uv);
    if (d > 1.0) discard;
    if (vSoft > 0.88) {
      // Creamy bokeh lens disc with subtle caustic outer ring
      float disc = smoothstep(1.0, 0.72, d);
      float ring = exp(-pow((d - 0.74) * 7.0, 2.0)) * 0.42;
      mask = disc * 0.58 + ring;
    } else {
      float core = exp(-d * d * 7.5);
      float halo = exp(-d * d * 2.2) * 0.48;
      mask = core + halo;
      tint = mix(tint, vec3(1.0), core * 0.65);
    }
  } else if (vShape < 1.5) {
    // 1: Crisp 4-point anamorphic supergiant diffraction star flare
    float d = length(uv);
    if (d > 1.0) discard;
    float core = exp(-d * d * 14.0);
    float spikeH = exp(-abs(uv.y) * 14.0) * exp(-abs(uv.x) * 2.6);
    float spikeV = exp(-abs(uv.x) * 14.0) * exp(-abs(uv.y) * 3.4);
    float halo = exp(-d * d * 3.0) * 0.32;
    mask = clamp(core * 1.2 + spikeH * 0.85 + spikeV * 0.65 + halo, 0.0, 1.0);
    tint = mix(tint, vec3(1.0), clamp(core + (spikeH + spikeV) * 0.5, 0.0, 1.0));
  } else if (vShape < 2.5) {
    // 2: Authentic heart-notched Kyoto cherry blossom petal SDF
    vec2 q = vec2(r.x / max(0.35, vTilt), r.y);
    // Taper base downward and widen upper lobes with signature top cleft notch
    float widen = 0.62 + 0.32 * smoothstep(-0.75, 0.45, q.y);
    float notch = exp(-abs(q.x) * 6.5) * smoothstep(0.15, 0.75, q.y) * 0.28;
    float d = length(vec2(q.x / widen, (q.y + notch) * 1.06));
    float feather = mix(0.14, 0.44, vSoft);
    mask = smoothstep(0.76, 0.76 - feather, d);
    if (mask <= 0.005) discard;
    // Delicate translucent petal gradient & fine center vein highlight
    float vein = exp(-abs(q.x) * 18.0) * smoothstep(-0.5, 0.3, q.y) * 0.22;
    tint = mix(tint * 0.88, vec3(1.0, 0.96, 0.98), clamp(smoothstep(-0.6, 0.7, q.y) * 0.42 + vein, 0.0, 1.0));
  } else if (vShape < 3.5) {
    // 3: Faceted 3D diamond-cut crystal shard with dual-facet lighting
    vec2 q = vec2(r.x / max(0.4, vTilt), r.y * 0.68);
    float dia = abs(q.x) * 1.45 + abs(q.y);
    if (dia > 0.86) discard;
    float body = smoothstep(0.86, 0.72, dia);
    float rim = smoothstep(0.62, 0.80, dia) * body;
    // Split lighting across left/right crystal facets
    float facet = q.x > 0.0 ? 1.15 : 0.72;
    float ridge = exp(-abs(q.x) * 18.0) * body;
    mask = body * (0.48 + 0.52 * rim + 0.45 * ridge);
    tint = mix(tint * facet, vec3(1.0), clamp(rim * 0.55 + ridge * 0.75, 0.0, 1.0));
  } else {
    // 4: Velocity-stretched incandescent solar ember spark with hot white core
    vec2 q = vec2(r.x * 2.1, r.y * 0.92);
    float d = length(q);
    if (d > 1.0) discard;
    float core = exp(-d * d * 10.5);
    float tail = exp(-abs(r.x) * 7.0) * exp(-max(0.0, -r.y) * 2.6) * smoothstep(0.25, -0.1, r.y);
    float halo = exp(-d * d * 2.4) * 0.44;
    mask = clamp(core + halo + tail * 0.55, 0.0, 1.0);
    tint = mix(tint, vec3(1.0, 0.98, 0.90), clamp(core * 0.85, 0.0, 1.0));
  }

  float finalAlpha = mask * vColor.a;
  if (finalAlpha <= 0.003) discard;
  fragColor = vec4(tint * finalAlpha, finalAlpha);
}
`
