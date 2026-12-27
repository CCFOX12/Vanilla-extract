#include "/lib/common/common.glsl"
#include "/lib/post/aa_jitter.glsl"

out vec4 vColor;
out vec3 vViewPos;

void main() {
    gl_Position = ftransform();
    vColor = gl_Color;
    vViewPos = (gl_ModelViewMatrix * gl_Vertex).xyz;
    applyTaaJitter(gl_Position);
}
