//
//  AppDelegate.swift
//  Thor
//
//  Created by AlvinZhu on 4/18/16.
//  Copyright © 2016 AlvinZhu. All rights reserved.
//

import Cocoa
import SwiftUI
import MASShortcut
import LaunchAtLogin

@NSApplicationMain
class AppDelegate: NSObject, NSApplicationDelegate {

    // MARK: Properties

    private var modifierMonitors = [Any]()
    private var tap = ModifierDoubleTap()
    private var resumeTimer: Timer?

    var mainWindow: NSWindow?
    let mainViewState = MainViewState()

    @IBOutlet weak var statusItemController: StatusItemController!

    // MARK: Life cycle

    func applicationDidFinishLaunching(_ aNotification: Notification) {
        defaults.register(defaults: [
            DefaultsKeys.DeactivateKey.key: 0,
            DefaultsKeys.DelayInterval.key: 0.3,
            DefaultsKeys.EnableShortcut.key: true,
            DefaultsKeys.enableMenuBarIcon.key: true,
            DefaultsKeys.enableMenuBarIconShowHideKey.key: true
            ])

        NSApp.setActivationPolicy(.accessory)
        WindowManagement.shared.refresh()

        // 菜单栏图标始终显示（macOS 支持 ⌘+拖动移出；移出后重启应用即恢复）
        sharedAppDelegate?.statusItemController.showInMenuBar()

        configureModifierMonitor()

        if defaults.object(forKey: DefaultsKeys.LaunchAtLoginKey.key) != nil {
            LaunchAtLogin.isEnabled = defaults[.LaunchAtLoginKey]
            defaults.removeObject(forKey: DefaultsKeys.LaunchAtLoginKey.key)
        }

        MASShortcutValidator.shared().allowAnyShortcutWithOptionModifier = true
        ShortcutMonitor.register()

        if AppsManager.manager.selectedApps.count == 0 {
            showMainWindow()
        }
    }

    // 仅处理用户重新打开应用的请求。普通激活保留原有窗口状态。
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMainWindow()
        return false
    }

    /// 显示主窗口；select 不为空时同时切换标签（例如菜单栏齿轮直达设置页）
    func showMainWindow(select tab: MainTab? = nil) {
        if let tab = tab {
            mainViewState.selectedTab = tab
        }

        if let window = mainWindow {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        } else {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 600, height: 480),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false)
            window.title = "Thors"
            window.contentView = NSHostingView(rootView: MainView(state: mainViewState))
            window.setFrameAutosaveName("MainWindow")
            // 仅在无历史位置时居中；有记忆位置则恢复，避免覆盖
            if !window.setFrameUsingName("MainWindow") {
                window.center()
            }
            // 关键：防止关闭窗口时系统额外释放导致野指针崩溃
            window.isReleasedWhenClosed = false
            mainWindow = window
            window.makeKeyAndOrderFront(nil)
        }

        if !NSApp.isActive {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    // MARK: Listen events

    func configureModifierMonitor() {
        modifierMonitors.forEach { NSEvent.removeMonitor($0) }
        modifierMonitors.removeAll()
        tap = ModifierDoubleTap()
        resumeTimer?.invalidate()
        resumeTimer = nil
        ShortcutMonitor.temporarilyDisabled = false
        guard defaults[.EnableDeactivateKey] else { return }

        let index = min(max(defaults[.DeactivateKey], 0), MASShortcut.supportedModifiers.count - 1)
        let key = MASShortcut.supportedModifiers[index]
        let handle: (NSEvent) -> Void = { [weak self] event in
            guard let self, defaults[.EnableShortcut], !ShortcutMonitor.temporarilyDisabled,
                  AppsManager.manager.recordingAppURL == nil,
                  self.tap.update(event.modifierFlags, key: key, at: event.timestamp) else { return }

            ShortcutMonitor.temporarilyDisabled = true
            self.tap = ModifierDoubleTap()
            let interval = min(2, max(0.1, defaults[.DelayInterval]))
            let timer = Timer(timeInterval: interval, repeats: false) { _ in
                ShortcutMonitor.temporarilyDisabled = false
            }
            self.resumeTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged, handler: handle) {
            modifierMonitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged, handler: { event in
            handle(event)
            return event
        }) { modifierMonitors.append(local) }
    }
}

struct ModifierDoubleTap {
    private var pressed = false
    private var previous: TimeInterval?

    mutating func update(_ flags: NSEvent.ModifierFlags, key: NSEvent.ModifierFlags,
                         at time: TimeInterval) -> Bool {
        let modifiers = flags.intersection([.command, .option, .shift, .control])
        defer { pressed = modifiers.contains(key) }
        guard modifiers == key else {
            if !modifiers.isEmpty { previous = nil }
            return false
        }
        guard !pressed else { return false }
        if let previous, (0...0.3).contains(time - previous) {
            self.previous = nil
            return true
        }
        previous = time
        return false
    }
}
