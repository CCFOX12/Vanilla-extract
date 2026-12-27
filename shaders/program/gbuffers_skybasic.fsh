#include "/lib/common/common.glsl"

in vec4 vColor;
in vec3 vViewPos;

#ifndef UNIFORM_GBUFFER_MODELVIEW_INVERSE
#define UNIFORM_GBUFFER_MODELVIEW_INVERSE
uniform mat4 gbufferModelViewInverse;
#endif
#ifndef UNIFORM_FOG_COLOR
#define UNIFORM_FOG_COLOR
uniform vec3 fogColor;
#endif
uniform vec3 skyColor;
#ifndef UNIFORM_IS_EYE_IN_WATER
#define UNIFORM_IS_EYE_IN_WATER
uniform int isEyeInWater;
#endif
uniform float blindness;
uniform float darknessFactor;
#ifndef UNIFORM_RAIN_STRENGTH
#define UNIFORM_RAIN_STRENGTH
uniform float rainStrength;
#endif
uniform int renderStage;

/* RENDERTARGETS: 0,1 */
layout(location = 0) out vec4 fragColor;
layout(location = 1) out vec4 fragLight;

void main() {
    vec3 worldDir = safeNormalize((gbufferModelViewInverse * vec4(vViewPos, 0.0)).xyz);
    float upDot = clamp(worldDir.y, 0.0, 1.0);
    float horizonFog = pow(1.0 - upDot, 3.2);
    horizonFog = clamp(horizonFog + smoothstep(0.14, 0.0, worldDir.y), 0.0, 1.0);
    horizonFog = mix(horizonFog, 1.0, clamp(rainStrength * 0.55, 0.0, 0.7));
    if (isEyeInWater > 0) {
        horizonFog = mix(horizonFog, 1.0, 0.75);
    }

    bool isStar = false;
#ifdef MC_RENDER_STAGE_STARS
    isStar = (renderStage == MC_RENDER_STAGE_STARS);
#endif
    if (!isStar) {
        isStar =
            abs(vColor.r - vColor.g) < 0.04 &&
            abs(vColor.g - vColor.b) < 0.04 &&
            vColor.r > 0.45;
    }

    vec3 dome = mix(vColor.rgb, fogColor, horizonFog);
    if (worldDir.y < 0.0) {
        dome = fogColor;
    }
    if (isStar) {
        dome = mix(vColor.rgb, fogColor, pow(horizonFog, 0.7));
        if (worldDir.y < 0.0) {
            dome = fogColor;
        }
    }

    dome *= 1.0 - clamp(blindness, 0.0, 1.0);
    dome *= 1.0 - clamp(darknessFactor, 0.0, 1.0) * 0.9;

    fragColor = vec4(dome, vColor.a);
    fragLight = vec4(0.0, 0.0, 0.0, 0.0);
}
