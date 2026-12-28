# Iris 光影骨架

## 入口与逻辑分离

Iris 只从 `shaders/` 根目录加载程序文件名。本包根目录 `.vsh` / `.fsh` 仅：

```
#version 430 compatibility
#include "/program/config/<name>.glsl"   // 若该 pass 走 forward
#include "/program/..."
```

实现放在 `shaders/program/`。

## 原版直通公式

- 纹理：`gtexture`
- 染色：`gl_Color.rgb`（`oldLighting = false`，仅生物群系染色，不烤 0.6/0.5 面明暗）
- 面明暗：`calcGentleVanillaFaceShade` 在线性空间给出六面（顶 1.00、南/北 0.68、东/西 0.46、底 0.36、植被 0.94）
- `separateAo = true`：地形 AO 在 `gl_Color.a`，乘在光照上，不乘进 alpha；合成用 `pow(ao, 1.65)`（sRGB 约 ao^0.75），deferred / 前向 / Voxy 同源
- 天光拆分：`ambRatio = 1 - SHADOW_STRENGTH * 0.72`（默认 s=0.36 → 0.74 线性通透阴影）+ `dirRatio = SHADOW_STRENGTH * 1.18` 向阳提亮（受光约 1.165）；`SHADOW_GRAY_LIFT` 默认 0.04；`SSCS_STRENGTH` 默认 0.45
- 正常输出（`DEBUG_VIEW==0`）在 `pow(1/2.2)` 前走 `applyVanillaSoftShoulder`（膝点 0.86）；调试视图不压缩
- 雾：水下/失明/黑暗，以及下界/Boss 浓环境雾（`isThickVanillaEnvFog`：`fogEnd<=112` 且短于 `far*0.65`）走 `applyLinearVanillaEnvFog`，只混 `fogColor`；下界用球形距离以免洞顶方雾角。主世界露天仍为双层：`applyDualLayerVanillaFog` 先加球面指数大气薄雾（基准 rate 0.0030，`ATMO_FOG_START` 默认 40、`ATMO_FOG_MAX` 默认 0.28，天空蓝占比 0.30），再叠视距边界雾，边界色为 `computeSkyMatchedFogColor`（与 `gbuffers_skybasic` 同一地平线曲线）。无 Voxy 时边界仍为原版 `fogStart/fogEnd` 或 `far * 0.70–0.98`；`#ifdef VOXY` 时 `vxRenderDistance` 已是格（`round(sectionRenderDistance * 32)`），`computeVoxyFarBlocks` 再与 `far*2.5` 取大，边界 `* 0.72–0.98`。Voxy 与原版地形共用该公式。`IS_CLOUDS` 只走边界层
- 面明暗 / 肩部压缩 / 天光拆分：`lib/lighting/common_shading.glsl`（`calcGentleVanillaFaceShade`、`applyVanillaSoftShoulder`、`computeDistanceSkyAndDirectLight`），gbuffers_forward 与 Voxy LOD 同源

## 体素彩色光（MVP）

