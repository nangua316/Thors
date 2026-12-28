import Cocoa
import OSLog
import ApplicationServices
import Carbon.HIToolbox

/// Follow the native app switcher. No activation notification alone can trigger a restore.
struct CommandTabSession {
    private(set) var origin: pid_t?
    private(set) var mouseSelection = false

    mutating func begin(from pid: pid_t) {
        if origin == nil { origin = pid }
    }

    // The native switcher also accepts a click while Command is still held.
    // Keep the session until the bounded activation check completes.
    mutating func selectWithMouse() -> pid_t? {
        guard let origin, !mouseSelection else { return nil }
        mouseSelection = true
        return origin
    }

    mutating func resumeKeyboardSelection() {
        mouseSelection = false
    }

    mutating func finish() -> pid_t? {
        defer { origin = nil; mouseSelection = false }
        return origin
    }

    // Minimizing a window does not always deactivate its owning app. Give
    // the switcher time to change focus before considering the original PID.
    static func canInspect(origin: pid_t, target: pid_t, attempts: Int) -> Bool {
        target != origin || attempts == 1
    }

    // A click can select the app that still owns the menu bar after minimizing
    // its last window. Since clicking outside the switcher can also leave that
    // PID unchanged, only recover on a known window state and explicit absence
    // of on-screen windows. An actual empty AX list is valid (some apps remove
    // their minimized window from AXWindows), but a timeout is not an empty list.
    static func shouldRecoverSameMouseTarget(visibleWindow: Bool?, windowStateKnown: Bool,
                                             hasDialog: Bool) -> Bool {
        visibleWindow == false && windowStateKnown && !hasDialog
    }

    static let mouseActivationAttempts = 5

    // The click starts the activation check and releasing Command must not
    // reset its deadline. Subsequent keys/clicks still cancel a stale session.
    var shouldFinishOnCommandRelease: Bool { origin != nil && !mouseSelection }

    static func shouldRaiseAfterFocus(focusSucceeded: Bool, retries: Int) -> Bool {
        !focusSucceeded || retries == 0
    }

    enum Outcome: Equatable {
        case restored, retry, reopen, unavailable
    }

    // AX focus can be stale: use independent WindowServer evidence when available.
    static func acceptsFocus(_ focused: Bool, visibleWindow: Bool?) -> Bool {
        focused && visibleWindow != false
    }

    static func outcome(minimized: Bool?, focused: Bool, retries: Int,
                        visibleWindow: Bool? = nil) -> Outcome {
        if acceptsFocus(minimized == false && focused, visibleWindow: visibleWindow) { return .restored }
        if retries > 0 { return .retry }
        return minimized == true || visibleWindow == false ? .reopen : .unavailable
    }

    static func shouldReopen(windowCount: Int?, hasFocus: Bool, hasMain: Bool, retries: Int,
                             hasDialog: Bool = false, visibleWindow: Bool? = nil) -> Bool {
        guard retries == 0, !acceptsFocus(hasFocus, visibleWindow: visibleWindow),
              !hasDialog, let windowCount else { return false }
        // Some apps report an unfocused AX window even when no normal window is on screen.
        // Only reopen that case on positive visibility evidence, never on an AX timeout.
        if windowCount > 0 && visibleWindow == false { return true }
        return windowCount == 0 && !hasMain && visibleWindow != true
    }

    static func chooseWindow<Window>(dockWindow: Window?, minimized: [Window], hasFocusedWindow: Bool,
                                     hasDialog: Bool) -> Window? {
        if hasDialog { return nil }
        if let dockWindow { return dockWindow }
        return hasFocusedWindow ? nil : minimized.first
    }
}

final class CommandTabController {
    private let dock: DockClickController
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Thors", category: "CommandTab")

    init(dock: DockClickController) {
        self.dock = dock
    }

    private var tap: CFMachPort?
    private var session = CommandTabSession()
    private var generation = 0
    private let queue = DispatchQueue(label: "Thors.CommandTab", qos: .userInitiated)

    @discardableResult
    func start() -> Bool {
        if tap != nil { return true }
        let events: [CGEventType] = [.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown]
        let mask = events.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        // A session tap sees system shortcuts before the switcher consumes them.
        // Never change, suppress, or retain an input event.
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
            options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, context in
                if let context {
                    let controller = Unmanaged<CommandTabController>.fromOpaque(context).takeUnretainedValue()
                    controller.observe(type, event)
                }
                return Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        tap = port
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        return true
    }

