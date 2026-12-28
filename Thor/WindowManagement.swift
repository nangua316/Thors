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
            Toggle("Click the active Dock icon to minimize", isOn: $windows.dockEnabled)
            Toggle("Restore minimized windows with ⌘Tab", isOn: $windows.switcherEnabled)
            if windows.monitorFailed {
                Text("Window controls could not start. Check permissions or restart Thors.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 6) {
                if windows.dockEnabled || windows.switcherEnabled {
                    if windows.trusted {
                        Label("Window control access granted", systemImage: "checkmark.circle")
                    } else {
                        Label("Allow this copy of Thors to control windows in Privacy & Security.",
                              systemImage: "exclamationmark.triangle")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                HStack {
                    Button("Open Permission Settings") { windows.openPermissionSettings() }
                    if windows.dockEnabled || windows.switcherEnabled {
                        Button("Check Again") { windows.refresh(prompt: !windows.trusted) }
                    }
                }
            }
        } header: {
            Text("Window Management")
        } footer: {
            Text("Click the Dock icon again to restore. ⌘Tab restores a minimized window or asks a running app with no windows to reopen.")
                .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { windows.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            windows.refresh()
        }
    }
}
