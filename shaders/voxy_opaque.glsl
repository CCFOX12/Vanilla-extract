layout(location = 0) out vec4 fragColor;
layout(location = 1) out vec4 fragLight;
layout(location = 2) out vec4 fragNormal;
layout(location = 3) out vec4 fragExtra;

#include "/lib/voxy/voxy_emit.glsl"

void voxy_emitFragment(VoxyFragmentParameters parameters) {
    voxyWriteGBuffer(parameters);
}
