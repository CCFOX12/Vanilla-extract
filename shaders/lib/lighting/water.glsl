#ifndef LIB_LIGHTING_WATER
#define LIB_LIGHTING_WATER

vec3 calcUnderwaterCaustics(vec3 worldPos, vec3 geoNormal, vec3 shadowLightDir, float time) {
    float upMask = smoothstep(-0.1, 0.45, geoNormal.y);
    if (upMask <= 0.001) {
        return vec3(0.0);
    }

    float ly = max(shadowLightDir.y, 0.35);
    vec2 uv = worldPos.xz - shadowLightDir.xz * (worldPos.y / ly);
    float res = 16.0;
    uv = floor(uv * res) / res;

    float a = abs(sin(uv.x * 3.15 + time * 1.05) * cos(uv.y * 2.75 - time * 0.88));
    float b = abs(sin((uv.x + uv.y) * 2.35 - time * 0.72) * cos((uv.x - uv.y) * 2.05 + time * 0.81));
    float ridge = pow(a, 3.5) * 0.62 + pow(b, 3.5) * 0.52;
    vec3 cool = vec3(0.70, 0.95, 1.08) * ridge;
    vec3 warm = vec3(1.05, 0.90, 0.68) * ridge * ridge * 0.22;
    return (cool + warm) * upMask;
}

#endif
