layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;
const ivec3 workGroups = ivec3(16, 16, 16);

#include "/lib/common/common.glsl"
#include "/lib/voxel/voxel.glsl"
#include "/lib/voxel/light_colors.glsl"

layout(r32ui) coherent readonly uniform uimage3D voxelImg;
layout(rgba16f) coherent writeonly uniform image3D lightImgA;
layout(rgba16f) coherent readonly uniform image3D lightImgB;
layout(rgba16f) coherent writeonly uniform image3D lightDirImgA;
layout(rgba16f) coherent readonly uniform image3D lightDirImgB;
layout(rgba16f) coherent writeonly uniform image3D lightDir2ImgA;
layout(rgba16f) coherent readonly uniform image3D lightDir2ImgB;

#define FLOODFILL_SRC lightImgB
#define FLOODFILL_DST lightImgA
#define FLOODFILL_DIR_SRC lightDirImgB
#define FLOODFILL_DIR_DST lightDirImgA
#define FLOODFILL_DIR2_SRC lightDir2ImgB
#define FLOODFILL_DIR2_DST lightDir2ImgA
#include "/lib/voxel/floodfill_step.glsl"

void main() {
    ivec3 coord = ivec3(gl_GlobalInvocationID);
    if (!isInsideVoxelBounds(coord)) {
        return;
    }
    floodfillWriteCell(coord, ivec3(0));
}
