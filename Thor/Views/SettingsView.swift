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
            }

            Section {
                Toggle("Double-Tap Modifier to Disable", isOn: $enableDeactivateKey)

                Picker("Modifier", selection: $deactivateKey) {
                    Text("⇧ Shift").tag(0)
                    Text("⌃ Control").tag(1)
                    Text("⌥ Option").tag(2)
                    Text("⌘ Command").tag(3)
                }
                .disabled(!enableDeactivateKey)

                HStack {
                    Text("Re-enable Delay")
                    Slider(value: $delayInterval, in: 0.1...2.0, step: 0.1)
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
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .padding()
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
