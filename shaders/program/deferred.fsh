#include "/lib/common/common.glsl"
#include "/lib/common/gbuffer_encode.glsl"
#include "/lib/common/fog.glsl"
#include "/lib/post/aa_jitter.glsl"
#include "/lib/post/screen_space.glsl"
#include "/lib/lighting/common_shading.glsl"
#include "/lib/lighting/auto_material.glsl"

#ifndef UNIFORM_COLORTEX5
#define UNIFORM_COLORTEX5
uniform sampler2D colortex5;
#endif
#include "/lib/lighting/water.glsl"
#include "/lib/voxel/voxel.glsl"
#include "/lib/voxel/light_colors.glsl"
#include "/lib/voxel/voxel_sample.glsl"
#include "/lib/shadow/shadow.glsl"

#ifndef UNIFORM_VOXEL_SAMPLER
#define UNIFORM_VOXEL_SAMPLER
uniform usampler3D voxelSampler;
#endif
#include "/lib/voxel/voxel_shadow.glsl"

uniform sampler2D colortex0;
uniform sampler2D colortex1;
uniform sampler2D colortex3;
uniform sampler2D colortex4;
uniform sampler2D colortex6;
uniform sampler2D depthtex0;

#ifndef UNIFORM_GBUFFER_PROJECTION
#define UNIFORM_GBUFFER_PROJECTION
uniform mat4 gbufferProjection;
#endif
#ifndef UNIFORM_GBUFFER_PROJECTION_INVERSE
#define UNIFORM_GBUFFER_PROJECTION_INVERSE
uniform mat4 gbufferProjectionInverse;
#endif
#ifndef UNIFORM_GBUFFER_MODELVIEW_INVERSE
#define UNIFORM_GBUFFER_MODELVIEW_INVERSE
uniform mat4 gbufferModelViewInverse;
#endif
#ifndef UNIFORM_CAMERA_POSITION
#define UNIFORM_CAMERA_POSITION
uniform vec3 cameraPosition;
#endif
#ifndef UNIFORM_SHADOW_LIGHT_POSITION
#define UNIFORM_SHADOW_LIGHT_POSITION
uniform vec3 shadowLightPosition;
#endif
uniform int worldTime;
#ifndef UNIFORM_WETNESS
#define UNIFORM_WETNESS
uniform float wetness;
#endif
#ifndef UNIFORM_RAIN_STRENGTH
#define UNIFORM_RAIN_STRENGTH
uniform float rainStrength;
#endif
#ifndef UNIFORM_IS_EYE_IN_WATER
#define UNIFORM_IS_EYE_IN_WATER
uniform int isEyeInWater;
#endif
#ifndef UNIFORM_FRAME_TIME_COUNTER
#define UNIFORM_FRAME_TIME_COUNTER
uniform float frameTimeCounter;
#endif
#ifndef UNIFORM_VIEW_SIZE
#define UNIFORM_VIEW_SIZE
uniform float viewWidth;
uniform float viewHeight;
#endif

#ifdef VOXY
#ifndef UNIFORM_VOXY_TAA
#define UNIFORM_VOXY_TAA
uniform sampler2D vxDepthTexOpaque;
uniform mat4 vxProjInv;
uniform mat4 vxModelViewInv;
#endif
#endif

in vec2 vTexcoord;

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 fragColor;

