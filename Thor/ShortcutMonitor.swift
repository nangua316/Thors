//
//  ShortcutMonitor.swift
//  Thor
//
//  Created by Alvin on 5/14/16.
//  Copyright © 2016 AlvinZhu. All rights reserved.
//

import Foundation
import Cocoa
import MASShortcut

struct ShortcutMonitor {

    static func register() {
        let apps = AppsManager.manager.selectedApps
        for app in apps where app.shortcut != nil {
            MASShortcutMonitor.shared().register(app.shortcut, withAction: {
                guard defaults[.EnableShortcut] else { return }

                if app.isApplication {
                    if let frontmostAppIdentifier = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
                        let targetAppIdentifier = Bundle(url: app.appBundleURL)?.bundleIdentifier,
                        frontmostAppIdentifier == targetAppIdentifier {
                        NSRunningApplication.runningApplications(withBundleIdentifier: frontmostAppIdentifier).first?.hide()
                    } else {
                        if #available(macOS 10.15, *) {
                            let configuration = NSWorkspace.OpenConfiguration()
                            configuration.activates = true
                            NSWorkspace.shared.openApplication(at: app.appBundleURL,
                                                               configuration: configuration) { _, error in
                                if let error = error {
                                    NSLog("ERROR: \(error)")
                                }
                            }
                        } else {
                            NSWorkspace.shared.launchApplication(app.appBundleURL.lastPathComponent)
                        }
                    }
                } else {
                    // 文件/文件夹：用默认程序打开（文件夹在 Finder 中打开）
                    NSWorkspace.shared.open(app.appBundleURL)
                }
            })
        }
    }

    static func unregister() {
        let apps = AppsManager.manager.selectedApps
        for app in apps where app.shortcut != nil {
            MASShortcutMonitor.shared().unregisterShortcut(app.shortcut)
        }
    }

}
