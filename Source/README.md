# Codex 灵动岛源码

这里是 1.8.6 的 SwiftUI 与 AppKit 实现。

- `main.swift` 管理刘海窗口、工作台和任务状态提示。
- `Winter.swift` 绘制小雪人、铲雪车和雪球动画。
- `Monitor.swift` 与 `DesktopActivity.swift` 读取本地任务与桌面状态事件。
- `HostWatcher.swift` 管理应用启动联动。

如需从源码构建，在 Apple 芯片 Mac 上安装 Xcode 命令行工具，然后在本目录运行 `bash build.sh`。构建产物位于 `dist/`。

直接安装请使用 [Releases](https://github.com/kodiak-10/codex-island/releases) 中的 macOS DMG。
