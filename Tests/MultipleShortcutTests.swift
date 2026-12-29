import Cocoa
import MASShortcut

extension CoreTests {
    static func multipleShortcuts(in store: URL) throws {
        let manager = AppsManager.manager
        let backend = TestHotKeys.shared
        let backup = store.appendingPathExtension("multi")
        let legacy = """
        [{"appBundleURL":"file:///tmp/one","appDisplayName":"One","shortcut":"cmd+1"},
         {"appBundleURL":"file:///tmp/two","appDisplayName":"Two","shortcut":""}]
        """
        try Data(legacy.utf8).write(to: backup)
        manager.loadApps(from: backup)
        let one = manager.selectedApps[0], two = manager.selectedApps[1]
        precondition(backend.active == ["cmd+1"] && two.shortcuts.isEmpty)
        func key(_ text: String) -> MASShortcut { MASShortcut(from: text)! }
        for number in 1...20 {
            let fn = key("f"+String(number))
            precondition(MASShortcutValidator.shared().isShortcutValid(fn))
            precondition(fn.displayLabel == "F"+String(number))
        }
        precondition(key("cmd+f20").displayLabel == "⌘F20")
        let baseline = backend.attempts
        for name in ["f13", "f20"] {
            precondition(manager.setShortcut(key(name), for: one, at: nil))
        }
        precondition(backend.attempts == baseline + 2)
        precondition(!manager.setShortcut(key("f13"), for: one, at: nil))
        precondition(!manager.setShortcut(key("f13"), for: two, at: nil))
        precondition(!manager.setShortcut(key("f20"), for: one, at: 0))
        precondition(backend.active == ["cmd+1", "f13", "f20"])
        precondition(AppsManager().selectedApps[0].shortcuts.map { $0.toString() } == ["cmd+1", "f13", "f20"])
        var events = [String]()
        ShortcutMonitor.recordingHandler = { events.append($0.toString()) }
        defer { ShortcutMonitor.recordingHandler = nil }
        for name in ["cmd+1", "f13", "f20"] { backend.actions[name]?() }
        precondition(events == ["cmd+1", "f13", "f20"])
        let oldAction = backend.actions["f13"]!
        precondition(manager.setShortcut(key("ctrl+alt+k"), for: one, at: 1))
        oldAction()
        precondition(events.count == 3 && backend.attempts == baseline + 3)
        precondition(backend.active == ["cmd+1", "ctrl+alt+k", "f20"])
        manager.recordingAppURL = one.appBundleURL
        manager.recordingIndex = 0
        manager.removeShortcut(one, at: 0)
        manager.recordingAppURL = nil
        manager.recordingIndex = nil
        precondition(backend.active == ["ctrl+alt+k", "f20"])
        precondition(one.shortcut?.toString() == "ctrl+alt+k")
        try AppsManager.write(manager.selectedApps, to: backup)
        let values = try JSONSerialization.jsonObject(with: Data(contentsOf: backup)) as! [[String: Any]]
        precondition(values[0]["shortcuts"] as? [String] == ["ctrl+alt+k", "f20"])
        precondition(values[0]["shortcut"] as? String == "ctrl+alt+k")
        _ = manager.setShortcut(key("cmd+x"), for: one, at: nil)
        precondition(manager.registrationFailures[one.appBundleURL] == ["cmd+x"])
        precondition(backend.active == ["ctrl+alt+k", "f20"])
        manager.clearShortcut(one)
        precondition(backend.active.isEmpty && one.shortcuts.isEmpty && manager.registrationFailures.isEmpty)
        manager.loadApps(from: backup)
        precondition(backend.active == ["ctrl+alt+k", "f20"])
        ShortcutMonitor.temporarilyDisabled = true
        precondition(backend.active.isEmpty)
        ShortcutMonitor.temporarilyDisabled = false
        precondition(backend.active == ["ctrl+alt+k", "f20"])
        var malformed = values
        malformed[0]["shortcuts"] = ["f13", "unknownKey"]
        let invalidData = try JSONSerialization.data(withJSONObject: malformed)
        precondition((try? AppsManager.decodeApps(invalidData)) == nil)
        var extra = values[0]
        extra["shortcuts"] = ["f20", "f13", "f13"]
        let merged = try AppsManager.decodeApps(JSONSerialization.data(withJSONObject: values + [extra]))
        precondition(merged.count == 2 && merged[0].shortcuts.map { $0.toString() } == ["ctrl+alt+k", "f20", "f13"])
        var conflicting = values
        conflicting[1]["shortcuts"] = ["f20"]
        conflicting[1]["shortcut"] = "f20"
        let before = try Data(contentsOf: store)
        try JSONSerialization.data(withJSONObject: conflicting).write(to: backup)
        manager.errorMessage = nil
        manager.loadApps(from: backup)
        let after = try Data(contentsOf: store)
        precondition(before == after && manager.errorMessage != nil && backend.active == ["ctrl+alt+k", "f20"])
        manager.delete(0)
        precondition(backend.active.isEmpty && manager.selectedApps.count == 1)
        print("Multi-key editing, registration, conflicts and migration passed")
    }
}
