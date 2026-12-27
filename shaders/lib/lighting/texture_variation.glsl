#ifndef LIB_LIGHTING_TEXTURE_VARIATION
#define LIB_LIGHTING_TEXTURE_VARIATION

#include "/lib/common/common.glsl"

ivec3 getWorldBlockCoord(vec3 playerPos, vec3 camPos, vec3 geoNormal) {
    ivec3 camInt = ivec3(floor(camPos));
    ivec3 localBlock = ivec3(floor(playerPos + fract(camPos) - geoNormal * 0.05));
    return camInt + localBlock;
}

vec3 hash33FromBlock(ivec3 p) {
    uvec3 q = uvec3(p) * uvec3(1664525u, 1013904223u, 2246822519u);
    q.x += q.y * q.z;
    q.y += q.z * q.x;
    q.z += q.x * q.y;
    q ^= q >> 16u;
    q.x += q.y * q.z;
    q.y += q.z * q.x;
    q.z += q.x * q.y;
    return vec3(q & 0x00ffffffu) / float(0x01000000u);
}

mat2 makeTerrainUvRot(int rotIdx, float flipX) {
    mat2 rot;
    if (rotIdx == 0) {
        rot = mat2(1.0, 0.0, 0.0, 1.0);
    } else if (rotIdx == 1) {
        rot = mat2(0.0, 1.0, -1.0, 0.0);
    } else if (rotIdx == 2) {
        rot = mat2(-1.0, 0.0, 0.0, -1.0);
    } else {
        rot = mat2(0.0, -1.0, 1.0, 0.0);
    }
    return rot * mat2(flipX, 0.0, 0.0, 1.0);
}

void computeVariedTerrainUV(
    vec2 origUV,
    vec2 midUV,
    vec2 spriteHalf,
    vec3 playerPos,
    vec3 camPos,
    vec3 geoNormal,
    float blockId,
    vec2 texelSize,
    out vec2 outUV,
    out mat2 outUvRot,
    out bool outActive
) {
    outUV = origUV;
    outUvRot = mat2(1.0);
    outActive = false;

#if TEX_VAR_ENABLED == 1
    bool isFullNatural = (blockId > 59.5 && blockId < 60.5);
    bool isTopOnlyNatural = (blockId > 60.5 && blockId < 61.5) && (geoNormal.y > 0.85);
    if ((!isFullNatural && !isTopOnlyNatural) || spriteHalf.x < 1.0e-6 || spriteHalf.y < 1.0e-6) {
        return;
    }

    vec3 h = hash33FromBlock(getWorldBlockCoord(playerPos, camPos, geoNormal));
    int rotIdx = int(floor(h.x * 4.0)) & 3;
    float flipX = (h.y > 0.5) ? -1.0 : 1.0;
    mat2 uvRot = makeTerrainUvRot(rotIdx, flipX);

    vec2 localUV = clamp((origUV - (midUV - spriteHalf)) / (spriteHalf * 2.0), 0.0, 0.99999);
    vec2 u = uvRot * (localUV - 0.5) + 0.5;

#if TEX_VAR_SHIFT == 1
    vec2 pxShift = floor(vec2(fract(h.y * 13.37), h.z) * 16.0) / 16.0;
    u = fract(u + pxShift);
#endif

    vec2 minSafe = midUV - spriteHalf + texelSize * 0.52;
    vec2 maxSafe = midUV + spriteHalf - texelSize * 0.52;
    outUV = clamp((midUV - spriteHalf) + u * (spriteHalf * 2.0), minSafe, maxSafe);
    outUvRot = uvRot;
    outActive = true;
#endif
}

int wrapMod(int a, int m) {
    int r = a % m;
    return (r < 0) ? (r + m) : r;
}

void macroNoiseCoord(int worldInt, float worldFrac, int wavelength, out int cell, out float f) {
    int r = wrapMod(worldInt, wavelength);
    float wl = float(wavelength);
    float t = float(r) + worldFrac;
    float div = t / wl;
    int extra = int(floor(div));
    f = div - float(extra);
    cell = (worldInt - r) / wavelength + extra;
}

float hash21i(ivec2 p) {
    uvec2 q = uvec2(p) * uvec2(1597334677u, 3812015801u);
    uint n = (q.x ^ q.y) * 1597334677u;
    return float(n & 0x00ffffffu) / float(0x01000000u);
}

float macroValueNoiseXZ(ivec3 wi, vec3 wf, int wavelength) {
    int cx;
    int cz;
    float fx;
    float fz;
    macroNoiseCoord(wi.x, wf.x, wavelength, cx, fx);
    macroNoiseCoord(wi.z, wf.z, wavelength, cz, fz);
    vec2 u = vec2(fx, fz);
    u = u * u * (3.0 - 2.0 * u);
    float a = hash21i(ivec2(cx, cz));
    float b = hash21i(ivec2(cx + 1, cz));
    float c = hash21i(ivec2(cx, cz + 1));
    float d = hash21i(ivec2(cx + 1, cz + 1));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float calcMacroTerrainShade(vec3 playerPos, vec3 camPos, float blockId, vec3 geoNormal) {
#if TEX_VAR_ENABLED == 0
    return 1.0;
#else
    bool isFullNatural = (blockId > 59.5 && blockId < 60.5);
    bool isTopOnlyNatural = (blockId > 60.5 && blockId < 61.5) && (geoNormal.y > 0.85);
    bool isLeaves = (blockId > 50.5 && blockId < 51.5);
    if (float(TEX_VAR_MACRO) <= 0.01 || (!isFullNatural && !isTopOnlyNatural && !isLeaves)) {
        return 1.0;
    }

    vec3 local = playerPos + fract(camPos);
    ivec3 wi = ivec3(floor(camPos)) + ivec3(floor(local));
    vec3 wf = fract(local);
    float n = macroValueNoiseXZ(wi, wf, 11) * 0.65 + macroValueNoiseXZ(wi, wf, 27) * 0.35;
    n = n * 2.0 - 1.0;
    return 1.0 + n * (float(TEX_VAR_MACRO) * 0.04);
#endif
}

#endif
