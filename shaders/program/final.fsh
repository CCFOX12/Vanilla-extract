#include "/lib/common/common.glsl"
#include "/lib/post/antialiasing.glsl"

uniform sampler2D colortex0;
uniform sampler2D colortex1;
uniform sampler2D colortex3;
uniform sampler2D depthtex0;
uniform sampler2D shadowtex0;

in vec2 vTexcoord;

layout(location = 0) out vec4 fragColor;

void main() {
#if DEBUG_VIEW == 1
    float depth = texture(shadowtex0, vTexcoord).r;
    fragColor = vec4(vec3(depth), 1.0);
#elif DEBUG_VIEW == 2
    fragColor = vec4(texture(colortex1, vTexcoord).rg, 0.0, 1.0);
#elif DEBUG_VIEW != 0
    fragColor = texture(colortex0, vTexcoord);
#else
    vec2 invRes = 1.0 / max(vec2(viewWidth, viewHeight), vec2(1.0));
#if AA_MODE == 1
    fragColor = vec4(applyFXAAGeoEdge(colortex0, colortex1, colortex1, colortex3, depthtex0, vTexcoord, invRes), 1.0);
#elif AA_MODE == 3
    if (TAA_SHARPEN > 0.01) {
        fragColor = vec4(applyCAS(colortex0, colortex1, vTexcoord, invRes, TAA_SHARPEN), 1.0);
    } else {
        fragColor = texture(colortex0, vTexcoord);
    }
#else
    fragColor = texture(colortex0, vTexcoord);
#endif
#endif
}
