//
//  StatusItemController.swift
//  Thor
//
//  Created by Alvin on 5/12/16.
//  Copyright © 2016 AlvinZhu. All rights reserved.
//

import Cocoa

class StatusItemController: NSObject, NSMenuDelegate {

    // MARK: Properties

    var statusItem: NSStatusItem?

    @IBOutlet weak var statusMenu: NSMenu!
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
        sharedAppDelegate?.showMainWindow()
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
        statusItem?.menu = statusMenu

        // 隐藏「检查更新」菜单项（自动更新已禁用）
        updateMenuItem.isHidden = true
    }

}
