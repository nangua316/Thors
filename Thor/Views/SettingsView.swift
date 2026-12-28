//
//  SettingsView.swift
//  Thor
//
//  SwiftUI 重写的设置页
//

import SwiftUI
import LaunchAtLogin

struct SettingsView: View {
    @AppStorage(DefaultsKeys.EnableShortcut.key)
    private var enableShortcut = true

    @AppStorage(DefaultsKeys.EnableDeactivateKey.key)
    private var enableDeactivateKey = false

    @AppStorage(DefaultsKeys.DeactivateKey.key)
    private var deactivateKey = 0

    @AppStorage(DefaultsKeys.DelayInterval.key)
    private var delayInterval = 0.3

    @State private var launchAtLogin = LaunchAtLogin.isEnabled

    var body: some View {
        Form {
            Section {
                Toggle("Launch at Login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { newValue in
                        LaunchAtLogin.isEnabled = newValue
                    }

                Toggle("Enable Shortcuts", isOn: shortcutEnabledBinding)
            } header: {
                Text("General")
            }

            WindowManagementSection()

            Section {
                Toggle("Double-Tap Modifier to Disable", isOn: $enableDeactivateKey)
                    .onChange(of: enableDeactivateKey) { _ in sharedAppDelegate?.configureModifierMonitor() }

                Picker("Modifier", selection: $deactivateKey) {
                    Text("⇧ Shift").tag(0)
                    Text("⌃ Control").tag(1)
                    Text("⌥ Option").tag(2)
                    Text("⌘ Command").tag(3)
                }
                .onChange(of: deactivateKey) { _ in sharedAppDelegate?.configureModifierMonitor() }
                .disabled(!enableDeactivateKey)

                HStack {
                    Text("Re-enable Delay")
                    Slider(value: $delayInterval, in: 0.1...2.0, step: 0.1)
                        .accessibilityLabel("Re-enable Delay")
                    Text(String(format: "%.1fs", delayInterval))
                        .foregroundStyle(.secondary)
                        .frame(width: 40)
                        .monospacedDigit()
                }
                .disabled(!enableDeactivateKey)
            } header: {
                Text("Temporarily Disable".localized())
            } footer: {
                Text("Double-tap the chosen modifier to turn all shortcuts off; they turn back on automatically after the delay.".localized())
                    .foregroundStyle(.secondary)
            }

            Section {
                HStack {
                    Button("Export Shortcuts".localized()) {
                        exportShortcuts()
                    }
                    Button("Import Shortcuts".localized()) {
                        importShortcuts()
                    }
                    Spacer()
                }
            } header: {
                Text("Backup".localized())
            } footer: {
                Text("Export your shortcut bindings to a file, or restore them from a previously exported file.".localized())
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: 640)
        .padding(.horizontal, 12)
        .safeAreaInset(edge: .bottom) {
            HStack {
                Spacer()
                Button("Quit Thors") {
                    NSApp.terminate(nil)
                }
                .keyboardShortcut("q", modifiers: .command)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(.bar)
        }
    }

    // MARK: Bindings with side effects（对应老 SettingsViewController 的 IBAction 逻辑）

    /// 导出快捷键绑定到文件（原菜单栏功能移入设置页）
    private func exportShortcuts() {
        let savePanel = NSSavePanel()
        savePanel.title = "Export Shortcuts To File".localized()
        savePanel.canCreateDirectories = true
        savePanel.nameFieldStringValue = "thors_shortcuts"
        savePanel.isExtensionHidden = false

        guard savePanel.runModal() == .OK, let url = savePanel.url else { return }
        if !AppsManager.manager.saveData(to: url.path) {
            AppsManager.manager.errorMessage = "Could not save shortcuts. Check the destination and available disk space.".localized()
        }
    }

    /// 从文件导入快捷键绑定（原菜单栏功能移入设置页）
    private func importShortcuts() {
        let openPanel = NSOpenPanel()
        openPanel.title = "Import Shortcuts From File".localized()
        openPanel.canChooseDirectories = false
        openPanel.allowsMultipleSelection = false

        guard openPanel.runModal() == .OK, let url = openPanel.url else { return }
        AppsManager.manager.loadApps(from: url)
    }

    private var shortcutEnabledBinding: Binding<Bool> {
        Binding(
            get: { enableShortcut },
            set: { newValue in
                enableShortcut = newValue
                if newValue {
                    ShortcutMonitor.register()
                } else {
                    ShortcutMonitor.unregister()
                }
            }
        )
    }
}
