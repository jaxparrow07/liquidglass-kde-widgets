#version 440

// One pass of a separable Gaussian for the backdrop ("Quality" blur).
//
// `direction` is one texel of the source along the blur axis, in UV. `sigma`
// is in source texels. Taps are paired with the bilinear trick at whole-texel
// spacing (13 fetches cover +/-12 texels, which is 3 sigma for sigma <= 4).
// BackdropBlur.qml picks a downsample level that keeps sigma within that.
//
// blur_h/blur_v are a different filter: TextGlass uses them to turn the glyph
// coverage into a distance ramp, which depends on their exact response.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4  qt_Matrix;
    float qt_Opacity;
    float sigma;
    vec2  direction;
};

layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 uv = qt_TexCoord0;
    float s = clamp(sigma, 0.001, 4.0);
    float k = -0.5 / (s * s);

    vec4 sum = texture(source, uv);
    float total = 1.0;

    for (int i = 0; i < 6; i++) {
        float a = float(2 * i + 1);
        float b = a + 1.0;
        float wa = exp(k * a * a);
        float wb = exp(k * b * b);
        float w = wa + wb;
        // Both weights underflow for tiny sigma; skip instead of dividing by 0.
        if (w < 1e-6)
            break;
        vec2 o = direction * ((a * wa + b * wb) / w);
        sum += (texture(source, uv + o) + texture(source, uv - o)) * w;
        total += 2.0 * w;
    }

    fragColor = sum / total * qt_Opacity;
}
