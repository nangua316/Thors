//
//  AppsManager.swift
//  Thor
//
//  Created by AlvinZhu on 4/18/16.
//  Copyright © 2016 AlvinZhu. All rights reserved.
//

import Foundation
import MASShortcut
import OSLog

class AppsManager: NSObject, ObservableObject {

    // MARK: Properties

    static let manager = AppsManager()

    /// didSet 里发出 objectWillChange，驱动 SwiftUI 列表刷新
    @objc dynamic var selectedApps = [AppModel]() {
        didSet {
            objectWillChange.send()
        }
    }

    /// 当前正在录制快捷键的条目 URL（同一时间只允许一个）。
    /// 必须放在单例里而不是录制视图的 @State——SwiftUI List 会整体重建
    /// （右键菜单、切标签等都会触发），@State 会丢，导致「点了没反应」
    var recordingAppURL: URL? {
        didSet {
            objectWillChange.send()
        }
    }

    private var closure: (([AppModel]) -> Void)!

    private var selectedAppsFilePath: String {
        let dir = NSSearchPathForDirectoriesInDomains(.applicationSupportDirectory, .userDomainMask, true).first

        // 用 bundle ID 作为目录名，确保各版本（Thor / Thors / ThorsDev）数据完全隔离，
        // 不能再用 CFBundleName——名称相近时会意外共用数据目录
        let appName = Bundle.main.bundleIdentifier
            ?? (Bundle.main.infoDictionary?["CFBundleName"] as? String)
            ?? "Thors"

        guard let appSupportDir = dir else {
            return ""
        }

        let appDir = appSupportDir.appendingPathComponent(appName)
        if !FileManager.default.fileExists(atPath: appDir) {
            _ = try? FileManager.default.createDirectory(atPath: appDir, withIntermediateDirectories: true)
        }

        return appDir.appendingPathComponent("apps.json")
    }

    // MARK: Life cycle

    override init() {
        super.init()

        loadApps(from: selectedAppsFilePath)
    }

    // MARK: Actions

    func save(_ app: AppModel?, shortcut: MASShortcut?) {
        guard let app = app else { return }

        ShortcutMonitor.unregister()
        // 属性级修改不触发 selectedApps 的 didSet，需手动通知 SwiftUI 刷新
        objectWillChange.send()

        if let existedApp = selectedApps.filter({ $0 == app }).first {
            // 已存在：仅在明确传入了新快捷键时更新，避免「重复添加」把原快捷键清空
            if let shortcut = shortcut {
                existedApp.shortcut = shortcut
            }
        } else {
            app.shortcut = shortcut
            selectedApps.append(app)
        }

        // 无论写盘成功与否都要恢复快捷键注册，
        // 否则写盘失败会导致所有全局快捷键静默失效
        _ = saveData(to: selectedAppsFilePath)
        ShortcutMonitor.register()
    }

    /// 清除单个条目的快捷键（行内「重置」按钮 / 录制时按 Delete）
    func clearShortcut(_ app: AppModel) {
        ShortcutMonitor.unregister()
        // 属性级修改不触发 selectedApps 的 didSet，需手动通知 SwiftUI 刷新
        objectWillChange.send()

        app.shortcut = nil

        _ = saveData(to: selectedAppsFilePath)
        ShortcutMonitor.register()
    }

    func delete(_ index: Int) {
        guard 0 <= index && index < selectedApps.count else { return }

        ShortcutMonitor.unregister()

        selectedApps.remove(at: index)

        _ = saveData(to: selectedAppsFilePath)
        ShortcutMonitor.register()
    }

    func loadApps(from path: String) {
        do {
            var data = try Data(contentsOf: URL(fileURLWithPath: path))
            if let apps = try JSONSerialization.jsonObject(with: data) as? [[String: String]] {
                // 按 URL 去重（SwiftUI List 的 ForEach 要求 id 唯一，重复会导致崩溃）
                var seen = Set<String>()
                selectedApps = apps.compactMap { AppModel(jsonValue: $0) }.filter {
                    seen.insert($0.appBundleURL.absoluteString).inserted
                }
            } else {
                data = try Data(contentsOf: URL(fileURLWithPath: path).deletingPathExtension())
                if let apps = try NSKeyedUnarchiver.unarchivedObject(ofClasses: [NSDictionary.self,
                                                                                 NSArray.self,
                                                                                 NSString.self,
                                                                                 MASShortcut.self],
                                                                     from: data) as? [NSDictionary] {
                    // Backward compatibility
                    selectedApps = apps.compactMap { AppModel(dict: $0) }
                }
            }
            _ = saveData(to: selectedAppsFilePath)
        } catch {
            if #available(macOS 11.0, *) {
                Logger.app.error("can't load with err: \(error.localizedDescription), path: \(path)")
            }
        }
    }

    /// SwiftUI 拖拽排序语义（fromOffsets/toOffset）
    func move(from source: IndexSet, to destination: Int) {
        var apps = selectedApps
        apps.move(fromOffsets: source, toOffset: destination)
        selectedApps = apps

        _ = saveData(to: selectedAppsFilePath)
    }

    func saveData(to path: String) -> Bool {
        do {
            let apps = selectedApps.map { $0.encodeToJSONValue() }
            let encoded = try JSONSerialization.data(withJSONObject: apps, options: [.prettyPrinted, .sortedKeys])
            try encoded.write(to: URL(fileURLWithPath: path), options: [.atomic])
            return true
        } catch {
            if #available(macOS 11.0, *) {
                Logger.app.error("can't save with err: \(error.localizedDescription), path: \(path)")
            }
            return false
        }
    }

}
