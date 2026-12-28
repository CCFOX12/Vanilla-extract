layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;
const ivec3 workGroups = ivec3(16, 16, 16);

#include "/lib/common/common.glsl"
#include "/lib/voxel/voxel.glsl"
#include "/lib/voxel/light_colors.glsl"

uniform usampler3D voxelSampler;
uniform sampler3D lightSamplerA;
uniform sampler3D lightDirSamplerA;
uniform sampler3D lightDir2SamplerA;
layout(rgba16f) writeonly uniform image3D lightImgB;
layout(rgba16f) writeonly uniform image3D lightDirImgB;
layout(rgba16f) writeonly uniform image3D lightDir2ImgB;

uniform vec3 cameraPosition;
uniform vec3 previousCameraPosition;

#define FLOODFILL_SRC lightSamplerA
#define FLOODFILL_DST lightImgB
#define FLOODFILL_DIR_SRC lightDirSamplerA
#define FLOODFILL_DIR_DST lightDirImgB
#define FLOODFILL_DIR2_SRC lightDir2SamplerA
#define FLOODFILL_DIR2_DST lightDir2ImgB
#define FLOODFILL_READ_VOXEL(c) texelFetch(voxelSampler, (c), 0).r
#define FLOODFILL_READ_LIGHT(c) texelFetch(FLOODFILL_SRC, (c), 0).rgb
#define FLOODFILL_READ_DIR(c) texelFetch(FLOODFILL_DIR_SRC, (c), 0)
#define FLOODFILL_READ_DIR2(c) texelFetch(FLOODFILL_DIR2_SRC, (c), 0)
#include "/lib/voxel/floodfill_step.glsl"

void main() {
    ivec3 coord = ivec3(gl_GlobalInvocationID);
    if (!isInsideVoxelBounds(coord)) {
        return;
    }
    ivec3 shift = ivec3(floor(cameraPosition)) - ivec3(floor(previousCameraPosition));
    floodfillWriteCell(coord, shift);
}
