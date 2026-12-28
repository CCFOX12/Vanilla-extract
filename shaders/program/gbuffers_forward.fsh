#include "/lib/common/common.glsl"
#include "/lib/common/gbuffer_encode.glsl"

#ifdef USE_FOG
#include "/lib/common/fog.glsl"
#endif

#ifdef USE_LIGHTMAP
#include "/lib/lighting/lightmap.glsl"
#endif

#ifdef USE_VOXEL_LIGHT
#include "/lib/lighting/auto_material.glsl"
#include "/lib/lighting/texture_variation.glsl"
#include "/lib/lighting/emissive.glsl"
#ifndef UNIFORM_CAMERA_POSITION
#define UNIFORM_CAMERA_POSITION
uniform vec3 cameraPosition;
#endif
#ifndef UNIFORM_FRAME_TIME_COUNTER
#define UNIFORM_FRAME_TIME_COUNTER
uniform float frameTimeCounter;
#endif
#ifndef DEFERRED_GBUFFER_WRITE
#include "/lib/voxel/voxel.glsl"
#include "/lib/voxel/light_colors.glsl"
#include "/lib/voxel/voxel_sample.glsl"
#include "/lib/shadow/shadow.glsl"
#if !defined(IS_TERRAIN)
#define VOXEL_SHADOW_SIMPLE
#endif
#ifndef UNIFORM_VOXEL_SAMPLER
#define UNIFORM_VOXEL_SAMPLER
uniform usampler3D voxelSampler;
#endif
#include "/lib/voxel/voxel_shadow.glsl"
#include "/lib/lighting/common_shading.glsl"
uniform int worldTime;
uniform int renderStage;
#endif
#endif

#ifdef USE_TEXTURE
#ifndef UNIFORM_GTEXTURE
#define UNIFORM_GTEXTURE
uniform sampler2D gtexture;
#endif
#endif

#ifdef ALPHA_TEST
uniform float alphaTestRef;
#endif

in vec2 vTexcoord;
in vec4 vColor;

#ifdef USE_LIGHTMAP
in vec2 vLmcoord;
#endif

#ifdef USE_FOG
in vec3 vViewPos;
#endif

#if defined(USE_FOG) || defined(USE_VOXEL_LIGHT)
in vec3 vPlayerPos;
#endif

#ifdef USE_VOXEL_LIGHT
in vec3 vGeoNormal;
in vec4 vTangent;
#if defined(IS_TERRAIN) || defined(IS_WATER)
in float vBlockId;
#endif
#ifdef IS_TERRAIN
in float vEmission;
in vec2 vMidTexcoord;
in vec2 vSpriteHalf;
uniform sampler2D specular;
#endif
#endif

#ifdef DEFERRED_GBUFFER_WRITE
/* RENDERTARGETS: 0,1,3,4 */
layout(location = 0) out vec4 fragColor;
layout(location = 1) out vec4 fragLight;
layout(location = 2) out vec4 fragNormal;
layout(location = 3) out vec4 fragExtra;
#else
/* RENDERTARGETS: 0,1 */
layout(location = 0) out vec4 fragColor;
layout(location = 1) out vec4 fragLight;
#endif