- `shadow.vsh`：仅 SOLID / CUTOUT_MIPPED / CUTOUT / TRANSLUCENT 地形阶段写入 `voxelImg`（`coherent` r32ui，`imageAtomicMax`）；模型空间加 `at_midBlock` 后再变换。满格实心（`min(abs(at_midBlock))>=27` 且轴向法线）写 `FLAG_OPAQUE`（含 `grass_block`）。Iris 常把 CUTOUT 报成 SOLID，故用 `isNonFullGeometry` 把草/花等非满格打成 ID 50 全透；`block.51/52/53/54/56/57/64-71` 优先 `FLAG_POROUS`（树叶 / 栏杆格栅 / 木栅栏 / 石墙 / 下半砖 / 上半砖 / 八朝向楼梯）。半砖用 `%minecraft:slabs:type=bottom|top`，双层 `type=double` 不匹配 56/57，保持实心。楼梯 `block.64-71` 编码 half+facing，3D 为基底半砖 + 高阶台阶共 2 次 AABB。`block.100-126` 仅在 `emitLvl>0` 或始终发光（101 灵魂 / 113 熔岩 / 114 火岩浆菌光 / 125 下界门）时写 `FLAG_EMITTER`；emitLvl==0 时 113→15、125→11、其余始终发光→10。红石块、未激活铁轨、普通幽匿、末地门框、下界菌等 emitLvl==0 走常规几何，不在体素里造光。`block.126` 为激活态幽匿/校频感测体
- `prepare.csh`：读 A 写 B（含 `lightDirImg` + `lightDir2Img`），带跨帧相机位移；`prepare1.csh`：读 B 写 A，位移 0；`prepare2.csh`：再读 A 写 B，位移 0；`prepare3.csh`：再读 B 写 A，位移 0。每帧 4 步；最终稳定在 A。读侧一律 `texelFetch(usampler3D/sampler3D)`（`FLOODFILL_READ_*` 宏），写侧 `writeonly image3D` + `imageStore`，包内已无 `imageLoad`。`#define FLOODFILL_FINAL_PASS` **只出现在 `prepare3.csh`**：暗格清零与 Top-2 方向体积只在最后一步写回 A；前三步邻格仍传播 DIR，但 DIR2 仅在 `d1.w>0.0008` 时才读。`FLAG_OPAQUE` 不传播（彩色光与两个方向体积都写 0）；`FLAG_POROUS` 用 `getPorousTransmittance` 过滤传入光。无染色介质（`FLAG_TINTED` 位保留未用）。衰减为标量 `VOXEL_LIGHT_DECAY` 后按峰值截断（propPeak < 0.00015、nextPeak < 0.00012），保持 RGB 比例；亮起 mix 0.95、熄灭 0.85。邻格无光时跳过 12 次方向体积读取。方向体积跟踪 Top-2 互异活 `FLAG_EMITTER`（半径平方 400、约 20 格，拒绝鬼影零偏移）。发射混色权重 `pow(f/(4-3f), 0.70)`（`f = emitLvl/15`），亮度与照亮范围仍由 colortex6 锁定。采样侧 `voxHue` 分母 `mix(voxLuma, voxPeak, 0.35)`，`colorTrust` 用 `smoothstep(0.0002, 0.004, voxPeak)`。`sampleVoxelColoredLight` 默认沿切平面做防穿墙 4-tap 三次 B 样条（法向锁在空气格中心，`FLAG_OPAQUE` 邻格不跨）；alpha 为 `computeVoxelEdgeFade`（`playerPos` 沿法线 +0.52 后距 128³ 边界 2–12 格 fade）。无 `softCompressVoxelLight`
- 体素 DDA：`voxel_shadow.glsl` 用未像素锁定的连续 `airPos` 在墙/地切平面做 2x2 双线性，跳过 `FLAG_OPAQUE` 后重归一化，整数坐标去重最多 3 盏灯（标量 `candCount`）。`evalSingleTrackedLight` 直接吃发射体素中心。主循环 `lightCount = (frameCounter >= 0) ? candCount : min(candCount, 1)`，`maxSteps = clamp(manhattan+2, 1, 42)`。TAA 开着且 `DEBUG_VIEW==0` 时 `tapCount=1` + 时间抖动；关 TAA 或调试时仍 4-tap 四面体。`invDir` 碰到多孔格才算。`VOXEL_SHADOW_SOFTNESS` 默认 0.11。DDA 在 `i==0` 评估 startCell 的 `FLAG_POROUS` 3D AABB。背光 `ndl<=-0.04` 跳过 DDA、`vis=0.65` 间接反弹；掠射 `ndl∈[-0.04,0.10]` 与 0.65 平滑；迎光 wrap diffuse；灯距 `smoothstep(4.5,13.5)*0.45` 柔化远影。`dirConfidence = smoothstep(0.0008, 0.012, totalScore) * occupancy`。deferred 仅 `!isVoxy && vanLuma > 1e-5` 才 `sampleVoxelColoredLight`；体素阴影门槛 `blPeak > 0.0015`（且 `blPeak > skyPeak * 0.10`）。`bounceFloor = pow(clamp(1-STRENGTH, 0.35, 0.92), 2.2)`（默认 STRENGTH 0.30，全遮挡约 sRGB 70%）。`DEBUG_VIEW==7` 看 `outShadowMod`。非地形 `VOXEL_SHADOW_SIMPLE`；手持跳过体素阴影
- 延迟 G-Buffer：`DEFERRED_GBUFFER_WRITE` 开在 terrain / entities / block。`gbuffers_forward` 此分支只写 albedo、lm+matTag、八面体双法线、ao/emit，不算太阳阴影/体素 DDA/雾。光照在 `deferred.fsh`。水体/手持/`gbuffers_entities_translucent`/`gbuffers_textured_lit` 走前向。`colortex1.a` 为材质标签（天空 0、地形 0.25、草叶 0.35、多孔 0.45、实体 0.60、Voxy 0.75/0.85）。地形自发光：`lib/lighting/emissive.glsl` 按 blockId 用 HSL/色相隔离算逐像素 `emitAmt`（灯框/石壳/木柄为 0），再与 LabPBR `specular.a`（0.002–0.996）取 max；`emitMatId=0`。幽匿 118：HSV 峰值筛选 + 色相 200° 三次脉冲 + 20 格距离淡出 + 世界坐标 3D 慢呼吸；104 保留紫水晶并叠加同款青点微光；126 激活感测体无距离衰减。实体仍 `emitAmt=1`、`emitMatId=255`。`deferred.fsh` 用贴图原色 `mix(albedo, sqrt(albedo), 0.30)*emitAmt*1.15`，不再 `albedo*emitCol` 整块染色；户外阴影去饱和跳过 `emitAmt>0.01` 的像素。Voxy opaque 对 customId 100-126 走局部遮罩（远景 `camDist=100`，被动幽匿熄灭，不新增 uniform）。体素色表 100-126 与 default 直接套 Photon v1.4 `light_color[]` 原 RGB（Raw Rec.2020，经 Rec.2020→Rec.709 峰值归一后 × 0.85..1.20 混光权重）。无 PAL 滑块。无染色玻璃（`FLAG_TINTED` 位保留未用）
- `gbuffers_forward`：`USE_VOXEL_LIGHT` 开在 terrain / water / entities / hand / block / textured_lit / entities_translucent；clouds / skytextured / textured 不定义该宏
- `IS_TERRAIN` 仅 terrain：才读 `at_midBlock` / `mc_Entity`
- 天空光：gbuffers 仍采内置 `lightmap`（U 固定 0.03125）。deferred 不能绑 `lightmap`，改 `texture.deferred.colortex6 = minecraft:dynamic/lightmap_1`。该纹在 deferred 默认 GL_NEAREST，故用 `texelFetch` 一维手动线性插值（`sampleDeferredLightmap1DY(0, lm.y)` 天光、`sampleDeferredLightmap1DX(0, lm.x)` 方块光，`(0,0)` 为洞穴基底）。体素 Floodfill 只提供色相（`voxHue * vanLuma`）。不再对 blockLight 做 `softCompressVoxelLight`
- 太阳/月亮阴影：`deferred.fsh` 对非 Voxy 像素采样 `shadowtex1` 不透明深度（无彩色玻璃投影、不采 `shadowcolor0`）；畸变与 `shadow.vsh` 共用 `shadow_common.glsl`。Blocker 用常量 `kVogel6`、PCF 用 `kVogel10`。6 点全是 blocker 且中心已遮则 umbra 早退（`vis=0`），跳过 10-tap。先按 `distFade` 淡出阴影图再乘 facing/horizon/cave/weather（远距洞穴不再漏成全亮）。再乘 SSCS（IGN 相位、8 步、38 格内；`linearViewZ` 只抽 `projInvMat` 第三列）。Voxy 像素只用 facing/horizon/cave/weather。`SHADOW_PENUMBRA_STEPS` 默认 3。`entityShadowDistanceMul = 0.5`。`shadow.fsh` 只做镂空 `discard`，不声明 `out`；Iris 1.10.8 **不要**写空 `/* DRAWBUFFERS: */`（`createEmptyFramebuffer` 对未创建的 color0 调 `get(0)` 会 NPE）
- Pixel-Lock 仅 `IS_TERRAIN`（`isTerrainFlag`）；entities / water / hand 传 `false`，不做世界空间网格吸附
- `shadow.vsh`：体素 `imageAtomicMax` 用未畸变顶点；`gl_Position` 畸变放在体素写入之后
- `shadowHardwareFiltering = false`；`shadowtex0/1` 保持 `sampler2D`
- `DEBUG_VIEW` 3/4/5/6/7 改在 `deferred.fsh` 写 colortex0；final 对非 0/1/2 的调试视图 blit colortex0
- 自动法线：`lib/lighting/auto_material.glsl`。`AUTO_NORMAL_ENABLED==0` 时立即 `outNormal=geoNormal`、`outMicroAO=1.0` 并 return，deferred/forward 也不再叠 sunBump/voxBump 凹凸。开启时 `dist2>=1600`（40 格外）同样早退。`shadingNormal` 只用于受光与高光；`computePixelLockedShadow` / `sampleVoxelColoredLight` / DDA 仍用 `geoNormal`。地形 `mc_midTexCoord` + `vSpriteHalf` 预计算后走 `clampPrecomputedAtlasUV`；无切线时 TBN 回退 dFdx/dFdy。`AUTO_NORMAL_STYLE` 默认 0：纹素中心吸附后做 3x3 整像素 Sobel。`AUTO_NORMAL_STRENGTH` 默认 1.00。地形 gbuffer 仅 `blockId∈[100,126]` 或 `vEmission>0.05` 才算 `computeLocalEmissiveMask`
- 自然贴图去重复：`lib/lighting/texture_variation.glsl`。`TEX_VAR_ENABLED==0` 时 `calcMacroTerrainShade` 返回 1.0。开启时 `block.60` 全六面、`block.61` 仅顶面旋转翻转；宏观明暗幅度 `TEX_VAR_MACRO * 0.04`（最大约 ±4%）
- 抗锯齿：Halton 抖动 `pixel * 0.45 * 2.0 / resolution`（`aa_jitter.glsl` 与 `voxy.json` `taaOffset` 同式）。`TAA_BLEND_MIN` 默认 0.20；静止相机 prevUV 强制等于 uv。运动态深度膨胀为 5-tap X（中心 + 四对角），Voxy 远景同样 5 点。`sampleHistoryCatmullRom` 只做 5-tap 双线性，`return max(result, 0)`；钳制交给外层 3×3 YCoCg AABB（中心 tap 复用已采样的 `curr`）。`TAA_SHARPEN` 默认 0.42，CAS 钳到十字邻域 min/max，手臂 `aaMask>0.75` 跳过。`AA_MODE=1` 为几何边缘 FXAA（深度跳变 + oct 法线跳变，平面内部不糊）。地形在 TAA 下 `texture(..., -0.30)` / texVar 梯度 ×0.80

