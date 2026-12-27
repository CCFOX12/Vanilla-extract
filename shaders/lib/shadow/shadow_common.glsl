#ifndef LIB_SHADOW_COMMON
#define LIB_SHADOW_COMMON

#include "/lib/common/settings.glsl"

float calcShadowDistortFactor(vec2 shadowClipXY) {
    return length(shadowClipXY) * SHADOW_DISTORT_BIAS + (1.0 - SHADOW_DISTORT_BIAS);
}

vec3 distortShadowClipPos(vec3 shadowClipPos, out float distortFactor) {
    distortFactor = calcShadowDistortFactor(shadowClipPos.xy);
    vec3 distorted = shadowClipPos;
    distorted.xy /= distortFactor;
    distorted.z *= 0.5;
    return distorted;
}

vec3 applyPixelLockPlayerPos(vec3 playerPos, vec3 geoNormal, vec3 camPos, float res) {
    if (res <= 0.5) {
        return playerPos;
    }
    vec3 blockLocalPos = playerPos + fract(camPos);
    vec3 snapped = (floor(blockLocalPos * res + 0.0001) + 0.5) / res;
    vec3 delta = snapped - blockLocalPos;
    return playerPos + (delta - geoNormal * dot(delta, geoNormal));
}

#endif
