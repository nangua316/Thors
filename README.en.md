<p align="center">
  <img src="Thor/Assets.xcassets/AppIcon.appiconset/MAS-128.png" width="96" height="96" alt="Thors app icon">
</p>

<h1 align="center">Thors</h1>

<p align="center"><strong>Jump straight to what you need. Stay focused.</strong></p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13%2B-333333?logo=apple&logoColor=white" alt="macOS 13+">
  <img src="https://img.shields.io/badge/Swift-SwiftUI-F05138?logo=swift&logoColor=white" alt="Swift / SwiftUI">
  <img src="https://img.shields.io/badge/License-MIT-64748b" alt="MIT license">
</p>

<p align="center">
  <a href="README.md">简体中文</a> · <a href="README.en.md">English</a> · <a href="https://github.com/nangua316/Thors/releases">Download</a> · <a href="https://github.com/nangua316/Thors/issues">Feedback</a>
</p>

Thors is a lightweight, open-source macOS shortcut launcher and window manager. Assign global shortcuts to your favorite apps, files and folders and jump straight to what you need without repeatedly searching and clicking.

## Highlights

| Feature | Description |
| --- | --- |
| Quick launch | Open apps, files or folders quickly; assign multiple shortcuts to the same item. |
| Window restoration | Optionally restore minimized windows via ⌘Tab, including keyboard and mouse selection. |
| Dock click toggle | Click the active app's Dock icon to minimize its window, then click again to restore it. |
| Folder toggle | Press a folder's shortcut again to close the corresponding Finder window. |
| Menu bar management | View, search, edit and manage your shortcuts from the menu bar. |
| Custom settings | Launch at login, temporarily pause shortcuts, detect conflicts, and import or export configurations. |

## Interface preview

These images show the actual Thors interface using a separate example shortcut configuration.

**My Shortcuts**: manage apps, files and folders in one place, including multiple shortcuts for one app.

<p align="center">
  <img src="docs/screenshots/en-shortcuts.png" width="640" alt="Thors My Shortcuts screen">
</p>

| Menu bar quick access | Settings and window management |
| :---: | :---: |
| <img src="docs/screenshots/en-menu.png" width="260" alt="Thors menu bar shortcut panel"> | <img src="docs/screenshots/en-settings.png" width="400" alt="Thors settings and window management screen"> |

## Download and install

- System requirements: macOS 13 or later, supports Apple Silicon and Intel Macs (Universal).
- Visit [GitHub Releases](https://github.com/nangua316/Thors/releases) and download the latest `Thors-*-universal.dmg`.
- Open the DMG, drag Thors into the Applications folder, and launch it from Applications.

> **Note:** This is a community preview build. The application is ad-hoc signed but has not been signed with Apple Developer ID or notarized. macOS may prevent a downloaded app from running. If the system blocks launch, build from source using the instructions below or wait for a formally signed release. Do not disable system security protections.

## Getting started

1. Open Thors, then click the hammer icon in the menu bar to access the management interface.
2. Add your favorite apps, files or folders in My Shortcuts.
3. Click the shortcut recording area and press your desired key combination.
4. Optionally enable Dock click toggle, ⌘Tab restoration and other features in Settings.

For example, assign `⌃⌥B` to your browser and `⌃⌥F` to Finder or a project folder. These are just examples; use whatever suits your workflow.

> Window management requires macOS Accessibility permission (System Settings → Privacy & Security → Accessibility). Folder toggling may require permission for Thors to control Finder. Disable window-management features you do not need. Thors stores shortcut configurations locally.

## Build from source

- macOS 13 or later
- Xcode (development verification environment: Xcode 27.3)
- Swift Package Manager (Xcode resolves dependencies automatically; no CocoaPods required)

```bash
git clone --branch dev https://github.com/nangua316/Thors.git
cd Thors
xcodebuild -project Thor.xcodeproj -scheme Thor \
  -configuration Debug -derivedDataPath build build
open build/Build/Products/Debug/ThorsDev.app
```

Alternatively, open `Thor.xcodeproj` in Xcode and run the `Thor` scheme. Debug builds use local ad-hoc signing by default; a paid developer account is not required.

Run the automated tests (build first using the steps above):

```bash
bash Tests/run.sh
```

Build a Universal DMG (locally ad-hoc signed, not notarized, output in `dist/`):

```bash
bash dist.sh
```

The repository's `Releases/` directory contains inherited archives of the original project, not current Thors installers.

## Contributing

Report bugs and suggestions through [Issues](https://github.com/nangua316/Thors/issues) or submit a pull request. For window restoration issues, please include your macOS version, affected apps, steps to reproduce, and expected result.

## Credits & license

Thors builds on [Thor by Alvin Zhu](https://github.com/gbammc/Thor), retaining the original project's [MIT License](LICENSE) and copyright notice.

Thanks to the original project and open-source dependencies including [MASShortcut](https://github.com/shpakovski/MASShortcut) and [LaunchAtLogin](https://github.com/sindresorhus/LaunchAtLogin). The original project's UI was inspired by Pomodoro One.
