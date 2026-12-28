layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;
const ivec3 workGroups = ivec3(16, 16, 16);

#include "/lib/common/common.glsl"
#include "/lib/voxel/voxel.glsl"
#include "/lib/voxel/light_colors.glsl"

uniform usampler3D voxelSampler;
uniform sampler3D lightSamplerB;
uniform sampler3D lightDirSamplerB;
uniform sampler3D lightDir2SamplerB;
layout(rgba16f) writeonly uniform image3D lightImgA;
layout(rgba16f) writeonly uniform image3D lightDirImgA;
layout(rgba16f) writeonly uniform image3D lightDir2ImgA;

#define FLOODFILL_SRC lightSamplerB
#define FLOODFILL_DST lightImgA
#define FLOODFILL_DIR_SRC lightDirSamplerB
#define FLOODFILL_DIR_DST lightDirImgA
#define FLOODFILL_DIR2_SRC lightDir2SamplerB
#define FLOODFILL_DIR2_DST lightDir2ImgA
#define FLOODFILL_READ_VOXEL(c) texelFetch(voxelSampler, (c), 0).r
#define FLOODFILL_READ_LIGHT(c) texelFetch(FLOODFILL_SRC, (c), 0).rgb
#define FLOODFILL_READ_DIR(c) texelFetch(FLOODFILL_DIR_SRC, (c), 0)
#define FLOODFILL_READ_DIR2(c) texelFetch(FLOODFILL_DIR2_SRC, (c), 0)
#define FLOODFILL_FINAL_PASS
#include "/lib/voxel/floodfill_step.glsl"

void main() {
    ivec3 coord = ivec3(gl_GlobalInvocationID);
    if (!isInsideVoxelBounds(coord)) {
        return;
    }
    floodfillWriteCell(coord, ivec3(0));
}
