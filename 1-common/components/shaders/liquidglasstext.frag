#version 440

// Text-shaped liquid-glass fragment shader.
//
// A fork of liquidglass.frag whose silhouette comes from a precomputed glyph
// signed distance field (glyph_sdf.frag) rather than the analytic squircle
// SDF. Each glyph contour gets the same refracting bevel and lit rim as the
// widget glass; only the source of (depth, normal) differs. The light is
// fixed (no hover tilt).
//
// The "shared glass material" block is duplicated from liquidglass.frag
// (qsb has no #include); keep the two copies identical.
//
// qt_TexCoord0 is widget-local UV (0..1).
// uvOffset/uvScale map widget UV -> wallpaper UV (when blur is off).

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4  qt_Matrix;
    float qt_Opacity;
    vec2  size;              // widget size in px
    float refractThickness;  // edge band width in px
    float refractIOR;
    float refractScale;
    float chromaStrength;    // 0..1 chromatic aberration
    float sdfRange;          // px span packed into sdfTex.b (matches glyph_sdf)
    float solidMode;         // 1 = opaque fill, skip refraction
    float fallbackMode;      // 1 = translucent glyph fill (no wallpaper)
    float fallbackOpacity;   // alpha for the fallback fill
    vec4  tint;
    vec2  uvOffset;
    vec2  uvScale;
    float specStrength;      // 0..1 highlights
    float rimDepth;          // 0..1 dark outline and bevel shade
    float vibrancy;          // 0..1 saturation boost + contrast compression
    float bevelSteep;        // sine of the bevel's tilt at the contour (< 1)
};

layout(binding = 1) uniform sampler2D backdrop;
layout(binding = 2) uniform sampler2D sdfTex;   // rg=normal, b=signed dist, a=coverage
layout(binding = 3) uniform sampler2D maskTex;  // SHARP glyph coverage (a) — clips output

// Unpack the glyph SDF: returns vec3(d_px, nx, ny).
vec3 glyphSDFAndNormal(vec2 uv) {
    vec4 s = texture(sdfTex, uv);
    float d = (s.b - 0.5) * 2.0 * sdfRange;
    vec2  n = s.rg * 2.0 - vec2(1.0);
    float l = length(n);
    n = l > 1e-4 ? n / l : vec2(0.0, -1.0);
    return vec3(d, n);
}

vec3 sampleBackdrop(vec2 localUV) {
    vec2 wpUV = clamp(uvOffset + localUV * uvScale, vec2(0.0), vec2(1.0));
    return texture(backdrop, wpUV).rgb;
}

// --- shared glass material begin ---

const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);
const vec3 SPEC_COLOR = vec3(1.0, 0.985, 0.96);

// Fixed key light from straight above (screen y points down). `tilt` is
// -1..1: how far, of at most 15 degrees, it leans left or right.
vec2 lightDirection(float tilt) {
    float a = radians(15.0) * clamp(tilt, -1.0, 1.0);
    return vec2(sin(a), -cos(a));
}

// Bend a view ray through a bevel whose surface tilts toward `outward`.
// Returns the lateral shift per px of glass depth (it points inward).
vec2 bevelShift(vec2 outward, float sinTilt, float ior) {
    vec3 n = vec3(outward * sinTilt, sqrt(max(1.0 - sinTilt * sinTilt, 0.0)));
    vec3 r = refract(vec3(0.0, 0.0, -1.0), n, 1.0 / max(ior, 1.0));
    return r.xy / max(-r.z, 0.2);
}

// What the material does to the backdrop before tinting it.
vec3 applyVibrancy(vec3 c, float tintLum) {
    // Pull brightness toward a level that suits the tint: dark glass holds
    // highlights down, light glass lifts shadows. Light glass needs more of it,
    // or dark text gets lost over a dark wallpaper.
    float pivot = mix(0.30, 0.78, tintLum);
    c += vec3((pivot - dot(c, LUMA)) * vibrancy * mix(0.28, 0.58, tintLum));
    // Then give back the colour that blurring and tinting wash out.
    c = mix(vec3(dot(c, LUMA)), c, 1.0 + vibrancy * 0.9);
    return clamp(c, 0.0, 1.0);
}

