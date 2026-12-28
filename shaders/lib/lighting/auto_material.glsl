#ifndef LIB_LIGHTING_AUTO_MATERIAL
#define LIB_LIGHTING_AUTO_MATERIAL

#include "/lib/common/common.glsl"

#ifndef UNIFORM_GTEXTURE
#define UNIFORM_GTEXTURE
uniform sampler2D gtexture;
#endif

#ifndef UNIFORM_WETNESS
#define UNIFORM_WETNESS
uniform float wetness;
#endif

float calcAlbedoHeight(vec3 srgbColor) {
    return dot(max(srgbColor, vec3(0.0)), vec3(0.299, 0.587, 0.114));
}

vec2 clampPrecomputedAtlasUV(vec2 sampleUV, vec2 spriteMin, vec2 spriteSize, vec2 invSpriteSize, vec2 minSafe, vec2 maxSafe, vec2 midUV, bool hasBounds, bool wrapSprite) {
    if (!hasBounds) {
        return clamp(sampleUV, vec2(0.0), vec2(1.0));
    }
    vec2 uvOut = sampleUV;
    if (wrapSprite && spriteSize.x > 1e-6 && spriteSize.y > 1e-6) {
        vec2 local = fract((sampleUV - spriteMin) * invSpriteSize);
        uvOut = spriteMin + local * spriteSize;
    }
    if (minSafe.x < maxSafe.x) {
        uvOut.x = clamp(uvOut.x, minSafe.x, maxSafe.x);
    } else {
        uvOut.x = midUV.x;
    }
    if (minSafe.y < maxSafe.y) {
        uvOut.y = clamp(uvOut.y, minSafe.y, maxSafe.y);
    } else {
        uvOut.y = midUV.y;
    }
    return uvOut;
}

mat3 buildSafeTBN(vec3 geoNormal, vec4 tangentData, vec3 playerPos, vec2 uv) {
    if (dot(tangentData.xyz, tangentData.xyz) > 0.25) {
        vec3 T = safeNormalize(tangentData.xyz - geoNormal * dot(tangentData.xyz, geoNormal));
        vec3 B = safeNormalize(cross(geoNormal, T)) * tangentData.w;
        return mat3(T, B, geoNormal);
    }

    vec3 dp1 = dFdx(playerPos);
    vec3 dp2 = dFdy(playerPos);
    vec2 duv1 = dFdx(uv);
    vec2 duv2 = dFdy(uv);
    vec3 dp2perp = cross(dp2, geoNormal);
    vec3 dp1perp = cross(geoNormal, dp1);
    vec3 T = dp2perp * duv1.x + dp1perp * duv2.x;
    vec3 B = dp2perp * duv1.y + dp1perp * duv2.y;
    float t2 = dot(T, T);
    float b2 = dot(B, B);
    if (t2 > 1.0e-10 && b2 > 1.0e-10) {
        T *= inversesqrt(t2);
        B *= inversesqrt(b2);
        if (dot(cross(T, B), geoNormal) < 0.0) {
            B = -B;
        }
        return mat3(T, B, geoNormal);
    }

    vec3 axis = abs(geoNormal.y) < 0.999 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
    T = safeNormalize(cross(axis, geoNormal));
    B = cross(geoNormal, T);
    return mat3(T, B, geoNormal);
}

