//
//  GlobalShortcutsView.swift
//  Thor
//
//  macOS 系统快捷键速查：分类浏览与关键词搜索
//

import SwiftUI

struct GlobalShortcutsView: View {
    @State private var searchText = ""
    @State private var selectedCategory = 0

    private var filteredCatalog: [SystemShortcutCategory] {
        let categories = SystemShortcutCatalog.categories.enumerated().compactMap { index, category -> SystemShortcutCategory? in
            guard selectedCategory == 0 || selectedCategory == index + 1 else { return nil }

            guard !searchText.isEmpty else { return category }
            let items = category.items.filter { item in
                item.action.localized().localizedCaseInsensitiveContains(searchText)
                    || item.action.localizedCaseInsensitiveContains(searchText)
                    || item.keys.localizedCaseInsensitiveContains(searchText)
            }
            return items.isEmpty ? nil : SystemShortcutCategory(title: category.title, items: items)
        }
        return categories
    }

    private var resultCount: Int {
        filteredCatalog.reduce(0) { $0 + $1.items.count }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        TextField("Search system shortcuts".localized(), text: $searchText)
                            .textFieldStyle(.plain)
                            .accessibilityLabel("Search system shortcuts")
                        if !searchText.isEmpty {
                            Button { searchText = "" } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Clear Search")
                            .help("Clear Search")
                        }
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .background(.quaternary.opacity(0.55), in: RoundedRectangle(cornerRadius: 7))

                    Picker("Category".localized(), selection: $selectedCategory) {
                        Text("All".localized()).tag(0)
                        ForEach(Array(SystemShortcutCatalog.categories.enumerated()), id: \.offset) { index, category in
                            Text(category.title.localized()).tag(index + 1)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 142)
                }

                HStack {
                    Text("Default macOS shortcuts. Some can be changed in System Settings > Keyboard > Keyboard Shortcuts.".localized())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    Spacer(minLength: 8)
                    Text(String(format: "%d items".localized(), resultCount))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Divider()

            List(filteredCatalog) { category in
                Section(category.title.localized()) {
                    ForEach(category.items) { item in
                        HStack(spacing: 16) {
                            Text(item.action.localized())
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)

                            Text(item.keys)
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .layoutPriority(2)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .listStyle(.inset)
            .overlay {
                if filteredCatalog.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 30))
                            .foregroundStyle(.secondary)
                        Text("No matching shortcuts".localized())
                            .font(.headline)
                        Text("Try another keyword or category.".localized())
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(nsColor: .windowBackgroundColor))
                }
            }
        }
    }
}

private struct SystemShortcutItem: Identifiable {
    let keys: String
    let action: String

    var id: String { "\(keys)-\(action)" }
}

private struct SystemShortcutCategory: Identifiable {
    let title: String
    let items: [SystemShortcutItem]

    var id: String { title }
}

