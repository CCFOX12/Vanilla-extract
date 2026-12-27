#ifndef LIB_VOXEL_VOXEL
#define LIB_VOXEL_VOXEL

const int VOXEL_SIZE = 128;
const int VOXEL_HALF = 64;

const uint FLAG_OPAQUE = 1u << 16u;
const uint FLAG_EMITTER = 1u << 17u;
const uint FLAG_TINTED = 1u << 18u;
const uint FLAG_POROUS = 1u << 19u;

vec3 playerPosToVoxelPos(vec3 playerPos, vec3 camPos) {
    return playerPos + fract(camPos) + vec3(float(VOXEL_HALF));
}

bool isInsideVoxelBounds(ivec3 c) {
    return all(greaterThanEqual(c, ivec3(0))) && all(lessThan(c, ivec3(VOXEL_SIZE)));
}

uint packVoxelCell(uint priority, uint flags, uint emitLvl, uint matId) {
    return ((priority & 15u) << 28u) | flags | ((emitLvl & 15u) << 8u) | (matId & 255u);
}

uint unpackMatId(uint packedCell) {
    return packedCell & 255u;
}

uint unpackEmitLvl(uint packedCell) {
    return (packedCell >> 8u) & 15u;
}

#endif
