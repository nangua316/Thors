//
//  DockClickController.swift
//  Thor
//
//  Windows 任务栏式 Dock 点击切换：
//  左键点击 Dock 图标时，若点击的应用当前已是前台应用，则最小化其前台窗口；
//  再次点击优先恢复上次由 Thor 最小化的窗口。
//  其余点击交给 macOS 处理。
//
import Cocoa
import ApplicationServices

// MARK: - 纯逻辑（可单元测试）

/// 一次 Dock 点击手势是否成立：按下/抬起位移不超过拖动阈值视为点击，否则视为拖动。
struct DockClickGestureClassifier {
    /// 位移超过该值视为拖动而非点击（单位：pt）
    static let dragThreshold: CGFloat = 4

    static func isTap(mouseDownLocation: CGPoint, mouseUpLocation: CGPoint) -> Bool {
        let dx = mouseDownLocation.x - mouseUpLocation.x
        let dy = mouseDownLocation.y - mouseUpLocation.y
        return (dx * dx + dy * dy) <= dragThreshold * dragThreshold
    }
}

enum DockClickPolicy {
    static func shouldMinimize(matchesFrontmost: Bool, minimized: Bool, fullScreen: Bool) -> Bool {
        matchesFrontmost && !minimized && !fullScreen
    }
}

/// Snapshot the focused window on mouse-down, before the Dock activates the
/// clicked app. A later snapshot could immediately minimize a newly opened app.
final class DockClickController {
    private let queue = DispatchQueue(label: "Thors.Dock", qos: .userInitiated)
    private var monitor: Any?
    private var down: (point: CGPoint, time: TimeInterval)?
    private var generation = 0
    // Only accessed on queue.
    private struct Target {
        let app: NSRunningApplication
        let window: AXUIElement
        let restore: Bool
    }
    private var candidate: Target?
    private var lastMinimized: Target?

    // Called only from the switcher's AX worker. Serialize with the Dock
    // write so fast switches cannot overtake a pending minimize operation.
    func minimizedWindow(for app: NSRunningApplication) -> AXUIElement? {
        queue.sync {
            guard let target = lastMinimized, target.app == app, !app.isTerminated,
                  Self.attribute(target.window, kAXMinimizedAttribute) as? Bool == true else { return nil }
            return target.window
        }
    }

    func start() -> Bool {
        guard monitor == nil else { return true }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .leftMouseDragged]) {
            [weak self] event in self?.handle(event)
        }
        return monitor != nil
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        down = nil
        generation += 1
        queue.async { [weak self] in
            self?.candidate = nil
            self?.lastMinimized = nil
        }
    }

    private func handle(_ event: NSEvent) {
        guard let point = event.cgEvent?.location else { return }
        if event.type == .leftMouseDragged {
            if let down, !DockClickGestureClassifier.isTap(mouseDownLocation: down.point, mouseUpLocation: point) {
                self.down = nil
            }
            return
        }
        guard event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty else {
            down = nil
            return
        }
        if event.type == .leftMouseDown {
            generation += 1
            down = nil
            guard let app = NSWorkspace.shared.frontmostApplication else { return }
            down = (point, event.timestamp)
            queue.async { [weak self] in
                guard let self else { return }
                self.candidate = Self.target(at: point, frontmost: app, previous: self.lastMinimized)
            }
        } else {
            defer { down = nil }
            guard let down, event.timestamp - down.time < 0.5,
                  DockClickGestureClassifier.isTap(mouseDownLocation: down.point, mouseUpLocation: point) else { return }
            let token = generation
            queue.async { [weak self] in
                guard let self, let target = self.candidate else { return }
                self.candidate = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + (target.restore ? 0.15 : 0.06)) {
                    guard self.generation == token, self.monitor != nil,
                          target.app.isActive else { return }
                    self.queue.async {
                        guard target.app.isActive else { return }
                        let key = kAXMinimizedAttribute as CFString
                        if target.restore {
                            self.lastMinimized = nil
                            if Self.attribute(target.window, kAXMinimizedAttribute) as? Bool == true,
                               AXUIElementSetAttributeValue(target.window, key, kCFBooleanFalse) == .success,
                               target.app.isActive {
                                AXUIElementPerformAction(target.window, kAXRaiseAction as CFString)
                            }
                        } else if AXUIElementSetAttributeValue(target.window, key, kCFBooleanTrue) == .success {
                            self.lastMinimized = target
                        }
                    }
                }
            }
        }
    }

    private static func target(at point: CGPoint, frontmost: NSRunningApplication, previous: Target?) -> Target? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.15)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success,
              let item = hit else { return nil }
        var pid: pid_t = 0
        guard AXUIElementGetPid(item, &pid) == .success,
              NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.apple.dock",
              attribute(item, kAXSubroleAttribute) as? String == "AXApplicationDockItem" else { return nil }

        let url = attribute(item, kAXURLAttribute) as? URL
        func matches(_ app: NSRunningApplication) -> Bool {
            if let url { return url.standardizedFileURL.path == app.bundleURL?.standardizedFileURL.path }
            guard let name = app.localizedName else { return false }
            return attribute(item, kAXTitleAttribute) as? String == name
        }
        if let previous, !previous.app.isTerminated, matches(previous.app),
           attribute(previous.window, kAXMinimizedAttribute) as? Bool == true {
            return Target(app: previous.app, window: previous.window, restore: true)
        }
        guard matches(frontmost), frontmost.activationPolicy == .regular else { return nil }
        let app = AXUIElementCreateApplication(frontmost.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.15)
        guard let focused = attribute(app, kAXFocusedWindowAttribute),
              CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let window = focused as! AXUIElement
        guard attribute(window, kAXSubroleAttribute) as? String == kAXStandardWindowSubrole,
              let minimized = attribute(window, kAXMinimizedAttribute) as? Bool,
              DockClickPolicy.shouldMinimize(matchesFrontmost: frontmost.isActive, minimized: minimized,
                  fullScreen: attribute(window, "AXFullScreen") as? Bool ?? false) else { return nil }
        return Target(app: frontmost, window: window, restore: false)
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }
}
