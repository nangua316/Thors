import Cocoa
import OSLog
import ApplicationServices
import Carbon.HIToolbox

/// Follow the native app switcher. No activation notification alone can trigger a restore.
struct CommandTabSession {
    private(set) var origin: pid_t?

    mutating func begin(from pid: pid_t) {
        if origin == nil { origin = pid }
    }

    mutating func finish() -> pid_t? {
        defer { origin = nil }
        return origin
    }

    // Minimizing a window does not always deactivate its owning app. Give
    // the switcher time to change focus before considering the original PID.
    static func canInspect(origin: pid_t, target: pid_t, attempts: Int) -> Bool {
        target != origin || attempts == 1
    }

    enum Outcome: Equatable {
        case restored, retry, reopen, unavailable
    }

    static func outcome(minimized: Bool?, focused: Bool, retries: Int) -> Outcome {
        if minimized == false && focused { return .restored }
        if retries > 0 { return .retry }
        return minimized == true ? .reopen : .unavailable
    }

    static func shouldReopen(windowCount: Int?, hasFocus: Bool, hasMain: Bool, retries: Int,
                             hasDialog: Bool = false, visibleWindow: Bool? = nil) -> Bool {
        guard retries == 0, !hasFocus, !hasDialog, let windowCount else { return false }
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
                if session.origin == nil, let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier {
                    generation += 1
                    session.begin(from: pid)
                }
            } else if session.origin == nil || ![kVK_LeftArrow, kVK_RightArrow, kVK_ANSI_Grave].contains(code) {
                cancel()
            }
        case .flagsChanged:
            if !event.flags.contains(.maskCommand), let origin = session.finish() {
                Self.log.notice("Switcher released")
                checkActivation(from: origin, token: generation, attempts: 12)
            }
        default:
            cancel()
        }
    }

    // App activation can occur just before or after Command is released. Bound
    // retries to the transition itself so we never poll in the background.
    private func checkActivation(from origin: pid_t, token: Int, attempts: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.065) { [weak self] in
            guard let self, self.generation == token, self.tap != nil else { return }
            guard let app = NSWorkspace.shared.frontmostApplication,
                  app.activationPolicy == .regular,
                  CommandTabSession.canInspect(origin: origin, target: app.processIdentifier, attempts: attempts) else {
                if attempts > 1 { self.checkActivation(from: origin, token: token, attempts: attempts - 1) }
                return
            }
            self.queue.async {
                self.restore(app, token: token, retries: 2)
            }
        }
    }

    // All AX calls run on the serial worker. Re-check the switch token on
    // the main queue before every delayed action, including a reopen.
    private func restore(_ app: NSRunningApplication, token: Int, retries: Int) {
        guard app.isActive else { return }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.3)
        let saved = dock.minimizedWindow(for: app)
        var windowList: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, kAXWindowsAttribute as CFString, &windowList)
        let reportedWindows = windowList as? [AXUIElement]
        let windows = reportedWindows ?? []
        let focused = Self.focusedWindow(element)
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
        let hasFocus = focused.map { Self.isMinimized($0) == false } ?? false
        let selected = CommandTabSession.chooseWindow(dockWindow: saved, minimized: minimized,
            hasFocusedWindow: hasFocus, hasDialog: hasDialog)
        Self.log.notice("Target PID \(app.processIdentifier), windows \(windows.count), minimized \(minimized.count), focused \(hasFocus), dialog \(hasDialog), Dock match \(saved != nil)")
        guard let window = selected else {
            // An app can remain running with its main window dismissed. AX
            // cannot unminimize a window that no longer exists. Ask the app
            // to reopen just once, without treating AX timeouts as empty lists.
            if retries == 0 {
                let count = status == .noValue ? 0 : reportedWindows?.count
                let hasMain = Self.read(element, kAXMainWindowAttribute) != nil
                // Use the same guarded fallback for every app, including Safari and WeChat.
                let visible = count != nil && focused == nil && !hasDialog
                    ? Self.hasVisibleWindow(pid: app.processIdentifier) : nil
                if CommandTabSession.shouldReopen(windowCount: count, hasFocus: focused != nil,
                    hasMain: hasMain, retries: retries, hasDialog: hasDialog, visibleWindow: visible) {
                    Self.log.notice("Fallback reopening: window count \(count ?? -1), main \(hasMain), visible \(String(describing: visible), privacy: .public)")
                    reopen(app, token: token)
                } else if count == nil {
                    Self.log.notice("Window enumeration unavailable: \(status.rawValue)")
                }
                return
            }
            guard !hasDialog, !hasFocus else { return }
            schedule(app, token: token, delay: 0.14) {
                self.restore(app, token: token, retries: retries - 1)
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
        AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        // AX success acknowledges the request, not completion of the animation.
        schedule(app, token: token, delay: 0.35) {
            let element = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(element, 0.3)
            let focused = Self.focusedWindow(element)
            let isFocused = focused.map { CFEqual($0, window) } ?? false
            let state = Self.isMinimized(window)
            let outcome = CommandTabSession.outcome(minimized: state, focused: isFocused, retries: retries)
            Self.log.notice("Restore verification: \(String(describing: outcome), privacy: .public)")
            switch outcome {
            case .restored, .unavailable:
                break
            case .retry:
                if focused != nil && !isFocused && state == false { return }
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
                    let focused = Self.focusedWindow(element)
                    let shown = focused.map { Self.isMinimized($0) == false } ?? false
                    Self.log.notice("Reopen verification, focused non-minimized window: \(shown)")
                }
            }
        }
    }

    private static func read(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private static func focusedWindow(_ app: AXUIElement) -> AXUIElement? {
        guard let value = read(app, kAXFocusedWindowAttribute),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func isMinimized(_ window: AXUIElement) -> Bool? {
        read(window, kAXMinimizedAttribute) as? Bool
    }
}
