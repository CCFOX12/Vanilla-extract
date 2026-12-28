#ifndef LIB_POST_SCREEN_SPACE
#define LIB_POST_SCREEN_SPACE

#include "/lib/common/settings.glsl"

#ifndef UNIFORM_FRAME_COUNTER
#define UNIFORM_FRAME_COUNTER
uniform int frameCounter;
#endif

vec3 ssSafeNormalize(vec3 v) {
    float len2 = dot(v, v);
    return (len2 > 1.0e-8) ? (v * inversesqrt(len2)) : vec3(0.0, 0.0, -1.0);
}

float linearViewZ(float depth, mat4 projInvMat) {
    float ndcZ = depth * 2.0 - 1.0;
    float vz = projInvMat[2].z * ndcZ + projInvMat[3].z;
    float vw = projInvMat[2].w * ndcZ + projInvMat[3].w;
    return -(vz / max(vw, 1.0e-5));
}

float computeScreenSpaceContactShadow(
    vec3 viewPos,
    vec3 lightDirView,
    mat4 projMat,
    mat4 projInvMat,
    sampler2D depthTex,
    vec2 invRes,
    float dist,
    vec2 jitterUV,
    float geoNdotL
) {
#if SSCS_ENABLED == 0
    return 1.0;
#else
    if (dist > 38.0) {
        return 1.0;
    }
    float grazingFade = smoothstep(0.05, 0.25, geoNdotL);
    if (grazingFade <= 0.001) {
        return 1.0;
    }
    vec3 L = ssSafeNormalize(lightDirView);
    float marchLen = mix(0.55, 1.10, clamp(dist / 38.0, 0.0, 1.0));
    float phase = fract(52.9829189 * fract(dot(floor(gl_FragCoord.xy), vec2(0.06711056, 0.00583715))));
    float thickness = 0.28 + dist * 0.012;
    float distFade = 1.0 - smoothstep(28.0, 38.0, dist);
    vec4 clipStart = projMat * vec4(viewPos, 1.0);
    if (clipStart.w <= 1.0e-4 || viewPos.z >= 0.0) {
        return 1.0;
    }
    vec2 uv0 = (clipStart.xy / clipStart.w) * 0.5 + 0.5;
    if (uv0.x <= 0.0 || uv0.x >= 1.0 || uv0.y <= 0.0 || uv0.y >= 1.0) {
        return 1.0;
    }
    vec4 clipDir = projMat * vec4(L, 0.0);
    float edgeFade = smoothstep(0.0, 0.06, min(min(uv0.x, uv0.y), min(1.0 - uv0.x, 1.0 - uv0.y)));
    int steps = (frameCounter >= -1) ? 8 : 8;
    float occ = 0.0;
    for (int i = 1; i <= steps; i++) {
        float t = 0.06 + (float(i) - 0.5 * phase) / 8.0 * marchLen;
        vec4 clip = clipStart + clipDir * t;
        float rayZ = -(viewPos.z + L.z * t);
        if (clip.w <= 1.0e-4 || rayZ <= 0.0) {
            continue;
        }
        vec2 uv = (clip.xy / clip.w) * 0.5 + 0.5;
        if (uv.x <= 0.0 || uv.x >= 1.0 || uv.y <= 0.0 || uv.y >= 1.0) {
            continue;
        }
        float sampleZ = linearViewZ(texture(depthTex, uv + jitterUV).r, projInvMat);
        float deltaZ = rayZ - sampleZ;
        if (deltaZ > 0.025 + t * 0.03 && deltaZ < thickness) {
            occ = 1.0;
            break;
        }
    }
    return mix(1.0, 0.0, float(SSCS_STRENGTH) * occ * distFade * edgeFade * grazingFade);
#endif
}

#endif