## 程序

| 程序 | 作用 |
| --- | --- |
| `gbuffers_basic` | 拴绳 / 调试线：顶点色 + 雾 |
| `gbuffers_skybasic` | 天空盘 / 星：按 `worldDir.y` 把顶点色混向 `fogColor`，消地平线白圈；星星天顶保留、贴地平线隐入雾 |
| `gbuffers_skytextured` | 日 / 月 |
| `gbuffers_clouds` | 原版云 |
| `gbuffers_terrain` | 方块；separate AO |
| `gbuffers_water` | 半透明地形直通 |
| `gbuffers_entities` / `gbuffers_block` | 不透明实体 / 方块实体：写 G-Buffer |
| `gbuffers_entities_translucent` / `gbuffers_hand` / `gbuffers_hand_water` | 半透明实体 / 手 / 半透明手持物：deferred 之后前向光照。`blend.gbuffers_hand.colortex1 = off`（及 hand_water），aaMask=1、matTag=0 不被混合吞掉 |
| `gbuffers_textured` / `gbuffers_textured_lit` | 粒子等（lit 补 lightmap，避免粒子无光） |
| `deferred` | 屏幕空间主光照 + SSCS + 天空匹配雾 + Voxy 半透明合成 + 水下焦散；只写出 colortex0。`colortex5` 仅 `#ifdef VOXY` 且（天空/`matTag` 早退且 `gLight.b<0.75`，或 `isVoxy`）时采样。焦散 3D 查表前要求 `isEyeInWater==1` 或 `lmcoord.y<0.964` |
| `shadow` | 深度 + 镂空 discard（`a<0.1`）；片元不写颜色。顶点着色器写体素后做 clip 畸变。不要加空 DRAWBUFFERS |
| `prepare` / `prepare1` / `prepare2` / `prepare3` | 每帧 4 步 floodfill（A→B→A→B→A），shadow 之后、gbuffers 之前；读 sampler、写 image；`FLOODFILL_FINAL_PASS` 仅 prepare3；正向固定采样 A |
| `composite` | `AA_MODE>=2` 时 TAA（读 colortex0 当前、colortex2 历史、colortex1.b 遮罩），写出 colortex0 与 colortex2。`#ifdef VOXY` 时天空像素改用 `vxDepthTexOpaque/Trans` 与 `vxProjPrev` 重投影 |
| `final` | 默认 blit；`DEBUG_VIEW` 1=shadowtex0，2=lightmap UV，3/4/5/6/7=colortex0；正常画面 `AA_MODE` 1=几何边缘 FXAA、3=局部极值 CAS |
| `voxy.json` + `voxy_opaque.glsl` / `voxy_translucent.glsl` / `voxy_taa.glsl` | 位于 `shaders/` 根目录。Voxy 0.2.16-beta 原生补丁：`version=1`，`#define VOXY 2`，opaqueDrawBuffers `[0,1,3,4]`，translucentDrawBuffers `[5]`。补丁内禁止声明 uniform/sampler、禁止 dFdx/dFdy。`voxy_taa.glsl` 是 `vec2 taaShift()` 的函数体，返回与 `getTaaJitterOffset` 相同的 **NDC** 偏移（`pos.xy += offset * w`） |

