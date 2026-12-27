# 工作区内测试客户端

独立 Fabric 实例，不占用电脑上其它启动器档案。

| 项 | 版本 |
| --- | --- |
| Minecraft | 1.21.11 |
| Fabric Loader | 0.20.1 |
| Sodium | fabric-0.8.12+mc1.21.11 |
| Iris | fabric-1.10.8+mc1.21.11 |
| Fabric API | 0.141.7+1.21.11 |
| Voxy | 0.2.16-beta+1.21.11 |

在 Cursor 里按 **F5** 启动。第一次会下载游戏文件、Java 21 运行时和模组，之后秒开。

光影包通过 `shaderpacks/irisPJ/shaders` → 仓库 `shaders/` 的目录联接热重载（同盘 Junction）。游戏内按 **R**。

Iris 1.10.8 的硬依赖是 Sodium `0.8.x`，与钉死的 `0.8.12` 兼容。Voxy `0.2.16-beta` 需要 Fabric API，并钉死同一份 Sodium `0.8.12`（Modrinth `NFkjnzWE`）。光影需显式支持 Voxy 后远景 LoD 才会正确着色。
