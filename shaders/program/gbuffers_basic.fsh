#include "/lib/common/common.glsl"
#include "/lib/common/fog.glsl"

in vec4 vColor;
in vec3 vViewPos;

/* RENDERTARGETS: 0,1 */
layout(location = 0) out vec4 fragColor;
layout(location = 1) out vec4 fragLight;

void main() {
    vec4 color = vColor;
    color.rgb = applyVanillaFog(color.rgb, vViewPos);
    fragColor = color;
    fragLight = vec4(0.0, 0.0, 0.0, 0.0);
}
