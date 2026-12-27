#ifndef LIB_SHADOW_SHADOW
#define LIB_SHADOW_SHADOW

#include "/lib/common/common.glsl"
#include "/lib/shadow/shadow_common.glsl"

#ifndef UNIFORM_CAMERA_POSITION
#define UNIFORM_CAMERA_POSITION
uniform vec3 cameraPosition;
#endif

uniform sampler2D shadowtex0;
uniform sampler2D shadowtex1;
uniform sampler2D shadowcolor0;
uniform mat4 shadowModelView;
uniform mat4 shadowProjection;
#ifndef UNIFORM_SHADOW_LIGHT_POSITION
#define UNIFORM_SHADOW_LIGHT_POSITION
uniform vec3 shadowLightPosition;
#endif
#ifndef UNIFORM_GBUFFER_MODELVIEW_INVERSE
#define UNIFORM_GBUFFER_MODELVIEW_INVERSE
uniform mat4 gbufferModelViewInverse;
#endif
#ifndef UNIFORM_RAIN_STRENGTH
#define UNIFORM_RAIN_STRENGTH
uniform float rainStrength;
#endif

vec2 vogelDisk(int i, int n) {
    float r = sqrt((float(i) + 0.5) / float(n));
    float theta = float(i) * 2.399963229728653;
    return vec2(cos(theta), sin(theta)) * r;
}

vec3 sampleShadowTap(vec2 uv, float cmpZ) {
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
        return vec3(1.0);
    }
    float depthOpaque = texture(shadowtex1, uv).r;
    if (depthOpaque < cmpZ) {
        return vec3(0.0);
    }
    return vec3(1.0);
}

vec3 computePixelLockedShadow(vec3 playerPos, vec3 geoNormal, float skyLmY, bool isTerrain, bool isFoliage) {
    vec3 shadowLightDir = safeNormalize(mat3(gbufferModelViewInverse) * shadowLightPosition);
    float NdotL = dot(geoNormal, shadowLightDir);

    float horizonFade = smoothstep(0.02, 0.14, shadowLightDir.y);
    if (horizonFade <= 0.001) {
        return vec3(0.0);
    }

    float facing = isFoliage ? 1.0 : smoothstep(0.0, 0.12, NdotL);
    if (facing <= 0.001) {
        return vec3(0.0);
    }

    vec3 evalPos = isTerrain
        ? applyPixelLockPlayerPos(playerPos, geoNormal, cameraPosition, float(SHADOW_PIXEL_RES))
        : playerPos;

    float distFade = 1.0 - smoothstep(shadowDistance * 0.82, shadowDistance * 0.98, length(evalPos));
    if (distFade <= 0.001) {
        float caveGuardEarly = smoothstep(0.04, 0.16, skyLmY);
        float weatherFadeEarly = 1.0 - rainStrength * 0.85;
        return vec3(facing * horizonFade * caveGuardEarly * weatherFadeEarly);
    }

    vec4 estClip = shadowProjection * (shadowModelView * vec4(evalPos, 1.0));
    vec3 estNdc = estClip.xyz / estClip.w;
    float distortFactor = calcShadowDistortFactor(estNdc.xy);

    float baseTexel = (2.0 * shadowDistance) / float(shadowMapResolution);
    float localTexel = baseTexel * (distortFactor * distortFactor) / max(1.0 - SHADOW_DISTORT_BIAS, 0.05);
    float pixelMargin = (isTerrain && SHADOW_PIXEL_RES > 0) ? (0.45 / float(SHADOW_PIXEL_RES)) : 0.0;
    float slopeScale = mix(1.35, 0.65, clamp(abs(NdotL), 0.0, 1.0));
    float normalBias = clamp(localTexel * slopeScale + pixelMargin * 0.20, 0.008, 0.24);
    vec3 biasedPlayerPos = evalPos + geoNormal * normalBias;

    vec4 shadowClip = shadowProjection * (shadowModelView * vec4(biasedPlayerPos, 1.0));
    float finalDistort;
    vec3 shadowNDC = distortShadowClipPos(shadowClip.xyz / shadowClip.w, finalDistort);
    vec3 shadowScreen = shadowNDC * 0.5 + 0.5;
    if (shadowScreen.x < 0.001 || shadowScreen.x > 0.999 ||
        shadowScreen.y < 0.001 || shadowScreen.y > 0.999 ||
        shadowScreen.z < 0.0 || shadowScreen.z > 1.0) {
        return vec3(1.0);
    }

    float caveGuard = smoothstep(0.04, 0.16, skyLmY);
    float weatherFade = 1.0 - rainStrength * 0.85;
    float softness = float(SHADOW_SOFTNESS);
    vec3 vis;

    if (softness <= 0.01) {
        vis = sampleShadowTap(shadowScreen.xy, shadowScreen.z - 0.00025);
    } else {
        float worldToUV = 1.0 / (2.0 * shadowDistance * max(finalDistort, 0.15));
        float searchRadiusUV = clamp((0.14 * softness) * worldToUV, 0.0002, 0.0045);
        float searchCmp = shadowScreen.z - 0.00025;
        float avgBlockerDepth = 0.0;
        int blockerCount = 0;

        for (int i = 0; i < 6; i++) {
            vec2 uv = shadowScreen.xy + vogelDisk(i, 6) * searchRadiusUV;
            if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
                continue;
            }
            float d = texture(shadowtex1, uv).r;
            if (d < searchCmp) {
                avgBlockerDepth += d;
                blockerCount += 1;
            }
        }

        if (blockerCount == 0) {
            vis = sampleShadowTap(shadowScreen.xy, searchCmp);
        } else {
            avgBlockerDepth /= float(blockerCount);
            float blockerDist = clamp((shadowScreen.z - avgBlockerDepth) * 45.0, 0.0, 1.0);
            float worldPenumbra = mix(0.010, 0.120, smoothstep(0.03, 0.65, blockerDist)) * softness;
            float filterRadiusUV = clamp(worldPenumbra * worldToUV, 0.00015, 0.0042);
            float cmpZ = shadowScreen.z - 0.00025 - filterRadiusUV * 0.08;
            vis = vec3(0.0);
            for (int i = 0; i < 10; i++) {
                vec2 uv = shadowScreen.xy + vogelDisk(i, 10) * filterRadiusUV;
                vis += sampleShadowTap(uv, cmpZ);
            }
            vis /= 10.0;
        }
    }

#if SHADOW_PENUMBRA_STEPS > 0
    if (softness > 0.01) {
        float peak = max(vis.r, max(vis.g, vis.b));
        if (peak > 1.0e-4) {
            float steps = float(SHADOW_PENUMBRA_STEPS);
            float qPeak = floor(peak * steps + 0.5) / steps;
            vis *= (qPeak / peak);
        } else {
            vis = vec3(0.0);
        }
    }
#endif

    vis = mix(vec3(1.0), vis, distFade);
    return vis * (facing * horizonFade * caveGuard * weatherFade);
}

#endif