void generateAutoSurface(
    vec2 uv,
    vec2 midUV,
    vec2 spriteHalf,
    bool hasBounds,
    vec3 geoNormal,
    vec4 tangentData,
    vec3 playerPos,
    vec3 albedoSrgb,
    float strengthScale,
    mat2 uvRot,
    bool wrapSprite,
    out vec3 outNormal,
    out float outMicroAO
) {
    outNormal = geoNormal;
    outMicroAO = 1.0;
#if AUTO_NORMAL_ENABLED == 0
    return;
#else
    if (strengthScale <= 0.001) {
        return;
    }
    float dist2 = dot(playerPos, playerPos);
    if (dist2 >= 1600.0) {
        return;
    }
    float distFade = 1.0 - smoothstep(18.0, 40.0, sqrt(dist2));

    vec2 texSize = max(vec2(textureSize(gtexture, 0)), vec2(1.0));
    vec2 texelSize = 1.0 / texSize;
    vec2 spriteMin = midUV - spriteHalf;
    vec2 spriteSize = spriteHalf * 2.0;
    vec2 invSpriteSize = 1.0 / max(spriteSize, vec2(1.0e-6));
    vec2 minSafe = spriteMin + texelSize * 0.5;
    vec2 maxSafe = spriteMin + spriteSize - texelSize * 0.5;

    float dHdu;
    float dHdv;
    float styleGain;
    float hC;
    float hAvg;
    float lowContrastBoost;
#if AUTO_NORMAL_STYLE == 1
    vec2 offset = texelSize * 0.35;
    vec2 uvC = clampPrecomputedAtlasUV(uv, spriteMin, spriteSize, invSpriteSize, minSafe, maxSafe, midUV, hasBounds, wrapSprite);
    vec2 uvL = clampPrecomputedAtlasUV(uv - vec2(offset.x, 0.0), spriteMin, spriteSize, invSpriteSize, minSafe, maxSafe, midUV, hasBounds, wrapSprite);
    vec2 uvR = clampPrecomputedAtlasUV(uv + vec2(offset.x, 0.0), spriteMin, spriteSize, invSpriteSize, minSafe, maxSafe, midUV, hasBounds, wrapSprite);
    vec2 uvU = clampPrecomputedAtlasUV(uv - vec2(0.0, offset.y), spriteMin, spriteSize, invSpriteSize, minSafe, maxSafe, midUV, hasBounds, wrapSprite);
    vec2 uvD = clampPrecomputedAtlasUV(uv + vec2(0.0, offset.y), spriteMin, spriteSize, invSpriteSize, minSafe, maxSafe, midUV, hasBounds, wrapSprite);
    hC = calcAlbedoHeight(textureLod(gtexture, uvC, 0.0).rgb);
    float hL = calcAlbedoHeight(textureLod(gtexture, uvL, 0.0).rgb);
    float hR = calcAlbedoHeight(textureLod(gtexture, uvR, 0.0).rgb);
    float hU = calcAlbedoHeight(textureLod(gtexture, uvU, 0.0).rgb);
    float hD = calcAlbedoHeight(textureLod(gtexture, uvD, 0.0).rgb);
    dHdu = clamp(hR - hL, -0.55, 0.55);
    dHdv = clamp(hD - hU, -0.55, 0.55);
    styleGain = 1.45;
    hAvg = 0.25 * (hL + hR + hU + hD);
    lowContrastBoost = 1.0;
#else
    vec2 baseUV = (floor(uv * texSize) + vec2(0.5)) * texelSize;
    vec2 o = texelSize;
    float hTL = calcAlbedoHeight(textureLod(gtexture, clampPrecomputedAtlasUV(baseUV + vec2(-o.x, -o.y), spriteMin, spriteSize, invSpriteSize, minSafe, maxSafe, midUV, hasBounds, wrapSprite), 0.0).rgb);
    float hT  = calcAlbedoHeight(textureLod(gtexture, clampPrecomputedAtlasUV(baseUV + vec2( 0.0, -o.y), spriteMin, spriteSize, invSpriteSize, minSafe, maxSafe, midUV, hasBounds, wrapSprite), 0.0).rgb);
    float hTR = calcAlbedoHeight(textureLod(gtexture, clampPrecomputedAtlasUV(baseUV + vec2( o.x, -o.y), spriteMin, spriteSize, invSpriteSize, minSafe, maxSafe, midUV, hasBounds, wrapSprite), 0.0).rgb);
    float hL  = calcAlbedoHeight(textureLod(gtexture, clampPrecomputedAtlasUV(baseUV + vec2(-o.x,  0.0), spriteMin, spriteSize, invSpriteSize, minSafe, maxSafe, midUV, hasBounds, wrapSprite), 0.0).rgb);
    hC        = calcAlbedoHeight(textureLod(gtexture, clampPrecomputedAtlasUV(baseUV, spriteMin, spriteSize, invSpriteSize, minSafe, maxSafe, midUV, hasBounds, wrapSprite), 0.0).rgb);
    float hR  = calcAlbedoHeight(textureLod(gtexture, clampPrecomputedAtlasUV(baseUV + vec2( o.x,  0.0), spriteMin, spriteSize, invSpriteSize, minSafe, maxSafe, midUV, hasBounds, wrapSprite), 0.0).rgb);
    float hBL = calcAlbedoHeight(textureLod(gtexture, clampPrecomputedAtlasUV(baseUV + vec2(-o.x,  o.y), spriteMin, spriteSize, invSpriteSize, minSafe, maxSafe, midUV, hasBounds, wrapSprite), 0.0).rgb);
    float hB  = calcAlbedoHeight(textureLod(gtexture, clampPrecomputedAtlasUV(baseUV + vec2( 0.0,  o.y), spriteMin, spriteSize, invSpriteSize, minSafe, maxSafe, midUV, hasBounds, wrapSprite), 0.0).rgb);
    float hBR = calcAlbedoHeight(textureLod(gtexture, clampPrecomputedAtlasUV(baseUV + vec2( o.x,  o.y), spriteMin, spriteSize, invSpriteSize, minSafe, maxSafe, midUV, hasBounds, wrapSprite), 0.0).rgb);

    float gx = (hTR + 2.0 * hR + hBR) - (hTL + 2.0 * hL + hBL);
    float gy = (hBL + 2.0 * hB + hBR) - (hTL + 2.0 * hT + hTR);
    dHdu = gx * 0.25;
    dHdv = gy * 0.25;

    float localMin = min(hC, min(min(hL, hR), min(hT, hB)));
    float localMax = max(hC, max(max(hL, hR), max(hT, hB)));
    float localSpan = localMax - localMin;
    lowContrastBoost = mix(1.85, 1.0, smoothstep(0.04, 0.22, localSpan));
    styleGain = 4.2 * lowContrastBoost;
    hAvg = (hTL + hT + hTR + hL + hR + hBL + hB + hBR) * 0.125;
#endif

    vec2 tsGrad = vec2(-dHdu, -dHdv) * (AUTO_NORMAL_STRENGTH * strengthScale * distFade * styleGain);
#if AUTO_NORMAL_STYLE != 1
    tsGrad = clamp(tsGrad, vec2(-1.6), vec2(1.6));
#endif
    tsGrad = transpose(uvRot) * tsGrad;
    vec3 tsNormal = normalize(vec3(tsGrad, 1.0));
    mat3 TBN = buildSafeTBN(geoNormal, tangentData, playerPos, uv);
    outNormal = safeNormalize(TBN * tsNormal);

    float relHeight = (hC - hAvg) * lowContrastBoost;
    float cavityDarken = clamp(-relHeight * 3.2, 0.0, 1.0) * (AUTO_CAVITY_STRENGTH * 0.55);
    float ridgeLift = clamp(relHeight * 2.2, 0.0, 0.35) * (AUTO_CAVITY_STRENGTH * 0.25);
    outMicroAO = clamp(1.0 - cavityDarken + ridgeLift, 0.72, 1.12);
    outMicroAO = mix(1.0, outMicroAO, distFade * strengthScale);
#endif
}

