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

    /// 当前条目的最新快捷键（以 AppsManager 为准）
    private var shortcut: MASShortcut? {
        app.shortcut
    }

    /// 是否正在监听：以 AppsManager 单例为准（而非 @State），
    /// 列表整体重建（右键菜单/切标签/窗口操作都会触发）时状态不丢
    private var isListening: Bool {
        manager.recordingAppURL == app.appBundleURL
    }

    /// 同一时间只允许一个录制器处于监听状态，按键监视器也只有一个，
    /// 放静态变量里，不随视图的创建/销毁丢失
    private static var activeEventMonitor: Any?

    private static func removeActiveEventMonitor() {
        if let monitor = activeEventMonitor {
            NSEvent.removeMonitor(monitor)
            activeEventMonitor = nil
        }
    }

    /// 按钮底色（统一自制胶囊外观，不依赖系统 ButtonStyle）：
    /// 平时浅灰底；录制中蓝色；冲突时红色
    private var chipBackground: Color {
        if isListening {
            return conflictName != nil
                ? Color(red: 0.72, green: 0.19, blue: 0.19)
                : .accentColor
        }
        return colorScheme == .dark ? Color(white: 0.28) : Color(white: 0.94)
    }

    /// 文字色：彩色底（录制/冲突）用白字，灰底按外观模式取黑/白
    private var chipForeground: Color {
        if isListening { return .white }
        return colorScheme == .dark ? .white : .black
    }

    var body: some View {
        Group {
            if isListening, let name = conflictName {
                // 冲突提示直接显示在按钮上，比弹窗更显眼
                Text("Taken by \(name)")
            } else {
                Text(isListening ? "Press Shortcut".localized()
                                 : (shortcut?.description ?? "Click to Record".localized()))
            }
        }
        .lineLimit(1)
        // 所有行的快捷键按钮统一固定宽度，列对齐更美观
        .frame(width: 170)
        .padding(.horizontal, 10)
        // 垂直内边距控制在字高的 ~28%（macOS 列表内嵌控件的常规比例），
        // 胶囊视觉高度 ≈25pt，与图标可见主体齐平，不压过行内主元素
        .padding(.vertical, 4.5)
        .foregroundStyle(chipForeground)
        .background(chipBackground, in: RoundedRectangle(cornerRadius: 5))
        // 点击热区：必须用 Text + onTapGesture——.plain 的 Button 在 macOS 上
        // 热区只有文字大小（只有正中央能点），contentShape 对它无效；
        // 手势 + contentShape 则让整个胶囊区域都可点
        .contentShape(RoundedRectangle(cornerRadius: 5))
        .onTapGesture { toggleListening() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(String(format: "Shortcut for %@".localized(), app.appDisplayName)))
        .accessibilityValue(Text(isListening ? "Press Shortcut".localized() : (shortcut?.description ?? "Click to Record".localized())))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { toggleListening() }
        .help("Click to record; Esc cancels, Delete clears.")
        .onHover { inside in
            if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
        }
        .padding(.vertical, 2)
        .onDisappear { stopListening() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            stopListening()
        }
    }

    // MARK: Listening

    private func toggleListening() {
        if isListening {
            stopListening()
        } else {
            startListening()
        }
    }

    private func startListening() {
        // 先停掉另一个可能正在监听的录制器，避免同时安装两个按键监视器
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
        conflictTask?.cancel()
        ShortcutRecorder.removeActiveEventMonitor()
        conflictName = nil
        ShortcutMonitor.register()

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
            AppsManager.manager.clearShortcut(app)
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
        // 与其他条目冲突检测：同样的组合键不能绑定到多个目标
        if let conflict = AppsManager.manager.selectedApps.first(where: {
            $0 != app && $0.shortcut != nil
                && $0.shortcut!.keyCode == shortcut.keyCode
                && $0.shortcut!.modifierFlags == shortcut.modifierFlags
        }) {
            conflictName = conflict.appDisplayName
            // 2.5 秒后自动消失，期间保持监听让用户直接按新组合键
            conflictTask?.cancel()
            conflictTask = Task {
                do { try await Task.sleep(nanoseconds: 2_500_000_000) } catch { return }
                conflictName = nil
            }
            return
        }

        AppsManager.manager.save(app, shortcut: shortcut)
        stopListening()
    }
}
