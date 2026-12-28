//
//  StatusItemController.swift
//  Thor
//
//  Created by Alvin on 5/12/16.
//  Copyright © 2016 AlvinZhu. All rights reserved.
//

import Cocoa
import SwiftUI

class StatusItemController: NSObject, NSMenuDelegate, NSWindowDelegate {

    // MARK: Properties

    var statusItem: NSStatusItem?

    private var popoverEventMonitors = [Any]()
    /// 显式维护展开状态，确保再次点击锤子可可靠切换开关
    private var isShortcutPanelOpen = false

    /// 左键弹层使用非激活 Panel。
    /// .accessory + Stage Manager/桌面场景下，NSPopover 可能首次点击不显示；
    /// .nonactivatingPanel 不依赖应用激活状态，显示更可靠。
    private lazy var shortcutPanel: NSPanel = {
        let panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.acceptsMouseMovedEvents = true
        panel.delegate = self
        panel.contentViewController = NSHostingController(rootView: StatusPopoverView(
            openShortcutSettings: { [weak self] in
                self?.closeShortcutPanel()
                sharedAppDelegate?.showMainWindow(select: .shortcuts)
            },
            selectApp: { [weak self] app in
                self?.closeShortcutPanel()
                ShortcutMonitor.performAction(for: app)
            }
        ))
        return panel
    }()

    // statusItem.menu 必须为空以使用自定义左键弹层，因此这里需要强引用保留右键菜单
    @IBOutlet var statusMenu: NSMenu!
    @IBOutlet weak var versionMenuItem: NSMenuItem!
    @IBOutlet weak var updateMenuItem: NSMenuItem!
    @IBOutlet weak var toggleEnableStateMenuItem: NSMenuItem!

    // MARK: NSMenuDelegate

    func menuWillOpen(_ menu: NSMenu) {
        versionMenuItem.title = NSApplication.formattedVersion()
        var enableStateMenuItemTitle = NSLocalizedString("Enable Shortcuts", comment: "Enable Shortcuts")
        if defaults[.EnableShortcut] {
            enableStateMenuItemTitle = NSLocalizedString("Disable Shortcuts", comment: "Disable Shortcuts")
        }
        toggleEnableStateMenuItem.title = enableStateMenuItemTitle
    }

    // MARK: Actions

    @IBAction func showApps(_ sender: AnyObject) {
        sharedAppDelegate?.showMainWindow(select: .shortcuts)
    }

    @IBAction func privacyPolicy(_ sender: Any) {
        NSWorkspace.shared.open(URL(string: "https://github.com/gbammc/Thor/blob/master/privacy.md")!)
    }

    @IBAction func toggleEnableState(_ sender: Any) {
        let enable = !defaults[.EnableShortcut]
        defaults[.EnableShortcut] = enable

        if enable {
            ShortcutMonitor.register()
        } else {
            ShortcutMonitor.unregister()
        }
    }

    @IBAction func quit(_ sender: AnyObject) {
        NSApp.terminate(self)
    }

    // MARK: Status bar

    func showInMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem?.button?.image = NSImage(named: "menu-item")
        statusItem?.button?.target = self
        statusItem?.button?.action = #selector(statusItemClicked(_:))
        statusItem?.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        // menu 必须留空，否则左键会被系统直接用于弹出菜单，无法展示自定义弹层
        statusItem?.menu = nil

