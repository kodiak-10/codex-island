# ❄️ Codex 灵动岛

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-007ACC?logo=apple&logoColor=white)
![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-arm64-3B7A57)
![SwiftUI + AppKit](https://img.shields.io/badge/Swift-SwiftUI%20%2B%20AppKit-F05138?logo=swift&logoColor=white)
![Version 1.8.8](https://img.shields.io/badge/版本-v1.8.8-7960B8)

**把 ChatGPT 和 Codex 的任务进度放到 MacBook 的刘海旁。** 点开灵动岛可查看任务，遇到可识别的权限请求或提问时，灵动岛会亮起「待确认」。

[下载 macOS 安装包](https://github.com/kodiak-10/codex-island/releases/download/v1.8.8/CodexIsland-1.8.8-macOS-arm64.dmg) · [GitHub Releases](https://github.com/kodiak-10/codex-island/releases) · [Swift 源码](Source)

## 📦 下载与安装

适用 **Apple 芯片 Mac，macOS 14 或更新版本**。

1. 点击上方 **下载 macOS 安装包**，下载 `CodexIsland-1.8.8-macOS-arm64.dmg`。
2. 双击打开下载的文件，将 `CodexIsland.app` 拖到同一个窗口里的「应用程序」。
3. 从「应用程序」双击 CodexIsland。启动后，点屏幕顶部的灵动岛查看任务。

从旧版升级时，先在菜单栏的灵动岛菜单里退出应用，再替换「应用程序」里的旧版。此前若装在个人「应用程序」文件夹（`~/Applications`），可替换该位置的副本，避免系统中留有两份。

## 安装和启动遇到问题

| 遇到的问题 | 怎么处理 |
| --- | --- |
| 首次打开提示无法验证开发者 | 当前版本未经 Apple 公证。先尝试打开一次。若确认文件来自本仓库的 Releases，可在「系统设置 → 隐私与安全性」查看是否出现「仍要打开」。[Apple 支持](https://support.apple.com/zh-cn/102445) |
| 提示应用已损坏或包含恶意软件 | 停止打开，回到本仓库的 Releases 重新下载。若重复出现，请反馈系统提示。 |
| 可以手动打开，但没有随 ChatGPT 或 Codex 启动 | 点菜单栏灵动岛图标 →「检查自动上线设置」，在「系统设置 → 通用 → 登录项与扩展」查看灵动岛或启动助手的后台运行状态。[Apple 支持](https://support.apple.com/zh-cn/125671) |

## ✨ 核心功能

- **刘海工作台**。点击展开任务列表。设置中可预览和调整收起后的宽高。无刘海显示器上的灵动岛位于菜单栏下方。
- **任务状态提示**。执行时显示紫色「进行」，结束后显示绿色「完成」。同时执行多个任务时，「进行」优先于其他任务的「完成」。
- **待确认提醒**。收到可识别的权限请求或提问时，灵动岛优先显示「待确认」，菜单栏亮起铃铛。要额外识别 ChatGPT 和 Codex 的审批卡片，可在灵动岛设置中开启相应选项，并在「系统设置 → 隐私与安全性 → 辅助功能」授权。
- **圣诞雪景**。空闲时有飘雪和小雪人。任务运行时黄色铲雪车开始扫雪，完成后雪球滚向右侧并撞倒路障。
- **随应用启动**。启用启动助手后，打开 ChatGPT 或 Codex 时可自动显示灵动岛。

部分对话或审批卡片的提示仍取决于桌面端提供的事件和控件。

## 🧪 测试说明

| 验证项目 | 结果 |
| --- | --- |
| 安装包 | DMG 校验和及包内应用签名检查通过 |
| 后台任务 | 用实际事件回放验证「进行」与「完成」，并验证多任务并行时优先显示「进行」 |
| 待确认与动画 | 已通过待确认状态转换、扫雪、雪球撞击与完成动画排队测试 |

## 隐藏或恢复

点击菜单栏的灵动岛图标，选择「显示／隐藏灵动岛」。展开工作台后，点齿轮可调整主题与尺寸。
