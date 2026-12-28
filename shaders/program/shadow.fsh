#include "/lib/common/common.glsl"

uniform sampler2D gtexture;

in vec2 vTexcoord;
in vec4 vColor;

void main() {
    float alpha = texture(gtexture, vTexcoord).a * vColor.a;
    if (alpha < 0.1) {
        discard;
    }
}
