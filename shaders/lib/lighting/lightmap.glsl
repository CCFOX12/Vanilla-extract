#ifndef LIB_LIGHTING_LIGHTMAP
#define LIB_LIGHTING_LIGHTMAP

uniform sampler2D lightmap;

vec4 sampleLightmap(vec2 lmcoord) {
    return texture(lightmap, lmcoord);
}

#endif
