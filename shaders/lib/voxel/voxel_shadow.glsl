#ifndef LIB_VOXEL_SHADOW
#define LIB_VOXEL_SHADOW

#include "/lib/common/settings.glsl"
#include "/lib/voxel/voxel.glsl"
#include "/lib/voxel/light_colors.glsl"
#include "/lib/shadow/shadow_common.glsl"

uniform sampler3D lightDirSamplerA;
uniform sampler3D lightDir2SamplerA;
#ifndef UNIFORM_VOXEL_SAMPLER
#define UNIFORM_VOXEL_SAMPLER
uniform usampler3D voxelSampler;
#endif
#ifndef UNIFORM_CAMERA_POSITION
#define UNIFORM_CAMERA_POSITION
uniform vec3 cameraPosition;
#endif
#ifndef UNIFORM_FRAME_COUNTER
#define UNIFORM_FRAME_COUNTER
uniform int frameCounter;
#endif

struct VoxelRayResult { float geomVis; float porousVis; };
struct TrackedLightEval { float vis; vec3 toLightDir; vec3 emitCol; float facing; };

vec3 signedInvRayDir(vec3 d) {
    vec3 sgn = mix(vec3(-1.0), vec3(1.0), greaterThanEqual(d, vec3(0.0)));
    return sgn / max(abs(d), vec3(1.0e-6));
}

vec3 tetraJitterDir(int idx) {
    float sx = ((idx & 1) == 0) ? 0.57735027 : -0.57735027;
    float sy = ((idx & 2) == 0) ? 0.57735027 : -0.57735027;
    float sz = (((idx & 1) == ((idx >> 1) & 1)) ? 0.57735027 : -0.57735027);
    return vec3(sx, sy, sz);
}

#ifndef VOXEL_SHADOW_SIMPLE
float porousCellHash(vec3 p) {
    p = floor(p);
    vec3 s = fract(p * vec3(0.1031, 0.1030, 0.0973));
    s += dot(s, s.yzx + 33.33);
    return fract((s.x + s.y) * s.z);
}

bool intersectLocalAABB(vec3 ro, vec3 invDir, vec3 bMin, vec3 bMax, float tMinBound, float tMaxBound, out float hitT) {
    vec3 t0 = (bMin - ro) * invDir;
    vec3 t1 = (bMax - ro) * invDir;
    vec3 tSmall = min(t0, t1);
    vec3 tBig = max(t0, t1);
    float tNear = max(max(tSmall.x, tSmall.y), tSmall.z);
    float tFar = min(min(tBig.x, tBig.y), tBig.z);
    if (!(tFar >= max(tNear, tMinBound) && tNear <= tMaxBound)) { hitT = tMaxBound; return false; }
    hitT = max(tNear, tMinBound);
    return true;
}

bool isConnectorNeighbor(ivec3 c, uint selfMatId) {
    if (!isInsideVoxelBounds(c)) return false;
    uint v = texelFetch(voxelSampler, c, 0).r;
    if ((v & FLAG_OPAQUE) != 0u) return true;
    return unpackMatId(v) == selfMatId;
}

float evalBarWingMask(vec3 localHit, bool alongX) {
    int iu = int(floor(clamp(alongX ? localHit.x : localHit.z, 0.0, 0.9999) * 16.0));
    int iv = int(floor(clamp(localHit.y, 0.0, 0.9999) * 16.0));
    bool isHorizBar = (iv <= 1) || (iv == 7) || (iv == 8) || (iv >= 14);
    bool isVertBar = (iu == 0) || (iu == 7) || (iu == 8) || (iu == 15);
    return (isHorizBar || isVertBar) ? 0.0 : 1.0;
}

