#ifndef LIB_VOXEL_FLOODFILL_STEP
#define LIB_VOXEL_FLOODFILL_STEP

#include "/lib/voxel/voxel.glsl"
#include "/lib/voxel/light_colors.glsl"

bool isSameTrackedLight(vec3 offA, vec3 offB) {
    return all(lessThan(abs(offA - offB), vec3(0.5)));
}

void considerTrackedLight(
    ivec3 coord,
    vec3 candOffset,
    float candScore,
    bool skipSrcCheck,
    inout vec3 best1Offset,
    inout float best1Score,
    inout vec3 best2Offset,
    inout float best2Score
) {
    if (candScore <= 0.0008) {
        return;
    }
    if (dot(candOffset, candOffset) > 400.0) {
        return;
    }
    if (!skipSrcCheck && dot(candOffset, candOffset) < 0.5) {
        return;
    }

    if (best1Score > 0.0008 && isSameTrackedLight(candOffset, best1Offset)) {
        best1Score = max(best1Score, candScore);
        return;
    }
    if (best2Score > 0.0008 && isSameTrackedLight(candOffset, best2Offset)) {
        float newS = max(best2Score, candScore);
        if (newS > best1Score + 1e-4 || (abs(newS - best1Score) <= 1e-4 && dot(candOffset, candOffset) < dot(best1Offset, best1Offset))) {
            best2Offset = best1Offset;
            best2Score = best1Score;
            best1Offset = candOffset;
            best1Score = newS;
        } else {
            best2Score = newS;
        }
        return;
    }

    bool better2 = candScore > best2Score + 1e-4;
    bool tieCloser2 =
        abs(candScore - best2Score) <= 1e-4 &&
        dot(candOffset, candOffset) < dot(best2Offset, best2Offset);
    if (!(better2 || tieCloser2)) {
        return;
    }

    if (!skipSrcCheck) {
        ivec3 srcCell = coord + ivec3(round(candOffset));
        if (!isInsideVoxelBounds(srcCell)) {
            return;
        }
        if ((FLOODFILL_READ_VOXEL(srcCell) & FLAG_EMITTER) == 0u) {
            return;
        }
    }

    bool better1 = candScore > best1Score + 1e-4;
    bool tieCloser1 =
        abs(candScore - best1Score) <= 1e-4 &&
        dot(candOffset, candOffset) < dot(best1Offset, best1Offset);
    if (better1 || tieCloser1) {
        best2Offset = best1Offset;
        best2Score = best1Score;
        best1Offset = candOffset;
        best1Score = candScore;
    } else {
        best2Offset = candOffset;
        best2Score = candScore;
    }
}

