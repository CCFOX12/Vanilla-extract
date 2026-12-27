#ifndef LIB_POST_ANTIALIASING
#define LIB_POST_ANTIALIASING

#include "/lib/common/common.glsl"
#include "/lib/common/gbuffer_encode.glsl"
#include "/lib/post/aa_jitter.glsl"

#ifndef UNIFORM_GBUFFER_MODELVIEW_INVERSE
#define UNIFORM_GBUFFER_MODELVIEW_INVERSE
uniform mat4 gbufferModelViewInverse;
#endif
#ifndef UNIFORM_GBUFFER_MODELVIEW
#define UNIFORM_GBUFFER_MODELVIEW
uniform mat4 gbufferModelView;
#endif
#ifndef UNIFORM_GBUFFER_PROJECTION
#define UNIFORM_GBUFFER_PROJECTION
uniform mat4 gbufferProjection;
#endif
#ifndef UNIFORM_GBUFFER_PROJECTION_INVERSE
#define UNIFORM_GBUFFER_PROJECTION_INVERSE
uniform mat4 gbufferProjectionInverse;
#endif
#ifndef UNIFORM_CAMERA_POSITION
#define UNIFORM_CAMERA_POSITION
uniform vec3 cameraPosition;
#endif

uniform mat4 gbufferPreviousProjection;
uniform mat4 gbufferPreviousModelView;
uniform vec3 previousCameraPosition;

#ifdef VOXY
#ifndef UNIFORM_VOXY_TAA
#define UNIFORM_VOXY_TAA
uniform sampler2D vxDepthTexOpaque;
uniform sampler2D vxDepthTexTrans;
uniform mat4 vxProjInv;
uniform mat4 vxModelViewInv;
uniform mat4 vxModelViewPrev;
uniform mat4 vxProjPrev;
#endif
#endif

vec3 rgbToYCoCg(vec3 rgb) {
    return vec3(
        dot(rgb, vec3( 0.25, 0.50,  0.25)),
        dot(rgb, vec3( 0.50, 0.00, -0.50)),
        dot(rgb, vec3(-0.25, 0.50, -0.25))
    );
}

vec3 yCoCgToRgb(vec3 ycocg) {
    float tmp = ycocg.x - ycocg.z;
    return vec3(tmp + ycocg.y, ycocg.x + ycocg.z, tmp - ycocg.y);
}

vec3 sampleHistoryCatmullRom(sampler2D tex, vec2 uv, vec2 texSize) {
    vec2 samplePos = uv * texSize;
    vec2 texPos1 = floor(samplePos - 0.5) + 0.5;
    vec2 f = samplePos - texPos1;
    vec2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f));
    vec2 w1 = 1.0 + f * f * (-2.5 + 1.5 * f);
    vec2 w2 = f * (0.5 + f * (2.0 - 1.5 * f));
    vec2 w3 = f * f * (-0.5 + 0.5 * f);
    vec2 w12 = w1 + w2;
    vec2 offset12 = w2 / max(w12, vec2(1.0e-5));

    vec2 invSize = 1.0 / texSize;
    vec2 texPos0 = (texPos1 - 1.0) * invSize;
    vec2 texPos3 = (texPos1 + 2.0) * invSize;
    vec2 texPos12 = (texPos1 + offset12) * invSize;

    vec3 result = vec3(0.0);
    result += texture(tex, vec2(texPos12.x, texPos0.y)).rgb * (w12.x * w0.y);
    result += texture(tex, vec2(texPos0.x, texPos12.y)).rgb * (w0.x * w12.y);
    result += texture(tex, vec2(texPos12.x, texPos12.y)).rgb * (w12.x * w12.y);
    result += texture(tex, vec2(texPos3.x, texPos12.y)).rgb * (w3.x * w12.y);
    result += texture(tex, vec2(texPos12.x, texPos3.y)).rgb * (w12.x * w3.y);

    ivec2 p0 = ivec2(floor(samplePos - 0.5));
    vec3 c00 = texelFetch(tex, p0, 0).rgb;
    vec3 c10 = texelFetch(tex, p0 + ivec2(1, 0), 0).rgb;
    vec3 c01 = texelFetch(tex, p0 + ivec2(0, 1), 0).rgb;
    vec3 c11 = texelFetch(tex, p0 + ivec2(1, 1), 0).rgb;
    vec3 nMin = min(min(c00, c10), min(c01, c11));
    vec3 nMax = max(max(c00, c10), max(c01, c11));
    return clamp(result, nMin, nMax);
}