`gbuffers_textured_lit` 不在最初点名列表里，但不写则粒子走 `gbuffers_textured` 会丢掉 lightmap，画面会偏原版。只做同一套 forward 直通。

## Voxy LOD（0.2.16-beta）

- 仅当 Voxy 渲染开启时 Iris 注入 `#define VOXY 2`。雾、TAA 重投影的 Voxy 分支必须包在 `#ifdef VOXY`，卸载模组后走原版路径
- `voxy.json` 的 `version` 必须为 **1**（与 `IrisShaderPatch.VERSION` 一致）。`unusedSettings` 里 `#include "/lib/common/settings.glsl"` 让 JSON 预处理器展开 `AA_MODE`
- 补丁源码禁止手写 `uniform`/`sampler`（列在 json 的 uniforms/samplers，由 UBO/绑定注入）；禁止 `dFdx`/`dFdy`/`fwidth`（helper invocation 已丢弃）
- `vxRenderDistance` = `round(sectionRenderDistance * 32)`，单位是**格**不是区块（`VoxyUniforms.lambda$addUniforms$0`：`sectionRenderDistance * 32.0f` 再 `Math.round`）
- `voxy_taa` 是 `vec2 taaShift() { ... }` 的函数体。Voxy 顶点做 `pos.xy += taaOffset * w`，因此返回值必须是与 `getTaaJitterOffset` 相同的 NDC（Halton*0.45*2/resolution），不是像素
- `VoxyFragmentParameters.lightMap` 已是 lightmap UV `[0.03125, 0.96875]`；`tinting.rgb` 为生物群系染色，`tinting.a` 为染色 alpha（不是原版 AO 贴图）
- 0.2.16 的 `MixinShaderPackSourceNames` 只登记 `voxy.json` / `voxy_opaque.glsl` / `voxy_translucent.glsl`。`taaOffset` 同时写在 json 里，避免 `voxy_taa.glsl` 未被 Iris 纳入图时丢失抖动

