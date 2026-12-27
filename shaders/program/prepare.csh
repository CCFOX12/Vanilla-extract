layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;
const ivec3 workGroups = ivec3(16, 16, 16);

#include "/lib/common/common.glsl"
#include "/lib/voxel/voxel.glsl"
#include "/lib/voxel/light_colors.glsl"

layout(r32ui) coherent readonly uniform uimage3D voxelImg;
layout(rgba16f) coherent readonly uniform image3D lightImgA;
layout(rgba16f) coherent writeonly uniform image3D lightImgB;
layout(rgba16f) coherent readonly uniform image3D lightDirImgA;
layout(rgba16f) coherent writeonly uniform image3D lightDirImgB;
layout(rgba16f) coherent readonly uniform image3D lightDir2ImgA;
layout(rgba16f) coherent writeonly uniform image3D lightDir2ImgB;

uniform vec3 cameraPosition;
uniform vec3 previousCameraPosition;

#define FLOODFILL_SRC lightImgA
#define FLOODFILL_DST lightImgB
#define FLOODFILL_DIR_SRC lightDirImgA
#define FLOODFILL_DIR_DST lightDirImgB
#define FLOODFILL_DIR2_SRC lightDir2ImgA
#define FLOODFILL_DIR2_DST lightDir2ImgB
#include "/lib/voxel/floodfill_step.glsl"

void main() {
    ivec3 coord = ivec3(gl_GlobalInvocationID);
    if (!isInsideVoxelBounds(coord)) {
        return;
    }
    ivec3 shift = ivec3(floor(cameraPosition)) - ivec3(floor(previousCameraPosition));
    floodfillWriteCell(coord, shift);
}