bool isCameraFullyStill() {
    vec3 camDelta = cameraPosition - previousCameraPosition;
    if (dot(camDelta, camDelta) >= 1.0e-8) {
        return false;
    }
    vec4 test = vec4(1.0, 2.0, 3.0, 1.0);
    vec4 dView = gbufferPreviousModelView * test - gbufferModelView * test;
    vec4 dProj = gbufferPreviousProjection * test - gbufferProjection * test;
    return dot(dView, dView) < 1.0e-6 && dot(dProj, dProj) < 1.0e-6;
}

vec2 computePreviousUV(sampler2D depthTex, vec2 uv, out float closestDepth, out bool isSky) {
    vec2 texSize = max(vec2(viewWidth, viewHeight), vec2(1.0));
    vec2 invRes = 1.0 / texSize;

    if (isCameraFullyStill()) {
        closestDepth = texture(depthTex, uv).r;
        isSky = (closestDepth >= 0.99999);
#ifdef VOXY
        if (isSky) {
            float vxD = min(texture(vxDepthTexOpaque, uv).r, texture(vxDepthTexTrans, uv).r);
            if (vxD < 0.99999) {
                isSky = false;
                closestDepth = vxD;
            }
        }
#endif
        return uv;
    }

    closestDepth = 1.0;
    vec2 bestUV = uv;

    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            vec2 sampleUV = uv + vec2(float(x), float(y)) * invRes;
            float d = texture(depthTex, sampleUV).r;
            if (d < closestDepth) {
                closestDepth = d;
                bestUV = sampleUV;
            }
        }
    }

    isSky = (closestDepth >= 0.99999);

#ifdef VOXY
    if (isSky) {
        float closestVxDepth = 1.0;
        vec2 bestVxUV = uv;
        for (int y = -1; y <= 1; y++) {
            for (int x = -1; x <= 1; x++) {
                vec2 sUV = uv + vec2(float(x), float(y)) * invRes;
                float d = min(texture(vxDepthTexOpaque, sUV).r, texture(vxDepthTexTrans, sUV).r);
                if (d < closestVxDepth) {
                    closestVxDepth = d;
                    bestVxUV = sUV;
                }
            }
        }
        if (closestVxDepth < 0.99999) {
            isSky = false;
            closestDepth = closestVxDepth;
            vec2 jitterUV = getTaaJitterOffset(frameCounter) * 0.5;
            vec2 bestVxTrueUV = bestVxUV - jitterUV;
            vec4 clipPos = vec4(bestVxTrueUV * 2.0 - 1.0, closestVxDepth * 2.0 - 1.0, 1.0);
            vec4 viewPos = vxProjInv * clipPos;
            viewPos /= max(viewPos.w, 1.0e-5);
            vec3 playerPos = (vxModelViewInv * viewPos).xyz;
            vec3 prevPlayerPos = playerPos + (cameraPosition - previousCameraPosition);
            vec4 prevView = vxModelViewPrev * vec4(prevPlayerPos, 1.0);
            vec4 prevClip = vxProjPrev * prevView;
            vec2 prevBestVxTrueUV = (prevClip.xy / max(prevClip.w, 1.0e-5)) * 0.5 + 0.5;
            vec2 velocity = bestVxTrueUV - prevBestVxTrueUV;
            return uv - velocity;
        }
    }
#endif

    vec2 jitterUV = getTaaJitterOffset(frameCounter) * 0.5;
    vec2 bestTrueUV = bestUV - jitterUV;

    vec4 clipPos = vec4(bestTrueUV * 2.0 - 1.0, closestDepth * 2.0 - 1.0, 1.0);
    vec4 viewPos = gbufferProjectionInverse * clipPos;
    viewPos /= max(viewPos.w, 1.0e-5);
    vec3 playerPos = (gbufferModelViewInverse * viewPos).xyz;

    vec3 prevPlayerPos = isSky ? playerPos : (playerPos + (cameraPosition - previousCameraPosition));
    vec4 prevView = isSky
        ? vec4(mat3(gbufferPreviousModelView) * prevPlayerPos, 1.0)
        : (gbufferPreviousModelView * vec4(prevPlayerPos, 1.0));
    vec4 prevClip = gbufferPreviousProjection * prevView;
    vec2 prevBestTrueUV = (prevClip.xy / max(prevClip.w, 1.0e-5)) * 0.5 + 0.5;

    vec2 velocity = bestTrueUV - prevBestTrueUV;
    return uv - velocity;
}