float estimateAutoRoughness(vec3 albedoSrgb, float skyLmY, float wetnessFactor, bool isFoliage) {
    vec3 c = max(albedoSrgb, vec3(0.0));
    float luma = dot(c, vec3(0.299, 0.587, 0.114));
    float maxC = max(c.r, max(c.g, c.b));
    float minC = min(c.r, min(c.g, c.b));
    float sat = (maxC - minC) / max(maxC, 1.0e-4);

    float rough;
    if (isFoliage || (sat > 0.42 && luma < 0.62)) {
        rough = 0.92;
    } else if (sat < 0.16 && luma > 0.32) {
        rough = mix(0.72, 0.48, clamp((luma - 0.32) / 0.50, 0.0, 1.0));
    } else {
        rough = mix(0.88, 0.78, clamp(luma, 0.0, 1.0));
    }

    float wetMask = smoothstep(0.55, 0.95, skyLmY) * clamp(wetnessFactor, 0.0, 1.0);
    if (isFoliage) {
        wetMask = 0.0;
    }
    rough = mix(rough, mix(0.45, 0.28, clamp(luma, 0.0, 1.0)), wetMask);
    return clamp(rough, 0.28, 0.95);
}

float calcBlinnGGXSpecular(vec3 N, vec3 V, vec3 L, float roughness, float F0) {
    vec3 H = V + L;
    float h2 = dot(H, H);
    if (h2 < 1.0e-8) {
        return 0.0;
    }
    H *= inversesqrt(h2);
    float NdotH = max(dot(N, H), 0.0);
    float NdotL = max(dot(N, L), 0.0);
    float a = max(roughness * roughness, 0.045);
    float a2 = a * a;
    float d = NdotH * NdotH * (a2 - 1.0) + 1.0;
    float D = a2 / max(3.14159265 * d * d, 1.0e-6);
    float HoV = clamp(dot(H, V), 0.0, 1.0);
    float F = F0 + (1.0 - F0) * pow(1.0 - HoV, 5.0);
    return D * F * NdotL * (1.0 - roughness);
}

#endif