private enum SystemShortcutCatalog {
    static let categories = [
        SystemShortcutCategory(title: "System & Apps", items: [
            .init(keys: "⌘ Space", action: "Show or hide Spotlight search"),
            .init(keys: "⌥⌘ Space", action: "Open a Finder window with Spotlight search"),
            .init(keys: "⌘ Tab", action: "Switch to the next most recently used app"),
            .init(keys: "⇧⌘ Tab", action: "Switch to the previous app"),
            .init(keys: "⌘ `", action: "Switch to the next window in the active app"),
            .init(keys: "⇧⌘ `", action: "Switch to the previous window in the active app"),
            .init(keys: "⌘ H", action: "Hide the windows of the active app"),
            .init(keys: "⌥⌘ H", action: "Hide all apps except the active app"),
            .init(keys: "⌘ M", action: "Minimize the front window to the Dock"),
            .init(keys: "⌥⌘ M", action: "Minimize all windows of the active app"),
            .init(keys: "⌘ Q", action: "Quit the active app"),
            .init(keys: "⌥⌘ Esc", action: "Open the Force Quit Applications window"),
            .init(keys: "⌃⌘ Q", action: "Lock the screen immediately"),
            .init(keys: "⇧⌘ Q", action: "Log out with confirmation"),
            .init(keys: "⇧⌥⌘ Q", action: "Log out immediately without confirmation"),
            .init(keys: "⌃ Power / Touch ID", action: "Show the restart, sleep and shut down dialog"),
            .init(keys: "⌃⇧ Power / Touch ID", action: "Put displays to sleep"),
            .init(keys: "⌥⌘ Power / Touch ID", action: "Put the Mac to sleep"),
            .init(keys: "⌃⌘ Power / Touch ID", action: "Force the Mac to restart without prompting to save documents"),
            .init(keys: "⌃⌥⌘ Power / Touch ID", action: "Quit all apps and shut down"),
            .init(keys: "⌃⌘ Media Eject", action: "Quit all apps and restart after saving documents")
        ]),

        SystemShortcutCategory(title: "Windows & Desktops", items: [
            .init(keys: "⌃ ↑", action: "Open Mission Control"),
            .init(keys: "⌃ ↓", action: "Show all windows of the active app"),
            .init(keys: "⌃ ←", action: "Move to the desktop or full-screen app on the left"),
            .init(keys: "⌃ →", action: "Move to the desktop or full-screen app on the right"),
            .init(keys: "⌘ F3", action: "Show the desktop"),
            .init(keys: "⌃⌘ F", action: "Enter or exit full screen"),
            .init(keys: "Fn ⌃ ←", action: "Tile the window to the left (macOS 15 or later)"),
            .init(keys: "Fn ⌃ →", action: "Tile the window to the right (macOS 15 or later)"),
            .init(keys: "Fn ⌃ ↑", action: "Fill the screen with the current window (macOS 15 or later)"),
            .init(keys: "Fn ⌃ ↓", action: "Center the current window on screen (macOS 15 or later)")
        ]),

        SystemShortcutCategory(title: "Screenshots & Recording", items: [
            .init(keys: "⇧⌘ 3", action: "Capture the entire screen"),
            .init(keys: "⌃⇧⌘ 3", action: "Copy the entire screen to the clipboard"),
            .init(keys: "⇧⌘ 4", action: "Capture a selected portion of the screen"),
            .init(keys: "⌃⇧⌘ 4", action: "Copy a selected portion of the screen"),
            .init(keys: "⇧⌘ 4, then Space", action: "Capture a window or menu"),
            .init(keys: "⌃⇧⌘ 4, then Space", action: "Copy a window or menu to the clipboard"),
            .init(keys: "⇧⌘ 5", action: "Open screenshot and screen recording controls"),
            .init(keys: "⇧⌘ 6", action: "Capture the Touch Bar (if available)")
        ]),

        SystemShortcutCategory(title: "Keyboard & Input", items: [
            .init(keys: "⌃ Space", action: "Switch to the previous input source"),
            .init(keys: "⌃⌥ Space", action: "Switch to the next input source"),
            .init(keys: "⌃⌘ Space", action: "Show the Character Viewer and emoji picker"),
            .init(keys: "F5 / Fn", action: "Start dictation when enabled in Keyboard settings"),
            .init(keys: "F6 / Fn", action: "Turn Do Not Disturb on or off on supported keyboards"),
            .init(keys: "⌃ F1", action: "Turn keyboard navigation on or off"),
            .init(keys: "⌃ F2", action: "Move focus to the menu bar"),
            .init(keys: "⌃ F3", action: "Move focus to the Dock"),
            .init(keys: "⌃ F4", action: "Move focus to the next active window"),
            .init(keys: "⌃ F5", action: "Move focus to the window toolbar"),
            .init(keys: "⌃ F6", action: "Move focus to the floating window or utility panel"),
            .init(keys: "⌃ F7", action: "Change how Tab moves focus between controls"),
            .init(keys: "⌃ F8", action: "Move focus to status menus in the menu bar")
        ]),

        SystemShortcutCategory(title: "Accessibility", items: [
            .init(keys: "⌥⌘ F5", action: "Open Accessibility Shortcuts"),
            .init(keys: "⌘ F5", action: "Turn VoiceOver on or off"),
            .init(keys: "⌃⌥ F8", action: "Open VoiceOver Utility when VoiceOver is on"),
            .init(keys: "⌥⌘ 8", action: "Turn screen zoom on or off"),
            .init(keys: "⌥⌘ =", action: "Zoom in when screen zoom is enabled"),
            .init(keys: "⌥⌘ -", action: "Zoom out when screen zoom is enabled"),
            .init(keys: "⌃⌥⌘ 8", action: "Invert screen colors"),
            .init(keys: "⌃⌥⌘ ,", action: "Reduce contrast"),
            .init(keys: "⌃⌥⌘ .", action: "Increase contrast")
        ])
    ]
}