vec3 applyTAA(sampler2D currTex, sampler2D histTex, sampler2D maskTex, sampler2D depthTex, vec2 uv) {
    vec3 curr = max(texture(currTex, uv).rgb, vec3(0.0));
    float mask = texture(maskTex, uv).b;
    if (mask > 0.75) {
        return curr;
    }

    float closestDepth;
    bool isSky;
    vec2 prevUV = computePreviousUV(depthTex, uv, closestDepth, isSky);
    if (prevUV.x < 0.001 || prevUV.x > 0.999 || prevUV.y < 0.001 || prevUV.y > 0.999) {
        return curr;
    }

    vec2 texSize = max(vec2(viewWidth, viewHeight), vec2(1.0));
    vec2 invRes = 1.0 / texSize;
    vec3 m1 = vec3(0.0);
    vec3 m2 = vec3(0.0);
    vec3 minC = vec3(64.0);
    vec3 maxC = vec3(-64.0);

    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            vec3 s = rgbToYCoCg(max(texture(currTex, uv + vec2(float(x), float(y)) * invRes).rgb, vec3(0.0)));
            m1 += s;
            m2 += s * s;
            minC = min(minC, s);
            maxC = max(maxC, s);
        }
    }
    m1 /= 9.0;
    m2 /= 9.0;
    vec3 sigma = sqrt(max(m2 - m1 * m1, vec3(0.0)));

    float speedPx = length((uv - prevUV) * texSize);
    vec3 histRgbRaw;
    if (speedPx < 0.015) {
        histRgbRaw = texelFetch(histTex, ivec2(gl_FragCoord.xy), 0).rgb;
    } else {
        histRgbRaw = sampleHistoryCatmullRom(histTex, prevUV, texSize);
    }
    vec3 hist = rgbToYCoCg(max(histRgbRaw, vec3(0.0)));

    float motionFactor = smoothstep(0.12, 2.2, speedPx);
    float gamma;
    if (mask > 0.25) {
        gamma = 0.65;
    } else if (isSky) {
        gamma = 1.10;
    } else if (speedPx >= 0.015) {
        gamma = mix(0.80, 0.48, motionFactor);
    } else {
        gamma = mix(0.92, 0.58, motionFactor);
    }
    vec3 aabbMin = max(minC, m1 - gamma * sigma);
    vec3 aabbMax = min(maxC, m1 + gamma * sigma);
    vec3 histClipped = clamp(hist, aabbMin, aabbMax);
    float clipDist = length(hist - histClipped);

    vec3 histRgb = max(yCoCgToRgb(histClipped), vec3(0.0));
    float baseWeight = (mask > 0.25) ? max(float(TAA_BLEND_MIN), 0.30) : max(float(TAA_BLEND_MIN), 0.14);
    float blendHi = (speedPx >= 0.015) ? 0.72 : 0.52;
    float blendMax = (speedPx >= 0.015) ? 0.72 : 0.60;
    float blend = clamp(mix(baseWeight, blendHi, motionFactor), baseWeight, blendMax);
    if (clipDist > 0.08) {
        blend = max(blend, 0.65);
    }
    vec3 outCol = mix(histRgb, curr, blend);
    if (any(notEqual(outCol, outCol))) {
        outCol = curr;
    }
    return max(outCol, vec3(0.0));
}

