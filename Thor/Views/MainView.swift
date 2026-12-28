//
//  MainView.swift
//  Thor
//
//  SwiftUI 重写的主窗口：快捷键列表 + 设置
//

import SwiftUI

enum MainTab: Hashable {
    case shortcuts
    case globalShortcuts
    case settings
}

/// 主窗口标签状态由 AppDelegate 持有，菜单栏齿轮可指定直达设置页
final class MainViewState: ObservableObject {
    @Published var selectedTab: MainTab = .shortcuts
}

struct MainView: View {
    @ObservedObject private var manager = AppsManager.manager
    @ObservedObject var state: MainViewState

    var body: some View {
        TabView(selection: $state.selectedTab) {
            ShortcutListView()
                .tabItem {
                    Label("My Shortcuts", systemImage: "keyboard")
                }
                .tag(MainTab.shortcuts)
            GlobalShortcutsView()
                .tabItem {
                    Label("System Shortcuts", systemImage: "command.square")
                }
                .tag(MainTab.globalShortcuts)
            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape")
                }
                .tag(MainTab.settings)
        }
        .frame(minWidth: 560, minHeight: 440)
        .padding(.top, 8)
        .alert("Shortcuts", isPresented: Binding(
            get: { manager.errorMessage != nil },
            set: { if !$0 { manager.errorMessage = nil } }
        )) { Button("OK") {} } message: {
            Text(manager.errorMessage ?? "")
        }
    }
}
