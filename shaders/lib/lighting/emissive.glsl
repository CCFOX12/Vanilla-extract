#ifndef LIB_LIGHTING_EMISSIVE
#define LIB_LIGHTING_EMISSIVE

float emLinearStep(float e0, float e1, float x) {
    return clamp((x - e0) / max(e1 - e0, 1.0e-5), 0.0, 1.0);
}

vec3 emRgbToHsl(vec3 c) {
    float maxc = max(c.r, max(c.g, c.b));
    float minc = min(c.r, min(c.g, c.b));
    float l = 0.5 * (maxc + minc);
    float d = maxc - minc;
    float s = 0.0;
    float h = 0.0;
    if (d > 1.0e-6) {
        s = (l > 0.5) ? (d / max(2.0 - maxc - minc, 1.0e-6)) : (d / max(maxc + minc, 1.0e-6));
        if (maxc == c.r) {
            h = (c.g - c.b) / d + (c.g < c.b ? 6.0 : 0.0);
        } else if (maxc == c.g) {
            h = (c.b - c.r) / d + 2.0;
        } else {
            h = (c.r - c.g) / d + 4.0;
        }
        h *= 60.0;
    }
    return vec3(h, s, l);
}

float emIsolateHue(float hDeg, float targetDeg, float widthDeg) {
    float d = abs(mod(hDeg - targetDeg + 180.0, 360.0) - 180.0);
    return clamp(1.0 - d / max(widthDeg, 1.0), 0.0, 1.0);
}

float emPulseHue(float hDeg, float centerDeg, float widthDeg) {
    float d = abs(mod(hDeg - centerDeg + 180.0, 360.0) - 180.0) / max(widthDeg, 1.0);
    if (d >= 1.0) {
        return 0.0;
    }
    return 1.0 - d * d * (3.0 - 2.0 * d);
}

float emSculkOrganicWave(vec3 worldPos, float timeSec) {
    float w1 = sin(worldPos.x * 0.75 + worldPos.z * 0.55 + timeSec * 1.05);
    float w2 = sin(worldPos.y * 0.95 - worldPos.x * 0.45 + worldPos.z * 0.80 - timeSec * 0.78);
    float w3 = sin((worldPos.x + worldPos.y - worldPos.z) * 1.35 + timeSec * 1.45);
    float organic = clamp(0.50 + 0.24 * w1 + 0.16 * w2 + 0.14 * w3, 0.0, 1.0);
    return mix(0.24, 1.00, organic * organic);
}