float evalPorousCellVisibility(ivec3 cell, uint matId, vec3 rayOrigin, vec3 rayDir, vec3 invDir, float tMinBound, float tMaxBound) {
    if (tMaxBound <= tMinBound) return 1.0;
    vec3 ro = rayOrigin - vec3(cell);
    float hitT;
    if (matId == 56u) return intersectLocalAABB(ro, invDir, vec3(0.0), vec3(1.0, 0.5, 1.0), tMinBound, tMaxBound, hitT) ? 0.0 : 1.0;
    if (matId == 57u) return intersectLocalAABB(ro, invDir, vec3(0.0, 0.5, 0.0), vec3(1.0), tMinBound, tMaxBound, hitT) ? 0.0 : 1.0;
    if (matId >= 64u && matId <= 71u) {
        uint st = matId - 64u;
        bool isTop = (st >= 4u);
        uint dir = st & 3u;
        vec3 baseMin = isTop ? vec3(0.0, 0.5, 0.0) : vec3(0.0, 0.0, 0.0);
        vec3 baseMax = isTop ? vec3(1.0, 1.0, 1.0) : vec3(1.0, 0.5, 1.0);
        if (intersectLocalAABB(ro, invDir, baseMin, baseMax, tMinBound, tMaxBound, hitT)) {
            return 0.0;
        }
        float y0 = isTop ? 0.0 : 0.5;
        float y1 = isTop ? 0.5 : 1.0;
        vec3 stepMin = vec3((dir == 3u) ? 0.5 : 0.0, y0, (dir == 1u) ? 0.5 : 0.0);
        vec3 stepMax = vec3((dir == 2u) ? 0.5 : 1.0, y1, (dir == 0u) ? 0.5 : 1.0);
        return intersectLocalAABB(ro, invDir, stepMin, stepMax, tMinBound, tMaxBound, hitT) ? 0.0 : 1.0;
    }
    if (matId == 51u) {
        vec3 midLocal = clamp(ro + rayDir * (0.5 * (tMinBound + tMaxBound)), 0.0, 0.9999);
        return (porousCellHash(floor(midLocal * 6.0) + vec3(cell)) < 0.60) ? 0.96 : 0.32;
    }
    float halfC = (matId == 54u) ? 0.25 : ((matId == 53u) ? 0.125 : 0.0625);
    if (intersectLocalAABB(ro, invDir, vec3(0.5 - halfC, 0.0, 0.5 - halfC), vec3(0.5 + halfC, 1.0, 0.5 + halfC), tMinBound, tMaxBound, hitT)) return 0.0;
    const ivec2 horizDirs[4] = ivec2[4](ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1));
    float halfW = (matId == 54u) ? 0.1875 : 0.0625;
    for (int d = 0; d < 4; d++) {
        ivec2 dir = horizDirs[d];
        if (!isConnectorNeighbor(cell + ivec3(dir.x, 0, dir.y), matId)) continue;
        float x0, x1, z0, z1;
        if (dir.x != 0) {
            x0 = (dir.x > 0) ? (0.5 + halfC) : 0.0;
            x1 = (dir.x > 0) ? 1.0 : (0.5 - halfC);
            z0 = 0.5 - halfW; z1 = 0.5 + halfW;
        } else {
            z0 = (dir.y > 0) ? (0.5 + halfC) : 0.0;
            z1 = (dir.y > 0) ? 1.0 : (0.5 - halfC);
            x0 = 0.5 - halfW; x1 = 0.5 + halfW;
        }
        if (matId == 53u) {
            if (intersectLocalAABB(ro, invDir, vec3(x0, 0.375, z0), vec3(x1, 0.5625, z1), tMinBound, tMaxBound, hitT)) return 0.0;
            if (intersectLocalAABB(ro, invDir, vec3(x0, 0.75, z0), vec3(x1, 0.9375, z1), tMinBound, tMaxBound, hitT)) return 0.0;
        } else if (matId == 52u) {
            if (intersectLocalAABB(ro, invDir, vec3(x0, 0.0, z0), vec3(x1, 1.0, z1), tMinBound, tMaxBound, hitT) &&
                evalBarWingMask(clamp(ro + rayDir * hitT, 0.0, 1.0), dir.x != 0) < 0.5) return 0.0;
        } else if (intersectLocalAABB(ro, invDir, vec3(x0, 0.0, z0), vec3(x1, 0.875, z1), tMinBound, tMaxBound, hitT)) {
            return 0.0;
        }
    }
    return 1.0;
}
#endif

