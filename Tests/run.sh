#!/bin/bash
# Run after building Debug into the project's build/ directory.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
swiftc Thor/WindowManagement.swift Tests/WindowManagementTests.swift -o "$tmp/settings"
"$tmp/settings"
# Exercise real persistence and registration logic with a temporary store and
# a fake hotkey backend. No keyboard hooks or changes to the user's settings.
sed '/^    private var selectedAppsFilePath: String {/,/^    }/c\
    private var selectedAppsFilePath: String { CommandLine.arguments[1] }
' Thor/AppsManager.swift > "$tmp/AppsManager.swift"
sed 's/MASShortcutMonitor.shared()/TestHotKeys.shared/g' Thor/ShortcutMonitor.swift > "$tmp/ShortcutMonitor.swift"
grep -Fq 'private var selectedAppsFilePath: String { CommandLine.arguments[1] }' "$tmp/AppsManager.swift"
grep -Fq 'TestHotKeys.shared.register' "$tmp/ShortcutMonitor.swift"
{ echo 'import Cocoa'; sed -n '/^struct ModifierDoubleTap/,$p' Thor/AppDelegate.swift; } > "$tmp/Tap.swift"
swiftc -I build/SourcePackages/checkouts/MASShortcut/Framework/include \
    "$tmp/AppsManager.swift" "$tmp/ShortcutMonitor.swift" "$tmp/Tap.swift" \
    Thor/{AppModel,String+Extension,Defaults,DefaultsKeys+Extension,DockClickController,CommandTabController}.swift \
    Tests/CoreTests.swift Tests/MultipleShortcutTests.swift build/Build/Products/Debug/MASShortcut.o -framework Carbon -framework SwiftUI -o "$tmp/core"
"$tmp/core" "$tmp/apps.json"