vec3 reconstructViewPos(vec2 uv, float depth, mat4 projInv) {
    vec2 jitterUV = getTaaJitterOffset(frameCounter) * 0.5;
    vec2 trueUV = uv - jitterUV;
    vec4 clipPos = vec4(trueUV * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
    vec4 viewPos = projInv * clipPos;
    return viewPos.xyz / max(viewPos.w, 1.0e-5);
}

vec3 sampleDeferredLightmap1DX(int rowY, float u, ivec2 lmSize) {
    float fx = clamp(u * float(lmSize.x) - 0.5, 0.0, float(lmSize.x - 1));
    int x0 = int(floor(fx));
    int x1 = min(x0 + 1, lmSize.x - 1);
    float tx = clamp(fract(fx), 0.0, 1.0);
    int y = clamp(rowY, 0, lmSize.y - 1);
    vec3 c0 = texelFetch(colortex6, ivec2(x0, y), 0).rgb;
    vec3 c1 = texelFetch(colortex6, ivec2(x1, y), 0).rgb;
    return max(mix(c0, c1, tx), vec3(0.0));
}

vec3 sampleDeferredLightmap1DY(int colX, float v, ivec2 lmSize) {
    float fy = clamp(v * float(lmSize.y) - 0.5, 0.0, float(lmSize.y - 1));
    int y0 = int(floor(fy));
    int y1 = min(y0 + 1, lmSize.y - 1);
    float ty = clamp(fract(fy), 0.0, 1.0);
    int x = clamp(colX, 0, lmSize.x - 1);
    vec3 c0 = texelFetch(colortex6, ivec2(x, y0), 0).rgb;
    vec3 c1 = texelFetch(colortex6, ivec2(x, y1), 0).rgb;
    return max(mix(c0, c1, ty), vec3(0.0));
}

void main() {
    vec2 uv = vTexcoord;
    vec2 jitterUV = getTaaJitterOffset(frameCounter) * 0.5;
    vec4 gAlbedo = texture(colortex0, uv);
    vec4 gLight = texture(colortex1, uv);
    float matTag = gLight.a;
    vec2 invRes = 1.0 / max(vec2(viewWidth, viewHeight), vec2(1.0));

    if (matTag < 0.10 || matTag > 0.95) {
        vec3 outRgb = gAlbedo.rgb;
#ifdef VOXY
        if (gLight.b < 0.75) {
            vec4 voxyTrans = texture(colortex5, uv);
            if (voxyTrans.a > 0.001) {
                outRgb = outRgb * (1.0 - voxyTrans.a) + voxyTrans.rgb;
            }
        }
#endif
        fragColor = vec4(outRgb, 1.0);
        return;
    }

    bool isVoxy = (matTag >= 0.70);
    bool isFoliageFlag = (abs(matTag - MAT_FOLIAGE) < 0.04) || (abs(matTag - MAT_VOXY_FOLIAGE) < 0.04);
    bool isPorousSurface = abs(matTag - MAT_POROUS) < 0.04;
    bool isTerrainFlag = (matTag > 0.20 && matTag < 0.50) || isVoxy;

    vec3 viewPos;
    vec3 playerPos;
#ifdef VOXY
    if (isVoxy) {
        float vxDepth = texture(vxDepthTexOpaque, uv).r;
        viewPos = reconstructViewPos(uv, vxDepth, vxProjInv);
        playerPos = (vxModelViewInv * vec4(viewPos, 1.0)).xyz;
    } else
#endif
    {
        float depth = texture(depthtex0, uv).r;
        viewPos = reconstructViewPos(uv, depth, gbufferProjectionInverse);
        playerPos = (gbufferModelViewInverse * vec4(viewPos, 1.0)).xyz;
    }

    vec4 gNormal = texture(colortex3, uv);
    vec4 gExtra = texture(colortex4, uv);
    vec3 geoNormal = decodeOctNormal(gNormal.xy);
    vec3 shadingNormal = decodeOctNormal(gNormal.zw);
    float ao = gExtra.r;
    float microAO = gExtra.g * 2.0;
    float emitAmt = gExtra.b;
    float emitMatId = gExtra.a * 255.0;
    vec2 lmcoord = gLight.rg;
    vec3 albedoRgb = gAlbedo.rgb;
    vec3 albedoLinear = pow(max(albedoRgb, vec3(0.0)), vec3(2.2));

    ivec2 lmSize = max(textureSize(colortex6, 0), ivec2(1));
    vec3 lmZeroLin = pow(max(texelFetch(colortex6, ivec2(0, 0), 0).rgb, vec3(0.0)), vec3(2.2));
    vec3 vanillaSkyLinear = pow(sampleDeferredLightmap1DY(0, lmcoord.y, lmSize), vec3(2.2));
    vec3 lmBlockOnlyLin = pow(sampleDeferredLightmap1DX(0, lmcoord.x, lmSize), vec3(2.2));
    vec3 vanillaBlockLinear = max(lmBlockOnlyLin - lmZeroLin, vec3(0.0));
    float vanLuma = dot(vanillaBlockLinear, vec3(0.2126, 0.7152, 0.0722));
    vec4 vox = vec4(0.0);
    vec3 blockLight = vanillaBlockLinear;
    if (!isVoxy && vanLuma > 1.0e-5) {
        vox = sampleVoxelColoredLight(playerPos, geoNormal);
        float voxPeak = max(vox.r, max(vox.g, vox.b));
        float voxLuma = dot(vox.rgb, vec3(0.2126, 0.7152, 0.0722));
        if (voxPeak > 1.0e-4 && vox.w > 0.001) {
            vec3 voxHue = vox.rgb / max(mix(voxLuma, voxPeak, 0.35), 1.0e-4);
            float colorTrust = clamp(vox.w * smoothstep(0.0002, 0.004, voxPeak), 0.0, 1.0);
            blockLight = mix(vanillaBlockLinear, voxHue * vanLuma, colorTrust);
        }
    }

    bool isNight = (worldTime > 12700 && worldTime < 23300);
    vec3 shadowLightDir = safeNormalize(mat3(gbufferModelViewInverse) * shadowLightPosition);
    vec3 viewDir = safeNormalize(-playerPos);
    vec3 sunVis = vec3(1.0);
    vec3 voxelLightDir = vec3(0.0);
    float voxelDirWeight = 0.0;
    vec3 voxelShadowMod = vec3(1.0);
    vec3 specularLinear = vec3(0.0);
    float shadowMask = 0.0;
    float skyOpen = smoothstep(0.08, 0.65, lmcoord.y);

#ifdef SHADOW_ENABLED
#if SHADOW_ENABLED == 1
    if (!isVoxy) {
        sunVis = computePixelLockedShadow(playerPos, geoNormal, lmcoord.y, isTerrainFlag && !isPorousSurface, isFoliageFlag);
        float sscsGeoNdotL = dot(geoNormal, shadowLightDir);
        if (max(sunVis.r, max(sunVis.g, sunVis.b)) > 0.02 && lmcoord.y > 0.05 && sscsGeoNdotL > 0.05) {
            vec3 lightDirView = safeNormalize(shadowLightPosition);
            float sscs = computeScreenSpaceContactShadow(
                viewPos, lightDirView, gbufferProjection, gbufferProjectionInverse,
                depthtex0, invRes, length(playerPos), jitterUV, sscsGeoNdotL
            );
            sunVis *= mix(vec3(1.0), vec3(sscs), 0.85);
        }
    } else {
        float NdotL = dot(geoNormal, shadowLightDir);
        float horizonFade = smoothstep(0.02, 0.14, shadowLightDir.y);
        float facing = isFoliageFlag ? 1.0 : smoothstep(0.0, 0.12, NdotL);
        float caveGuard = smoothstep(0.04, 0.16, lmcoord.y);
        float weatherFade = 1.0 - rainStrength * 0.85;
        sunVis = vec3(facing * horizonFade * caveGuard * weatherFade);
    }
#endif
#endif

    vec3 skyAmbient;
    vec3 skyDirect;
    computeVanillaSkyAmbientAndDirect(vanillaSkyLinear, lmcoord.y, isNight, sunVis, skyAmbient, skyDirect);
    float geoNdotL = dot(geoNormal, shadowLightDir);
#if AUTO_NORMAL_ENABLED == 1
    float shadeNdotL = max(dot(shadingNormal, shadowLightDir), 0.0);
    float sunBump = isFoliageFlag
        ? mix(0.90, 1.10, shadeNdotL)
        : ((geoNdotL > 0.02) ? clamp(shadeNdotL / max(geoNdotL, 0.20), 0.52, 1.38) : 1.0);
    if (!isFoliageFlag && geoNdotL > 0.02 && max(sunVis.r, max(sunVis.g, sunVis.b)) > 0.05) {
        sunBump = clamp(sunBump + dot(shadingNormal - geoNormal, shadowLightDir) * 0.42, 0.50, 1.42);
    }
    skyDirect *= sunBump;
    vec3 skyFillDir = safeNormalize(vec3(-shadowLightDir.x * 0.45, 0.85, -shadowLightDir.z * 0.45));
    skyAmbient *= clamp(1.0 + dot(shadingNormal - geoNormal, skyFillDir) * 0.55, 0.74, 1.26);
#endif
    vec3 finalSkyLight = skyAmbient + skyDirect;
    shadowMask = 1.0 - clamp(max(sunVis.r, max(sunVis.g, sunVis.b)), 0.0, 1.0);

#ifdef VOXEL_SHADOW_ENABLED
#if VOXEL_SHADOW_ENABLED == 1
    if (!isVoxy) {
        float blPeak = max(blockLight.r, max(blockLight.g, blockLight.b));
        float skyPeak = max(finalSkyLight.r, max(finalSkyLight.g, finalSkyLight.b));
        if (blPeak > 0.0015 && blPeak > skyPeak * 0.10) {
            blockLight = modulateVoxelBlockLight(
                blockLight, playerPos, geoNormal, isTerrainFlag, isFoliageFlag, isPorousSurface, vox.w,
                voxelLightDir, voxelDirWeight, voxelShadowMod
            );
        }
    }
#endif
#endif

    float autoRough = 0.0;
    if (AUTO_SPECULAR_STRENGTH > 0.01) {
        autoRough = estimateAutoRoughness(albedoRgb, lmcoord.y, wetness, isFoliageFlag);
    }

    float voxDirW = clamp(voxelDirWeight * 2.5, 0.0, 1.0);
    if (voxDirW > 0.02 && dot(voxelLightDir, voxelLightDir) > 1.0e-6) {
        vec3 Lvox = safeNormalize(voxelLightDir);
#if AUTO_NORMAL_ENABLED == 1
        float geoNdotVox = dot(geoNormal, Lvox);
        float shadeNdotVox = max(dot(shadingNormal, Lvox), 0.0);
        float voxBump = (geoNdotVox > 0.02)
            ? clamp(shadeNdotVox / max(geoNdotVox, 0.18), 0.78, 1.18)
            : 1.0;
        voxBump = clamp(voxBump + dot(shadingNormal - geoNormal, Lvox) * 0.18, 0.78, 1.18);
        blockLight *= mix(1.0, voxBump, voxDirW);
#endif
        if (AUTO_SPECULAR_STRENGTH > 0.01) {
            specularLinear += blockLight * calcBlinnGGXSpecular(shadingNormal, viewDir, Lvox, autoRough, 0.035) * AUTO_SPECULAR_STRENGTH * 0.24;
        }
    }

    if (AUTO_SPECULAR_STRENGTH > 0.01) {
        float specSun = calcBlinnGGXSpecular(shadingNormal, viewDir, shadowLightDir, autoRough, 0.035);
        float specMask = (1.0 - rainStrength * 0.75) * smoothstep(0.02, 0.15, geoNdotL);
        vec3 directTint = isNight ? vec3(0.76, 0.84, 1.02) : vec3(1.03, 1.00, 0.95);
        specularLinear += directTint * sunVis * specSun * specMask * AUTO_SPECULAR_STRENGTH * 0.38;
    }

#ifdef WATER_CAUSTICS_ENABLED
#if WATER_CAUSTICS_ENABLED == 1
    if (!isVoxy) {
        float dist = length(playerPos);
        float sunAmt = max(sunVis.r, max(sunVis.g, sunVis.b));
        float blAmt = max(blockLight.r, max(blockLight.g, blockLight.b));
        bool causticsLikely =
            (isEyeInWater == 1) ||
            (dist < 56.0 && lmcoord.y > 0.08 && lmcoord.y < 0.964 && (sunAmt > 0.02 || blAmt > 0.04));
        if (causticsLikely) {
            ivec3 outCell = ivec3(floor(playerPosToVoxelPos(playerPos + geoNormal * 0.52, cameraPosition)));
            bool voxelSubmerged = isInsideVoxelBounds(outCell) &&
                (unpackMatId(texelFetch(voxelSampler, outCell, 0).r) == 152u);
            bool isSubmerged = voxelSubmerged || (isEyeInWater == 1);
            if (isSubmerged) {
                vec3 worldPos = playerPos + cameraPosition;
                vec3 caust = calcUnderwaterCaustics(worldPos, geoNormal, shadowLightDir, frameTimeCounter);
                float skyAmt = smoothstep(0.15, 0.75, lmcoord.y);
                float weather = 1.0 - rainStrength * 0.85;
                finalSkyLight += caust * sunAmt * skyAmt * weather * WATER_CAUSTICS_STRENGTH;
                if (isNight || sunAmt < 0.08) {
                    float ambientWave = 0.07 * clamp(length(blockLight), 0.0, 1.5);
                    finalSkyLight += caust * ambientWave * WATER_CAUSTICS_STRENGTH;
                }
            }
        }
    }
#endif
#endif

    float gentleAo = pow(clamp(ao, 0.0, 1.0), 1.65);
    float shadingAO = gentleAo * clamp(microAO, 0.72, 1.12);
    float faceShade = calcGentleVanillaFaceShade(geoNormal, isFoliageFlag);
    vec3 litLinear = albedoLinear * (finalSkyLight + blockLight) * (shadingAO * faceShade) + specularLinear * shadingAO;

    bool isEmissiveSurf = false;
    if (emitAmt > 0.01) {
        if (emitMatId > 254.0) {
            litLinear = max(litLinear, albedoLinear * 1.15);
        } else {
            vec3 emitCore = mix(albedoLinear, sqrt(max(albedoLinear, vec3(0.0))), 0.30);
            litLinear = max(litLinear, emitCore * (emitAmt * 1.15));
        }
        isEmissiveSurf = true;
    }

    if (!isEmissiveSurf && !isNight) {
        float outdoorShadow = shadowMask * skyOpen;
        if (outdoorShadow > 0.05) {
            float colorProtect = 1.0 - clamp(length(blockLight) * 1.5, 0.0, 1.0);
            float desatAmt = min(float(SHADOW_GRAY_LIFT) * 0.65 * outdoorShadow * colorProtect, 0.18);
            float luma = dot(litLinear, vec3(0.2126, 0.7152, 0.0722));
            litLinear = mix(litLinear, vec3(luma), desatAmt);
        }
    }

    vec3 finalSrgb;
#if DEBUG_VIEW == 3
    finalSrgb = pow(max(blockLight * ao, vec3(0.0)), vec3(1.0 / 2.2));
#elif DEBUG_VIEW == 4
    ivec3 vc = ivec3(floor(playerPosToVoxelPos(playerPos - geoNormal * 0.05, cameraPosition)));
    uint packedV = 0u;
    if (isInsideVoxelBounds(vc)) {
        packedV = texelFetch(voxelSampler, vc, 0).r;
    }
    vec3 vis = vec3(0.06);
    if ((packedV & FLAG_EMITTER) != 0u) {
        vis = getVoxelEmitterColor(unpackMatId(packedV));
    } else if ((packedV & FLAG_OPAQUE) != 0u) {
        vis = vec3(0.45, 0.08, 0.08);
    } else if ((packedV & FLAG_POROUS) != 0u) {
        vis = vec3(0.20, 0.90, 0.75);
    } else if (packedV != 0u) {
        vis = vec3(0.35, 0.85, 0.40);
    }
    finalSrgb = vis;
#elif DEBUG_VIEW == 5
    finalSrgb = pow(max(sunVis, vec3(0.0)), vec3(1.0 / 2.2));
#elif DEBUG_VIEW == 6
    finalSrgb = shadingNormal * 0.5 + 0.5;
#elif DEBUG_VIEW == 7
    finalSrgb = pow(max(voxelShadowMod, vec3(0.0)), vec3(1.0 / 2.2));
#else
    finalSrgb = pow(max(applyVanillaSoftShoulder(litLinear), vec3(0.0)), vec3(1.0 / 2.2));
    finalSrgb = applyVanillaFog(finalSrgb, viewPos, playerPos);
#endif

#ifdef VOXY
    if (isVoxy) {
        vec4 voxyTrans = texture(colortex5, uv);
        if (voxyTrans.a > 0.001) {
            finalSrgb = finalSrgb * (1.0 - voxyTrans.a) + voxyTrans.rgb;
        }
    }
#endif

    fragColor = vec4(finalSrgb, 1.0);
}
