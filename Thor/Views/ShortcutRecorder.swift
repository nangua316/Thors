//
//  ShortcutRecorder.swift
//  Thor
//
//  纯 SwiftUI 的快捷键录制器：
//  点击按钮进入监听状态 → 直接按组合键完成录制
//  Esc 取消，Delete 清除，录制期间将已注册的全局快捷键转发给录制器（避免误触发）
//

import SwiftUI
import MASShortcut
import Carbon.HIToolbox

struct ShortcutRecorder: View {
    let app: AppModel

    // 注意：@State 必须全部集中声明在结构体顶部（成员顺序），
    // 分散在计算属性之间会触发 Swift 编译器 init accessors 的 bug
    @State private var conflictName: String?
    @State private var conflictTask: Task<Void, Never>?

    @Environment(\.colorScheme) private var colorScheme

    /// 订阅管理器：shortcut 是 AppModel 上的普通属性，SwiftUI 观察不到，
    /// 必须通过 AppsManager 的 objectWillChange 驱动刷新，
    @ObservedObject private var manager = AppsManager.manager

    private var index: Int? { manager.recordingIndex }
    private var isListening: Bool { manager.recordingAppURL == app.appBundleURL }

    /// 同一时间只允许一个录制器处于监听状态，按键监视器也只有一个，
    /// 放静态变量里，不随视图的创建/销毁丢失
    private static var activeEventMonitor: Any?

    private static func removeActiveEventMonitor() {
        if let monitor = activeEventMonitor {
            NSEvent.removeMonitor(monitor)
            activeEventMonitor = nil
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            VStack(spacing: 5) {
                ForEach(app.shortcuts.indices, id: \.self) { i in
                    if app.shortcuts.indices.contains(i) {
                        let key = app.shortcuts[i]
                        HStack(spacing: 5) {
                            if manager.registrationFailures[app.appBundleURL]?.contains(key.toString()) == true {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.orange)
                                    .help("Could not register this shortcut. Choose another combination.")
                            }
                            chip(key.displayLabel, at: i)
                            Button {
                                stopListening()
                                manager.removeShortcut(app, at: i)
                            } label: {
                                Image(systemName: "xmark.circle").frame(width: 20, height: 25)
                            }
                            .buttonStyle(.borderless)
                            .help("Remove Shortcut")
                            .accessibilityLabel(Text("Remove Shortcut") + Text(" " + key.displayLabel))
                        }
                    }
                }
                if app.shortcuts.isEmpty || (isListening && index == nil) {
                    chip("Click to Record".localized(), at: nil)
                }
            }
            if !app.shortcuts.isEmpty {
                Button { toggleListening(at: nil) } label: {
                    Image(systemName: isListening && index == nil ? "minus.circle" : "plus.circle")
                        .frame(width: 22, height: 25)
                }
                .buttonStyle(.borderless)
                .help(isListening && index == nil ? "Cancel".localized() : "Add Shortcut".localized())
                .accessibilityLabel(Text(isListening && index == nil ? "Cancel".localized() : "Add Shortcut".localized()))
            }
        }
        .frame(width: 200)
        .padding(.vertical, 2)
        .onDisappear { stopListening() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            stopListening()
        }
    }

    private func chip(_ label: String, at slot: Int?) -> some View {
        let active = isListening && index == slot
        let gray = colorScheme == .dark ? Color(white: 0.28) : Color(white: 0.94)
        let text = conflictName.map { String(format: "Taken by %@".localized(), $0) } ?? "Press Shortcut".localized()
        return Text(active ? text : label)
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: 25)
            .foregroundStyle(active ? Color.white : Color.primary)
            .background(active ? (conflictName == nil ? Color.accentColor : Color.red) : gray, in: RoundedRectangle(cornerRadius: 5))
            .contentShape(Rectangle())
            .onTapGesture { toggleListening(at: slot) }
            .accessibilityLabel(Text(String(format: "Shortcut for %@".localized(), app.appDisplayName)))
            .accessibilityValue(Text(active ? text : label))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { toggleListening(at: slot) }
            .help("Click to record; Esc cancels, Delete clears.")
    }

    private func toggleListening(at slot: Int?) {
        if isListening && index == slot {
            stopListening()
            return
        }
        conflictTask?.cancel()
        conflictName = nil
        manager.recordingIndex = slot
        ShortcutRecorder.removeActiveEventMonitor()
        manager.recordingAppURL = app.appBundleURL

        // Carbon consumes registered key presses before the local monitor sees them.
        // Route those presses to the same validator without releasing other bindings.
        ShortcutMonitor.recordingHandler = { shortcut in
            guard self.isListening else { return }
            self.accept(shortcut)
        }
        ShortcutRecorder.activeEventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            self.handleKey(event)
            // 吞掉按键，防止输入到其他控件
            return nil
        }
    }

    private func stopListening() {
        guard isListening else { return }
        ShortcutMonitor.recordingHandler = nil
        manager.recordingAppURL = nil
        manager.recordingIndex = nil
        conflictTask?.cancel()
        ShortcutRecorder.removeActiveEventMonitor()
        conflictName = nil
    }

    private func handleKey(_ event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])

        // Esc：取消录制
        if event.keyCode == kVK_Escape && modifiers.isEmpty {
            stopListening()
            return
        }

        // Delete（无修饰键）：清除已设置的快捷键
        if (event.keyCode == kVK_Delete || event.keyCode == kVK_ForwardDelete) && modifiers.isEmpty {
            if let index { manager.removeShortcut(app, at: index) }
            stopListening()
            return
        }

        // 用 MASShortcutValidator 校验（自带规则：允许 F 键无修饰键、
        // 拒绝纯修饰键等），非法组合直接忽略
        let shortcut = MASShortcut(keyCode: Int(event.keyCode), modifierFlags: modifiers)
        guard MASShortcut.keycodeMap[Int(event.keyCode)] != nil,
              MASShortcutValidator.shared().isShortcutValid(shortcut) else {
            NSSound.beep()
            return
        }

        accept(shortcut)
    }

    private func accept(_ shortcut: MASShortcut) {
        if manager.setShortcut(shortcut, for: app, at: index) {
            stopListening()
            return
        }
        guard let conflict = manager.selectedApps.first(where: { $0.shortcuts.contains(shortcut) }) else {
            stopListening()
            return
        }
        conflictName = conflict.appDisplayName
        conflictTask?.cancel()
        conflictTask = Task {
            do { try await Task.sleep(nanoseconds: 2_500_000_000) } catch { return }
            conflictName = nil
        }
    }
}
