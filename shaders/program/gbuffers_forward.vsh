#include "/lib/common/common.glsl"
#include "/lib/post/aa_jitter.glsl"

out vec2 vTexcoord;
out vec4 vColor;

#ifdef USE_LIGHTMAP
out vec2 vLmcoord;
#endif

#ifdef USE_FOG
out vec3 vViewPos;
#endif

#if defined(USE_FOG) || defined(USE_VOXEL_LIGHT)
#ifndef UNIFORM_GBUFFER_MODELVIEW_INVERSE
#define UNIFORM_GBUFFER_MODELVIEW_INVERSE
uniform mat4 gbufferModelViewInverse;
#endif
out vec3 vPlayerPos;
#endif

#ifdef USE_VOXEL_LIGHT
in vec4 at_tangent;
out vec3 vGeoNormal;
out vec4 vTangent;
#if defined(IS_TERRAIN) || defined(IS_WATER)
in vec4 mc_Entity;
out float vBlockId;
#endif
#ifdef IS_TERRAIN
in vec4 at_midBlock;
in vec2 mc_midTexCoord;
out float vEmission;
out vec2 vMidTexcoord;
out vec2 vSpriteHalf;
#endif
#endif

void main() {
    gl_Position = ftransform();
    vTexcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    vColor = gl_Color;

    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;

#ifdef USE_LIGHTMAP
    vLmcoord = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
#endif

#ifdef USE_FOG
    vViewPos = viewPos.xyz;
#endif

#if defined(USE_FOG) || defined(USE_VOXEL_LIGHT)
    vPlayerPos = (gbufferModelViewInverse * viewPos).xyz;
#endif

#ifdef USE_VOXEL_LIGHT
    vGeoNormal = safeNormalize(mat3(gbufferModelViewInverse) * safeNormalize(gl_NormalMatrix * gl_Normal));
    vec3 rawTan = mat3(gbufferModelViewInverse) * (gl_NormalMatrix * at_tangent.xyz);
    vec3 orthoTan = rawTan - vGeoNormal * dot(rawTan, vGeoNormal);
    float tanLen2 = dot(orthoTan, orthoTan);
    vTangent = (tanLen2 > 1.0e-8)
        ? vec4(orthoTan * inversesqrt(tanLen2), (at_tangent.w < 0.0) ? -1.0 : 1.0)
        : vec4(0.0, 0.0, 0.0, 1.0);
#if defined(IS_TERRAIN) || defined(IS_WATER)
    vBlockId = mc_Entity.x;
#endif
#ifdef IS_TERRAIN
    vEmission = clamp(at_midBlock.w / 15.0, 0.0, 1.0);
    vMidTexcoord = mc_midTexCoord;
    vSpriteHalf = abs(vTexcoord - mc_midTexCoord);
#endif
#endif

#ifndef IS_HAND
    applyTaaJitter(gl_Position);
#endif
}