void main() {
    vec4 color;
    float ao = 1.0;
    vec2 sampleUV = vTexcoord;
    mat2 uvRot = mat2(1.0);
    bool texVarActive = false;

#ifdef USE_TEXTURE
    vec2 dUVdx = dFdx(vTexcoord);
    vec2 dUVdy = dFdy(vTexcoord);
#if defined(USE_VOXEL_LIGHT) && defined(IS_TERRAIN)
    vec2 atlasTexelSize = 1.0 / max(vec2(textureSize(gtexture, 0)), vec2(1.0));
    computeVariedTerrainUV(
        vTexcoord, vMidTexcoord, vSpriteHalf,
        vPlayerPos, cameraPosition, vGeoNormal, vBlockId, atlasTexelSize,
        sampleUV, uvRot, texVarActive
    );
#endif
#if defined(IS_TERRAIN) && AA_MODE >= 2 && DEBUG_VIEW == 0
    if (texVarActive) {
        color = textureGrad(gtexture, sampleUV, uvRot * dUVdx * 0.80, uvRot * dUVdy * 0.80);
    } else {
        color = texture(gtexture, vTexcoord, -0.30);
    }
#else
    if (texVarActive) {
        color = textureGrad(gtexture, sampleUV, uvRot * dUVdx, uvRot * dUVdy);
    } else {
        color = texture(gtexture, vTexcoord);
    }
#endif
#ifdef SEPARATE_AO
    color.rgb *= vColor.rgb;
    ao = vColor.a;
#else
    color *= vColor;
#endif
#else
    color = vColor;
#endif

#ifdef IS_HAND
#ifdef IS_HAND_WATER
    if (color.a < 0.004) {
        discard;
    }
#else
    if (color.a < max(alphaTestRef, 0.1)) {
        discard;
    }
#endif
#elif defined(ALPHA_TEST)
    if (color.a < alphaTestRef) {
        discard;
    }
#endif

    float aaMask = 0.0;
#ifdef IS_HAND
    aaMask = 1.0;
#elif defined(IS_ENTITY)
    aaMask = 0.5;
#endif

#ifdef DEFERRED_GBUFFER_WRITE
#ifdef USE_VOXEL_LIGHT
    vec3 nrm = safeNormalize(vGeoNormal);
    vec3 albedoRgb = color.rgb;
#ifdef IS_TERRAIN
    albedoRgb *= calcMacroTerrainShade(vPlayerPos, cameraPosition, vBlockId, nrm);
#endif
    bool isFoliageFlag = false;
    bool isPorousSurface = false;
    float matTag = MAT_ENTITY;
#ifdef IS_TERRAIN
    isFoliageFlag = (vBlockId > 49.5 && vBlockId < 51.5);
    isPorousSurface = (vBlockId >= 51.5 && vBlockId <= 57.5) || (vBlockId >= 63.5 && vBlockId <= 71.5);
    matTag = MAT_TERRAIN;
    if (isFoliageFlag) {
        matTag = MAT_FOLIAGE;
    } else if (isPorousSurface) {
        matTag = MAT_POROUS;
    }
#endif
    float strengthScale = 1.0;
#ifdef IS_TERRAIN
    if (isFoliageFlag) {
        strengthScale = 0.32;
    }
#else
    strengthScale = 0.40;
#endif

#ifdef IS_TERRAIN
    bool hasAtlasBounds = true;
    vec2 midUV = vMidTexcoord;
    vec2 spriteHalf = vSpriteHalf;
#else
    bool hasAtlasBounds = false;
    vec2 midUV = vTexcoord;
    vec2 spriteHalf = vec2(0.5);
#endif

    vec3 shadingNormal = nrm;
    float microAO = 1.0;
    vec2 autoNormalUV = texVarActive ? sampleUV : vTexcoord;
    generateAutoSurface(
        autoNormalUV, midUV, spriteHalf, hasAtlasBounds,
        nrm, vTangent, vPlayerPos, albedoRgb, strengthScale,
        uvRot, texVarActive,
        shadingNormal, microAO
    );

    float emitAmt = 0.0;
    float emitMatId = 0.0;
#ifdef IS_TERRAIN
    int blockIdInt = int(vBlockId + 0.5);
    float localEmit = 0.0;
    if ((blockIdInt >= 100 && blockIdInt <= 126) || vEmission > 0.05) {
        vec3 worldPos = vPlayerPos + cameraPosition;
        vec3 blockLocalPos = fract(worldPos);
        float camDist = length(vPlayerPos);
        localEmit = computeLocalEmissiveMask(
            blockIdInt, color.rgb, blockLocalPos, worldPos, camDist, frameTimeCounter, vEmission
        );
    }
    if (localEmit < 0.99) {
        vec2 specUV = texVarActive ? sampleUV : vTexcoord;
        float specAlpha = texture(specular, specUV).a;
        if (specAlpha > 0.002 && specAlpha < 0.996) {
            localEmit = max(localEmit, specAlpha);
        }
    }
    emitAmt = clamp(localEmit, 0.0, 1.0);
    emitMatId = 0.0;
#else
    bool isEntityFire = (vLmcoord.x > 0.90 && vLmcoord.y < 0.08);
    bool isFullbrightEntity = (vLmcoord.x > 0.93);
    if (isEntityFire || isFullbrightEntity) {
        emitAmt = 1.0;
        emitMatId = 255.0;
    }
#endif

    fragColor = vec4(albedoRgb, color.a);
    fragLight = vec4(vLmcoord, aaMask, matTag);
    fragNormal = vec4(encodeOctNormal(nrm), encodeOctNormal(shadingNormal));
    fragExtra = vec4(ao, clamp(microAO * 0.5, 0.0, 1.0), emitAmt, emitMatId / 255.0);
    return;
#endif
#endif

#ifdef USE_VOXEL_LIGHT
#ifndef DEFERRED_GBUFFER_WRITE
    vec3 albedoRgb = color.rgb;
    vec3 vanillaSkyLinear = pow(max(sampleLightmap(vec2(0.03125, vLmcoord.y)).rgb, vec3(0.0)), vec3(2.2));
    vec3 nrm = safeNormalize(vGeoNormal);
    vec3 lmZeroLin = pow(max(sampleLightmap(vec2(0.03125, 0.03125)).rgb, vec3(0.0)), vec3(2.2));
    vec3 lmBlockOnlyLin = pow(max(sampleLightmap(vec2(clamp(vLmcoord.x, 0.03125, 0.96875), 0.03125)).rgb, vec3(0.0)), vec3(2.2));
    vec3 vanillaBlockLinear = max(lmBlockOnlyLin - lmZeroLin, vec3(0.0));
    float vanLuma = dot(vanillaBlockLinear, vec3(0.2126, 0.7152, 0.0722));
    vec4 vox = vec4(0.0);
    vec3 blockLight = vanillaBlockLinear;
    if (vanLuma > 1.0e-5) {
        vox = sampleVoxelColoredLight(vPlayerPos, nrm);
        float voxPeak = max(vox.r, max(vox.g, vox.b));
        float voxLuma = dot(vox.rgb, vec3(0.2126, 0.7152, 0.0722));
        if (voxPeak > 1.0e-4 && vox.w > 0.001) {
            vec3 voxHue = vox.rgb / max(mix(voxLuma, voxPeak, 0.35), 1.0e-4);
            float colorTrust = clamp(vox.w * smoothstep(0.0002, 0.004, voxPeak), 0.0, 1.0);
            blockLight = mix(vanillaBlockLinear, voxHue * vanLuma, colorTrust);
        }
    }
    vec3 albedoLinear = pow(max(albedoRgb, vec3(0.0)), vec3(2.2));

    bool isTerrainFlag = false;
    bool isFoliageFlag = false;
    bool isPorousSurface = false;
    bool isWaterSurface = false;
#ifdef IS_WATER
    isWaterSurface = (vBlockId > 151.5 && vBlockId < 152.5);
#endif
    vec3 voxelLightDir = vec3(0.0);
    float voxelDirWeight = 0.0;
    vec3 voxelShadowMod = vec3(1.0);
#ifdef VOXEL_SHADOW_ENABLED
#if VOXEL_SHADOW_ENABLED == 1
#if !defined(IS_HAND) && !defined(IS_WATER)
    if (vanLuma > 1.0e-5 && vox.w >= 0.02) {
        blockLight = modulateVoxelBlockLight(
            blockLight, vPlayerPos, nrm, isTerrainFlag, isFoliageFlag, isPorousSurface, vox.w,
            voxelLightDir, voxelDirWeight, voxelShadowMod
        );
    }
#endif
#endif
#endif

    float strengthScale = 1.0;
#ifdef IS_WATER
    if (isWaterSurface) {
        strengthScale = 0.0;
    }
#endif
#if !defined(IS_TERRAIN) && !defined(IS_WATER)
    strengthScale = 0.40;
#endif

    bool hasAtlasBounds = false;
    vec2 midUV = vTexcoord;
    vec2 spriteHalf = vec2(0.5);
    vec3 shadingNormal = nrm;
    float microAO = 1.0;
    generateAutoSurface(
        vTexcoord, midUV, spriteHalf, hasAtlasBounds,
        nrm, vTangent, vPlayerPos, albedoRgb, strengthScale,
        uvRot, texVarActive,
        shadingNormal, microAO
    );

    vec3 sunVis = vec3(1.0);
    vec3 finalSkyLight = vanillaSkyLinear;
    vec3 specularLinear = vec3(0.0);
    bool isNight = (worldTime > 12700 && worldTime < 23300);
    vec3 shadowLightDir = safeNormalize(mat3(gbufferModelViewInverse) * shadowLightPosition);
    float skyOpen = smoothstep(0.08, 0.65, vLmcoord.y);
    float shadowMask = 0.0;
#ifdef SHADOW_ENABLED
#if SHADOW_ENABLED == 1
#ifndef IS_HAND
    sunVis = computePixelLockedShadow(vPlayerPos, nrm, vLmcoord.y, false, false);
#else
    float NdotL = dot(nrm, shadowLightDir);
    float horizonFade = smoothstep(0.02, 0.14, shadowLightDir.y);
    float facing = smoothstep(0.0, 0.12, NdotL);
    float caveGuard = smoothstep(0.04, 0.16, vLmcoord.y);
    float weatherFade = 1.0 - rainStrength * 0.85;
    sunVis = vec3(facing * horizonFade * caveGuard * weatherFade);
#endif
    vec3 skyAmbient;
    vec3 skyDirect;
#ifdef IS_WATER
    sunVis = mix(vec3(1.0), sunVis, 0.50);
#endif
    computeVanillaSkyAmbientAndDirect(vanillaSkyLinear, vLmcoord.y, isNight, sunVis, skyAmbient, skyDirect);
#ifdef IS_WATER
    vec3 waterTint = isNight ? vec3(0.86, 0.92, 1.04) : vec3(0.95, 0.98, 1.04);
    skyAmbient = max(skyAmbient, vanillaSkyLinear * waterTint * 0.84);
#endif
#if AUTO_NORMAL_ENABLED == 1
    float geoNdotL = dot(nrm, shadowLightDir);
    float shadeNdotL = max(dot(shadingNormal, shadowLightDir), 0.0);
    float sunBump = (geoNdotL > 0.02) ? clamp(shadeNdotL / max(geoNdotL, 0.20), 0.52, 1.38) : 1.0;
    skyDirect *= sunBump;
    vec3 skyFillDir = safeNormalize(vec3(-shadowLightDir.x * 0.45, 0.85, -shadowLightDir.z * 0.45));
    float ambDelta = dot(shadingNormal - nrm, skyFillDir);
    skyAmbient *= clamp(1.0 + ambDelta * 0.55, 0.74, 1.26);
#endif
    finalSkyLight = skyAmbient + skyDirect;
    shadowMask = 1.0 - clamp(max(sunVis.r, max(sunVis.g, sunVis.b)), 0.0, 1.0);
#endif
#endif

    float gentleAo = pow(clamp(ao, 0.0, 1.0), 1.65);
    float shadingAO = gentleAo * microAO;
    float faceShade = calcGentleVanillaFaceShade(nrm, false);
    vec3 litLinear = albedoLinear * (finalSkyLight + blockLight) * (shadingAO * faceShade) + specularLinear * shadingAO;
    bool isEmissiveSurf = false;
    bool isEntityFire = (vLmcoord.x > 0.90 && vLmcoord.y < 0.08);
    float voxPeak = max(vox.r, max(vox.g, vox.b));
    bool isFullbrightEntity = (vLmcoord.x > 0.93 && voxPeak < 0.15);
    if (isEntityFire || isFullbrightEntity) {
        litLinear = max(litLinear, albedoLinear * 1.15);
        isEmissiveSurf = true;
    }

    color.rgb = pow(max(applyVanillaSoftShoulder(litLinear), vec3(0.0)), vec3(1.0 / 2.2));
#endif
#elif defined(USE_LIGHTMAP)
    color *= sampleLightmap(vLmcoord);
#endif

#ifdef USE_FOG
#if DEBUG_VIEW == 0
    color.rgb = applyVanillaFog(color.rgb, vViewPos, vPlayerPos);
#endif
#endif

    fragColor = color;
#ifdef USE_LIGHTMAP
    fragLight = vec4(vLmcoord, aaMask, MAT_SKIP_DEFERRED);
#else
    fragLight = vec4(0.0, 0.0, aaMask, MAT_SKIP_DEFERRED);
#endif
}
