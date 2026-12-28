import ApplicationServices
import SwiftUI

/// Keeps the user's choices separate from macOS authorization. No permission
/// prompt at launch, even when a previously authorized build was replaced.
@MainActor
final class WindowManagement: ObservableObject {
    static let shared = WindowManagement()
    private let preferences: UserDefaults
    private let checkTrust: (Bool) -> Bool
    private let dock = DockClickController()
    private lazy var switcher = CommandTabController(dock: dock)
    private var dockRunning = false
    private var switcherRunning = false
    private var settingsObserver: NSObjectProtocol?

    @Published private(set) var trusted = false
    @Published private(set) var monitorFailed = false
    @Published var dockEnabled: Bool {
        didSet {
            preferences.set(dockEnabled, forKey: "MinimizeOnDockClick")
            refresh(prompt: dockEnabled)
        }
    }
    @Published var switcherEnabled: Bool {
        didSet {
            preferences.set(switcherEnabled, forKey: "RestoreOnCommandTab")
            refresh(prompt: switcherEnabled)
        }
    }

    init(preferences: UserDefaults = .standard, checkTrust: @escaping (Bool) -> Bool = { prompt in
        AXIsProcessTrustedWithOptions(
            prompt ? [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary : nil
        )
    }) {
        self.preferences = preferences
        self.checkTrust = checkTrust
        dockEnabled = preferences.bool(forKey: "MinimizeOnDockClick")
        switcherEnabled = preferences.bool(forKey: "RestoreOnCommandTab")
    }

    func openPermissionSettings() {
        let links = [
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
            "x-apple.systempreferences:com.apple.preference.security"
        ]
        for link in links {
            if let url = URL(string: link), NSWorkspace.shared.open(url) { return }
        }
        if let settings = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") {
            NSWorkspace.shared.open(settings)
        }
    }

    func refresh(prompt: Bool = false) {
        let enabled = dockEnabled || switcherEnabled
        if enabled && settingsObserver == nil {
            settingsObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didDeactivateApplicationNotification, object: nil, queue: .main
            ) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      app.bundleIdentifier == "com.apple.systempreferences" else { return }
                Task { @MainActor in self?.refresh() }
            }
        } else if !enabled, let observer = settingsObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            settingsObserver = nil
        }

        let allowed = enabled && checkTrust(prompt)
        if trusted != allowed { trusted = allowed }
        let runDock = allowed && dockEnabled
        let runSwitcher = allowed && switcherEnabled
        if runDock != dockRunning {
            if runDock { dockRunning = dock.start() }
            else { dock.stop(); dockRunning = false }
        }
        if runSwitcher != switcherRunning {
            if runSwitcher { switcherRunning = switcher.start() }
            else { switcher.stop(); switcherRunning = false }
        }
        let failed = runDock != dockRunning || runSwitcher != switcherRunning
        if failed != monitorFailed { monitorFailed = failed }
    }
}

struct WindowManagementSection: View {
    @ObservedObject private var windows = WindowManagement.shared

    var body: some View {
        Section {
            Toggle(isOn: $windows.dockEnabled) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Dock Click to Minimize")
                    Text("Click the active app in the Dock to minimize it; click again to restore.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Toggle(isOn: $windows.switcherEnabled) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Restore with ⌘Tab")
                    Text("Select an app with the keyboard or mouse to restore its minimized window.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if windows.dockEnabled || windows.switcherEnabled {
                VStack(alignment: .leading, spacing: 8) {
                    if windows.monitorFailed {
                        Label("Window controls could not start. Check permissions or restart Thors.", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Color.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if windows.trusted {
                        Label("Window control access granted", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(Color.green)
                    } else {
                        Label("Accessibility permission required", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Color.orange)
                        Text("Allow this copy of Thors to control windows in Privacy & Security.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !windows.trusted || windows.monitorFailed {
                        HStack {
                            Button("Open Permission Settings") { windows.openPermissionSettings() }
                                .buttonStyle(.borderedProminent)
                            Button("Check Again") { windows.refresh(prompt: !windows.trusted) }
                        }
                    }
                }
                .font(.callout)
            } else {
                Label("Enable either option to use window controls.", systemImage: "info.circle")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
        } header: {
            Text("Window Management")
        }
        .onAppear { windows.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            windows.refresh()
        }
    }
}
