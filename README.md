# ❄️ Codex 灵动岛

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-007ACC?logo=apple&logoColor=white)
![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-arm64-3B7A57)
![SwiftUI + AppKit](https://img.shields.io/badge/Swift-SwiftUI%20%2B%20AppKit-F05138?logo=swift&logoColor=white)
![Version 1.8.3](https://img.shields.io/badge/版本-v1.8.3-7960B8)

**把 Codex 的任务进度放到 MacBook 的刘海旁。**

打开 ChatGPT 或 Codex，灵动岛随应用出现。平时可以看看落雪和黄色小铲车，有任务在跑时，点开就能查看手头项目的状态。

[一句话安装](#-下载与安装) · [下载 Skill](https://github.com/kodiak-10/codex-island/blob/main/Codex-Island-Skill.zip)

---

## 🧪 测试说明

| 项目 | 已验证 |
| --- | --- |
| 本机环境 | MacBook Air · Apple M3 · macOS 26.5.1 |
| 桌面交互 | 刘海贴合、宽高实机调节、工作台展开和收起、空闲扫雪 |
| 任务状态 | 当前 Work 会话显示、任务完成清雪的状态测试 |
| 自动上线 | 退出灵动岛后再次打开 ChatGPT，启动助手成功唤起灵动岛 |

安装包要求 **Apple 芯片 Mac 和 macOS 14 或更新版本**。实机测试使用上表所列设备。

## ✨ 核心功能

- **刘海工作台**  
  收起时贴合实体刘海，点击展开任务列表。设置中可预览和调整收起后的实际宽高。无刘海的显示器会把岛放在菜单栏下方。
- **任务状态同步**  
  每秒查看本机的 Codex 会话、ChatGPT 桌面端记录的 Work 状态和对话事件，以及进度文件。展开后可查看任务名称和更新时间。ChatGPT 未提供本地开始事件的对话可能延迟显示进行中。
- **圣诞积雪与铲雪车**  
  圣诞主题左侧常驻小雪人，旁边的小圆点显示任务状态。空闲时也会飘雪，小车隔一会儿出来扫一趟。任务完成后，小车扫清底边，积雪滚成雪球撞倒右侧路障。多个任务接连完成时，动画依次播放。
- **悬停反馈**  
  鼠标移入时灵动岛会轻轻弹动并放大。实体触感由 macOS 支持的触控设备提供。
- **随 ChatGPT 或 Codex 启动**  
  启动助手开启后，打开应用时会出现灵动岛，完全退出 ChatGPT 和 Codex 后会收起并退出。

## 📦 下载与安装

### 方式一 · 发给 Codex 一句话（推荐）

把下面整句发给能访问本机 Mac 的 Codex。

```text
请下载 https://raw.githubusercontent.com/kodiak-10/codex-island/main/Install-Codex-Island.sh ，先用 bash 加 --check 校验，通过后用 bash 运行脚本，安装并打开 Codex 灵动岛，同时确认启动助手已加入 macOS 登录项。
```

脚本会校验应用包并安装到个人「应用程序」文件夹。首次启动时，如果 macOS 或 Codex 提示确认，请在本机处理。

### 方式二 · 导入 Skill

下载 [Codex-Island-Skill.zip](https://github.com/kodiak-10/codex-island/blob/main/Codex-Island-Skill.zip) 并导入其中的 `codex-island`。以后可让 Codex 使用 `$codex-island` 安装、打开或恢复显示。

### 方式三 · 从源码构建

安装 Apple 的 Xcode 命令行工具后，解压 Skill 包，在解压目录运行以下命令。编译产物在 `Source/dist/`。

```bash
unzip codex-island/assets/CodexIsland-macOS.zip
cd CodexIsland-AutoStart/Source
bash build.sh
```

## 🎛 使用说明

| 想做什么 | 怎么操作 |
| --- | --- |
| 查看任务 | 点击屏幕顶部的灵动岛。按 `Esc` 或点击外部收起 |
| 隐藏或恢复 | 点击菜单栏的波形图标 →「显示／隐藏灵动岛」 |
| 调整主题和尺寸 | 展开工作台 → 齿轮。可切换经典深色与圣诞积雪，并调整宽高 |
| 确认自动上线 | 在「系统设置 → 通用 → 登录项与扩展」确认 `CodexIslandWatcher` 已加入「登录时打开」 |

隐藏只影响本次运行。重新启动 ChatGPT 或 Codex 后，灵动岛会恢复显示。

## 📁 文件结构

| 文件或目录 | 用途 |
| --- | --- |
| [Install-Codex-Island.sh](https://raw.githubusercontent.com/kodiak-10/codex-island/main/Install-Codex-Island.sh) | 一句话安装使用的独立安装器 |
| [Codex-Island-Skill.zip](https://github.com/kodiak-10/codex-island/blob/main/Codex-Island-Skill.zip) | Skill 入口、安装脚本和应用包 |
| `CodexIsland-AutoStart/Source/` | 应用包内的 Swift 源码与构建脚本 |

安装脚本 SHA-256 为 `3507d7d059d236ece847fa8653f29c52ef5e3c604834a2ef3465343ba2de5881`。
