#ifndef LIB_COMMON_FOG_MATH
#define LIB_COMMON_FOG_MATH

#include "/lib/common/settings.glsl"

float computeFogDistance(vec3 viewPos, vec3 playerPos, bool useCylindrical) {
    if (useCylindrical) {
        return max(length(playerPos.xz), abs(playerPos.y));
    }
    return length(viewPos);
}

vec3 applyIrisDistanceFog(vec3 color, vec3 playerPos, vec3 fogCol, float startDist, float endDist) {
    float fogDist = max(length(playerPos.xz), abs(playerPos.y));
    float fogFactor = smoothstep(startDist, max(endDist, startDist + 1.0e-3), fogDist);
    return mix(color, fogCol, fogFactor);
}

vec3 computeSkyMatchedFogColor(vec3 viewDirWorld, vec3 skyCol, vec3 fogCol, float rainAmt, int eyeInWater) {
    float len2 = dot(viewDirWorld, viewDirWorld);
    vec3 dir = (len2 > 1.0e-8) ? (viewDirWorld * inversesqrt(len2)) : vec3(0.0, 1.0, 0.0);
    float upDot = clamp(dir.y, 0.0, 1.0);
    float horizonFog = pow(1.0 - upDot, 3.2);
    horizonFog = clamp(horizonFog + smoothstep(0.14, 0.0, dir.y), 0.0, 1.0);
    horizonFog = mix(horizonFog, 1.0, clamp(rainAmt * 0.55, 0.0, 0.7));
    if (eyeInWater > 0) {
        horizonFog = mix(horizonFog, 1.0, 0.75);
    }
    vec3 dome = mix(skyCol, fogCol, horizonFog);
    if (dir.y < 0.0) {
        dome = fogCol;
    }
    return dome;
}

float computeVoxyFarBlocks(int vxDist, float renderFar) {
    return max(float(vxDist), renderFar * 2.5);
}

bool isThickVanillaEnvFog(float fogStartVal, float fogEndVal, float renderFarVal) {
    return (fogEndVal > 0.0)
        && (fogEndVal > fogStartVal + 0.5)
        && (fogEndVal <= 112.0)
        && (fogEndVal < renderFarVal * 0.65)
        && (fogStartVal < fogEndVal * 0.35);
}

vec3 applyLinearVanillaEnvFog(vec3 color, vec3 playerPos, vec3 fogCol, float startDist, float endDist, bool cylindrical) {
    float fogDist = cylindrical
        ? max(length(playerPos.xz), abs(playerPos.y))
        : length(playerPos);
    float fogFactor = clamp((fogDist - startDist) / max(endDist - startDist, 1.0e-3), 0.0, 1.0);
    return mix(color, fogCol, fogFactor);
}

vec3 applyDualLayerVanillaFog(
    vec3 color,
    vec3 playerPos,
    vec3 fogCol,
    vec3 skyCol,
    float rainAmt,
    float borderStart,
    float borderEnd,
    bool borderCylindrical,
    int eyeInWater
) {
#if ATMO_FOG_ENABLED == 1
#ifndef IS_CLOUDS
    float sphereDist = length(playerPos);
    float d = max(sphereDist - float(ATMO_FOG_START), 0.0);
    float rainBoost = 1.0 + clamp(rainAmt, 0.0, 1.0) * 0.65;
    float rate = 0.0030 * float(ATMO_FOG_DENSITY) * rainBoost;
    float maxCap = clamp(float(ATMO_FOG_MAX) + clamp(rainAmt, 0.0, 1.0) * 0.15, 0.0, 0.85);
    float atmoFactor = maxCap * (1.0 - exp(-d * rate));
    float skyMix = 0.30 * (1.0 - clamp(rainAmt, 0.0, 1.0) * 0.70);
    vec3 atmoColor = mix(fogCol, skyCol, skyMix);
    color = mix(color, atmoColor, atmoFactor);
#endif
#endif

    float borderDist = borderCylindrical
        ? max(length(playerPos.xz), abs(playerPos.y))
        : length(playerPos);
    float borderFactor = smoothstep(borderStart, max(borderEnd, borderStart + 1.0e-3), borderDist);
    vec3 fadeCol = computeSkyMatchedFogColor(playerPos, skyCol, fogCol, rainAmt, eyeInWater);
    return mix(color, fadeCol, borderFactor);
}

#endif

#ifndef SKIP_FOG_UNIFORMS
#ifndef LIB_COMMON_FOG
#define LIB_COMMON_FOG

#ifndef UNIFORM_FOG_COLOR
#define UNIFORM_FOG_COLOR
uniform vec3 fogColor;
#endif
#ifndef UNIFORM_SKY_COLOR
#define UNIFORM_SKY_COLOR
uniform vec3 skyColor;
#endif
#ifndef UNIFORM_RAIN_STRENGTH
#define UNIFORM_RAIN_STRENGTH
uniform float rainStrength;
#endif
uniform float fogStart;
uniform float fogEnd;
uniform int fogShape;
uniform float far;
#ifndef UNIFORM_IS_EYE_IN_WATER
#define UNIFORM_IS_EYE_IN_WATER
uniform int isEyeInWater;
#endif
uniform float blindness;
uniform float darknessFactor;

#ifndef UNIFORM_GBUFFER_MODELVIEW_INVERSE
#define UNIFORM_GBUFFER_MODELVIEW_INVERSE
uniform mat4 gbufferModelViewInverse;
#endif

#ifdef VOXY
#ifndef UNIFORM_VX_RENDER_DISTANCE
#define UNIFORM_VX_RENDER_DISTANCE
uniform int vxRenderDistance;
#endif
#endif

vec3 applyVanillaFog(vec3 color, vec3 viewPos, vec3 playerPos) {
    float renderFar = max(far, 16.0);
    bool statusEnvFog =
        (isEyeInWater > 0) ||
        (blindness > 0.001) ||
        (darknessFactor > 0.001);
    bool thickDimFog = isThickVanillaEnvFog(fogStart, fogEnd, renderFar);
#ifndef VOXY
    bool validVanillaFog =
        (fogEnd > 0.0) &&
        (fogEnd > fogStart + 0.5) &&
        (fogEnd < renderFar * 1.5);
#endif

    float borderStart;
    float borderEnd;
    bool borderCylindrical;

    if ((statusEnvFog || thickDimFog) && fogEnd > 0.0) {
        float startD = max(fogStart, 0.0);
        bool isCyl = (fogShape == 1) && !thickDimFog;
        return applyLinearVanillaEnvFog(color, playerPos, fogColor, startD, fogEnd, isCyl);
#ifdef VOXY
    } else {
        float voxyFarBlocks = computeVoxyFarBlocks(vxRenderDistance, renderFar);
        borderStart = voxyFarBlocks * 0.72;
        borderEnd = voxyFarBlocks * 0.98;
        borderCylindrical = true;
#else
    } else if (validVanillaFog) {
        borderStart = max(fogStart, 0.0);
        borderEnd = fogEnd;
        borderCylindrical = (fogShape == 1);
    } else {
        borderStart = renderFar * 0.70;
        borderEnd = renderFar * 0.98;
        borderCylindrical = true;
#endif
    }

    return applyDualLayerVanillaFog(
        color, playerPos, fogColor, skyColor, rainStrength,
        borderStart, borderEnd, borderCylindrical, isEyeInWater
    );
}

vec3 applyVanillaFog(vec3 color, vec3 viewPos) {
    vec3 playerPos = (gbufferModelViewInverse * vec4(viewPos, 1.0)).xyz;
    return applyVanillaFog(color, viewPos, playerPos);
}

#endif
#endif
