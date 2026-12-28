#version 440

// Rounds the corners of a shape (glyphs, here) without softening its edges.
//
// The coverage is blurred over `radius` texels, then cut again at 0.5. A
// straight edge's blurred coverage crosses 0.5 exactly where the edge was,
// so edges stay put and stay crisp; at a corner less than half the blur
// footprint is covered, so the cut moves inward and the corner comes out
// round (inner corners fill in the same way). Used by CondensedNumber.qml
// for the clock digits, which Apple draws with slightly soft corners.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4  qt_Matrix;
    float qt_Opacity;
    vec2  texel;    // one texel of `source`, in UV
    float radius;   // blur reach in texels; the corner radius follows it
};

layout(binding = 1) uniform sampler2D source;

void main() {
    // Gaussian over a 7x7 grid spanning +-radius.
    float sigma = max(radius * 0.5, 1e-3);
    float step = radius / 3.0;
    vec4 sum = vec4(0.0);
    float wsum = 0.0;
    for (int j = -3; j <= 3; j++) {
        for (int i = -3; i <= 3; i++) {
            vec2 o = vec2(float(i), float(j)) * step;
            float w = exp(-dot(o, o) / (2.0 * sigma * sigma));
            sum += texture(source, qt_TexCoord0 + o * texel) * w;
            wsum += w;
        }
    }
    vec4 avg = sum / wsum;

    // Cut at half coverage, antialiased over about one pixel.
    float aa = max(fwidth(avg.a), 1e-3);
    float a = smoothstep(0.5 - aa, 0.5 + aa, avg.a);
    vec3 rgb = avg.a > 1e-4 ? avg.rgb / avg.a : vec3(0.0);
    fragColor = vec4(rgb * a, a) * qt_Opacity;
}
