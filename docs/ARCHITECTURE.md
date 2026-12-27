# Architecture

## 产品定位

- 平台：Minecraft Java 版 **Iris Shaders**（OpenGL 4.3+）
- 画风：原版美术质感（天空 / 云 / 水体基调），拒绝过度写实滤镜
- 后期核心：
  1. 异色彩色方块光（Iris 3D 体素化 + Compute Floodfill）
  2. 高精度像素对齐阴影（Shadow Map + 世界空间像素网格对齐）

## 当前阶段

- [x] 工程环境与原版直通骨架（Vanilla Pass-through）
- [x] 彩色 Floodfill 光照
- [x] 像素对齐阴影（地形 Pixel-Lock + 彩色玻璃投影）
- [x] 体素 DDA 光源阴影 + 染色玻璃/多孔介质 + 调色板
- [x] 水下菲涅尔 / 斯涅尔窗 / 水底焦散
- [ ] （其它阶段待填）

## 目录约定

| 路径 | 职责 |
| --- | --- |
| `shaders/*.vsh` `shaders/*.fsh` | Iris 入口，只做 `#include "/program/..."` |
| `shaders/program/` | 各 pass 实际逻辑 |
| `shaders/lib/common/` | 选项、缓冲格式、雾、工具 |
| `shaders/lib/lighting/` | 光照（原版 lightmap） |
| `shaders/lib/shadow/` | 阴影畸变 / Pixel-Lock / 双深度采样 |
| `shaders/lib/voxel/` | 体素打包与 Floodfill 采样 |

## 管线（现状）

```
shadow（体素写入 → clip 畸变 → 深度 + shadowcolor0）
       → prepare（A→B 光与主光源偏移）→ prepare1（B→A）
       → gbuffers（纹理 × AO ×（天光环境+像素阴影直射 + 体素方块光×DDA）× 雾）
       → composite（colortex0 直通）
       → final（默认 blit colortex0；DEBUG_VIEW 1=shadowtex0，2=lightmap UV，3/4/5=colortex0）
```

## 缓冲

集中声明见 `shaders/lib/common/buffers.glsl`。

| 缓冲 | 现状 | 备注 |
| --- | --- | --- |
| `colortex0` | RGBA8，场景色 | 后期若上 HDR 再升格式 |
| `colortex1` | RGBA8，RG = lightmap UV | 仅 Debug |
| `shadowtex0` | 深度（含半透明） | 彩色玻璃 / 镂空；`sampler2D`，无 hardware filtering |
| `shadowtex1` | 深度（不透明） | 实心遮挡 |
| `shadowcolor0` | 默认 RGBA8 | 玻璃染色 |

## 阴影约束

- Shadow Distortion 只改最终 `gl_Position`，且在体素写入之后
- Pixel-Lock 仅地形（`#ifdef IS_TERRAIN`）
- 禁止 `shadowHardwareFiltering`

## 未决 / 禁止提前做

- 不实现 PBR / 水波 / 体积云 / Bloom / 色差 / 暗角 / 强 tonemap
