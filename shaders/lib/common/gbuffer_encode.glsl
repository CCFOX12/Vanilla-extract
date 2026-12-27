#ifndef LIB_COMMON_GBUFFER_ENCODE
#define LIB_COMMON_GBUFFER_ENCODE

const float MAT_SKIP_DEFERRED = 0.0;
const float MAT_TERRAIN       = 0.25;
const float MAT_FOLIAGE       = 0.35;
const float MAT_POROUS        = 0.45;
const float MAT_ENTITY        = 0.60;
const float MAT_VOXY_OPAQUE   = 0.75;
const float MAT_VOXY_FOLIAGE  = 0.85;

vec2 encodeOctNormal(vec3 n) {
    float len2 = dot(n, n);
    n = (len2 > 1.0e-8) ? (n * inversesqrt(len2)) : vec3(0.0, 1.0, 0.0);
    float sumAbs = max(abs(n.x) + abs(n.y) + abs(n.z), 1.0e-6);
    n /= sumAbs;
    vec2 e = n.xy;
    if (n.z < 0.0) {
        vec2 sgn = mix(vec2(-1.0), vec2(1.0), greaterThanEqual(e, vec2(0.0)));
        e = (vec2(1.0) - abs(e.yx)) * sgn;
    }
    return clamp(e * 0.5 + 0.5, vec2(0.0), vec2(1.0));
}

vec3 decodeOctNormal(vec2 e) {
    e = clamp(e, vec2(0.0), vec2(1.0)) * 2.0 - 1.0;
    vec3 n = vec3(e.xy, 1.0 - abs(e.x) - abs(e.y));
    float t = max(-n.z, 0.0);
    n.x += (n.x >= 0.0) ? -t : t;
    n.y += (n.y >= 0.0) ? -t : t;
    float len2 = dot(n, n);
    return (len2 > 1.0e-8) ? (n * inversesqrt(len2)) : vec3(0.0, 1.0, 0.0);
}

#endif