VoxelRayResult traceVoxelRay(vec3 rayOrigin, vec3 targetVox, bool cheapPorous) {
    VoxelRayResult r;
    r.geomVis = 1.0; r.porousVis = 1.0;
    vec3 rayVec = targetVox - rayOrigin;
    float dist = length(rayVec);
    if (dist < 0.45) return r;
    vec3 rayDir = rayVec / dist;
    ivec3 cell = ivec3(floor(rayOrigin));
    ivec3 targetCell = ivec3(floor(targetVox));
    ivec3 rayStep = ivec3(sign(rayDir));
    vec3 absInvDir = 1.0 / max(abs(rayDir), vec3(1.0e-6));
    vec3 tDelta = absInvDir;
    vec3 voxelOrigin = floor(rayOrigin);
    vec3 tMax;
    tMax = mix(rayOrigin - voxelOrigin, voxelOrigin + 1.0 - rayOrigin, greaterThan(rayDir, vec3(0.0))) * absInvDir;
    tMax = mix(tMax, vec3(1.0e30), equal(rayStep, ivec3(0)));
    float maxT = max(dist - 0.35, 0.0);
    float tEnter = 0.0;
    ivec3 diffCell = abs(targetCell - cell);
    int maxSteps = clamp(diffCell.x + diffCell.y + diffCell.z + 2, 1, 42);
#ifndef VOXEL_SHADOW_SIMPLE
    bool hasInvDir = false;
    vec3 invDir = vec3(0.0);
#endif
    for (int i = 0; i < maxSteps; i++) {
        if (tEnter >= maxT || cell == targetCell || !isInsideVoxelBounds(cell)) break;
        float tExit = min(tMax.x, min(tMax.y, tMax.z));
        uint packedV = texelFetch(voxelSampler, cell, 0).r;
        if (i > 0) {
            if ((packedV & FLAG_EMITTER) != 0u) break;
            if ((packedV & FLAG_OPAQUE) != 0u) { r.geomVis = 0.0; break; }
        }
        uint hitMat = unpackMatId(packedV);
        if ((packedV & FLAG_POROUS) != 0u) {
#ifdef VOXEL_SHADOW_SIMPLE
            r.porousVis *= (hitMat == 51u) ? 0.72 : 0.85;
#else
            if (cheapPorous) {
                r.porousVis *= (hitMat == 51u) ? 0.72 : 0.85;
            } else {
                if (!hasInvDir) {
                    invDir = signedInvRayDir(rayDir);
                    hasInvDir = true;
                }
                r.porousVis *= evalPorousCellVisibility(cell, hitMat, rayOrigin, rayDir, invDir, max(tEnter, 0.002), min(tExit, maxT));
            }
#endif
            if (r.geomVis * r.porousVis <= 0.01) break;
        }
        if (tMax.x < tMax.y) {
            if (tMax.x < tMax.z) { tMax.x += tDelta.x; cell.x += rayStep.x; }
            else { tMax.z += tDelta.z; cell.z += rayStep.z; }
        } else if (tMax.y < tMax.z) { tMax.y += tDelta.y; cell.y += rayStep.y; }
        else { tMax.z += tDelta.z; cell.z += rayStep.z; }
        tEnter = tExit;
    }
    return r;
}