// The lit edge.
//   edgeN    unit contour normal, for the hairline strokes
//   bevelN   the bevel's normal, for the soft layers. It must stay continuous
//            across the whole band or its jumps show as seams.
//   depthPx  distance inside the silhouette
//   t        0 at the silhouette .. 1 where the bevel meets the flat face
//   sinTilt  bevel tilt at this pixel, for Fresnel
//   w        stroke width scale (1 = widget edge; < 1 for thin glyphs)
//   pixel    size of one screen pixel in px (1 at 100% scale, 0.5 at 200%)
//   lineW    width of the specular line (1 = the 0.5px hairline)
vec3 applyRim(vec3 c, vec2 edgeN, vec2 bevelN, float depthPx, float t,
              float sinTilt, vec2 light, float tintLum, float ior, float w,
              float pixel, float lineW) {
    float depth = max(depthPx, 0.0) / w;
    float f = dot(bevelN, light);           // +1 facing the light, -1 away
    float lit = max(f, 0.0);
    float back = max(-f, 0.0);
    float edgeF = dot(edgeN, light);

    // 1. Bevel shade: the surface turning away from the light.
    float height = sqrt(max(t * (2.0 - t), 0.0));
    float fall = (1.0 - height) * (1.0 - height);
    c *= 1.0 - rimDepth * mix(0.42, 0.24, tintLum) * fall * (1.0 - lit);

    // 2. Faint highlight just inside the lit edge, and a weaker one where the
    //    light leaves through the opposite lip.
    float inner = 1.0 - smoothstep(1.5, 5.0, depth);
    float glow = inner * inner * (0.07 * lit * lit + 0.03 * back * back);
    c += (SPEC_COLOR - c) * glow * specStrength;

    // 3. Fresnel: the steep part of the bevel reflects the surroundings.
    float r0 = (ior - 1.0) / (ior + 1.0);
    r0 *= r0;
    float cosView = sqrt(max(1.0 - sinTilt * sinTilt, 0.0));
    // Only the part above face-on reflectance: the flat face must get nothing,
    // or the normal's flip along the diagonals would show through the middle.
    float fresnel = (1.0 - r0) * pow(1.0 - cosView, 5.0);
    c += (SPEC_COLOR - c) * clamp(fresnel * (0.25 + 0.75 * f * f) * specStrength, 0.0, 1.0);

    // 4. Specular line: top, plus its dimmer reflection along the bottom.
    // A 0.5px hairline just inside the outline, as the share of each screen
    // pixel it covers. At 200% that is exactly one pixel; at 100% it can't be
    // narrower than a pixel, so it lights one at half strength. Curves split
    // that same light between neighbours instead of widening the line.
    float aa = max(pixel / w, 1e-3);
    float linePx = 0.5 * lineW;
    float line = clamp((min(depth + 0.5 * aa, 1.0 + linePx) - max(depth - 0.5 * aa, 1.0)) / aa,
                       0.0, 1.0);
    // A wider line fades inward, so it reads as a glow and not as a border.
    line *= mix(1.0, clamp(1.0 - (depth - 1.0) / max(linePx, 1e-3), 0.0, 1.0),
                clamp(lineW - 1.0, 0.0, 1.0));
    float spec = 0.07 + 0.93 * (pow(max(edgeF, 0.0), 2.5)
                                + 0.62 * pow(max(-edgeF, 0.0), 2.5));
    c += (SPEC_COLOR - c) * clamp(line * spec * mix(0.95, 1.15, tintLum) * specStrength, 0.0, 1.0);

    // 5. Dark outline, darkest on the sides. Lighter on light glass.
    float outline = 1.0 - smoothstep(0.6, 1.7, depth);
    float dark = rimDepth * (0.50 + 0.50 * (1.0 - edgeF * edgeF))
                 * mix(1.0, 0.62, tintLum);
    c *= 1.0 - clamp(outline * dark, 0.0, 0.92);

    return c;
}

// --- shared glass material end ---

// Glyph strokes are narrow, so the rim's strokes are drawn a little finer than
// on a widget edge.
const float GLYPH_RIM_SCALE = 0.85;

