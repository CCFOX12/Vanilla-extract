out vec2 vTexcoord;

void main() {
    gl_Position = ftransform();
    vTexcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
}
