#ifndef LIB_COMMON_BUFFERS
#define LIB_COMMON_BUFFERS

// All colortex / shadowtex / image format constants live here.
// Do not declare colortexNFormat in individual programs.

/* const int colortex0Format = R11F_G11F_B10F; */
/* const int colortex1Format = RGBA16; */
const vec4 colortex1ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
/* const int colortex2Format = R11F_G11F_B10F; */
const bool colortex2Clear = false;
/* const int colortex3Format = RGBA16F; */
/* const int colortex4Format = RGBA8; */
/* const int colortex5Format = RGBA8; */

const int shadowMapResolution = 2048; // [512 1024 2048 4096]
const float shadowDistance = 128.0; // [64.0 96.0 128.0 192.0 256.0]
const float voxelDistance = 64.0;
const float shadowDistanceRenderMul = 1.0;
const float entityShadowDistanceMul = 0.5;
const float shadowIntervalSize = 2.0;
const float sunPathRotation = -30.0;

#endif
