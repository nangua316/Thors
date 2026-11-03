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

    var hasLaunched = false
    var isGoingToDisableShortcut = false

    var anewShortcutTimer: Timer?
    var delayTimer: Timer?

    var mainWindow: NSWindow?

    /// 记录停用键当前是否处于按下状态，用于边沿检测，避免组合键变化时重复触发
    private var isDeactivateModifierPressed = false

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

        // 菜单栏图标始终显示（macOS 支持 ⌘+拖动移出；移出后重启应用即恢复）
        sharedAppDelegate?.statusItemController.showInMenuBar()

        shortcutEnableMonitor()

        if defaults.object(forKey: DefaultsKeys.LaunchAtLoginKey.key) != nil {
            defaults.removeObject(forKey: DefaultsKeys.LaunchAtLoginKey.key)
            LaunchAtLogin.isEnabled = defaults[.LaunchAtLoginKey]
        }

        MASShortcutValidator.shared().allowAnyShortcutWithOptionModifier = true
        ShortcutMonitor.register()

        if AppsManager.manager.selectedApps.count == 0 {
            showMainWindow()
        }
    }

    func applicationWillBecomeActive(_ notification: Notification) {
        if hasLaunched {
            showMainWindow()
        } else {
            hasLaunched = true
        }
    }

    func showMainWindow() {
        if let window = mainWindow {
            window.makeKeyAndOrderFront(nil)
        } else {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 600, height: 480),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false)
            window.title = "Thors"
            window.contentView = NSHostingView(rootView: MainView())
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

        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: Listen events

    private func shortcutEnableMonitor() {
        let delayInterval: TimeInterval        = 0.3

        let shortcutActivateHandler = { (event: NSEvent) in
            let anewShortcutInterval: TimeInterval = defaults[.DelayInterval]
            // 防止异常的用户默认值越界崩溃（正常值是弹出框索引 0-3）
            let deactivateIndex = min(max(defaults[.DeactivateKey], 0), MASShortcut.supportedModifiers.count - 1)
            let deactivateKey = MASShortcut.supportedModifiers[deactivateIndex]
            let allModifiers: NSEvent.ModifierFlags = [.shift, .control, .option, .command]

            // 边沿检测 + 要求停用键是唯一按着的修饰键：
            // 否则按住 Cmd 打字时敲击 Shift 也会被当成「按下 Shift」
            let containsDeactivate = event.modifierFlags.intersection(deactivateKey) == deactivateKey
            let isPressed = event.modifierFlags.intersection(allModifiers) == deactivateKey

            // flag 跟踪停用键的物理按下状态；触发则要求它是唯一修饰键的按下沿
            guard isPressed, !self.isDeactivateModifierPressed, defaults[.EnableDeactivateKey] else {
                self.isDeactivateModifierPressed = containsDeactivate
                return
            }
            self.isDeactivateModifierPressed = true

            if self.isGoingToDisableShortcut {
                self.isGoingToDisableShortcut = false

                // 失效可能尚未触发的另一分支定时器，避免状态错乱
                self.delayTimer?.invalidate()
                self.delayTimer = nil

                ShortcutMonitor.unregister()
                defaults[.EnableShortcut] = false

                self.anewShortcutTimer = Timer(timeInterval: anewShortcutInterval,
                                               target: self,
                                               selector: #selector(self.anewShortcutEnable),
                                               userInfo: nil,
                                               repeats: false)
                RunLoop.current.add(self.anewShortcutTimer!, forMode: RunLoop.Mode.common)
            } else {
                self.isGoingToDisableShortcut = true

                self.anewShortcutTimer?.invalidate()
                self.anewShortcutTimer = nil

                self.delayTimer = Timer(timeInterval: delayInterval,
                                        target: self,
                                        selector: #selector(self.checkShortcutEnable(_:)),
                                        userInfo: nil,
                                        repeats: false)
                RunLoop.current.add(self.delayTimer!, forMode: RunLoop.Mode.common)
            }
        }

        NSEvent.addGlobalMonitorForEvents(matching: [.flagsChanged], handler: { (event) in
            shortcutActivateHandler(event)
        })

        NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged], handler: { (event) -> NSEvent? in
            shortcutActivateHandler(event)
            return event
        })
    }

    @objc private func checkShortcutEnable(_ timer: Timer) {
        delayTimer?.invalidate()
        delayTimer = nil

        isGoingToDisableShortcut = false
    }

    @objc private func anewShortcutEnable(_ timer: Timer) {
        anewShortcutTimer?.invalidate()
        anewShortcutTimer = nil

        defaults[.EnableShortcut] = true
        ShortcutMonitor.register()
    }

}
