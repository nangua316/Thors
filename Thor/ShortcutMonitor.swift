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
                    if app.appBundleURL.hasDirectoryPath {
                        // 文件夹：和应用一样的开/关切换——
                        // 该文件夹的 Finder 窗口已在前台则关闭，否则打开并前置
                        toggleFolderWindow(app.appBundleURL)
                    } else {
                        // 文件：用默认程序打开
                        NSWorkspace.shared.open(app.appBundleURL)
                    }
                }
            })
        }
    }

    /// 文件夹的开/关切换。
    /// 通过 Finder AppleScript 实现（首次触发时系统会弹一次"允许控制 Finder"的授权框）；
    /// 未授权或脚本失败时回退为直接打开，保证快捷键永远有响应。
    private static func toggleFolderWindow(_ url: URL) {
        // AppleScript 字符串转义：先转义反斜杠本身，再转义双引号
        // （顺序不能反，否则会把转义产生的反斜杠再次转义）
        let escapedPath = url.path
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let source = """
        tell application "Finder"
            set theAlias to POSIX file "\(escapedPath)" as alias
            if (count of windows) > 0 and (target of front window as alias) = theAlias then
                close front window
            else
                open theAlias
                activate
            end if
        end tell
        """

        guard let script = NSAppleScript(source: source) else {
            NSWorkspace.shared.open(url)
            return
        }

        var error: NSDictionary?
        script.executeAndReturnError(&error)
        // 未授权（-1743）或脚本失败时回退为直接打开，保证快捷键永远有响应。
        // 注意：Info.plist 必须声明 NSAppleEventsUsageDescription，
        // 否则系统会静默拒绝（不弹授权框），这里将永远走兜底。
        if error != nil {
            NSWorkspace.shared.open(url)
        }
    }

    static func unregister() {
        let apps = AppsManager.manager.selectedApps
        for app in apps where app.shortcut != nil {
            MASShortcutMonitor.shared().unregisterShortcut(app.shortcut)
        }
    }

}
