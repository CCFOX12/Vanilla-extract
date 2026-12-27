#include "/lib/common/common.glsl"
#include "/lib/post/antialiasing.glsl"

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

uniform sampler2D colortex0;
uniform sampler2D colortex1;
uniform sampler2D colortex2;
uniform sampler2D depthtex0;

in vec2 vTexcoord;

/* RENDERTARGETS: 0,2 */
layout(location = 0) out vec4 fragColor;
layout(location = 1) out vec4 fragHistory;

void main() {
    vec3 outColor;
#if AA_MODE >= 2 && DEBUG_VIEW == 0
    outColor = applyTAA(colortex0, colortex2, colortex1, depthtex0, vTexcoord);
#else
    outColor = texture(colortex0, vTexcoord).rgb;
#endif
    fragColor = vec4(outColor, 1.0);
    fragHistory = vec4(outColor, 1.0);
}
