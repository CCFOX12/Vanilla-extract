#ifndef LIB_LIGHTING_COMMON_SHADING
#define LIB_LIGHTING_COMMON_SHADING

#include "/lib/common/settings.glsl"

float calcGentleVanillaFaceShade(vec3 nrm, bool isFoliage) {
    if (isFoliage) {
        return 0.94;
    }
    if (nrm.y > 0.5) {
        return 1.00;
    }
    if (nrm.y < -0.5) {
        return 0.36;
    }
    if (abs(nrm.z) > abs(nrm.x)) {
        return 0.68;
    }
    return 0.46;
}

vec3 applyVanillaSoftShoulder(vec3 c) {
    float peak = max(c.r, max(c.g, c.b));
    const float knee = 0.86;
    const float headroom = 0.14;
    if (peak <= knee) {
        return c;
    }
    float excess = peak - knee;
    float compressed = knee + headroom * (excess / (excess + headroom));
    vec3 scaled = c * (compressed / max(peak, 1.0e-5));
    float desat = smoothstep(1.3, 3.2, peak) * 0.22;
    return mix(scaled, vec3(compressed), desat);
}

void computeVanillaSkyAmbientAndDirect(
    vec3 vanillaSkyLinear,
    float skyLmY,
    bool isNight,
    vec3 sunVis,
    out vec3 skyAmbient,
    out vec3 skyDirect
) {
    float s = clamp(float(SHADOW_STRENGTH), 0.0, 0.85);
    float ambRatio = clamp(1.0 - s * 0.72, 0.35, 0.92);
    float dirRatio = s * 1.18;
    vec3 ambientTint = isNight ? vec3(0.86, 0.92, 1.04) : vec3(0.95, 0.98, 1.04);
    vec3 directTint = isNight ? vec3(0.82, 0.90, 1.06) : vec3(1.04, 1.01, 0.95);
    skyAmbient = vanillaSkyLinear * ambientTint * ambRatio;
    skyDirect = vanillaSkyLinear * directTint * (dirRatio * sunVis);

    float skyOpen = smoothstep(0.08, 0.65, skyLmY);
    float shadowMask = 1.0 - clamp(max(sunVis.r, max(sunVis.g, sunVis.b)), 0.0, 1.0);
    float liftAmt = float(SHADOW_GRAY_LIFT) * (isNight ? 0.35 : 1.0) * skyOpen * shadowMask;
    skyAmbient += vanillaSkyLinear * vec3(0.96, 0.97, 0.99) * (liftAmt * 0.65);
}

vec3 computeDistanceSkyAndDirectLight(
    vec3 nrm,
    vec3 vanillaSkyLinear,
    vec3 shadowLightDir,
    float skyLmY,
    bool isNight,
    bool isFoliage,
    float rainAmt,
    vec3 sunVis
) {
    vec3 skyAmbient;
    vec3 skyDirect;
    computeVanillaSkyAmbientAndDirect(vanillaSkyLinear, skyLmY, isNight, sunVis, skyAmbient, skyDirect);
    float geoNdotL = dot(nrm, shadowLightDir);
    float shadeNdotL = max(geoNdotL, 0.0);
    float sunBump = isFoliage
        ? mix(0.92, 1.08, shadeNdotL)
        : ((geoNdotL > 0.02) ? clamp(shadeNdotL / max(geoNdotL, 0.26), 0.72, 1.22) : 1.0);
    skyDirect *= sunBump;
    skyDirect *= (1.0 - 0.0 * clamp(rainAmt, 0.0, 1.0));
    return skyAmbient + skyDirect;
}

#endif
