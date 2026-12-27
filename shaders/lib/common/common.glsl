#ifndef LIB_COMMON_COMMON
#define LIB_COMMON_COMMON

#include "/lib/common/settings.glsl"
#include "/lib/common/buffers.glsl"

vec3 safeNormalize(vec3 v) {
    float len2 = dot(v, v);
    return (len2 > 1e-8) ? (v * inversesqrt(len2)) : vec3(0.0, 1.0, 0.0);
}

#endif