## 缓冲

只在 `lib/common/buffers.glsl` 声明。`colortex0Format` / `colortex1Format` / `colortex2Format` / `colortex3Format` / `colortex4Format` / `colortex5Format` 必须写成块注释。`colortex0` / `colortex2` 为 `R11F_G11F_B10F`（11/11/10-bit 浮点，无 alpha；Iris 1.10.8 `InternalTextureFormat` 支持该枚举，全包不读 `.a`）。`colortex1` 为 RGBA16，存 lightmap UV + B 通道 AA 遮罩 + A 通道材质标签，`colortex1ClearColor = vec4(0.0)`（Iris 默认清 1.0 会把未写像素误判成 Voxy）。**不要**把 colortex1 降成 8-bit（白墙光梯度会断层）。`colortex2Clear = false`。`colortex3` 保持 RGBA16F（八面体法线）。`colortex4` ao/microAO/emit 为 RGBA8。`colortex5` 为 Voxy 半透明 RGBA8（`voxy.json` `translucentDrawBuffers: [5]`）；`deferred.fsh` 只读它做合成，不再回写场景拷贝。水面无菲涅尔/SSR/波纹，水下焦散仍走 `calcUnderwaterCaustics`（`block.152`），干地用 `lmcoord.y < 0.964` 跳过 3D 查表。`colortex6` 仅 deferred 绑定原版动态光照图，不是渲染目标。`entityShadowDistanceMul = 0.5`。

## properties 注释（Iris JCPP）

`shaders.properties` 与 `block.properties` 走 C 预处理器：无 BOM、注释纯 ASCII，禁止 `#` 后直接跟数字（会被当成 `#line`）。

## 测试启动

Cursor F5 启动 `test-client/`（工作区内 Fabric 1.21.11）。`shaderpacks/irisPJ/shaders` 是指向仓库 `shaders/` 的 Junction，不要把整个仓库根目录联进这个实例（会递归套住 `test-client/`）。

## shaders.properties 注意

- 用户任务里的 `clouds = default`：Iris 只接受 `fast` / `fancy` / `off`。不写该项 = 沿用视频设置，语义上就是 default。
- `voxelizeLightBlocks = true`，`shadow.culling = reversed`，`voxelDistance = 64.0`（须 `shadowDistance >= voxelDistance`）。
---