// True px depth near the contour, for the rim strokes. The SDF is estimated
// from a blurred copy of the text: fine for the soft bevel, but its distances
// are several times too large, which would squeeze a 1px stroke into the
// antialiasing fringe. So step outward along the normal through the sharp
// glyph raster instead. Saturates at 8.5px, past the widest rim layer.
float contourDepth(vec2 uv, vec2 outward) {
    float depth = 0.5;
    float inside = 1.0;
    for (int i = 1; i <= 8; i++) {
        inside *= texture(maskTex, uv + outward * float(i) / size).a;
        depth += inside;
    }
    return depth;
}

vec3 glyphRim(vec3 col, vec2 ndir, float depthPx, float band) {
    float t = clamp(depthPx / band, 0.0, 1.0);
    float sinTilt = (1.0 - t) * (1.0 - t) * clamp(bevelSteep, 0.0, 0.99);
    return applyRim(col, ndir, ndir, contourDepth(qt_TexCoord0, ndir), t,
                    sinTilt, lightDirection(0.0),
                    dot(tint.rgb, LUMA), refractIOR, GLYPH_RIM_SCALE,
                    fwidth(qt_TexCoord0.x * size.x), 1.0);
}

void main() {
    vec2 uv = qt_TexCoord0;
    vec3 dn = glyphSDFAndNormal(uv);
    float d = dn.x;          // signed px distance to contour (neg inside)
    vec2 ndir = dn.yz;       // unit outward normal
    float depthPx = -d;      // depth into the glyph from its contour

    // Sharp glyph coverage from the original (un-blurred) text raster. This is
    // the authoritative silhouette: it hard-clips ALL output to the true glyph
    // shape, so refraction can never spill past the letter edge, and it carries
    // the font rasteriser's own antialiasing for clean edges.
    float mask = texture(maskTex, uv).a;
    if (mask <= 0.001) {
        fragColor = vec4(0.0);
        return;
    }

    if (solidMode > 0.5) {
        // Opaque fill (panels / no-wallpaper fallback): flat tinted glyph.
        vec3 col = glyphRim(tint.rgb, ndir, depthPx, 8.0);
        fragColor = vec4(col * mask, mask) * qt_Opacity;
        return;
    }

    if (fallbackMode > 0.5) {
        // Glass mode but no wallpaper to refract (plasmoidviewer / panels):
        // translucent tinted glyph so the widget is still visible.
        float a = mask * fallbackOpacity;
        vec3 col = glyphRim(tint.rgb, ndir, depthPx, 8.0);
        fragColor = vec4(col * a, a) * qt_Opacity;
        return;
    }

    float band = max(refractThickness, 0.0);
    // The outer AA feather (depthPx <= 0) clamps to the contour.
    float bevelT = band > 0.0 ? clamp(depthPx / band, 0.0, 1.0) : 1.0;

    vec3 col;
    if (bevelT >= 1.0) {
        col = sampleBackdrop(uv);
    } else {
        float sinTilt = (1.0 - bevelT) * (1.0 - bevelT) * clamp(bevelSteep, 0.0, 0.99);
        vec2 toUV = band * 1.5 * (refractScale / 100.0) / size;
        float spread = chromaStrength * 0.15;

        col.g = sampleBackdrop(uv + bevelShift(ndir, sinTilt, refractIOR) * toUV).g;
        col.r = sampleBackdrop(uv + bevelShift(ndir, sinTilt, refractIOR * (1.0 - spread)) * toUV).r;
        col.b = sampleBackdrop(uv + bevelShift(ndir, sinTilt, refractIOR * (1.0 + spread)) * toUV).b;
    }
    col = applyVibrancy(col, dot(tint.rgb, LUMA));
    col = mix(col, tint.rgb, tint.a);

    col = glyphRim(col, ndir, depthPx, band > 0.0 ? band : 8.0);

    // Qt Quick blends ShaderEffect output as premultiplied alpha. `mask` is the
    // sharp glyph coverage sampled above — output is hard-contained in the glyph.
    fragColor = vec4(col * mask, mask) * qt_Opacity;
}
