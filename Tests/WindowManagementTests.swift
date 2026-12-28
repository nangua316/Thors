// Compile this file with Thor/WindowManagement.swift only. No AX permission or real input required.
import Foundation

@MainActor final class DockClickController {
    static var calls: [Bool] = []
    func start() -> Bool { Self.calls.append(true); return true }
    func stop() { Self.calls.append(false) }
}

@MainActor final class CommandTabController {
    init(dock: DockClickController) {}
    static var calls: [Bool] = []
    func start() -> Bool { Self.calls.append(true); return true }
    func stop() { Self.calls.append(false) }
}

@main
struct WindowManagementTests {
    @MainActor static func main() {
        let suite = "test.thors.\(UUID().uuidString)"
        let prefs = UserDefaults(suiteName: suite)!
        defer { prefs.removePersistentDomain(forName: suite) }
        var allowed = false
        var requests = [Bool]()
        let controls = WindowManagement(preferences: prefs) { prompt in
            requests.append(prompt)
            return allowed
        }
        controls.refresh()
        precondition(requests.isEmpty && !controls.dockEnabled && !controls.switcherEnabled)
        controls.dockEnabled = true
        precondition(requests == [true] && DockClickController.calls.isEmpty)
        allowed = true
        controls.refresh()
        controls.refresh()
        precondition(DockClickController.calls == [true] && CommandTabController.calls.isEmpty)
        controls.switcherEnabled = true
        controls.dockEnabled = false
        precondition(DockClickController.calls == [true, false] && CommandTabController.calls == [true])
        allowed = false
        controls.refresh()
        precondition(!controls.trusted && CommandTabController.calls == [true, false])
        let nextLaunch = WindowManagement(preferences: prefs) { prompt in
            precondition(!prompt)
            return true
        }
        nextLaunch.refresh()
        precondition(!nextLaunch.dockEnabled && nextLaunch.switcherEnabled)
        nextLaunch.switcherEnabled = false
        precondition(CommandTabController.calls == [true, false, true, false])
        controls.switcherEnabled = false
        print("Window settings and permission checks passed")
    }
}
