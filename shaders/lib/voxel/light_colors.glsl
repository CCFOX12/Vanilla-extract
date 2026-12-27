#ifndef LIB_VOXEL_LIGHT_COLORS
#define LIB_VOXEL_LIGHT_COLORS

// Photon v1.4 light_color[] is stored raw and added into Rec.2020 lighting
// with no srgb_eotf_inv and no rec709_to_rec2020. irisPJ lighting is Linear
// Rec.709, so convert Rec.2020 -> Rec.709 then peak-normalize hue.
vec3 photonColorToLinear709(vec3 c) {
    vec3 r709 = max(vec3(
        dot(c, vec3( 1.6604910, -0.5876411, -0.0728499)),
        dot(c, vec3(-0.1245505,  1.1328999, -0.0083494)),
        dot(c, vec3(-0.0181508, -0.1005789,  1.1187297))
    ), vec3(0.0));
    float pk = max(r709.r, max(r709.g, r709.b));
    return (pk > 1.0e-5) ? (r709 / pk) : vec3(1.0);
}

vec3 getVoxelEmitterColor(uint matId) {
    switch (int(matId)) {
        case 100:
            return photonColorToLinear709(vec3(1.00, 0.55, 0.27)) * 1.15;
        case 101:
            return photonColorToLinear709(vec3(0.45, 0.73, 1.00)) * 0.95;
        case 102:
            return photonColorToLinear709(vec3(1.00, 0.18, 0.10)) * 0.90;
        case 103:
            return photonColorToLinear709(vec3(1.00, 1.00, 1.00)) * 1.15;
        case 104:
            return photonColorToLinear709(vec3(0.75, 0.44, 1.00)) * 0.90;
        case 105:
            return photonColorToLinear709(vec3(1.00, 0.65, 0.30)) * 1.00;
        case 106:
            return photonColorToLinear709(vec3(0.86, 1.00, 0.44)) * 1.00;
        case 107:
            return photonColorToLinear709(vec3(0.75, 0.44, 1.00)) * 1.00;
        case 108:
            return photonColorToLinear709(vec3(1.00, 0.57, 0.30)) * 1.00;
        case 109:
            return photonColorToLinear709(vec3(1.00, 1.00, 1.00)) * 1.00;
        case 110:
            return photonColorToLinear709(vec3(1.00, 1.00, 1.00)) * 0.85;
        case 111:
            return photonColorToLinear709(vec3(1.00, 0.57, 0.30)) * 0.95;
        case 112:
            return photonColorToLinear709(vec3(1.00, 0.57, 0.30)) * 1.00;
        case 113:
            return photonColorToLinear709(vec3(1.00, 0.38, 0.10)) * 1.05;
        case 114:
            return photonColorToLinear709(vec3(1.00, 0.45, 0.10)) * 1.05;
        case 115:
            return photonColorToLinear709(vec3(1.00, 0.63, 0.15)) * 0.85;
        case 116:
            return photonColorToLinear709(vec3(1.00, 0.57, 0.30)) * 1.10;
        case 117:
            return photonColorToLinear709(vec3(0.45, 0.73, 1.00)) * 1.20;
        case 118:
            return photonColorToLinear709(vec3(0.75, 1.00, 0.83)) * 0.95;
        case 119:
            return photonColorToLinear709(vec3(0.75, 1.00, 0.83)) * 0.85;
        case 120:
            return photonColorToLinear709(vec3(0.60, 0.10, 1.00)) * 0.95;
        case 121:
            return photonColorToLinear709(vec3(0.75, 1.00, 0.50)) * 0.85;
        case 122:
            return photonColorToLinear709(vec3(1.00, 0.50, 0.25)) * 0.90;
        case 123:
            return photonColorToLinear709(vec3(1.00, 0.57, 0.30)) * 1.00;
        case 124:
            return photonColorToLinear709(vec3(0.85, 1.30, 1.00)) * 0.95;
        case 125:
            return photonColorToLinear709(vec3(0.60, 0.10, 1.00)) * 1.15;
        case 126:
            return photonColorToLinear709(vec3(0.75, 1.00, 0.83)) * 1.05;
        default:
            return photonColorToLinear709(vec3(1.00, 0.57, 0.30)) * 1.00;
    }
}

vec3 getPorousTransmittance(uint matId) {
    int id = int(matId);
    if (id == 51) {
        return vec3(0.88, 0.94, 0.84);
    }
    if (id == 52 || id == 53 || id == 54 || id == 56 || id == 57 || (id >= 64 && id <= 71)) {
        return vec3(0.96, 0.96, 0.96);
    }
    return vec3(0.86);
}

#endif