float computeLocalEmissiveMask(
    int blockId,
    vec3 albedoSrgb,
    vec3 blockLocalPos,
    vec3 worldPos,
    float camDist,
    float timeSec,
    float vEmission
) {
    vec3 hsl = emRgbToHsl(clamp(albedoSrgb, vec3(0.0), vec3(1.0)));
    float r = albedoSrgb.r;
    float g = albedoSrgb.g;
    float b = albedoSrgb.b;
    float redness = max(r - 0.5 * (g + b), 0.0);
    float blueness = max(b - r, 0.0);
    float l = hsl.z;
    float s = hsl.y;
    float h = hsl.x;

    switch (blockId) {
        case 100: {
            float warm = emIsolateHue(h, 35.0, 48.0);
            return 0.92 * emLinearStep(0.36, 0.62, 0.25 * s + 0.62 * l) * (0.25 + 0.75 * warm);
        }
        case 101: {
            return 0.92 * emLinearStep(0.52, 0.82, blueness * 0.75 + l * 0.75) * emLinearStep(0.28, 0.55, s);
        }
        case 102: {
            return 0.78 * emLinearStep(0.26, 0.46, redness);
        }
        case 103: {
            return 0.95 * (0.14 + 0.86 * (l * l * l));
        }
        case 104: {
            float amethystEmit = 0.55 * emIsolateHue(h, 285.0, 55.0) * emLinearStep(0.35, 0.68, l) * emLinearStep(0.25, 0.55, s);
            float v = max(r, max(g, b));
            float mn = min(r, min(g, b));
            float sv = (v - mn) / max(v, 1.0e-5);
            float distFade = mix(1.0, 0.46, smoothstep(6.0, 20.0, camDist));
            float sculkEmit = (sv >= 0.05)
                ? (0.28 * emPulseHue(h, 200.0, 42.0) * smoothstep(0.50, 0.74, v) * distFade * emSculkOrganicWave(worldPos, timeSec))
                : 0.0;
            return max(amethystEmit, sculkEmit);
        }
        case 105:
        case 106:
        case 107: {
            return 0.85 * (0.18 + 0.82 * (l * l * l));
        }
        case 108: {
            float warmBulb = emIsolateHue(h, 38.0, 38.0);
            return 0.92 * emLinearStep(0.52, 0.70, l) * emLinearStep(0.38, 0.65, s) * warmBulb;
        }
        case 109: {
            return 0.88 * emLinearStep(0.72, 0.88, l);
        }
        case 110: {
            return 0.22 * (0.10 + 0.90 * (l * l * l * l));
        }
        case 111: {
            float berryWarm = emIsolateHue(h, 38.0, 38.0);
            return 0.82 * emLinearStep(0.45, 0.65, l) * emLinearStep(0.35, 0.60, s) * berryWarm;
        }
        case 112: {
            float fireWarm = emIsolateHue(h, 35.0, 42.0);
            return 0.92 * emLinearStep(0.48, 0.70, l) * emLinearStep(0.35, 0.65, s) * fireWarm;
        }
        case 113: {
            float lavaWarm = emIsolateHue(h, 28.0, 42.0);
            return 1.00 * (0.20 + 0.80 * emLinearStep(0.32, 0.65, l)) * emLinearStep(0.35, 0.58, s) * lavaWarm;
        }
        case 114: {
            float magWarm = emIsolateHue(h, 30.0, 45.0);
            return 0.90 * emLinearStep(0.34, 0.62, l) * emLinearStep(0.35, 0.60, s) * magWarm;
        }
        case 115: {
            float brewWarm = emIsolateHue(h, 42.0, 40.0);
            return 0.80 * emLinearStep(0.62, 0.80, l) * brewWarm;
        }
        case 116: {
            return 0.90 * emLinearStep(0.58, 0.74, l) * emLinearStep(0.45, 0.70, s);
        }
        case 117: {
            vec3 dCenter = abs(blockLocalPos - vec3(0.5));
            float inCore = 1.0 - step(0.40, max(dCenter.x, max(dCenter.y, dCenter.z)));
            return 0.95 * inCore * emLinearStep(0.25, 0.50, l);
        }
        case 118: {
            float v = max(r, max(g, b));
            float mn = min(r, min(g, b));
            float sv = (v - mn) / max(v, 1.0e-5);
            if (sv < 0.05) {
                return 0.0;
            }
            float distFade = mix(1.0, 0.46, smoothstep(6.0, 20.0, camDist));
            float hueMask = emPulseHue(h, 200.0, 42.0);
            float valMask = smoothstep(0.50, 0.74, v);
            float wave = emSculkOrganicWave(worldPos, timeSec);
            return 0.28 * hueMask * valMask * distFade * wave;
        }
        case 119: {
            return 0.55 * emIsolateHue(h, 130.0, 45.0) * emLinearStep(0.28, 0.52, l) * emLinearStep(0.35, 0.60, s);
        }
        case 120: {
            return 0.82 * emIsolateHue(h, 285.0, 50.0) * emLinearStep(0.24, 0.48, l) * emLinearStep(0.38, 0.65, s);
        }
        case 121: {
            return 0.65 * emLinearStep(0.60, 0.80, l);
        }
        case 122: {
            float eyeWarm = emIsolateHue(h, 30.0, 40.0);
            return 0.65 * emLinearStep(0.48, 0.68, l) * emLinearStep(0.40, 0.65, s) * eyeWarm;
        }
        case 123: {
            return 0.65 * emLinearStep(0.55, 0.85, l) * clamp(blockLocalPos.y * 1.8, 0.25, 1.0);
        }
        case 124: {
            float mintHue = emIsolateHue(h, 148.0, 52.0);
            return 0.90 * emLinearStep(0.60, 0.78, l) * mintHue;
        }
        case 125: {
            return 0.95;
        }
        case 126: {
            float v = max(r, max(g, b));
            return 0.55 * (0.15 + 0.85 * v) * emLinearStep(0.25, 0.55, v);
        }
        default: {
            if (vEmission > 0.05) {
                float vanEmit = clamp(vEmission, 0.0, 1.0) / (4.0 - 3.0 * clamp(vEmission, 0.0, 1.0));
                return pow(vanEmit, 1.65) * emLinearStep(0.35, 0.72, l);
            }
            return 0.0;
        }
    }
}

#endif
