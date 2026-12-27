#ifndef LIB_POST_AA_JITTER
#define LIB_POST_AA_JITTER

#include "/lib/common/settings.glsl"

#ifndef UNIFORM_FRAME_COUNTER
#define UNIFORM_FRAME_COUNTER
uniform int frameCounter;
#endif
#ifndef UNIFORM_VIEW_SIZE
#define UNIFORM_VIEW_SIZE
uniform float viewWidth;
uniform float viewHeight;
#endif

vec2 getTaaJitterOffset(int frame) {
    const vec2 kHalton8[8] = vec2[8](
        vec2( 0.000000, -0.166667),
        vec2(-0.250000,  0.166667),
        vec2( 0.250000, -0.388889),
        vec2(-0.375000, -0.055556),
        vec2( 0.125000,  0.277778),
        vec2(-0.125000, -0.277778),
        vec2( 0.375000,  0.055556),
        vec2(-0.437500,  0.388889)
    );
    int idx = int(mod(float(frame), 8.0));
    if (idx < 0) {
        idx += 8;
    }
    vec2 pixel = kHalton8[idx];
    return pixel * 0.45 * 2.0 / max(vec2(viewWidth, viewHeight), vec2(1.0));
}

void applyTaaJitter(inout vec4 clipPos) {
#if AA_MODE >= 2 && DEBUG_VIEW == 0
    clipPos.xy += getTaaJitterOffset(frameCounter) * clipPos.w;
#endif
}

#endif