        // 隐藏「检查更新」菜单项（自动更新已禁用）
        updateMenuItem.isHidden = true
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            closeShortcutPanel()
            presentStatusMenu()
        } else {
            toggleShortcutPanel()
        }
    }

    /// 在状态栏按钮位置直接弹出原菜单，左键仍由自定义弹层处理
    private func presentStatusMenu() {
        guard let button = statusItem?.button else { return }
        statusMenu.popUp(positioning: nil, at: .zero, in: button)
    }

    private func toggleShortcutPanel() {
        guard let button = statusItem?.button else { return }

        if isShortcutPanelOpen {
            closeShortcutPanel()
            return
        }

        let itemCount = AppsManager.manager.selectedApps.filter { $0.shortcut != nil }.count
        guard let frame = panelFrame(for: button, itemCount: itemCount) else { return }
        shortcutPanel.setFrame(frame, display: true)
        // 非激活面板可以直接成为 key window，无需 NSApp.activate，
        // 因而也不会触发 applicationWillBecomeActive 连带打开主窗口
        shortcutPanel.makeKeyAndOrderFront(nil)
        isShortcutPanelOpen = true
        startPopoverEventMonitors()
    }

    /// 将弹层放在锤子下方，并限制在当前屏幕可见范围内
    private func panelFrame(for button: NSStatusBarButton, itemCount: Int) -> NSRect? {
        guard let buttonRect = statusButtonScreenFrame(for: button),
              let buttonWindow = button.window else { return nil }
        let visibleFrame = (buttonWindow.screen ?? NSScreen.screens.first)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let size = NSSize(
            width: StatusPopoverView.width,
            height: StatusPopoverView.contentHeight(for: itemCount)
        )
        let x = min(
            max(buttonRect.midX - size.width / 2, visibleFrame.minX + 8),
            visibleFrame.maxX - size.width - 8
        )
        let y = max(buttonRect.minY - size.height - 4, visibleFrame.minY + 8)
        return NSRect(origin: NSPoint(x: x, y: y), size: size)
    }

    private func statusButtonScreenFrame(for button: NSStatusBarButton) -> NSRect? {
        guard let buttonWindow = button.window else { return nil }
        return buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
    }

    // MARK: 点击弹层外部自动关闭

    private func startPopoverEventMonitors() {
        stopPopoverEventMonitors()

        let mouseButtons: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]

        // 点击其他应用或桌面；锤子区域除外，否则第二次点击会先关后开
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: mouseButtons, handler: { [weak self] _ in
            guard let self = self else { return }
            let mouseLocation = NSEvent.mouseLocation
            if let button = self.statusItem?.button,
               let buttonFrame = self.statusButtonScreenFrame(for: button),
               buttonFrame.contains(mouseLocation) {
                return
            }
            DispatchQueue.main.async {
                self.closeShortcutPanel()
            }
        }) {
            popoverEventMonitors.append(monitor)
        }

        // 点击本应用的其他窗口；弹层内部和锤子本身不拦截，由各自控件处理
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: mouseButtons, handler: { [weak self] event in
            guard let self = self else { return event }
            let mouseLocation = NSEvent.mouseLocation
            if self.shortcutPanel.frame.contains(mouseLocation) {
                return event
            }
            // 用屏幕坐标识别锤子点击，避免 mouseDown 先关、mouseUp 又重开
            if let button = self.statusItem?.button,
               let buttonFrame = self.statusButtonScreenFrame(for: button),
               buttonFrame.contains(mouseLocation) {
                return event
            }
            if event.window == self.statusItem?.button?.window {
                return event
            }
            self.closeShortcutPanel()
            return event
        }) {
            popoverEventMonitors.append(monitor)
        }

        // Esc 关闭弹层，其他按键照常传递
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard event.keyCode == 53 else { return event } // Esc
            self?.closeShortcutPanel()
            return nil
        }) {
            popoverEventMonitors.append(monitor)
        }
    }

    private func closeShortcutPanel() {
        guard isShortcutPanelOpen else { return }
        isShortcutPanelOpen = false
        shortcutPanel.close()
        stopPopoverEventMonitors()
    }

    private func stopPopoverEventMonitors() {
        popoverEventMonitors.forEach { NSEvent.removeMonitor($0) }
        popoverEventMonitors.removeAll()
    }

    func windowWillClose(_ notification: Notification) {
        isShortcutPanelOpen = false
        stopPopoverEventMonitors()
    }

}
