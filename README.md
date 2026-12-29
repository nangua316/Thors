<p align="center">
  <img src="Thor/Assets.xcassets/AppIcon.appiconset/MAS-128.png" width="96" height="96" alt="Thors app icon">
</p>

<h1 align="center">Thors</h1>

<p align="center"><strong>一键直达，专注当前。</strong><br>Jump to the apps, files and folders you need.</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13%2B-333333?logo=apple&logoColor=white" alt="macOS 13+">
  <img src="https://img.shields.io/badge/Swift-SwiftUI-F05138?logo=swift&logoColor=white" alt="Swift / SwiftUI">
  <img src="https://img.shields.io/badge/License-MIT-64748b" alt="MIT license">
</p>

<p align="center">
  <a href="#功能亮点">中文</a> · <a href="#english">English</a> · <a href="https://github.com/nangua316/Thors/issues">反馈 / Issues</a>
</p>

Thors 是一款轻量的 macOS 快捷键与窗口管理工具。为常用应用、文件和文件夹绑定全局快捷键，无需反复搜索、点击，即可直达正在使用的内容。

## 功能亮点

| 功能 | 说明 |
| --- | --- |
| 快捷启动 | 快速打开应用、文件或文件夹；同一项目可绑定多个快捷键。 |
| 窗口恢复 | 可选的 ⌘Tab 恢复最小化窗口，支持键盘及鼠标切换。 |
| Dock 点击切换 | 点击当前活动应用的 Dock 图标可最小化，再点击恢复。 |
| 文件夹切换 | 再按一次文件夹快捷键，可关闭对应 Finder 窗口。 |
| 菜单栏管理 | 从菜单栏查看快捷键，搜索、编辑和管理常用项目。 |
| 个性化设置 | 支持登录时启动、临时暂停快捷键、冲突检查与配置导入导出。 |

## 快速上手

1. 打开 Thors，点击菜单栏中的锤子图标，进入管理界面。
2. 在「我的快捷键」中添加常用应用、文件或文件夹。
3. 点击快捷键录制区域，按下你想使用的组合键。
4. 在「设置」中按需开启 Dock 点击切换、⌘Tab 恢复等功能。

例如：将浏览器绑定为 `⌃⌥B`，将 Finder 或项目文件夹绑定为 `⌃⌥F`。以上为示例，可按个人习惯配置。

> 窗口管理需要 macOS 辅助功能授权（系统设置 → 隐私与安全性 → 辅助功能）。不需要的窗口管理功能可以关闭。Thors 的快捷键配置保存在本机。

## 获取 Thors

当前开发版本以源码形式提供，尚未发布经过 Developer ID 签名及 Apple 公证的独立安装包。可使用下方步骤在自己的 Mac 上构建。

### 从源码构建

- macOS 13 或更新版本
- Xcode（开发验证环境：Xcode 27.3）
- Swift Package Manager（Xcode 自动解析依赖，无需 CocoaPods）

```bash
git clone --branch dev https://github.com/nangua316/Thors.git
cd Thors
xcodebuild -project Thor.xcodeproj -scheme Thor \
  -configuration Debug -derivedDataPath build build
open build/Build/Products/Debug/ThorsDev.app
```

也可以直接用 Xcode 打开 `Thor.xcodeproj`，选择 `Thor` scheme 后运行。默认 Debug 构建使用本地 ad-hoc 签名，不需要付费开发者账号。

运行自动化测试（先按上述步骤构建）：

```bash
bash Tests/run.sh
```

仓库中的 `Releases/` 是原项目继承的历史归档，并非当前 Thors 的安装包。

## English

**Thors** is a lightweight, open-source macOS utility for launching apps, files and folders with global shortcuts and managing minimized windows.

- Assign multiple shortcuts to a single item.
- Optionally restore minimized windows via Command–Tab, including mouse selection.
- Click the active app's Dock icon to minimize or restore its window.
- Toggle a Finder folder window with its shortcut.
- Search and manage bindings from the menu bar; import and export your shortcuts.
- Configure login launch and temporarily pause shortcuts.

**Requirements:** macOS 13+ and Xcode. Build the `Thor` scheme from the `dev` branch using the instructions above. The Debug app is named `ThorsDev.app`. Accessibility permission is required for optional window-management features. A notarized standalone installer is not yet available.

## 参与贡献 · Contributing

欢迎通过 [Issues](https://github.com/nangua316/Thors/issues) 反馈问题和建议，或提交 Pull Request。报告窗口恢复问题时，建议附上 macOS 版本、涉及的应用、操作步骤与预期结果。

Bug reports, suggestions and pull requests are welcome. Please include your macOS version and reproduction steps.

## 致谢与许可 · Credits & License

Thors 基于 [Alvin Zhu 的 Thor](https://github.com/gbammc/Thor) 开源项目继续开发，保留原项目的 MIT 许可与版权声明。

感谢原项目及 [MASShortcut](https://github.com/shpakovski/MASShortcut)、[LaunchAtLogin](https://github.com/sindresorhus/LaunchAtLogin) 等开源依赖。原项目 UI 灵感来自 Pomodoro One。

Based on the original [Thor](https://github.com/gbammc/Thor) by Alvin Zhu. Released under the [MIT License](LICENSE); the original copyright and license notice are retained.
