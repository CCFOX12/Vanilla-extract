layout(location = 0) out vec4 fragTrans;

#define VOXY_TRANSLUCENT
#include "/lib/voxy/voxy_emit.glsl"

void voxy_emitFragment(VoxyFragmentParameters parameters) {
    voxyShadeTranslucent(parameters);
}
