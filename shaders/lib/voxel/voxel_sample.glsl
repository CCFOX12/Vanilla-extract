#ifndef LIB_VOXEL_SAMPLE
#define LIB_VOXEL_SAMPLE

#include "/lib/common/settings.glsl"
#include "/lib/voxel/voxel.glsl"

uniform sampler3D lightSamplerA;
#ifndef UNIFORM_CAMERA_POSITION
#define UNIFORM_CAMERA_POSITION
uniform vec3 cameraPosition;
#endif
#ifndef UNIFORM_VOXEL_SAMPLER
#define UNIFORM_VOXEL_SAMPLER
uniform usampler3D voxelSampler;
#endif

float computeVoxelEdgeFade(vec3 playerPos, vec3 geoNormal) {
    vec3 biasedPos = playerPosToVoxelPos(playerPos, cameraPosition) + geoNormal * 0.52;
    vec3 fromMin = biasedPos;
    vec3 fromMax = vec3(float(VOXEL_SIZE)) - biasedPos;
    float edgeDist = min(
        min(min(fromMin.x, fromMin.y), fromMin.z),
        min(min(fromMax.x, fromMax.y), fromMax.z)
    );
    return smoothstep(2.0, 12.0, edgeDist);
}

bool isVoxelAirCell(ivec3 c) {
    return isInsideVoxelBounds(c) && ((texelFetch(voxelSampler, c, 0).r & FLAG_OPAQUE) == 0u);
}

vec2 computeSafeAxisBounds(ivec3 centerCell, ivec3 axisDir, float centerCoord) {
    float lo = centerCoord;
    if (isVoxelAirCell(centerCell - axisDir)) {
        lo = centerCoord - 1.0;
        if (isVoxelAirCell(centerCell - axisDir * 2)) {
            lo = centerCoord - 2.0;
        }
    }
    float hi = centerCoord;
    if (isVoxelAirCell(centerCell + axisDir)) {
        hi = centerCoord + 1.0;
        if (isVoxelAirCell(centerCell + axisDir * 2)) {
            hi = centerCoord + 2.0;
        }
    }
    return vec2(lo, hi);
}

vec4 computeBSpline1D(float x, float loBound, float hiBound) {
    float p = x - 0.5;
    float i = floor(p);
    float f = p - i;
    float f2 = f * f;
    float f3 = f2 * f;
    float w0 = (1.0 - 3.0 * f + 3.0 * f2 - f3) * (1.0 / 6.0);
    float w1 = (4.0 - 6.0 * f2 + 3.0 * f3) * (1.0 / 6.0);
    float w2 = (1.0 + 3.0 * f + 3.0 * f2 - 3.0 * f3) * (1.0 / 6.0);
    float w3 = f3 * (1.0 / 6.0);
    float g0 = w0 + w1;
    float g1 = w2 + w3;
    float x0 = clamp((i + 0.5) - 1.0 + (w1 / max(g0, 1.0e-5)), loBound, hiBound);
    float x1 = clamp((i + 0.5) + 1.0 + (w3 / max(g1, 1.0e-5)), loBound, hiBound);
    return vec4(x0, x1, g0, g1);
}

vec4 sampleVoxelColoredLight(vec3 playerPos, vec3 geoNormal) {
    vec3 baseVox = playerPosToVoxelPos(playerPos, cameraPosition);
    vec3 biasedPos = baseVox + geoNormal * 0.52;
    ivec3 centerCell = ivec3(floor(biasedPos));
    if (!isVoxelAirCell(centerCell)) {
        biasedPos = baseVox + geoNormal * 0.08;
        centerCell = ivec3(floor(biasedPos));
    }

    vec3 rgb;
#if VOXEL_SNAP_GRID == 1
    biasedPos = floor(biasedPos) + vec3(0.5);
    vec3 uvwSnap = biasedPos / float(VOXEL_SIZE);
    uvwSnap = clamp(uvwSnap, vec3(0.5 / float(VOXEL_SIZE)), vec3(1.0 - 0.5 / float(VOXEL_SIZE)));
    rgb = texture(lightSamplerA, uvwSnap).rgb;
#else
    vec3 an = abs(geoNormal);
    ivec3 axisU;
    ivec3 axisV;
    float coordU;
    float coordV;
    vec3 sampleBase = vec3(centerCell) + vec3(0.5);
    if (an.y >= an.x && an.y >= an.z) {
        axisU = ivec3(1, 0, 0);
        axisV = ivec3(0, 0, 1);
        coordU = biasedPos.x;
        coordV = biasedPos.z;
    } else if (an.x >= an.z) {
        axisU = ivec3(0, 1, 0);
        axisV = ivec3(0, 0, 1);
        coordU = biasedPos.y;
        coordV = biasedPos.z;
    } else {
        axisU = ivec3(1, 0, 0);
        axisV = ivec3(0, 1, 0);
        coordU = biasedPos.x;
        coordV = biasedPos.y;
    }

    float uCenter = dot(sampleBase, vec3(axisU));
    float vCenter = dot(sampleBase, vec3(axisV));
    vec2 uBounds = computeSafeAxisBounds(centerCell, axisU, uCenter);
    vec2 vBounds = computeSafeAxisBounds(centerCell, axisV, vCenter);
    vec4 uSpline = computeBSpline1D(coordU, uBounds.x, uBounds.y);
    vec4 vSpline = computeBSpline1D(coordV, vBounds.x, vBounds.y);

    vec3 p00 = sampleBase + vec3(axisU) * (uSpline.x - uCenter) + vec3(axisV) * (vSpline.x - vCenter);
    vec3 p10 = sampleBase + vec3(axisU) * (uSpline.y - uCenter) + vec3(axisV) * (vSpline.x - vCenter);
    vec3 p01 = sampleBase + vec3(axisU) * (uSpline.x - uCenter) + vec3(axisV) * (vSpline.y - vCenter);
    vec3 p11 = sampleBase + vec3(axisU) * (uSpline.y - uCenter) + vec3(axisV) * (vSpline.y - vCenter);

    float uvMin = 0.5 / float(VOXEL_SIZE);
    float uvMax = 1.0 - uvMin;
    vec3 s00 = texture(lightSamplerA, clamp(p00 / float(VOXEL_SIZE), vec3(uvMin), vec3(uvMax))).rgb;
    vec3 s10 = texture(lightSamplerA, clamp(p10 / float(VOXEL_SIZE), vec3(uvMin), vec3(uvMax))).rgb;
    vec3 s01 = texture(lightSamplerA, clamp(p01 / float(VOXEL_SIZE), vec3(uvMin), vec3(uvMax))).rgb;
    vec3 s11 = texture(lightSamplerA, clamp(p11 / float(VOXEL_SIZE), vec3(uvMin), vec3(uvMax))).rgb;
    rgb = (uSpline.z * vSpline.z) * s00
        + (uSpline.w * vSpline.z) * s10
        + (uSpline.z * vSpline.w) * s01
        + (uSpline.w * vSpline.w) * s11;
#endif

    return vec4(rgb, computeVoxelEdgeFade(playerPos, geoNormal));
}

#endif
