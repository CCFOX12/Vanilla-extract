# irisPJ

面向 Minecraft Java 版 **Iris Shaders** 的原版画风光影包。

当前仓库是 **体素彩色光 + 像素对齐太阳/月亮阴影**：128^3 玩家中心体素 + 单步 Floodfill + 实心遮挡，地形 Pixel-Lock 直射阴影与彩色玻璃投影，正向融合到原版天空光。尚未做：手持动态光、水体反射、体积云、Bloom。

## 要求

- Minecraft Java 1.21+（`block.properties` 含铜灯等 1.21 方块名；更早版本一般会忽略未知 ID）
- [Iris](https://irisshaders.dev/)（需支持 `CUSTOM_IMAGES` 与 `COMPUTE_SHADERS`）
- GPU：OpenGL 4.3+

## 目录

```
irisPJ/
  shaders/          # 光影包本体（Iris 只读这里）
  scripts/          # 测试客户端启动 / shaderpacks 联接
  test-client/      # 工作区内 1.21.11 Fabric 测试实例（F5）
  .vscode/          # F5 launch.json
  docs/             # 架构笔记
  memory/           # 本仓库开发记忆
```

着色器入口在 `shaders/` 根目录，逻辑在 `shaders/program/`，公共头在 `shaders/lib/`。

## 测试客户端（F5）

工作区内独立实例：Minecraft **1.21.11** + Fabric Loader 0.20.1 + Sodium `0.8.12+mc1.21.11` + Iris `1.10.8+mc1.21.11` + Fabric API `0.141.7+1.21.11` + Voxy `0.2.16-beta+1.21.11`。

在 Cursor 按 **F5**（配置名「启动测试客户端 (1.21.11 Iris)」）。第一次会下载游戏与 Java 21 运行时到 `test-client/`，之后直接进游戏。光影包已联接到本仓库 `shaders/`，游戏内按 **R** 热重载。

只安装不启动：

```powershell
.\scripts\launch_test_client.ps1 -Action setup
```

## 开发：目录联接到其它 shaderpacks

也可以把本仓库联接到别的 Minecraft `shaderpacks` 目录。改代码后在游戏内按 **R** 热重载。

PowerShell 示例（原版启动器）：

```powershell
.\scripts\link_shaderpack.ps1 -ShaderpacksDir "$env:APPDATA\.minecraft\shaderpacks"
```

指定光影包显示名：

```powershell
.\scripts\link_shaderpack.ps1 -ShaderpacksDir "$env:APPDATA\.minecraft\shaderpacks" -PackName "irisPJ"
```

若提示无法执行脚本：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\link_shaderpack.ps1 -ShaderpacksDir "$env:APPDATA\.minecraft\shaderpacks"
```

联接成功后：视频设置 → 光影包 → 选中 `irisPJ` → 进世界。日志里不应出现程序编译失败；设置里可切换 Debug 视图（关 / Shadow Map / Lightmap UV）。

## 现阶段会做什么 / 不会做什么

- 做：原版纹理/顶点色/雾/天空；体素彩色方块光与实心墙遮挡；地形像素对齐太阳/月亮阴影与彩色玻璃投影；Debug 3/4/5。
- 不做：手持动态光、PBR、水波、体积云、Bloom、色差、暗角、强 tonemap。

## 许可

尚未指定。在发布前补上。
---
