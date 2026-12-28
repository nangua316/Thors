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
import OSLog

struct ShortcutMonitor {

    // Keep the actual registrations independent of the mutable model. Replacing an
    // import must release old callbacks even if the same key now targets another URL.
    private static var registered = [URL: MASShortcut]()
    static var recordingHandler: ((MASShortcut) -> Void)?
    static var temporarilyDisabled = false {
        didSet { if oldValue != temporarilyDisabled { register() } }
    }

    static func register() {
        let manager = AppsManager.manager
        guard defaults[.EnableShortcut], !temporarilyDisabled else {
            unregister()
            return
        }
        let desired = manager.selectedApps.reduce(into: [URL: MASShortcut]()) {
            $0[$1.appBundleURL] = $1.shortcut
        }
        for (url, key) in registered where desired[url] != key {
            MASShortcutMonitor.shared().unregisterShortcut(key)
            registered[url] = nil
        }
        var failed = Set<URL>()
        for app in manager.selectedApps {
            let url = app.appBundleURL
            guard registered[url] == nil, let key = app.shortcut else { continue }
            let ok = MASShortcutMonitor.shared().register(key, withAction: { [weak app] in
                guard let app, registered[url] == key, defaults[.EnableShortcut] else { return }
                if let recordingHandler {
                    recordingHandler(key)
                } else {
                    performAction(for: app)
                }
            })
            if ok { registered[url] = key } else { failed.insert(url) }
        }
        manager.registrationFailures = failed
    }

    static func unregister() {
        for key in registered.values { MASShortcutMonitor.shared().unregisterShortcut(key) }
        registered.removeAll()
        AppsManager.manager.registrationFailures = []
    }

    /// 快捷键和菜单栏弹层共用的目标打开/切换逻辑。
    /// 热键是否启用由调用方决定：键盘热键受开关控制，弹层手动点击始终可用。
    static func performAction(for app: AppModel) {
        if app.isApplication {
            if let frontmostAppIdentifier = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
                let targetAppIdentifier = app.cachedBundleIdentifier,
                frontmostAppIdentifier == targetAppIdentifier {
                NSWorkspace.shared.frontmostApplication?.hide()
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
                // 该文件夹的 Finder 窗口已在前台（Finder 本身是活动应用）则关闭，否则打开并前置。
                // 注意必须要求 Finder frontmost：否则在其他应用里按快捷键时，
                // 会把后台已打开的文件夹窗口直接关掉，而不是带到前台
                toggleFolderWindow(app.appBundleURL)
            } else {
                // 文件：用默认程序打开
                NSWorkspace.shared.open(app.appBundleURL)
            }
        }
    }

    // Finder can stall while mounting a volume or waiting for automation permission.
    // Run scripts in order, away from AppKit, and pass the path as data.
    static let folderScript = """
    on run argv
        set destination to POSIX file (item 1 of argv) as alias
        with timeout of 3 seconds
            tell application "Finder"
                if frontmost and (count of windows) > 0 and (target of front window as alias) = destination then
                    close front window
                else
                    open destination
                    activate
                end if
            end tell
        end timeout
    end run
    """
    private static let finderQueue = DispatchQueue(label: "Thors.Finder", qos: .userInitiated)

    private static func toggleFolderWindow(_ url: URL) {
        finderQueue.async {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", folderScript, url.path]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            do {
                try process.run()
                process.waitUntilExit()
                if process.terminationStatus == 0 { return }
            } catch {
                Logger.shortcut.error("Could not run Finder script: \(error.localizedDescription)")
            }
            DispatchQueue.main.async { NSWorkspace.shared.open(url) }
        }
    }

}
