import Cocoa
import MASShortcut

final class TestHotKeys {
    static let shared = TestHotKeys()
    var active = Set<String>()
    var attempts = 0
    var actions = [String: () -> Void]()
    func register(_ key: MASShortcut, withAction: @escaping () -> Void) -> Bool {
        attempts += 1
        guard key.toString() != "cmd+x", active.insert(key.toString()).inserted else { return false }
        actions[key.toString()] = withAction
        return true
    }
    func unregisterShortcut(_ key: MASShortcut) {
        actions[key.toString()] = nil
        active.remove(key.toString())
    }
}

@main
enum CoreTests {
    static func main() throws {
        let url = URL(fileURLWithPath: CommandLine.arguments[1])
        let backend = TestHotKeys.shared
        defaults.register(defaults: [DefaultsKeys.EnableShortcut.key: true])
        let manager = AppsManager.manager
        let a = AppModel(jsonValue: ["appBundleURL":"file:///tmp/a", "appDisplayName":"A", "shortcut":""])!
        let b = AppModel(jsonValue: ["appBundleURL":"file:///tmp/b", "appDisplayName":"B"])!
        manager.save(a, shortcut: nil)
        precondition(AppsManager().selectedApps.first?.shortcut == nil && AppsManager().selectedApps.count == 1)
        manager.save(a, shortcut: MASShortcut(from: "cmd+a"))
        manager.save(b, shortcut: MASShortcut(from: "ctrl+b"))
        precondition(backend.attempts == 2)
        var recorded: String?
        ShortcutMonitor.recordingHandler = { recorded = $0.toString() }
        backend.actions["ctrl+b"]?()
        precondition(recorded == "ctrl+b")
        ShortcutMonitor.recordingHandler = nil
        manager.clearShortcut(a)
        precondition(backend.attempts == 2 && backend.active == ["ctrl+b"])
        precondition(AppsManager().selectedApps.count == 2)
        manager.save(a, shortcut: MASShortcut(from: "cmd+x"))
        precondition(manager.registrationFailures == [a.appBundleURL: ["cmd+x"]])
        let imported = url.appendingPathExtension("import")
        let old = try Data(contentsOf: url)
        try Data("invalid".utf8).write(to: imported)
        manager.loadApps(from: imported)
        let after = try Data(contentsOf: url)
        precondition(old == after && backend.active == ["ctrl+b"] && manager.errorMessage != nil)
        a.shortcut = MASShortcut(from: "alt+z")
        try AppsManager.write([a], to: imported)
        manager.loadApps(from: imported)
        precondition(backend.active == ["alt+z"] && manager.registrationFailures.isEmpty)
        ShortcutMonitor.temporarilyDisabled = true
        ShortcutMonitor.register()
        precondition(backend.active.isEmpty)
        ShortcutMonitor.temporarilyDisabled = false
        precondition(backend.active == ["alt+z"])
        try multipleShortcuts(in: url)
        let damaged = Data("[{}]".utf8)
        try damaged.write(to: url)
        let corrupt = AppsManager()
        precondition(corrupt.errorMessage != nil && !corrupt.saveData(to: url.path))
        let preserved = try Data(contentsOf: url)
        precondition(preserved == damaged)
        var tap = ModifierDoubleTap()
        precondition(!tap.update(.shift, key: .shift, at: 1))
        precondition(!tap.update([], key: .shift, at: 1.1))
        precondition(tap.update(.shift, key: .shift, at: 1.2))
        precondition(!tap.update(.shift, key: .shift, at: 1.21))
        precondition(!DockClickGestureClassifier.isTap(mouseDownLocation: .zero, mouseUpLocation: CGPoint(x: 9,y: 0)))
        for same in [true, false] {
            for minimized in [true, false] {
                for full in [true, false] {
                    precondition(DockClickPolicy.shouldMinimize(matchesFrontmost: same, minimized: minimized,
                        fullScreen: full) == (same && !minimized && !full))
                }
            }
        }
        var switcher = CommandTabSession()
        precondition(switcher.finish() == nil)
        switcher.begin(from: 21)
        switcher.begin(from: 22)
        precondition(switcher.finish() == 21 && switcher.finish() == nil)
        // Mouse selection is ignored outside a real Cmd+Tab session, and a
        // successful mouse selection is consumed so releasing Command never
        // triggers a second restore. Keyboard navigation can resume the session.
        precondition(switcher.selectWithMouse() == nil)
        switcher.begin(from: 21)
        precondition(switcher.shouldFinishOnCommandRelease)
        precondition(switcher.selectWithMouse() == 21 && switcher.mouseSelection)
        precondition(!switcher.shouldFinishOnCommandRelease)
        precondition(switcher.selectWithMouse() == nil)
        switcher.resumeKeyboardSelection()
        precondition(!switcher.mouseSelection && switcher.origin == 21)
        precondition(switcher.selectWithMouse() == 21)
        precondition(switcher.finish() == 21 && !switcher.mouseSelection)
        precondition(switcher.finish() == nil)
        typealias Switch = CommandTabSession
        precondition(Switch.shouldRecoverSameMouseTarget(visibleWindow: false, windowStateKnown: true, hasDialog: false))
        precondition(!Switch.shouldRecoverSameMouseTarget(visibleWindow: true, windowStateKnown: true, hasDialog: false))
        precondition(!Switch.shouldRecoverSameMouseTarget(visibleWindow: nil, windowStateKnown: true, hasDialog: false))
        precondition(!Switch.shouldRecoverSameMouseTarget(visibleWindow: false, windowStateKnown: false, hasDialog: false))
        precondition(!Switch.shouldRecoverSameMouseTarget(visibleWindow: false, windowStateKnown: true, hasDialog: true))
        // A known empty AX list is a known state; an AX timeout is not.
        precondition(Switch.shouldReopen(windowCount: 0, hasFocus: false, hasMain: false, retries: 0, visibleWindow: false))
        precondition(!Switch.shouldReopen(windowCount: nil, hasFocus: false, hasMain: false, retries: 0, visibleWindow: false))
        precondition(Switch.mouseActivationAttempts == 5)
        precondition(!Switch.shouldRaiseAfterFocus(focusSucceeded: true, retries: 1))
        precondition(Switch.shouldRaiseAfterFocus(focusSucceeded: false, retries: 1))
        precondition(Switch.shouldRaiseAfterFocus(focusSucceeded: true, retries: 0))
        precondition(Switch.canInspect(origin: 21, target: 22, attempts: 12))
        precondition(!Switch.canInspect(origin: 21, target: 21, attempts: 12))
        precondition(Switch.canInspect(origin: 21, target: 21, attempts: 1))
        precondition(Switch.chooseWindow(dockWindow: 7, minimized: [], hasFocusedWindow: true, hasDialog: false) == 7)
        precondition(Switch.chooseWindow(dockWindow: 7, minimized: [7], hasFocusedWindow: false, hasDialog: true) == nil)
        precondition(Switch.chooseWindow(dockWindow: nil, minimized: [8], hasFocusedWindow: true, hasDialog: false) == nil)
        precondition(Switch.chooseWindow(dockWindow: nil, minimized: [8,9], hasFocusedWindow: false, hasDialog: false) == 8)
        precondition(Switch.outcome(minimized: false, focused: true, retries: 1) == .restored)
        precondition(Switch.outcome(minimized: false, focused: false, retries: 1) == .retry)
        precondition(Switch.outcome(minimized: true, focused: false, retries: 1) == .retry)
        precondition(Switch.outcome(minimized: true, focused: false, retries: 0) == .reopen)
        precondition(Switch.outcome(minimized: nil, focused: false, retries: 0) == .unavailable)
        precondition(Switch.acceptsFocus(true, visibleWindow: true))
        precondition(Switch.acceptsFocus(true, visibleWindow: nil))
        precondition(!Switch.acceptsFocus(true, visibleWindow: false))
        precondition(Switch.outcome(minimized: false, focused: true, retries: 1, visibleWindow: false) == .retry)
        precondition(Switch.outcome(minimized: false, focused: true, retries: 0, visibleWindow: false) == .reopen)
        precondition(Switch.outcome(minimized: false, focused: true, retries: 0, visibleWindow: true) == .restored)
        precondition(Switch.outcome(minimized: nil, focused: false, retries: 0, visibleWindow: nil) == .unavailable)
        precondition(Switch.shouldReopen(windowCount: 0, hasFocus: false, hasMain: false, retries: 0))
        precondition(!Switch.shouldReopen(windowCount: 0, hasFocus: true, hasMain: false, retries: 0))
        precondition(!Switch.shouldReopen(windowCount: 0, hasFocus: false, hasMain: true, retries: 0))
        precondition(!Switch.shouldReopen(windowCount: 0, hasFocus: false, hasMain: false, retries: 1))
        precondition(!Switch.shouldReopen(windowCount: nil, hasFocus: false, hasMain: false, retries: 0))
        precondition(!Switch.shouldReopen(windowCount: 1, hasFocus: false, hasMain: false, retries: 0))
        precondition(Switch.shouldReopen(windowCount: 1, hasFocus: false, hasMain: true, retries: 0,
                                         visibleWindow: false))
        // Safari and other apps may report an AX window but no focused or visible window.
        precondition(Switch.shouldReopen(windowCount: 1, hasFocus: false, hasMain: false, retries: 0,
                                         visibleWindow: false))
        precondition(Switch.shouldReopen(windowCount: 1, hasFocus: true, hasMain: false, retries: 0,
                                         visibleWindow: false))
        precondition(!Switch.shouldReopen(windowCount: 1, hasFocus: true, hasMain: false, retries: 0,
                                          visibleWindow: true))
        precondition(!Switch.shouldReopen(windowCount: 1, hasFocus: false, hasMain: false, retries: 1,
                                          visibleWindow: false))
        precondition(!Switch.shouldReopen(windowCount: nil, hasFocus: false, hasMain: false, retries: 0,
                                          visibleWindow: false))
        for visible in [true, nil] as [Bool?] {
            precondition(!Switch.shouldReopen(windowCount: 1, hasFocus: false, hasMain: false, retries: 0,
                                              visibleWindow: visible))
        }
        precondition(!Switch.shouldReopen(windowCount: 1, hasFocus: false, hasMain: false, retries: 0,
                                          hasDialog: true, visibleWindow: false))
        precondition(!Switch.shouldReopen(windowCount: 0, hasFocus: false, hasMain: false, retries: 0,
                                          visibleWindow: true))
        print("Persistence, registration, pause and window checks passed")
    }
}