vec3 applyFXAA(sampler2D tex, vec2 uv, vec2 invRes) {
    const vec3 lumaWts = vec3(0.299, 0.587, 0.114);
    vec3 rgbM = texture(tex, uv).rgb;
    float lumaM = dot(rgbM, lumaWts);
    float lumaN = dot(texture(tex, uv + vec2(0.0, -invRes.y)).rgb, lumaWts);
    float lumaS = dot(texture(tex, uv + vec2(0.0,  invRes.y)).rgb, lumaWts);
    float lumaE = dot(texture(tex, uv + vec2( invRes.x, 0.0)).rgb, lumaWts);
    float lumaWest = dot(texture(tex, uv + vec2(-invRes.x, 0.0)).rgb, lumaWts);

    float lumaMin = min(lumaM, min(min(lumaN, lumaWest), min(lumaS, lumaE)));
    float lumaMax = max(lumaM, max(max(lumaN, lumaWest), max(lumaS, lumaE)));
    float lumaRange = lumaMax - lumaMin;
    if (lumaRange < max(0.0312, lumaMax * 0.125)) {
        return rgbM;
    }

    float lumaNW = dot(texture(tex, uv + vec2(-invRes.x, -invRes.y)).rgb, lumaWts);
    float lumaNE = dot(texture(tex, uv + vec2( invRes.x, -invRes.y)).rgb, lumaWts);
    float lumaSW = dot(texture(tex, uv + vec2(-invRes.x,  invRes.y)).rgb, lumaWts);
    float lumaSE = dot(texture(tex, uv + vec2( invRes.x,  invRes.y)).rgb, lumaWts);

    float lumaNS = lumaN + lumaS;
    float lumaWE = lumaE + lumaWest;
    float edgeHorz =
        abs(-2.0 * lumaWest + lumaNW + lumaSW) +
        abs(-2.0 * lumaM + lumaNS) * 2.0 +
        abs(-2.0 * lumaE + lumaNE + lumaSE);
    float edgeVert =
        abs(-2.0 * lumaN + lumaNW + lumaNE) +
        abs(-2.0 * lumaM + lumaWE) * 2.0 +
        abs(-2.0 * lumaS + lumaSW + lumaSE);
    bool horzSpan = edgeHorz >= edgeVert;

    float luma1 = horzSpan ? lumaN : lumaWest;
    float luma2 = horzSpan ? lumaS : lumaE;
    vec2 off = horzSpan ? vec2(0.0, invRes.y) : vec2(invRes.x, 0.0);
    float gradient1 = luma1 - lumaM;
    float gradient2 = luma2 - lumaM;
    bool pairN = abs(gradient1) >= abs(gradient2);
    if (!pairN) {
        off = -off;
    }
    float lumaEnd = pairN ? luma1 : luma2;
    float gradientScaled = max(abs(gradient1), abs(gradient2)) * 0.25;
    float lumaLocalAvg = 0.5 * (lumaM + lumaEnd);

    vec2 posN = uv - off * 0.5;
    vec2 posP = uv - off * 0.5;
    vec2 stepDir = horzSpan ? vec2(invRes.x, 0.0) : vec2(0.0, invRes.y);
    bool doneN = false;
    bool doneP = false;
    float lumaEndN = 0.0;
    float lumaEndP = 0.0;

    for (int i = 0; i < 8; i++) {
        if (!doneN) {
            posN -= stepDir;
            lumaEndN = dot(texture(tex, posN).rgb, lumaWts) - lumaLocalAvg;
            doneN = abs(lumaEndN) >= gradientScaled;
        }
        if (!doneP) {
            posP += stepDir;
            lumaEndP = dot(texture(tex, posP).rgb, lumaWts) - lumaLocalAvg;
            doneP = abs(lumaEndP) >= gradientScaled;
        }
        if (doneN && doneP) {
            break;
        }
    }

    float distN = horzSpan ? (uv.x - posN.x) : (uv.y - posN.y);
    float distP = horzSpan ? (posP.x - uv.x) : (posP.y - uv.y);
    bool dstNSmaller = distN < distP;
    float dist = min(distN, distP);
    float spanLen = distN + distP;
    float pixelOffset = -dist / max(spanLen, 1.0e-5) + 0.5;
    bool lumaMLess = lumaM < lumaLocalAvg;
    bool goodSpan = ((dstNSmaller ? lumaEndN : lumaEndP) < 0.0) != lumaMLess;

    float lumaCorners = lumaNW + lumaNE + lumaSW + lumaSE;
    float subpix = abs((lumaNS + lumaWE) * (1.0 / 12.0) + lumaCorners * (1.0 / 12.0) - lumaM * 0.5);
    subpix = clamp(subpix / max(lumaRange, 1.0e-5), 0.0, 1.0);
    subpix = (-2.0 * subpix + 3.0) * subpix * subpix;
    subpix = subpix * subpix * 0.75;

    float offset = goodSpan ? max(pixelOffset, subpix) : subpix;
    return texture(tex, uv + off * offset).rgb;
}

