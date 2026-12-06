#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

/// Animated water fill for the hydration view.
/// size: view size in points, time: seconds, level: 0...1 fill, deep/light: water colors, tilt: -1...1 slosh.
[[ stitchable ]] half4 waterFill(float2 position, half4 color, float2 size, float time, float level,
                                 half4 deep, half4 light, float tilt) {
    float x = position.x / size.x;
    float y = position.y / size.y;           // 0 at top, 1 at bottom
    float surface = 1.0 - clamp(level, 0.0, 1.0);
    float slope = tilt * 0.06 * (x - 0.5);

    // Two waves at different speeds give the surface depth.
    float front = surface + slope + 0.014 * sin(x * 9.0 + time * 2.1) + 0.007 * sin(x * 21.0 - time * 3.3);
    float back  = surface + slope + 0.018 * sin(x * 6.5 - time * 1.6 + 1.7);

    float top = min(front, back);
    if (y < top || level <= 0.001) {
        return half4(0.0);
    }

    float depth = clamp((y - surface) / max(level, 0.05), 0.0, 1.0);
    half4 c = mix(light, deep, half(depth));

    // Only the back wave shows above the front wave, slightly lighter and translucent.
    if (y < front) {
        c = mix(c, light, 0.35h);
        c.a *= 0.6h;
    }

    // Soft caustic shimmer and a bright surface line.
    float shimmer = 0.05 * sin(x * 38.0 + time * 1.3) * sin(y * 26.0 - time * 0.9);
    float edge = smoothstep(0.012, 0.0, fabs(y - front));
    c.rgb = clamp(c.rgb + half3(shimmer) + half3(edge * 0.35), 0.0h, 1.0h);

    return half4(c.rgb * c.a, c.a);
}
