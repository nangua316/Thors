//
//  MainView.swift
//  Thor
//
//  SwiftUI 重写的主窗口：快捷键列表 + 设置
//

import SwiftUI

struct MainView: View {
    var body: some View {
        TabView {
            ShortcutListView()
                .tabItem {
                    Label("Shortcuts", systemImage: "keyboard")
                }
            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape")
                }
        }
        .frame(minWidth: 560, minHeight: 440)
        .padding(.top, 8)
    }
}