float sampleFxaaSceneDepth(sampler2D depthTex, vec2 uv) {
    float d = texture(depthTex, uv).r;
#ifdef VOXY
    if (d >= 0.9999) {
        d = texture(vxDepthTexOpaque, uv).r;
    }
#endif
    return d;
}

vec3 applyFXAAGeoEdge(sampler2D tex, sampler2D maskTex, sampler2D gbuf1, sampler2D gbuf3, sampler2D depthTex, vec2 uv, vec2 invRes) {
    vec3 origCol = texture(tex, uv).rgb;
    if (texture(maskTex, uv).b > 0.75) {
        return origCol;
    }

    float dC = sampleFxaaSceneDepth(depthTex, uv);
    float dN = sampleFxaaSceneDepth(depthTex, uv + vec2(0.0, -invRes.y));
    float dS = sampleFxaaSceneDepth(depthTex, uv + vec2(0.0,  invRes.y));
    float dE = sampleFxaaSceneDepth(depthTex, uv + vec2( invRes.x, 0.0));
    float dW = sampleFxaaSceneDepth(depthTex, uv + vec2(-invRes.x, 0.0));
    float depthDiff = max(max(abs(dC - dN), abs(dC - dS)), max(abs(dC - dE), abs(dC - dW)));
    float relDepthDiff = depthDiff / max(1.0 - dC, 1.0e-4);

    float matTag = texture(gbuf1, uv).a;
    float normalDiff = 0.0;
    if (matTag >= 0.10 && matTag <= 0.95) {
        vec3 nC = decodeOctNormal(texture(gbuf3, uv).rg);
        vec3 nN = decodeOctNormal(texture(gbuf3, uv + vec2(0.0, -invRes.y)).rg);
        vec3 nS = decodeOctNormal(texture(gbuf3, uv + vec2(0.0,  invRes.y)).rg);
        vec3 nE = decodeOctNormal(texture(gbuf3, uv + vec2( invRes.x, 0.0)).rg);
        vec3 nW = decodeOctNormal(texture(gbuf3, uv + vec2(-invRes.x, 0.0)).rg);
        float minDot = min(min(dot(nC, nN), dot(nC, nS)), min(dot(nC, nE), dot(nC, nW)));
        normalDiff = 1.0 - clamp(minDot, 0.0, 1.0);
    }

    float geoEdge = clamp(
        smoothstep(0.0025, 0.012, relDepthDiff) + smoothstep(0.08, 0.25, normalDiff),
        0.0,
        1.0
    );
    if (geoEdge <= 0.001) {
        return origCol;
    }
    return mix(origCol, applyFXAA(tex, uv, invRes), geoEdge);
}

vec3 applyCAS(sampler2D tex, sampler2D maskTex, vec2 uv, vec2 invRes, float strength) {
    vec3 c = texture(tex, uv).rgb;
    if (texture(maskTex, uv).b > 0.75) {
        return c;
    }
    vec3 n = texture(tex, uv + vec2(0.0, -invRes.y)).rgb;
    vec3 s = texture(tex, uv + vec2(0.0,  invRes.y)).rgb;
    vec3 e = texture(tex, uv + vec2( invRes.x, 0.0)).rgb;
    vec3 wPx = texture(tex, uv + vec2(-invRes.x, 0.0)).rgb;

    vec3 localMin = min(c, min(min(n, s), min(e, wPx)));
    vec3 localMax = max(c, max(max(n, s), max(e, wPx)));
    vec3 amp = clamp(min(localMin, vec3(1.0) - localMax) / max(localMax, vec3(1.0e-5)), vec3(0.0), vec3(1.0));
    amp = sqrt(amp);
    vec3 w = clamp(-amp * mix(0.0, 0.18, clamp(strength, 0.0, 1.0)), vec3(-0.18), vec3(0.0));
    vec3 sharp = (c + (n + s + e + wPx) * w) / (vec3(1.0) + 4.0 * w);
    return clamp(sharp, localMin, localMax);
}

#endif
