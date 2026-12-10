#version 440

// Liquid-glass fragment shader, modelled on the macOS 27 material.
//
// The panel is treated as a thick slab with a rounded bevel along its edge:
//   * Refraction: the bevel gives every pixel in the edge band a 3D normal and
//     the view ray is bent through it with refract() (R/G/B use slightly
//     different indices for dispersion). The flat interior doesn't bend.
//   * Vibrancy: the backdrop is saturated and its brightness pulled toward the
//     tint, so busy wallpapers calm down without turning gray.
//   * Rim: lit from straight above (leaning a little toward the cursor on
//     hover). From the silhouette inward: a dark outline that is darkest on the
//     sides, a bright specular line on the top and bottom, then the bevel's own
//     shade and a faint inner highlight. That dark / light / dark stack is what
//     gives the glass its thickness.
//
// The "shared glass material" block is duplicated in liquidglasstext.frag
// (qsb has no #include); keep the two copies identical.
//
// qt_TexCoord0 is widget-local UV (0..1).
// uvOffset/uvScale map widget UV -> wallpaper UV.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4  qt_Matrix;
    float qt_Opacity;
    vec2  size;              // widget size in px
    float radius;            // corner radius in px
    float roundness;         // superellipse exponent; 2 = circle, 5 ≈ iOS squircle
    float refractThickness;  // bevel width in px
    float refractIOR;
    float refractScale;      // 100 = the bevel is 1.5x as deep as it is wide
    float chromaStrength;    // 0..1 chromatic aberration
    vec4  tint;
    vec4  tintBottom;
    vec4  solidHalo;         // rgb = glow colour, a = strength (0 = off); solid fills only
    vec2  uvOffset;
    vec2  uvScale;
    vec2  mousePos;          // widget-local UV (0..1); (-1,-1) = no mouse
    float mouseFade;         // 0..1 hover fade
    float specStrength;      // 0..1 highlights
    vec4  overlayDarken;     // rgb = target blend color, a = band height (0 = off)
    float rimDepth;          // 0..1 dark outline and bevel shade
    float vibrancy;          // 0..1 saturation boost + contrast compression
    float bevelSteep;        // sine of the bevel's tilt at the silhouette (< 1)
    float highlightFollow;   // 0 = lit from above, 1 = highlight follows the cursor
    float highlightWidth;    // 1 = the normal width
};

layout(binding = 1) uniform sampler2D backdrop;

// --- Shape SDF: superellipse-cornered rounded rect (squircle) ---

// Squircle / rounded-box SDF with analytic gradient.
//
// Returns vec3(d, nx, ny) where (nx, ny) is the unit outward normal.
//
//   q     = |p| - b + r
//   arc   = (qx^n + qy^n)^(1/n)   — qx = max(q.x, 0), qy = max(q.y, 0)
//   d_rel = min(max(q.x, q.y), 0) + arc - r
//   d     = d_rel / |∇|           — normalize to unit-gradient distance
//
// Fast paths:
//   * Interior (qx == 0 && qy == 0): level-set slope is 1 from the
//     min/max term; no pow() needed.
//   * Straight edge (exactly one of qx/qy is zero): p-norm collapses to
//     |q.x| or |q.y|; gradient is axis-aligned; no pow() needed.
//   * Corner wedge (both qx > 0 && qy > 0): p-norm and analytic
//     gradient.
//
// Sign convention: normal flipped by sign(p) at return time so it
// points outward in original p-space (q uses abs(p)).
vec3 sceneSDFAndNormal(vec2 p) {
    vec2 b = size * 0.5;
    float n = max(roundness, 2.0);
    float r = clamp(radius, 0.0, min(b.x, b.y));

    vec2 q = abs(p) - b + vec2(r);
    float qx = max(q.x, 0.0);
    float qy = max(q.y, 0.0);

    float d;
    vec2 nrm;

    if (qx <= 0.0 && qy <= 0.0) {
        // Interior: nearest silhouette is the straight edge. Level-set
        // slope is 1 already; normal is the axis with the larger q.
        d = max(q.x, q.y) - r;
        nrm = q.x >= q.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
    } else if (qx == 0.0) {
        // Top/bottom straight edge past the corner box.
        d = qy - r;
        nrm = vec2(0.0, 1.0);
    } else if (qy == 0.0) {
        // Left/right straight edge past the corner box.
        d = qx - r;
        nrm = vec2(1.0, 0.0);
    } else {
        // Corner wedge: both qx, qy > 0.
        float qxn = pow(qx, n);
        float qyn = pow(qy, n);
        float arc = pow(qxn + qyn, 1.0 / n);
        // ∂arc/∂x = (qx/arc)^(n-1); same for y.
        float gx = pow(qx / arc, n - 1.0);
        float gy = pow(qy / arc, n - 1.0);
        float gradLen = sqrt(gx*gx + gy*gy);
        d   = (arc - r) / max(gradLen, 1e-3);
        nrm = vec2(gx, gy) / max(gradLen, 1e-3);
    }

    // q uses abs(p); flip the normal back to original-space signs.
    nrm *= vec2(p.x < 0.0 ? -1.0 : 1.0, p.y < 0.0 ? -1.0 : 1.0);
    return vec3(d, nrm);
}

