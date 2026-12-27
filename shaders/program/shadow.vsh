#include "/lib/common/common.glsl"
#include "/lib/voxel/voxel.glsl"
#include "/lib/shadow/shadow_common.glsl"

in vec4 mc_Entity;
in vec4 at_midBlock;

uniform mat4 shadowModelViewInverse;
uniform vec3 cameraPosition;
uniform int renderStage;

layout(r32ui) coherent uniform uimage3D voxelImg;

out vec2 vTexcoord;
out vec4 vColor;

void main() {
    vTexcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    vColor = gl_Color;
    gl_Position = ftransform();

    bool isTerrainStage =
        renderStage == MC_RENDER_STAGE_TERRAIN_SOLID ||
        renderStage == MC_RENDER_STAGE_TERRAIN_CUTOUT_MIPPED ||
        renderStage == MC_RENDER_STAGE_TERRAIN_CUTOUT ||
        renderStage == MC_RENDER_STAGE_TERRAIN_TRANSLUCENT;

    if (isTerrainStage && dot(at_midBlock.xyz, at_midBlock.xyz) > 0.0001) {
        vec3 modelCenter = gl_Vertex.xyz + at_midBlock.xyz / 64.0;
        vec3 playerCenter = (shadowModelViewInverse * (gl_ModelViewMatrix * vec4(modelCenter, 1.0))).xyz;
        ivec3 voxelCoord = ivec3(floor(playerCenter + fract(cameraPosition))) + ivec3(VOXEL_HALF);
        if (isInsideVoxelBounds(voxelCoord)) {
            int blockId = int(mc_Entity.x + 0.5);
            uint emitLvl = uint(clamp(round(at_midBlock.w), 0.0, 15.0));
            vec3 absMid = abs(at_midBlock.xyz);
            float minMid = min(absMid.x, min(absMid.y, absMid.z));
            vec3 absNrm = abs(gl_Normal);
            float maxNrm = max(absNrm.x, max(absNrm.y, absNrm.z));
            bool isNonFullGeometry = (minMid < 27.0) || (maxNrm < 0.95);
            uint packedV;

            bool isAlwaysEmitter = (blockId == 113 || blockId == 114 || blockId == 101 || blockId == 125);
            if (blockId >= 100 && blockId <= 126 && (emitLvl > 0u || isAlwaysEmitter)) {
                if (emitLvl == 0u) {
                    emitLvl = (blockId == 113) ? 15u : ((blockId == 125) ? 11u : 10u);
                }
                packedV = packVoxelCell(4u, FLAG_EMITTER, emitLvl, uint(blockId));
            } else if (emitLvl > 0u) {
                packedV = packVoxelCell(4u, FLAG_EMITTER, emitLvl, 63u);
            } else if (blockId == 55) {
                packedV = packVoxelCell(1u, FLAG_OPAQUE, 0u, 55u);
            } else if (blockId == 152) {
                packedV = packVoxelCell(2u, 0u, 0u, 152u);
            } else if (
                blockId == 51 || blockId == 52 || blockId == 53 ||
                blockId == 54 || blockId == 56 || blockId == 57 ||
                (blockId >= 64 && blockId <= 71)
            ) {
                packedV = packVoxelCell(2u, FLAG_POROUS, 0u, uint(blockId));
            } else if (
                blockId == 50 ||
                isNonFullGeometry ||
                renderStage == MC_RENDER_STAGE_TERRAIN_TRANSLUCENT
            ) {
                packedV = packVoxelCell(2u, 0u, 0u, 50u);
            } else {
                packedV = packVoxelCell(1u, FLAG_OPAQUE, 0u, 1u);
            }

            uint existingV = imageLoad(voxelImg, voxelCoord).r;
            if (packedV > existingV) {
                imageAtomicMax(voxelImg, voxelCoord, packedV);
            }
        }
    }

    float distortFactor;
    vec3 ndc = gl_Position.xyz / gl_Position.w;
    gl_Position = vec4(distortShadowClipPos(ndc, distortFactor), 1.0);
}