    func stop() {
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        cancel()
    }

    private func cancel() {
        generation += 1
        session = CommandTabSession()
    }

    private func observe(_ type: CGEventType, _ event: CGEvent) {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            cancel()
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        case .keyDown:
            let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
            if code == kVK_Tab, event.flags.contains(.maskCommand),
               event.flags.intersection([.maskControl, .maskAlternate]).isEmpty {
                if session.mouseSelection {
                    generation += 1
                    session.resumeKeyboardSelection()
                }
                if session.origin == nil, let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier {
                    generation += 1
                    session.begin(from: pid)
                }
            } else if session.origin == nil || ![kVK_LeftArrow, kVK_RightArrow, kVK_ANSI_Grave].contains(code) {
                cancel()
            } else if session.mouseSelection {
                generation += 1
                session.resumeKeyboardSelection()
            }
        case .leftMouseDown:
            guard event.flags.contains(.maskCommand), let origin = session.selectWithMouse() else {
                cancel()
                return
            }
            // Forward the click unchanged. A click can commit the native
            // selection before Command is released, so start watching now.
            Self.log.notice("Switcher mouse selection, origin PID \(origin)")
            checkActivation(from: origin, token: generation, attempts: CommandTabSession.mouseActivationAttempts,
                            mouseSelection: true, finishSessionOnActivation: true)
        case .flagsChanged:
            if !event.flags.contains(.maskCommand) {
                if session.shouldFinishOnCommandRelease, let origin = session.finish() {
                    Self.log.notice("Switcher released, mouse false")
                    checkActivation(from: origin, token: generation, attempts: 12)
                } else if session.mouseSelection {
                    Self.log.notice("Switcher released during mouse selection; continuing existing check")
                }
            }
        default:
            cancel()
        }
    }

    // App activation can occur just before or after Command is released. Bound
    // retries to the transition itself so we never poll in the background.
    private func checkActivation(from origin: pid_t, token: Int, attempts: Int,
                                 mouseSelection: Bool = false, finishSessionOnActivation: Bool = false) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.065) { [weak self] in
            guard let self, self.generation == token, self.tap != nil else { return }
            guard let app = NSWorkspace.shared.frontmostApplication,
                  app.activationPolicy == .regular,
                  CommandTabSession.canInspect(origin: origin, target: app.processIdentifier, attempts: attempts) else {
                if attempts > 1 {
                    self.checkActivation(from: origin, token: token, attempts: attempts - 1,
                                         mouseSelection: mouseSelection,
                                         finishSessionOnActivation: finishSessionOnActivation)
                } else if mouseSelection {
                    if finishSessionOnActivation { _ = self.session.finish() }
                    Self.log.notice("Mouse selection ended without a regular active app, origin PID \(origin)")
                }
                return
            }
            let sameMouseTarget = mouseSelection && app.processIdentifier == origin
            if finishSessionOnActivation { _ = self.session.finish() }
            if mouseSelection {
                Self.log.notice("Mouse selection candidate PID \(app.processIdentifier), unchanged \(sameMouseTarget)")
            }
            self.queue.async {
                self.restore(app, token: token, retries: sameMouseTarget ? 0 : 2,
                             requireKnownHiddenState: sameMouseTarget)
            }
        }
    }

    // All AX calls run on the serial worker. Re-check the switch token on
    // the main queue before every delayed action, including a reopen.
    private func restore(_ app: NSRunningApplication, token: Int, retries: Int,
                         requireKnownHiddenState: Bool = false) {
        guard app.isActive else { return }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.3)
        let saved = dock.minimizedWindow(for: app)
        var windowList: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, kAXWindowsAttribute as CFString, &windowList)
        let reportedWindows = windowList as? [AXUIElement]
        var windows = reportedWindows ?? []
        let focused = Self.focusedWindow(element)
        let main = Self.windowAttribute(element, kAXMainWindowAttribute)
        // An app can publish a main/key window outside its AXWindows list.
        for candidate in [focused, main].compactMap({ $0 }) {
            if !windows.contains(where: { CFEqual($0, candidate) }) { windows.append(candidate) }
        }
        var minimized = [AXUIElement]()
        var hasDialog = false
        for window in windows {
            let role = Self.read(window, kAXSubroleAttribute) as? String
            if role == kAXDialogSubrole || role == kAXSystemDialogSubrole {
                if Self.isMinimized(window) != true { hasDialog = true }
                continue
            }
            // Some cross-platform apps do not expose AXStandardWindow.
            // A positive AXMinimized is stronger evidence than a missing subrole.
            if Self.isMinimized(window) == true { minimized.append(window) }
        }
        let axFocus = focused.map { Self.isMinimized($0) == false } ?? false
        let visible = !hasDialog && (axFocus || retries == 0 || requireKnownHiddenState)
            ? Self.hasVisibleWindow(pid: app.processIdentifier) : nil
        let knownCount = status == .noValue ? 0 : reportedWindows?.count
        if requireKnownHiddenState {
            let known = knownCount != nil || !windows.isEmpty || saved != nil
            guard CommandTabSession.shouldRecoverSameMouseTarget(visibleWindow: visible,
                    windowStateKnown: known, hasDialog: hasDialog) else {
                Self.log.notice("Unchanged mouse target skipped: AX count \(knownCount ?? -1), status \(status.rawValue), visible \(String(describing: visible), privacy: .public), dialog \(hasDialog)")
                return
            }
            Self.log.notice("Unchanged mouse target has known hidden state, AX count \(knownCount ?? -1); attempting recovery")
        }
        let hasFocus = CommandTabSession.acceptsFocus(axFocus, visibleWindow: visible)
        let selected = CommandTabSession.chooseWindow(dockWindow: saved, minimized: minimized,
            hasFocusedWindow: hasFocus, hasDialog: hasDialog)
        Self.log.notice("Target PID \(app.processIdentifier), windows \(windows.count), minimized \(minimized.count), focused \(axFocus), visible \(String(describing: visible), privacy: .public), dialog \(hasDialog), Dock match \(saved != nil)")
        guard let window = selected else {
            // An app can remain running with its main window dismissed. AX
            // cannot unminimize a window that no longer exists. Ask the app
            // to reopen just once, without treating AX timeouts as empty lists.
            if retries == 0 {
                let count = knownCount
                guard !hasDialog, !hasFocus else { return }
                // Level 2: a stale AX focus or lost focus can often be repaired by
                // raising the existing main/key window instead of opening another.
                if let candidate = [focused, main].compactMap({ $0 }).first(where: Self.isStandardWindow),
                   count != nil && visible != nil {
                    Self.log.notice("Fallback raising existing window")
                    schedule(app, token: token, delay: 0) {
                        self.show(candidate, in: app, token: token, retries: 1)
                    }
                    return
                }
                // Level 3: reopen the existing process only on known state.
                if CommandTabSession.shouldReopen(windowCount: count, hasFocus: axFocus,
                    hasMain: main != nil, retries: retries, hasDialog: hasDialog, visibleWindow: visible) {
                    Self.log.notice("Fallback reopening: window count \(count ?? -1), main \(main != nil), visible \(String(describing: visible), privacy: .public)")
                    reopen(app, token: token)
                } else if count == nil {
                    Self.log.notice("Window enumeration unavailable: \(status.rawValue)")
                }
                return
            }
            guard !hasDialog, !hasFocus else { return }
            schedule(app, token: token, delay: 0.14) {
                self.restore(app, token: token, retries: retries - 1,
                             requireKnownHiddenState: requireKnownHiddenState)
            }
            return
        }
        schedule(app, token: token, delay: 0) {
            self.show(window, in: app, token: token, retries: 1)
        }
    }

    private func schedule(_ app: NSRunningApplication, token: Int, delay: TimeInterval,
                          _ work: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.generation == token, self.tap != nil, app.isActive else { return }
            self.queue.async { if app.isActive { work() } }
        }
    }

    private func show(_ window: AXUIElement, in app: NSRunningApplication, token: Int, retries: Int) {
        AXUIElementSetMessagingTimeout(window, 0.35)
        if Self.isMinimized(window) == true {
            let result = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            Self.log.notice("Unminimize AX result \(result.rawValue)")
        }
        guard app.isActive else { return }
        let mainResult = AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
        let focusResult = AXUIElementSetAttributeValue(window, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        // A successful focus request is normally enough for an active app.
        // Some apps block the AXRaise call until its timeout; verify first and
        // issue the explicit raise only on focus failure or retry.
        if CommandTabSession.shouldRaiseAfterFocus(focusSucceeded: focusResult == .success, retries: retries) {
            let raiseResult = AXUIElementPerformAction(window, kAXRaiseAction as CFString)
            Self.log.notice("Raise results: main \(mainResult.rawValue), focus \(focusResult.rawValue), raise \(raiseResult.rawValue)")
        } else {
            Self.log.notice("Focus accepted: main \(mainResult.rawValue), focus \(focusResult.rawValue); verifying before raise")
        }
        // AX success acknowledges the request, not completion of the animation.
        schedule(app, token: token, delay: 0.35) {
            let element = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(element, 0.3)
            let focused = Self.focusedWindow(element)
            let isFocused = focused.map { CFEqual($0, window) } ?? false
            let state = Self.isMinimized(window)
            let visible = Self.hasVisibleWindow(pid: app.processIdentifier)
            let outcome = CommandTabSession.outcome(minimized: state, focused: isFocused, retries: retries,
                                                     visibleWindow: visible)
            Self.log.notice("Restore verification: \(String(describing: outcome), privacy: .public), visible \(String(describing: visible), privacy: .public)")
            switch outcome {
            case .restored, .unavailable:
                break
            case .retry:
                if focused != nil && !isFocused && state == false && visible != false { return }
                self.show(window, in: app, token: token, retries: retries - 1)
            case .reopen:
                guard focused == nil || isFocused else { return }
                self.reopen(app, token: token)
            }
        }
    }

    private static func hasVisibleWindow(pid: pid_t) -> Bool? {
        guard let entries = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID) as? [[String: Any]] else { return nil }
        return entries.contains { item in
            guard item[kCGWindowOwnerPID as String] as? pid_t == pid,
                  item[kCGWindowLayer as String] as? Int == 0,
                  let bounds = item[kCGWindowBounds as String] as? [String: Any],
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return false }
            return frame.width > 64 && frame.height > 64 && (item[kCGWindowAlpha as String] as? Double ?? 1) > 0
        }
    }

    private func reopen(_ app: NSRunningApplication, token: Int) {
        DispatchQueue.main.async {
            guard self.generation == token, self.tap != nil, app.isActive, !app.isTerminated,
                  let url = app.bundleURL else { return }
            let config = NSWorkspace.OpenConfiguration()
            config.createsNewApplicationInstance = false
            config.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: config) { running, error in
                let accepted = error == nil && running?.processIdentifier == app.processIdentifier
                Self.log.notice("Reopen accepted for existing process: \(accepted)")
                guard accepted else { return }
                self.schedule(app, token: token, delay: 0.45) {
                    let element = AXUIElementCreateApplication(app.processIdentifier)
                    AXUIElementSetMessagingTimeout(element, 0.3)
                    let focused = Self.focusedWindow(element)
                    let axFocus = focused.map { Self.isMinimized($0) == false } ?? false
                    let visible = Self.hasVisibleWindow(pid: app.processIdentifier)
                    Self.log.notice("Reopen verification, focused \(axFocus), visible \(String(describing: visible), privacy: .public)")
                    // The reopen is the last fallback; never take focus back after the user moves on.
                    if !CommandTabSession.acceptsFocus(axFocus, visibleWindow: visible) {
                        Self.log.notice("Restore stopped after bounded fallback")
                    }
                }
            }
        }
    }

    private static func read(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private static func windowAttribute(_ app: AXUIElement, _ name: String) -> AXUIElement? {
        guard let value = read(app, name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func focusedWindow(_ app: AXUIElement) -> AXUIElement? {
        windowAttribute(app, kAXFocusedWindowAttribute)
    }

    private static func isStandardWindow(_ window: AXUIElement) -> Bool {
        let subrole = read(window, kAXSubroleAttribute) as? String
        if subrole == kAXDialogSubrole || subrole == kAXSystemDialogSubrole { return false }
        return subrole == kAXStandardWindowSubrole || (read(window, kAXRoleAttribute) as? String == kAXWindowRole)
    }

    private static func isMinimized(_ window: AXUIElement) -> Bool? {
        read(window, kAXMinimizedAttribute) as? Bool
    }
}