void floodfillWriteCell(ivec3 coord, ivec3 shift) {
    uint curVoxel = FLOODFILL_READ_VOXEL(coord);
    if ((curVoxel & FLAG_OPAQUE) != 0u) {
        imageStore(FLOODFILL_DST, coord, vec4(0.0));
        return;
    }

    uint matId = unpackMatId(curVoxel);

    ivec3 prevSelf = coord + shift;
    vec3 selfLight = isInsideVoxelBounds(prevSelf)
        ? FLOODFILL_READ_LIGHT(prevSelf)
        : vec3(0.0);

    const ivec3 offsets[6] = ivec3[6](
        ivec3( 1,  0,  0),
        ivec3(-1,  0,  0),
        ivec3( 0,  1,  0),
        ivec3( 0, -1,  0),
        ivec3( 0,  0,  1),
        ivec3( 0,  0, -1)
    );

    vec3 sumLight = vec3(0.0);
    vec3 maxLight = vec3(0.0);
    float validCount = 0.0;

    vec3 emitLight = vec3(0.0);
    vec3 best1Offset = vec3(0.0);
    float best1Score = 0.0;
    vec3 best2Offset = vec3(0.0);
    float best2Score = 0.0;
    bool isEmitter = (curVoxel & FLAG_EMITTER) != 0u;
    if (isEmitter) {
        float fLvl = clamp(float(unpackEmitLvl(curVoxel)) / 15.0, 0.0, 1.0);
        float vanillaCurve = fLvl / (4.0 - 3.0 * fLvl);
        float strength = pow(vanillaCurve, 0.70);
        emitLight = getVoxelEmitterColor(matId) * strength * VOXEL_EMIT_BOOST;
        considerTrackedLight(
            coord,
            vec3(0.0),
            max(emitLight.r, max(emitLight.g, emitLight.b)),
            true,
            best1Offset, best1Score,
            best2Offset, best2Score
        );
    }

    float mediumFactor = ((curVoxel & FLAG_POROUS) != 0u) ? 0.98 : 1.0;

    for (int i = 0; i < 6; i++) {
        ivec3 nCoord = coord + offsets[i];
        if (!isInsideVoxelBounds(nCoord)) {
            continue;
        }
        uint nVoxel = FLOODFILL_READ_VOXEL(nCoord);
        if ((nVoxel & FLAG_OPAQUE) != 0u) {
            continue;
        }

        ivec3 prevN = nCoord + shift;
        vec3 nLight = vec3(0.0);
        if (isInsideVoxelBounds(prevN)) {
            nLight = FLOODFILL_READ_LIGHT(prevN);
        }
        sumLight += nLight;
        maxLight = max(maxLight, nLight);
        validCount += 1.0;

        if (max(nLight.r, max(nLight.g, nLight.b)) > 0.0004) {
            vec4 d1 = FLOODFILL_READ_DIR(prevN);
            float decayed = VOXEL_LIGHT_DECAY * mediumFactor;
            if (d1.w > 0.0008) {
                considerTrackedLight(
                    coord,
                    d1.xyz + vec3(offsets[i]),
                    d1.w * decayed,
                    false,
                    best1Offset, best1Score,
                    best2Offset, best2Score
                );
                vec4 d2 = FLOODFILL_READ_DIR2(prevN);
                if (d2.w > 0.0008) {
                    considerTrackedLight(
                        coord,
                        d2.xyz + vec3(offsets[i]),
                        d2.w * decayed,
                        false,
                        best1Offset, best1Score,
                        best2Offset, best2Score
                    );
                }
            }
        }
    }

    float maxNPeak = max(maxLight.r, max(maxLight.g, maxLight.b));
    float curPeak = max(selfLight.r, max(selfLight.g, selfLight.b));
    if (!isEmitter && curPeak < 0.00012 && maxNPeak < 0.00015) {
        imageStore(FLOODFILL_DST, coord, vec4(0.0));
#ifdef FLOODFILL_FINAL_PASS
        imageStore(FLOODFILL_DIR_DST, coord, vec4(0.0));
#endif
        return;
    }

    vec3 avgLight = sumLight / max(validCount, 1.0);
    vec3 incoming = mix(avgLight, maxLight, 0.35);
    vec3 propagated = incoming * VOXEL_LIGHT_DECAY;
    float propPeak = max(propagated.r, max(propagated.g, propagated.b));
    if (propPeak < 0.00015) {
        propagated = vec3(0.0);
    }
    if ((curVoxel & FLAG_POROUS) != 0u) {
        propagated *= getPorousTransmittance(matId);
    }
    float blendRate = (propPeak >= curPeak) ? 0.95 : 0.85;
    vec3 nextLight = mix(selfLight, propagated, blendRate);
    float nextPeak = max(nextLight.r, max(nextLight.g, nextLight.b));
    if (nextPeak < 0.00012) {
        nextLight = vec3(0.0);
        nextPeak = 0.0;
    }
    if (isEmitter) {
        nextLight = max(nextLight, emitLight);
        nextPeak = max(nextLight.r, max(nextLight.g, nextLight.b));
    }

    imageStore(FLOODFILL_DST, coord, vec4(nextLight, 1.0));
#ifdef FLOODFILL_FINAL_PASS
    imageStore(FLOODFILL_DIR_DST, coord, vec4(best1Offset, best1Score));
    if (best1Score > 0.0008) {
        imageStore(FLOODFILL_DIR2_DST, coord, vec4(best2Offset, best2Score));
    }
#else
    if (nextPeak >= 0.00012) {
        imageStore(FLOODFILL_DIR_DST, coord, vec4(best1Offset, best1Score));
        imageStore(FLOODFILL_DIR2_DST, coord, vec4(best2Offset, best2Score));
    }
#endif
}

#endif
