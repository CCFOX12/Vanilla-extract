#ifndef LIB_VOXY_EMIT
#define LIB_VOXY_EMIT

#define SKIP_FOG_UNIFORMS
#include "/lib/common/fog.glsl"
#include "/lib/common/gbuffer_encode.glsl"
#include "/lib/lighting/common_shading.glsl"
#include "/lib/voxel/light_colors.glsl"
#include "/lib/lighting/emissive.glsl"

vec3 voxySafeNormalize(vec3 v) {
    float len2 = dot(v, v);
    return (len2 > 1.0e-8) ? (v * inversesqrt(len2)) : vec3(0.0, 1.0, 0.0);
}

vec3 voxyReconstructPlayerPos() {
    vec2 screenUV = gl_FragCoord.xy / max(vec2(viewWidth, viewHeight), vec2(1.0));
    vec4 clipPos = vec4(screenUV * 2.0 - 1.0, gl_FragCoord.z * 2.0 - 1.0, 1.0);
    vec4 viewPos = vxProjInv * clipPos;
    viewPos /= max(viewPos.w, 1.0e-5);
    return (vxModelViewInv * viewPos).xyz;
}

vec3 voxyDecodeFaceNormal(uint f) {
    return vec3(
        float((f >> 1u) == 2u),
        float((f >> 1u) == 0u),
        float((f >> 1u) == 1u)
    ) * (float(int(f) & 1) * 2.0 - 1.0);
}

void voxyApplyDistanceFog(inout vec3 color, vec3 playerPos) {
    float renderFar = max(far, 16.0);
    bool statusEnvFog =
        (isEyeInWater > 0) ||
        (blindness > 0.001) ||
        (darknessFactor > 0.001);
    bool thickDimFog = isThickVanillaEnvFog(fogStart, fogEnd, renderFar);
    if ((statusEnvFog || thickDimFog) && fogEnd > 0.0) {
        color = applyLinearVanillaEnvFog(color, playerPos, fogColor, max(fogStart, 0.0), fogEnd, !thickDimFog);
    } else {
        float voxyFarBlocks = computeVoxyFarBlocks(vxRenderDistance, renderFar);
        color = applyDualLayerVanillaFog(
            color, playerPos, fogColor, skyColor, rainStrength,
            voxyFarBlocks * 0.72, voxyFarBlocks * 0.98, true, isEyeInWater
        );
    }
}

#ifndef VOXY_TRANSLUCENT
void voxyWriteGBuffer(VoxyFragmentParameters parameters) {
    vec4 baseCol = parameters.sampledColour;
    if (baseCol.a < 0.1) {
        discard;
    }

    vec3 nrm = voxySafeNormalize(voxyDecodeFaceNormal(parameters.face));
    baseCol.rgb *= parameters.tinting.rgb;
    float ao = parameters.tinting.a;
    vec2 lmUV = clamp(parameters.lightMap, vec2(0.03125), vec2(0.96875));
    bool isFoliage = (parameters.customId == 50u || parameters.customId == 51u);
    float matTag = isFoliage ? MAT_VOXY_FOLIAGE : MAT_VOXY_OPAQUE;
    float emitAmt = 0.0;
    float emitMatId = 0.0;
    if (parameters.customId >= 100u && parameters.customId <= 126u) {
        emitAmt = computeLocalEmissiveMask(int(parameters.customId), baseCol.rgb, vec3(0.5), vec3(0.0), 100.0, 0.0, 1.0);
        emitMatId = 0.0;
    }

    vec2 octN = encodeOctNormal(nrm);
    fragColor = vec4(baseCol.rgb, baseCol.a);
    fragLight = vec4(lmUV, 0.0, matTag);
    fragNormal = vec4(octN, octN);
    fragExtra = vec4(ao, 0.5, emitAmt, emitMatId / 255.0);
}
#else
void voxyShadeTranslucent(VoxyFragmentParameters parameters) {
    vec4 baseCol = parameters.sampledColour;
    vec3 playerPos = voxyReconstructPlayerPos();
    vec3 nrm = voxySafeNormalize(voxyDecodeFaceNormal(parameters.face));
    baseCol.rgb *= parameters.tinting.rgb;
    float ao = parameters.tinting.a;
    float gentleAo = pow(clamp(ao, 0.0, 1.0), 1.65);

    vec2 lmUV = clamp(parameters.lightMap, vec2(0.03125), vec2(0.96875));
    vec3 vanillaSkyLinear = pow(max(texture(lightmap, vec2(0.03125, lmUV.y)).rgb, vec3(0.0)), vec3(2.2));
    float vanillaBL = clamp((lmUV.x - 0.03125) / 0.9375, 0.0, 1.0);
    vec3 blockLight = vec3(1.0, 0.62, 0.28) * pow(vanillaBL, 2.2);

    vec3 shadowLightDir = voxySafeNormalize(mat3(gbufferModelViewInverse) * shadowLightPosition);
    bool isFoliage = (parameters.customId == 50u || parameters.customId == 51u);
    bool isNight = (worldTime > 12700 && worldTime < 23300);
    float NdotL = dot(nrm, shadowLightDir);
    float horizonFade = smoothstep(0.02, 0.14, shadowLightDir.y);
    float facing = isFoliage ? 1.0 : smoothstep(0.0, 0.12, NdotL);
    float caveGuard = smoothstep(0.04, 0.16, lmUV.y);
    float weatherFade = 1.0 - rainStrength * 0.85;
    vec3 sunVis = vec3(facing * horizonFade * caveGuard * weatherFade);

    vec3 albedoLinear = pow(max(baseCol.rgb, vec3(0.0)), vec3(2.2));
    vec3 finalSkyLight = computeDistanceSkyAndDirectLight(
        nrm, vanillaSkyLinear, shadowLightDir, lmUV.y,
        isNight, isFoliage, rainStrength, sunVis
    );
    float faceShade = calcGentleVanillaFaceShade(nrm, isFoliage);
    vec3 litLinear = albedoLinear * (finalSkyLight + blockLight) * (gentleAo * faceShade);
    vec3 finalSrgb = pow(max(applyVanillaSoftShoulder(litLinear), vec3(0.0)), vec3(1.0 / 2.2));
    float outAlpha = baseCol.a;

    voxyApplyDistanceFog(finalSrgb, playerPos);
    fragTrans = vec4(finalSrgb, outAlpha);
}
#endif

#endif