void accumulateTrackedCandidateScalar(
    ivec3 emitterCell,
    float weightedScore,
    inout ivec3 c0,
    inout float s0,
    inout ivec3 c1,
    inout float s1,
    inout ivec3 c2,
    inout float s2,
    inout int candCount
) {
    if (weightedScore <= 1.0e-5) {
        return;
    }
    if (candCount > 0 && c0 == emitterCell) {
        s0 += weightedScore;
        return;
    }
    if (candCount > 1 && c1 == emitterCell) {
        s1 += weightedScore;
        return;
    }
    if (candCount > 2 && c2 == emitterCell) {
        s2 += weightedScore;
        return;
    }
    if (candCount < 3) {
        if (candCount == 0) {
            c0 = emitterCell;
            s0 = weightedScore;
        } else if (candCount == 1) {
            c1 = emitterCell;
            s1 = weightedScore;
        } else {
            c2 = emitterCell;
            s2 = weightedScore;
        }
        candCount += 1;
        return;
    }
    int minIdx = 0;
    float minS = s0;
    if (s1 < minS) {
        minIdx = 1;
        minS = s1;
    }
    if (s2 < minS) {
        minIdx = 2;
        minS = s2;
    }
    if (weightedScore > minS) {
        if (minIdx == 0) {
            c0 = emitterCell;
            s0 = weightedScore;
        } else if (minIdx == 1) {
            c1 = emitterCell;
            s1 = weightedScore;
        } else {
            c2 = emitterCell;
            s2 = weightedScore;
        }
    }
}

void gatherAirCellCandidates(
    ivec3 sc,
    float w,
    ivec3 centerCell,
    bool centerBad,
    inout float validWeight,
    inout ivec3 c0,
    inout float s0,
    inout ivec3 c1,
    inout float s1,
    inout ivec3 c2,
    inout float s2,
    inout int candCount
) {
    if (w <= 1.0e-4 || !isInsideVoxelBounds(sc)) {
        return;
    }
    if (sc != centerCell || centerBad) {
        if ((texelFetch(voxelSampler, sc, 0).r & FLAG_OPAQUE) != 0u) {
            return;
        }
    }
    validWeight += w;
    vec4 d0 = texelFetch(lightDirSamplerA, sc, 0);
    if (d0.w < 0.001) {
        return;
    }
    accumulateTrackedCandidateScalar(
        sc + ivec3(round(d0.xyz)), d0.w * w,
        c0, s0, c1, s1, c2, s2, candCount
    );
    vec4 d1 = texelFetch(lightDir2SamplerA, sc, 0);
    if (d1.w >= 0.001) {
        accumulateTrackedCandidateScalar(
            sc + ivec3(round(d1.xyz)), d1.w * w,
            c0, s0, c1, s1, c2, s2, candCount
        );
    }
}

TrackedLightEval evalSingleTrackedLight(ivec3 targetCell, vec3 rayOrigin, vec3 geoNormal, bool isFoliage, int tapCount, bool useTemporalJitter, bool cheapPorous) {
    TrackedLightEval e;
    e.vis = 0.0; e.toLightDir = vec3(0.0); e.emitCol = vec3(1.0); e.facing = 0.0;
    vec3 targetVox = vec3(targetCell) + vec3(0.5);
    if (isInsideVoxelBounds(targetCell)) {
        uint tv = texelFetch(voxelSampler, targetCell, 0).r;
        if ((tv & FLAG_EMITTER) != 0u) e.emitCol = getVoxelEmitterColor(unpackMatId(tv));
    }
    vec3 toLight = targetVox - rayOrigin;
    float dist = length(toLight);
    if (dist < 0.40) {
        e.vis = 1.0; e.facing = 1.0;
        e.toLightDir = (dist > 1.0e-6) ? (toLight / dist) : geoNormal;
        return e;
    }
    e.toLightDir = toLight / dist;
    float ndl = dot(geoNormal, e.toLightDir);
    if (!isFoliage && ndl <= -0.04) {
        e.vis = 0.65;
        e.facing = mix(0.78, 0.90, clamp(ndl * 0.5 + 0.5, 0.0, 1.0));
        e.vis = mix(e.vis, 1.0, smoothstep(4.5, 13.5, dist) * 0.45);
        return e;
    }
    float softness = float(VOXEL_SHADOW_SOFTNESS);
    float rayVis;
    if (useTemporalJitter) {
        int jIdx = ((int(gl_FragCoord.x) & 1) | ((int(gl_FragCoord.y) & 1) << 1)) ^ (frameCounter & 3);
        VoxelRayResult one = traceVoxelRay(rayOrigin, targetVox + tetraJitterDir(jIdx) * softness, cheapPorous);
        rayVis = one.geomVis * one.porousVis;
    } else {
        float visAcc = 0.0;
        for (int k = 0; k < tapCount; k++) {
            vec3 tgt = (tapCount == 1) ? targetVox : (targetVox + tetraJitterDir(k) * softness);
            VoxelRayResult one = traceVoxelRay(rayOrigin, tgt, cheapPorous);
            visAcc += one.geomVis * one.porousVis;
        }
        rayVis = visAcc / float(tapCount);
    }
    float backBlend = isFoliage ? 1.0 : smoothstep(-0.04, 0.10, ndl);
    e.vis = mix(0.65, rayVis, backBlend);
    e.facing = isFoliage
        ? mix(0.88, 1.04, clamp(ndl * 0.5 + 0.5, 0.0, 1.0))
        : mix(0.84, 1.04, smoothstep(-0.04, 0.72, ndl));
    e.vis = mix(e.vis, 1.0, smoothstep(4.5, 13.5, dist) * 0.45);
    return e;
}

