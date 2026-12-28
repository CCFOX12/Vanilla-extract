# Architecture

管线、缓冲、体素、Voxy 的现行口径以 [`memory/Iris光影骨架.md`](../memory/Iris光影骨架.md) 为准。版本钉死在 [`memory/项目基线.md`](../memory/项目基线.md)。改动日志只追加 [`memory/修改记录.md`](../memory/修改记录.md)。给下一台电脑的开工说明在仓库根 [`README.md`](../README.md)。

本文只留目录约定。下面清单里「彩色玻璃投影 / 水面菲涅尔 / PAL 调色板」都已否决或删掉，不要按旧勾选项施工。

## 产品定位

- 平台：Minecraft Java 版 Iris Shaders（OpenGL 4.3+）
- 画风：原版美术质感。拒绝 PBR、体积云、Bloom、色差、暗角、强 tonemap
- 核心：体素 Floodfill 彩色方块光 + 地形 Pixel-Lock 太阳影 + 延迟光照 + Voxy LOD

## 目录约定

| 路径 | 职责 |
| --- | --- |
| `shaders/*.vsh` `shaders/*.fsh` `shaders/*.csh` | Iris 入口，只做 version + include |
| `shaders/program/` | 各 pass 实际逻辑 |
| `shaders/lib/common/` | 选项、缓冲格式、雾、工具 |
| `shaders/lib/lighting/` | 自发光 / 焦散 / 自动法线 / 面明暗 |
| `shaders/lib/shadow/` | 阴影畸变 / Pixel-Lock / Vogel PCF |
| `shaders/lib/voxel/` | 体素打包、Floodfill、采样、DDA |
| `shaders/lib/post/` | TAA / FXAA / SSCS |
| `shaders/lib/voxy/` | Voxy LOD 共用 emit |
| `memory/` | 开发记忆（真源） |

## 管线（2026-12-28）

```
shadow.vsh 写体素 → clip 畸变 → shadow.fsh 只 discard（不写色）
  → prepare / prepare1 / prepare2 / prepare3（sampler 读 + image 写，4 步回到 A）
  → gbuffers 不透明写 G-Buffer；半透明/手持前向
  → deferred 算光（按需读 colortex5，焦散有 lmcoord.y 快筛）
  → composite TAA（5-tap 深度膨胀）
  → final CAS / blit
```

缓冲格式见 `shaders/lib/common/buffers.glsl`：colortex0/2 = `R11F_G11F_B10F`，colortex1 = RGBA16，colortex3 = RGBA16F，colortex4/5 = RGBA8。

## 阴影约束

- Shadow Distortion 只改最终 `gl_Position`，且在体素写入之后
- Pixel-Lock 仅地形（`#ifdef IS_TERRAIN`）
- 禁止 `shadowHardwareFiltering`
- Iris 1.10.8 不要给 `shadow.fsh` 加空 `DRAWBUFFERS`

## 禁止提前做

- 不实现 PBR / 水面菲涅尔 / SSR / 波纹 / 体积云 / Bloom / 色差 / 暗角 / 强 tonemap
- 不恢复 `FLAG_TINTED` / 染色玻璃光
- 不建 `shaders/worldN`
