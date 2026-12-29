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
    var recordingIndex: Int?
    var recordingAppURL: URL? {
        didSet {
            objectWillChange.send()
        }
    }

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

    var registrationFailures = [URL: Set<String>]() {
        didSet { if oldValue != registrationFailures { objectWillChange.send() } }
    }
    @Published var errorMessage: String?
    private var unreadableStore = false

    override init() {
        super.init()
        let file = URL(fileURLWithPath: selectedAppsFilePath)
        let legacy = file.deletingPathExtension()
        if FileManager.default.fileExists(atPath: file.path) {
            loadApps(from: file, importing: false)
        } else if FileManager.default.fileExists(atPath: legacy.path) {
            loadApps(from: legacy, importing: false)
        }
    }

    private func persistChanges() {
        if !saveData(to: selectedAppsFilePath) {
            errorMessage = "Could not save shortcuts. Check the destination and available disk space.".localized()
        }
        ShortcutMonitor.register()
    }

    func save(_ app: AppModel?, shortcut: MASShortcut?) {
        guard let app else { return }
        if let existing = selectedApps.first(where: { $0 == app }) {
            if let shortcut {
                _ = setShortcut(shortcut, for: existing, at: existing.shortcuts.indices.first)
            }
            return
        }
        if let shortcut {
            guard !selectedApps.contains(where: { $0.shortcuts.contains(shortcut) }) else { return }
            app.shortcut = shortcut
        }
        selectedApps.append(app)
        persistChanges()
    }

    @discardableResult
    func setShortcut(_ shortcut: MASShortcut, for app: AppModel, at index: Int?) -> Bool {
        guard selectedApps.contains(where: { $0 === app }), !shortcut.toString().isEmpty else { return false }
        if let index {
            guard app.shortcuts.indices.contains(index) else { return false }
            if app.shortcuts[index] == shortcut { return true }
        }
        guard !selectedApps.contains(where: { $0.shortcuts.contains(shortcut) }) else { return false }
        objectWillChange.send()
        if let index { app.shortcuts[index] = shortcut }
        else { app.shortcuts.append(shortcut) }
        persistChanges()
        return true
    }

    func removeShortcut(_ app: AppModel, at index: Int) {
        guard app.shortcuts.indices.contains(index) else { return }
        objectWillChange.send()
        app.shortcuts.remove(at: index)
        persistChanges()
    }

    func clearShortcut(_ app: AppModel) {
        guard !app.shortcuts.isEmpty else { return }
        objectWillChange.send()
        app.shortcuts.removeAll()
        persistChanges()
    }

    func delete(_ index: Int) {
        guard selectedApps.indices.contains(index) else { return }
        selectedApps.remove(at: index)
        persistChanges()
    }

    static func decodeApps(_ data: Data) throws -> [AppModel] {
        let apps: [AppModel]
        if data.starts(with: Data("bplist".utf8)) {
            guard let records = try NSKeyedUnarchiver.unarchivedObject(
                ofClasses: [NSDictionary.self, NSArray.self, NSString.self, MASShortcut.self], from: data
            ) as? [NSDictionary] else { throw CocoaError(.fileReadCorruptFile) }
            apps = try records.map {
                guard let app = AppModel(dict: $0) else { throw CocoaError(.fileReadCorruptFile) }
                return app
            }
        } else {
            guard let records = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                throw CocoaError(.fileReadCorruptFile)
            }
            apps = try records.map {
                guard let app = AppModel(jsonValue: $0) else { throw CocoaError(.fileReadCorruptFile) }
                return app
            }
        }
        var owners = [MASShortcut: URL]()
        var targets = [URL: AppModel]()
        var result = [AppModel]()
        for app in apps {
            for key in app.shortcuts {
                if let owner = owners[key], owner != app.appBundleURL {
                    throw CocoaError(.fileReadCorruptFile)
                }
                owners[key] = app.appBundleURL
            }
            if let target = targets[app.appBundleURL] {
                for key in app.shortcuts where !target.shortcuts.contains(key) {
                    target.shortcuts.append(key)
                }
            } else {
                targets[app.appBundleURL] = app
                result.append(app)
            }
        }
        return result
    }

    func loadApps(from file: URL, importing: Bool = true) {
        do {
            let apps = try Self.decodeApps(Data(contentsOf: file))
            if importing {
                // Commit atomically before changing either the UI or the registered actions.
                try Self.write(apps, to: URL(fileURLWithPath: selectedAppsFilePath))
                ShortcutMonitor.unregister()
            }
            unreadableStore = false
            selectedApps = apps
            if importing { ShortcutMonitor.register() }
        } catch {
            if !importing { unreadableStore = true }
            errorMessage = "Could not load shortcuts. Check the file and try again.".localized()
        }
    }

    /// SwiftUI 拖拽排序语义（fromOffsets/toOffset）
    func move(from source: IndexSet, to destination: Int) {
        var apps = selectedApps
        apps.move(fromOffsets: source, toOffset: destination)
        selectedApps = apps

        if !saveData(to: selectedAppsFilePath) {
            errorMessage = "Could not save shortcuts. Check the destination and available disk space.".localized()
        }
    }

    static func write(_ apps: [AppModel], to url: URL) throws {
        let data = try JSONSerialization.data(withJSONObject: apps.map { $0.encodeToJSONValue() })
        try data.write(to: url, options: .atomic)
    }

    func saveData(to path: String) -> Bool {
        // Never overwrite a store that failed to load with an empty or partial list.
        if unreadableStore && path == selectedAppsFilePath { return false }
        do {
            try Self.write(selectedApps, to: URL(fileURLWithPath: path))
            return true
        } catch {
            return false
        }
    }
}
