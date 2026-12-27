#include "/lib/common/common.glsl"

uniform sampler2D gtexture;

in vec2 vTexcoord;
in vec4 vColor;

layout(location = 0) out vec4 fragColor;

void main() {
    vec4 color = texture(gtexture, vTexcoord) * vColor;
    if (color.a < 0.1) {
        discard;
    }
    fragColor = color;
}