// Distance-only helper for the silhouette mask / outside test.
float sceneSDF(vec2 p) {
    return sceneSDFAndNormal(p).x;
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

// A corner curve of radius r and exponent n, moved inward until it passes
// through p. Returns vec3(depth, normal): how far it moved, and its normal
// there. With a and a - k*r the larger and smaller of q, the depth d solves
// (a+d)^n + (a+d-k*r)^n = r^n.
vec3 insetCorner(vec2 p, float r, float n) {
    vec2 q = abs(p) - size * 0.5 + vec2(r);
    float a = max(q.x, q.y);

    float k = abs(q.x - q.y) / r;
    float x = 1.0;                      // (a + d) / r
    vec2 axes = vec2(1.0, 0.0);         // normal along (larger, smaller) axis
    if (k < 1.0) {
        // Newton from 1: the function is convex, so it only descends onto the
        // root. Four steps are plenty for exponents up to 10.
        for (int i = 0; i < 4; i++) {
            float y = max(x - k, 0.0);
            float xp = pow(x, n - 1.0);
            float yp = pow(y, n - 1.0);
            x -= (xp * x + yp * y - 1.0) / (n * (xp + yp));
        }
        axes = normalize(vec2(pow(x, n - 1.0), pow(max(x - k, 0.0), n - 1.0)));
    }

    vec2 nrm = q.x >= q.y ? axes : axes.yx;
    nrm *= vec2(p.x < 0.0 ? -1.0 : 1.0, p.y < 0.0 ? -1.0 : 1.0);
    return vec3(r * x - a, nrm);
}

// The bevel's depth and tilt direction, for its shading (the refraction has
// its own, see bendPx). Every line of equal depth is one corner curve moved
// inward, so the light turns the corner smoothly at any bevel width. The true
// contour distance can't do that: its corners get tighter the further in it
// goes, and fold into a hard diagonal seam.
//
// The curve is the widget's own corner, made at least as wide as the bevel
// (a tighter one would shade four flat faces meeting on the diagonals, like a
// pyramid seen from above) and at least as square as exponent 4.
vec3 bevelGeometry(vec2 p, float band, float reach) {
    float maxR = min(size.x, size.y) * 0.5;
    float r = clamp(max(radius, band), 2.0, maxR);
    float n = max(roundness, 4.0);

    // Deep interior: past every layer that reads this (x never drops below
    // 0.7), so skip the solve.
    vec2 q = abs(p) - size * 0.5 + vec2(r);
    if (0.7 * r - max(q.x, q.y) >= reach) return vec3(reach, 0.0, 0.0);

    return insetCorner(p, r, n);
}

// The bevel's tilt (as a sine) at t: 0 = silhouette, 1 = flat face. Zero slope
// where the two meet, so there's no visible seam.
float bevelTilt(float t) {
    float u = 1.0 - clamp(t, 0.0, 1.0);
    return u * u * clamp(bevelSteep, 0.0, 0.99);
}

// --- Corner refraction ---

// Length, in px, of the refraction's inward shift for a tilt.
float bendLen(float sinTilt, float ior, float glassDepth) {
    return -bevelShift(vec2(1.0, 0.0), sinTilt, ior).x * glassDepth;
}

// How far the bevel follows the outline around the corners (0..1). Bending
// toward the outline only works while the corner is wider than both the bevel
// and the longest shift: past that the shifts cross the corner's centre, and
// the backdrop folds into wedges and islands along the diagonals.
float cornerFollow(float r, float band, float maxShift) {
    return smoothstep(1.0, 1.6, r / max(max(band, maxShift), 1.0));
}

// The refraction's shift, in px, for one colour.
//
// Tight corners: a pane with a bevel on each side. The left/right bevels only
// bend x and the top/bottom ones only bend y, so where two meet both simply
// apply. There is no direction to turn through the corner, so nothing can
// split along the diagonal, at any radius down to a square corner.
// Round corners: along the outline's normal, so a circle is a round lens.
//
// `tilts` are the bevel's tilts by distance to the side (x), to the top or
// bottom (y) and to the outline (z). `inward` points at the centre, per axis.
vec2 bendPx(vec3 tilts, vec2 inward, vec2 outlineN, float follow, float ior,
            float glassDepth) {
    vec2 pane = inward * vec2(bendLen(tilts.x, ior, glassDepth),
                              bendLen(tilts.y, ior, glassDepth));
    if (follow <= 0.0) return pane;
    return mix(pane, -outlineN * bendLen(tilts.z, ior, glassDepth), follow);
}

// --- Highlight that follows the cursor ---

// Free-following border specular. A primary highlight tracks the
// cursor (or rests at TL); a secondary highlight appears at the
// antipodal point at reduced intensity. Both attenuate exponentially
// from their respective positions.
vec3 cornerSpec(vec2 p, float depthPx) {
    if (specStrength <= 0.0) return vec3(0.0);

    float maxStrokePx = 3.0 * highlightWidth;
    float featherPx   = 2.0 * highlightWidth;
    const float SECONDARY_INT = 0.65;

    vec2 b = size * 0.5;

    vec2 restLight = vec2(-b.x, b.y) * 1.2;
    bool hovering  = mouseFade > 0.0 && mousePos.x >= 0.0 && mousePos.y >= 0.0;
    vec2 cursorPx  = (mousePos - vec2(0.5)) * size;
    vec2 lightPx   = hovering ? mix(restLight, cursorPx, mouseFade) : restLight;

    vec2 antiLight = -lightPx;

    float taper = max(size.x, size.y) * 0.7;
    float primaryAtt   = exp(-distance(p, lightPx)   / taper);
    float secondaryAtt = exp(-distance(p, antiLight)  / taper) * SECONDARY_INT;

    float tPx = max(primaryAtt, secondaryAtt) * maxStrokePx;
    float stroke = 1.0 - smoothstep(tPx - featherPx, tPx, depthPx);

    float I = stroke * specStrength * 0.55;
    return vec3(1.0, 0.98, 0.94) * I;
}

vec3 edgeSpec(vec2 ndir, float depthPx) {
    if (specStrength <= 0.0) return vec3(0.0);

    // A very shallow lip highlight around the silhouette. Directional
    // weighting keeps it from becoming a flat white outline.
    float lip = 1.0 - smoothstep(0.0, 3.0 * highlightWidth, max(depthPx, 0.0));
    vec2 lightDir = normalize(vec2(-0.45, 0.90));
    float facing = 0.35 + 0.65 * clamp(dot(ndir, lightDir) * 0.5 + 0.5, 0.0, 1.0);
    float I = lip * facing * specStrength * 0.10;
    return vec3(1.0, 0.98, 0.94) * I;
}

void main() {
    vec2 uv = qt_TexCoord0;
    float pixel = fwidth(uv.x * size.x);
    vec2 p  = (uv - vec2(0.5)) * size;
    vec3 dn = sceneSDFAndNormal(p);
    float d = dn.x;
    vec2 ndir = dn.yz;

    // Outside the shape (past the feather band): fully transparent.
    if (d > 1.5) {
        fragColor = vec4(0.0);
        return;
    }

    float depthPx = -d;
    float band = clamp(refractThickness, 0.0, min(size.x, size.y) * 0.5);

    vec3 tintColor = mix(tint.rgb, tintBottom.rgb, tintBottom.a > 0.0 ? uv.y : 0.0);
    if (solidHalo.a > 0.0) {
        // A soft glow rising from below the bottom edge, widest at the centre.
        vec2 g = vec2((uv.x - 0.5) / 0.9, (uv.y - 1.1) / 0.85);
        float glow = 1.0 - smoothstep(0.0, 1.0, length(g));
        tintColor = mix(tintColor, solidHalo.rgb, solidHalo.a * glow * glow);
    }
    float tintAlpha = tint.a;
    // Dark vs light rim balance follows the tint itself.
    float tintLum = dot(tintColor, LUMA);

    // Position on the bevel. Fragments in the outer AA feather clamp to t = 0;
    // the silhouette mask blends them out.
    // Solid mode has no bevel to refract through, but shades a narrow one so
    // the fill still gets the same edge.
    float shadeBand = band > 0.0 ? band : 12.0;
    // The rim's inner glow reads the normal up to 8px in, even on a thin bevel.
    vec3 bevel = bevelGeometry(p, shadeBand, max(shadeBand, 8.0));
    float t = clamp(bevel.x / shadeBand, 0.0, 1.0);
    float sinTilt = bevelTilt(t);

    vec3 col;
    vec2 edgeDist = size * 0.5 - abs(p);
    if (band <= 0.0 || min(min(edgeDist.x, edgeDist.y), depthPx) >= band) {
        col = sampleBackdrop(uv);
    } else {
        float glassDepth = band * 1.5 * (refractScale / 100.0);
        float spread = chromaStrength * 0.15;
        float r = clamp(radius, 0.0, min(size.x, size.y) * 0.5);
        float follow = cornerFollow(r, band, bendLen(bevelTilt(0.0), refractIOR, glassDepth));
        vec2 inward = vec2(p.x < 0.0 ? 1.0 : -1.0, p.y < 0.0 ? 1.0 : -1.0);
        vec3 tilts = vec3(bevelTilt(edgeDist.x / band), bevelTilt(edgeDist.y / band),
                          follow > 0.0 ? bevelTilt(depthPx / band) : 0.0);

        col.g = sampleBackdrop(uv + bendPx(tilts, inward, ndir, follow, refractIOR, glassDepth) / size).g;
        col.r = sampleBackdrop(uv + bendPx(tilts, inward, ndir, follow, refractIOR * (1.0 - spread), glassDepth) / size).r;
        col.b = sampleBackdrop(uv + bendPx(tilts, inward, ndir, follow, refractIOR * (1.0 + spread), glassDepth) / size).b;
    }
    // A fully opaque tint (solid mode) hides the backdrop either way.
    col = applyVibrancy(col, tintLum);
    col = mix(col, tintColor, tintAlpha);

    // Overlay darken: bottom gradient blending toward a target color (lyrics mode)
    if (overlayDarken.a > 0.0) {
        float darkenT = smoothstep(1.0 - overlayDarken.a, 1.0, uv.y);
        col = mix(col, overlayDarken.rgb, darkenT);
    }

    if (highlightFollow > 0.5) {
        col += edgeSpec(ndir, depthPx) + cornerSpec(p, depthPx);
    } else {
        float tilt = (mousePos.x >= 0.0) ? (mousePos.x - 0.5) * 2.0 * mouseFade : 0.0;
        col = applyRim(col, ndir, bevel.yz, depthPx, t, sinTilt, lightDirection(tilt),
                       tintLum, refractIOR, 1.0, pixel, highlightWidth);
    }

    // Final AA mask at the silhouette. ~1px feather centered exactly
    // on the geometric edge — narrower than the previous 2.5px so
    // corners (where the AA feather covers more screen pixels per SDF
    // unit) don't read as a bright halo against the wallpaper.
    float mask = 1.0 - smoothstep(-0.5, 0.5, d);

    // Qt Quick blends ShaderEffect output as premultiplied alpha. The
    // silhouette feather must premultiply RGB by the mask; otherwise
    // fractional-alpha edge pixels still carry full tint/solid color and
    // blend as a bright fringe, most visible around squircle corners.
    fragColor = vec4(col * mask, mask) * qt_Opacity;
}
