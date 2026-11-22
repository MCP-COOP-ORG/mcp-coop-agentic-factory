#include <metal_stdlib>
using namespace metal;

static inline float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

static inline float smoothValueNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);

    float a = hash21(i);
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));

    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

/// Мягкая органическая текстура (бумага / меловая доска) с перцептивной адаптацией под светлую и тёмную темы.
[[stitchable]] half4 fineGrainNoise(float2 position, half4 color, float intensity) {
    // Два мягких масштаба без резкой попиксельной ряби
    float n1 = smoothValueNoise(position * 0.45);
    float n2 = smoothValueNoise(position * 0.18 + 17.3);
    float combined = (n1 * 0.65 + n2 * 0.35) - 0.5;

    // На тёмной поверхности глаз острее воспринимает перепады яркости — мягко снижаем амплитуду
    half luma = dot(color.rgb, half3(0.299h, 0.587h, 0.114h));
    half perceptualScale = mix(half(0.38), half(1.0), luma);
    half delta = half(combined * intensity) * perceptualScale;

    return half4(clamp(color.rgb + delta, half3(0.0h), half3(1.0h)), color.a);
}
