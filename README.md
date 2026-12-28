# Vanilla-extract（工作区名 irisPJ）

面向 Minecraft Java **Iris Shaders** 的原版画风光影包。公开仓库：[CCFOX12/Vanilla-extract](https://github.com/CCFOX12/Vanilla-extract)，分支 `main`。

目标：看起来像原版，但有体素彩色方块光、像素对齐太阳影、延迟光照、Voxy 远景、下界浓雾、幽匿微光。**不是** PBR / 电影后处理包。

---

## 给下一台电脑上的 AI（先读完再改代码）

1. 读本 README。
2. 读 `.cursor/rules/` 三份铁律（始终生效）：`iris-shader.mdc`、`no-real-delete.mdc`、`record-memory.mdc`。
3. 真源在 `memory/`，不要凭本 README 里过期的一句话覆盖专题文档：
   - [`memory/项目基线.md`](memory/项目基线.md) — 版本、模组钉死版本、当前阶段
   - [`memory/Iris光影骨架.md`](memory/Iris光影骨架.md) — 管线、缓冲、体素、Voxy、雾的精确口径
   - [`memory/修改记录.md`](memory/修改记录.md) — **只追加不改写**；最新条目在文件顶部
4. 严格按用户**这一轮任务**施工。未点名的 Bloom / 色差 / 暗角 / 体积云 / PBR / 水面菲涅尔 / SSR / 波纹 **不准加回去**。
5. 改完机制必须同一轮更新 `memory/`，不要等用户提醒。

旧 README 里「尚未做水体反射 / 已有水面 SSR」都过时了。以本文「当前画面」和 `memory/` 为准。

---

## 克隆后第一次开工

Git 仓库**不含** Minecraft 本体、Java、mods JAR、存档。另一台电脑必须重新下测试客户端。

```powershell
git clone https://github.com/CCFOX12/Vanilla-extract.git
cd Vanilla-extract
```

需要：Windows、Git、**Python 3**（`py -3`）、Cursor。然后任选：

- Cursor 打开仓库根 → **F5**（配置名「启动测试客户端 (1.21.11 Iris)」）
- 或只安装不启动：

```powershell
.\scripts\launch_test_client.ps1 -Action setup
```

脚本会把 `test-client/shaderpacks/irisPJ/shaders` **Junction** 到仓库 `shaders/`。游戏内按 **R** 热重载。不要把整个仓库根联进 shaderpacks（会递归套住 `test-client/`）。

钉死版本（也写在 `test-client/instance.json`）：

| 项 | 版本 |
| --- | --- |
| Minecraft | 1.21.11 |
| Fabric Loader | 0.20.1 |
| Sodium | fabric-0.8.12+mc1.21.11 |
| Iris | fabric-1.10.8+mc1.21.11 |
| Fabric API | 0.141.7+1.21.11 |
| Voxy | 0.2.16-beta+1.21.11 |

Voxy 测试实例：`section_render_distance=8`、`service_threads=2`。Iris 1.10.8 硬依赖 Sodium 0.8.x。GPU 需要 OpenGL 4.3+。

联到其它启动器档案：

```powershell
.\scripts\link_shaderpack.ps1 -ShaderpacksDir "$env:APPDATA\.minecraft\shaderpacks" -PackName "irisPJ"
```

---

## 铁律（违反就会炸或被用户否决）

### 平台与 GLSL

- 只做 **Iris + OpenGL 4.3+**。入口 `#version 430 compatibility`。禁止 OptiFine hack、禁止 `#version xxx core` + `vaPosition` 当唯一路径。
- sampler 禁止名叫 `texture`；主纹理只用 `gtexture`。
- 片段输出：`/* RENDERTARGETS: ... */` + `layout(location = N)`，不要新写 `DRAWBUFFERS`。
- include 一律 Iris 绝对路径：`#include "/lib/..."`。根目录 `.vsh/.fsh` 只放 version + 宏 + include，逻辑在 `shaders/program/`。
- 玩家选项只写在 `shaders/lib/common/settings.glsl`（或 `buffers.glsl`），改选项同步 `shaders.properties` 的 `screen`/`sliders` 和 `lang/en_US.lang`、`lang/zh_CN.lang`。

### properties / 缓冲

- `shaders.properties` / `block.properties`：**无 BOM、注释纯 ASCII、禁止 `#` 后直接跟数字**（Iris JCPP 当成 `#line`）。
- `colortexNFormat` 只写在 `shaders/lib/common/buffers.glsl`，且必须是**块注释**（`RGBA16F` 不是合法 GLSL 标识符）。
- `image.<name> = ...` 只写在 `shaders.properties`。
- **严禁创建 `shaders/world-1`（或任何 `worldN`）文件夹**。Iris 一旦检测到 world 文件夹，会停止加载根 `shaders/` 下全部程序。下界雾用 `fogStart`/`fogEnd` 判定，不要做维度分包。

### 禁止真实删除

用户说「删掉」= **Move-Item 到 `已删除文件/<原相对路径>`**。禁止 Delete 工具、`rm`/`del`/`git rm`/`git clean`。`已删除文件/` 已被 ignore，**不要**加成工作区根（Java 语言服务会当成没有 Minecraft 的工程）。代理不要主动翻里面的内容。例外：Gradle `build/` / `target/` 可 clean。

### Voxy 补丁

- 仅当 Voxy 开启时 Iris 注入 `#define VOXY 2`。所有 Voxy 专用代码必须 `#ifdef VOXY`。
- `shaders/voxy.json` 的 `version` 必须为 **1**。`voxy_opaque.glsl` / `voxy_translucent.glsl` / `voxy_emit.glsl`：**禁止新增 uniform/sampler 声明**，禁止 `dFdx`/`dFdy`/`fwidth`。
- `vxRenderDistance` 单位是**格**：`round(sectionRenderDistance * 32)`，不是区块。

### 体素 / 阴影（不要「顺手重构」）

- 不要改 `shadow.vsh` 的体素坐标计算；clip 畸变只作用于最终 `gl_Position`，且必须在体素写入**之后**。
- 不要开 `shadowHardwareFiltering`。
- 不要改 `prepare.csh`–`prepare3.csh` 的读写方向（A↔B ping-pong）。读侧是 `usampler3D`/`sampler3D` + `texelFetch`，写侧仍是 `writeonly image3D`；不要把读改回 `imageLoad`。不要把 DDA 改回 NVIDIA 会强制展开的嵌套循环。
- **不要**给 `shadow.fsh` 加空 `/* DRAWBUFFERS: */`。Iris 1.10.8 能解析成 `drawBuffers.length==0`，但 `ShadowRenderTargets.createEmptyFramebuffer` 对尚未创建的 `shadowcolor0` 调 `get(0)` 会 NPE。片元只 `discard`、不写 `out` 即可。
- Pixel-Lock 仅 `IS_TERRAIN`。不要恢复 `FLAG_TINTED` / `SHADOW_COLORED_GLASS`（染色玻璃光已否决）。
- **永远不要改 `block.152` 水体识别**，也不要删焦散。水面菲涅尔 / SSR / 波纹已移除，不要加回去，除非用户本轮明确要求。

---

## 当前画面（2026-12-28）

画风口径没变。12-28 落地的是性能 Phase 1–4（缓冲减半、Floodfill 读 sampler、TAA/焦散/colortex5 少采、shadow 片元不再写色），细节在 `memory/Iris光影骨架.md`。

已落地：

- 延迟 G-Buffer（terrain / entities / block 写，`deferred.fsh` 算光）
- 体素 Floodfill 彩色方块光（128³，每帧 4 步 prepare，最终采样 A）
- 地形 Pixel-Lock 太阳/月亮阴影 + SSCS
- Top-2 体素接触影（曼哈顿 DDA，中低亮度灯 `dirConfidence` 0.0008–0.012）
- 半砖 / 楼梯 / 栏杆 3D 多孔遮挡（`block.56/57`、`64-71`）
- 逐像素局部自发光（Photon 色表 100–126 + HSL/HSV 遮罩 + LabPBR `specular.a`）
- 主世界双层薄雾（`ATMO_FOG_START` 40、`ATMO_FOG_MAX` 0.28）+ Voxy 远山 `0.72–0.98`
- 下界 / Boss 浓雾：`isThickVanillaEnvFog`，线性混 `fogColor`，球形距离
- 幽匿：被动 118 在 6–20 格把线性亮度收到 0.46 并保留 3D 慢呼吸；激活 126 不衰减
- 水下焦散 + 洞口水面提亮；**无**水面菲涅尔 / SSR / 波纹
- TAA+CAS（默认 `AA_MODE=3`），第一人称手臂

明确未做：手持动态光、体积云、Bloom、色差、暗角、强 tonemap（只有膝点 0.86 的柔和肩部）、PBR。

---

## 目录地图

```
Vanilla-extract/
  shaders/                 # Iris 只读这里（光影包本体）
    *.vsh *.fsh *.csh      # 入口：version + include
    shaders.properties
    block.properties
    voxy.json + voxy_*.glsl
    lang/en_US.lang  lang/zh_CN.lang
    lib/common/            # settings / buffers / fog / encode
    lib/lighting/          # emissive / water(焦散) / auto_material / shading
    lib/shadow/
    lib/voxel/             # floodfill / sample / DDA / light_colors
    lib/voxy/voxy_emit.glsl
    lib/post/              # TAA / FXAA / SSCS
    program/               # 真正的 pass 实现
  scripts/                 # F5 测试客户端、shaderpacks Junction
  test-client/             # 工作区内 Fabric 实例（JAR/世界不进 git）
  memory/                  # 开发记忆（真源）
  docs/                    # 架构笔记、正式实例诊断
  .cursor/rules/           # 始终生效的铁律
  .vscode/launch.json      # F5
  dist/                    # 偶尔打的测试 zip
```

着色器改完看 `memory/Iris光影骨架.md` 的程序表。主路径：

| 文件 | 干什么 |
| --- | --- |
| `program/gbuffers_forward.fsh` | 不透明写 G-Buffer；地形算 `computeLocalEmissiveMask` |
| `program/deferred.fsh` | 主光照、太阳影、体素影、SSCS、雾、Voxy 半透明合成、水下焦散；只写 colortex0。`colortex5` 只在 `#ifdef VOXY` 且真正合成时才采 |
| `program/shadow.vsh` | 先写体素再畸变 |
| `program/shadow.fsh` | 只做 `alpha < 0.1` discard，不写颜色。不要加空 DRAWBUFFERS（见上） |
| `lib/lighting/emissive.glsl` | 100–126 局部自发光 |
| `lib/voxel/light_colors.glsl` | Photon Rec.2020→Rec.709 色表 |
| `lib/common/fog.glsl` | 主世界双层薄雾 + 下界线性浓雾 |
| `lib/voxy/voxy_emit.glsl` | Voxy LOD 的 G-Buffer / 半透明；远景幽匿 `camDist=100` |

---

## 缓冲（改格式只动 `buffers.glsl` + properties）

| 缓冲 | 用途 |
| --- | --- |
| colortex0 R11F_G11F_B10F | 最终/延迟颜色（无 alpha；全包不读 `.a`） |
| colortex1 RGBA16 | lm.xy + AA 遮罩 + 材质标签；`clearColor = 0`（默认清 1.0 会把未写像素当成 Voxy）。**不要**降成 RGBA8 |
| colortex2 R11F_G11F_B10F | TAA 历史，`colortex2Clear = false`（无 alpha） |
| colortex3 RGBA16F | 双八面体法线。**不要**降格式 |
| colortex4 RGBA8 | ao / microAO / emitAmt / emitMatId |
| colortex5 RGBA8 | **只给 Voxy 半透明**（`voxy.json` `translucentDrawBuffers: [5]`，0..1 sRGB + 8-bit alpha）。deferred 只读不写 |
| colortex6 | deferred 绑定 `minecraft:dynamic/lightmap_1`，不是渲染目标 |

材质标签（`colortex1.a`）：天空 0、地形 0.25、草叶 0.35、多孔 0.45、实体 0.60、Voxy 0.75/0.85。

体素 flag：`FLAG_OPAQUE 1<<16`、`FLAG_EMITTER 1<<17`、`FLAG_TINTED 1<<18`（保留未用）、`FLAG_POROUS 1<<19`。

`separateAo = true`：地形 AO 在 `gl_Color.a`，乘在光照上，**不要**乘进 alpha。

---

## 方块 ID（每个方块状态只能出现在一个 `block.<id>`）

几何：`50` 全透，`51` 树叶，`52–54/56/57` 多孔，`55` 遮光玻璃，`60/61` 自然贴图变化，`64–71` 八朝向楼梯，`152` **水（禁止改识别）**。

发光（Photon 对齐，体素 `100–126`）：

| ID | 内容 |
| --- | --- |
| 100 | 萤石 / 灯笼 / 亮红石灯 / 活跃裂杆之心 |
| 101 | 灵魂火把系（始终可写 FLAG_EMITTER） |
| 102 | 亮红石火把/矿/块/线/充能铁轨与元件 |
| 103 | 海晶灯 / 潮涌核心 |
| 104 | 紫水晶簇 + **未激活/冷却校频幽匿感测体** |
| 105–107 | 三种蛙明灯 |
| 108 | 亮铜灯 |
| 109 | 末地烛 / light |
| 110 | 发光地衣 |
| 111 | 发光浆果藤 |
| 112 | 火把 / 营火 / 熔炉 / 非凶兆试炼笼 |
| 113 | 熔岩（始终发光） |
| 114 | 火 / 岩浆块 / 菌光体（始终发光） |
| 115–117 | 酿造台 / 南瓜灯 / 信标 |
| 118 | 被动幽匿 + 未激活/冷却感测体 + 凶兆试炼笼 |
| 119 | 有眼的末地门框 |
| 120 | 哭泣黑曜石 / 重生锚 / 刷怪笼 / 附魔台 |
| 121 | 浸水海泡菜 |
| 122 | 下界菌 / 开放的眼花 |
| 123 | 点燃的蜡烛 |
| 124 | 铜火把 / 铜灯笼 |
| 125 | 下界传送门（始终发光） |
| 126 | **激活**幽匿感测体 / 激活校频感测体（不吃 20 格衰减） |

`shadow.vsh`：仅 `emitLvl>0` 或始终发光（101/113/114/125）写 `FLAG_EMITTER`。红石块、普通幽匿 emitLvl==0 不造假光源。

色表：Photon v1.4 `light_color[]` 是 Raw Rec.2020；本包 `photonColorToLinear709` 转 Rec.709 再峰值归一，再乘 0.85–1.20。Floodfill 发射权重 `pow(vanillaCurve, 0.70)`，亮度范围仍由 colortex6 锁定。

参考 Photon zip **不在本仓库**。上一台机路径是 `D:\MC\.minecraft\profiles\摸鱼镇fabric 1.0.0\shaderpacks\photon_v1.4.zip`，用 Python `zipfile` 只读，不要解压进本仓库。

---

## 近期机制（容易踩的）

**幽匿自发光**（`emissive.glsl`）：

- 118 / 104 的青点：HSV 峰值筛选 + 色相 200° 三次脉冲 `emPulseHue` + `emSculkOrganicWave`。
- 距离：`mix(1.0, 0.46, smoothstep(6.0, 20.0, camDist))`，20 格外保留约 70% 视觉亮度，**不要再归零**。
- 126：无距离衰减。
- `gbuffers_forward` 传 `worldPos`、`length(vPlayerPos)`、`frameTimeCounter`。
- Voxy 不声明时间 uniform；被动幽匿远景 `camDist=100`、`timeSec=0`。

**雾**：

- 主世界：`applyDualLayerVanillaFog`（指数薄雾 + 视距边界，边界色跟天空地平线）。
- 水下 / 失明 / 黑暗 / 下界浓雾：`applyLinearVanillaEnvFog`，只混 `fogColor`。下界用球形距离，避免洞顶方雾角。
- Iris 1.10.8 的 `fogStart`/`fogEnd` 来自 Sodium `environmentalStart/End`。1.21.11 下界维度属性是 start 10、end 96。主世界不要误伤：判定要 `fogEnd<=112` 且 `fogEnd < far*0.65`。

**水体**：`water.glsl` 只留 `calcUnderwaterCaustics`。`deferred.fsh` 为 `RENDERTARGETS: 0`，不要再往 colortex5 写场景拷贝（会盖掉 Voxy 半透明）。焦散 3D 查表前有快筛：`isEyeInWater==1`，或 `dist<56` 且 `0.08 < lmcoord.y < 0.964`（露天干地天光 15 级 ≈ 0.96875，浅水顶点最高约 0.953）。不要把 0.964 放宽到盖住干地。

**TAA**：运动态深度膨胀是 5-tap X 形（中心 + 四对角），不是 3×3。`sampleHistoryCatmullRom` 只做 5-tap 双线性，外层 YCoCg AABB 钳历史；不要把 2×2 `texelFetch` min/max 加回去。静止路径仍 `prevUV=uv` + `texelFetch`。

**Floodfill**：`prepare`–`prepare3` 读 `texelFetch(sampler)`、写 `imageStore`。方向体积只在 `prepare3`（`FLOODFILL_FINAL_PASS`）的最终 A 上认真写；前三步暗格可跳过 DIR2。不要改 7 个 image 绑定名。

**NVIDIA**：体素 DDA / 楼梯 AABB 必须运行期循环边界，禁止为「好看」写死可被编译器完全展开的双重循环，历史上会编译栈溢出。

---

## Debug

`DEBUG_VIEW`（菜单 Debug）：0 关，1 shadowtex0，2 lightmap UV，3 体素光，4 体素占用，5 太阳影，6 自动法线，7 体素阴影。3–7 在 `deferred.fsh` 写 colortex0，`final` blit。

热重载后日志不应有程序编译失败。改 `block.properties` 后通常要重进世界或重载光影。

---

## Git

- 远程：`https://github.com/CCFOX12/Vanilla-extract.git`
- 不要 `git rm` / `git clean`（会真删工作区文件，违反铁律）。
- 不要把密钥写进 memory 或提交。`.gitignore` 已排除 `test-client` 的 JAR/世界/runtime、`已删除文件/`。
- 用户没说「提交 / 推送」就不要 commit、不要 push。

---

## 许可

MIT。见仓库根目录 `LICENSE`（Copyright 2026 leyang chen）。