vec3 modulateVoxelBlockLight(vec3 blockLight, vec3 playerPos, vec3 geoNormal, bool isTerrain, bool isFoliage, bool isPorousSurface, float occupancy, out vec3 dominantDir, out float dominantWeight, out vec3 outShadowMod) {
    dominantDir = vec3(0.0); dominantWeight = 0.0;
    outShadowMod = vec3(1.0);
    if (occupancy < 0.02) return blockLight;

    vec3 baseVox = playerPosToVoxelPos(playerPos, cameraPosition);
    vec3 airPos = baseVox + geoNormal * 0.52;
    ivec3 centerCell = ivec3(floor(airPos));
    bool centerBad = !isInsideVoxelBounds(centerCell);
    if (!centerBad) {
        centerBad = (texelFetch(voxelSampler, centerCell, 0).r & FLAG_OPAQUE) != 0u;
    }
    if (centerBad) {
        airPos = baseVox + geoNormal * 0.08;
    }

    vec3 an = abs(geoNormal);
    ivec3 axisU;
    ivec3 axisV;
    ivec3 baseCell;
    float tu;
    float tv;
    if (an.y >= an.x && an.y >= an.z) {
        axisU = ivec3(1, 0, 0);
        axisV = ivec3(0, 0, 1);
        float fu = airPos.x - 0.5;
        float fv = airPos.z - 0.5;
        baseCell = ivec3(int(floor(fu)), int(floor(airPos.y)), int(floor(fv)));
        tu = fu - floor(fu);
        tv = fv - floor(fv);
    } else if (an.x >= an.z) {
        axisU = ivec3(0, 1, 0);
        axisV = ivec3(0, 0, 1);
        float fu = airPos.y - 0.5;
        float fv = airPos.z - 0.5;
        baseCell = ivec3(int(floor(airPos.x)), int(floor(fu)), int(floor(fv)));
        tu = fu - floor(fu);
        tv = fv - floor(fv);
    } else {
        axisU = ivec3(1, 0, 0);
        axisV = ivec3(0, 1, 0);
        float fu = airPos.x - 0.5;
        float fv = airPos.y - 0.5;
        baseCell = ivec3(int(floor(fu)), int(floor(fv)), int(floor(airPos.z)));
        tu = fu - floor(fu);
        tv = fv - floor(fv);
    }

    ivec3 c0 = ivec3(0);
    ivec3 c1 = ivec3(0);
    ivec3 c2 = ivec3(0);
    float s0 = 0.0;
    float s1 = 0.0;
    float s2 = 0.0;
    int candCount = 0;
    float validWeight = 0.0;

    gatherAirCellCandidates(baseCell, (1.0 - tu) * (1.0 - tv), centerCell, centerBad, validWeight, c0, s0, c1, s1, c2, s2, candCount);
    gatherAirCellCandidates(baseCell + axisU, tu * (1.0 - tv), centerCell, centerBad, validWeight, c0, s0, c1, s1, c2, s2, candCount);
    gatherAirCellCandidates(baseCell + axisV, (1.0 - tu) * tv, centerCell, centerBad, validWeight, c0, s0, c1, s1, c2, s2, candCount);
    gatherAirCellCandidates(baseCell + axisU + axisV, tu * tv, centerCell, centerBad, validWeight, c0, s0, c1, s1, c2, s2, candCount);

    if (validWeight <= 1.0e-4 || candCount == 0) {
        return blockLight;
    }
    float invValidW = 1.0 / validWeight;
    float totalScore = 0.0;
    if (candCount > 0) {
        s0 *= invValidW;
        totalScore += s0;
    }
    if (candCount > 1) {
        s1 *= invValidW;
        totalScore += s1;
    }
    if (candCount > 2) {
        s2 *= invValidW;
        totalScore += s2;
    }
    if (totalScore < 0.001) {
        return blockLight;
    }

    vec3 evalPos = playerPos;
#ifdef VOXEL_SHADOW_PIXEL_LOCK
#if VOXEL_SHADOW_PIXEL_LOCK == 1
    if (isTerrain && !isPorousSurface) evalPos = applyPixelLockPlayerPos(playerPos, geoNormal, cameraPosition, float(SHADOW_PIXEL_RES));
#endif
#endif
    vec3 rayOrigin = playerPosToVoxelPos(evalPos, cameraPosition) + geoNormal * 0.012;
    float dist = length(playerPos);
    bool cheapPorous = dist > 26.0 || !isTerrain;
    int tapCount;
    bool useTemporalJitter;
#ifdef VOXEL_SHADOW_SIMPLE
    tapCount = 1;
    useTemporalJitter = false;
    cheapPorous = true;
#else
    if (float(VOXEL_SHADOW_SOFTNESS) <= 0.001 || dist > 22.0 || !isTerrain) {
        tapCount = 1;
        useTemporalJitter = false;
    } else if (AA_MODE >= 2 && DEBUG_VIEW == 0) {
        tapCount = 1;
        useTemporalJitter = true;
    } else {
        tapCount = (frameCounter >= -1) ? 4 : 1;
        useTemporalJitter = false;
    }
#endif
    vec3 rawSum = vec3(0.0);
    vec3 litSum = vec3(0.0);
    vec3 visVec = vec3(0.0);
    float bestDomW = 0.0;
    int lightCount = (frameCounter >= 0) ? candCount : min(candCount, 1);
    for (int li = 0; li < lightCount; li++) {
        ivec3 curCell = (li == 0) ? c0 : ((li == 1) ? c1 : c2);
        float sc = (li == 0) ? s0 : ((li == 1) ? s1 : s2);
        if (sc < 0.0005) continue;
        TrackedLightEval e = evalSingleTrackedLight(curCell, rayOrigin, geoNormal, isFoliage, tapCount, useTemporalJitter, cheapPorous);
        vec3 raw = e.emitCol * sc;
        rawSum += raw;
        litSum += raw * (e.vis * e.facing);
        visVec += e.toLightDir * (sc * e.vis * e.facing);
        bestDomW = max(bestDomW, sc * e.vis);
    }
    vec3 directRatio = clamp(litSum / max(rawSum, vec3(1.0e-4)), vec3(0.0), vec3(1.08));
    float srgbFloor = clamp(1.0 - float(VOXEL_SHADOW_STRENGTH), 0.35, 0.92);
    float bounceFloor = pow(srgbFloor, 2.2);
    vec3 shadowedMod = mix(vec3(bounceFloor), vec3(1.0), clamp(directRatio, vec3(0.0), vec3(1.0)));
    float dirConfidence = smoothstep(0.0008, 0.012, totalScore) * occupancy;
    outShadowMod = mix(vec3(1.0), shadowedMod, dirConfidence);
    if (dot(visVec, visVec) > 1.0e-6) {
        dominantDir = normalize(visVec);
        dominantWeight = bestDomW;
    }
    return max(blockLight * outShadowMod, vec3(0.0));
}

#endif
