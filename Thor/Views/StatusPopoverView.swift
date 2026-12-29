//
//  StatusPopoverView.swift
//  Thor
//
//  菜单栏锤子弹层：只读展示已设置的快捷键，右上角进入设置页
//

import SwiftUI

struct StatusPopoverView: View {
    let openShortcutSettings: () -> Void
    let selectApp: (AppModel) -> Void

    @ObservedObject private var manager = AppsManager.manager

    private var apps: [AppModel] {
        manager.selectedApps.filter { !$0.shortcuts.isEmpty }
    }

    static let width: CGFloat = 260

    /// 少量条目时紧凑；提高列表上限并压缩行高，常规数量尽量一屏展示
    static func contentHeight(for itemCount: Int) -> CGFloat {
        let bodyHeight: CGFloat = itemCount == 0
            ? 168
            : min(480, CGFloat(itemCount) * 36 + 4)
        return 40 + bodyHeight
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Shortcuts".localized())
                    .font(.headline)
                Spacer()
                Button(action: openShortcutSettings) {
                    Label("Manage", systemImage: "slider.horizontal.3")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .frame(height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Manage Shortcuts")
                .accessibilityLabel("Manage Shortcuts")
            }
            .padding(.horizontal, 12)
            .frame(height: 40)

            Divider()

            if apps.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(apps, id: \.appBundleURL) { app in
                            StatusShortcutRow(app: app) {
                                selectApp(app)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .frame(width: Self.width, height: Self.contentHeight(for: apps.count))
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "keyboard")
                .font(.system(size: 28))
                .foregroundStyle(.secondary)
            Text("No shortcuts yet".localized())
                .font(.headline)
            Text("Add an app, file or folder to assign a shortcut".localized())
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Manage Shortcuts", action: openShortcutSettings)
                .buttonStyle(.borderedProminent)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct StatusShortcutRow: View {
    let app: AppModel
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                ShortcutIcon(app: app)
                    .frame(width: 22, height: 22)

                VStack(alignment: .leading, spacing: 1) {
                    Text(app.appDisplayName)
                        .font(.body)
                        .lineLimit(1)
                    if !app.isApplication {
                        Text(app.appBundleURL.deletingLastPathComponent().path)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }

                Spacer(minLength: 8)

                let labels = app.shortcuts.map { $0.displayLabel }
                ViewThatFits(in: .horizontal) {
                    if labels.count > 1 {
                        badges(labels, limit: 2)
                    }
                    badges(labels, limit: 1)
                }
                .fixedSize(horizontal: false, vertical: true)
                .help(labels.joined(separator: "  /  "))
                .accessibilityLabel(Text(labels.joined(separator: ", ")))
            }
            .padding(.leading, 12)
            // 为覆盖式滚动条预留空间，避免出现时贴住快捷键胶囊
            .padding(.trailing, 20)
            .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
            .background(isHovering ? Color.primary.opacity(0.08) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            isHovering = inside
            if inside {
                NSCursor.pointingHand.set()
            } else {
                NSCursor.arrow.set()
            }
        }
        .onDisappear {
            NSCursor.arrow.set()
        }
    }

    private func badges(_ labels: [String], limit: Int) -> some View {
        HStack(spacing: 3) {
            ForEach(Array(labels.prefix(limit).enumerated()), id: \.offset) { _, label in
                Text(label)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
            }
            if labels.count > limit {
                Text(verbatim: "+\(labels.count - limit)").foregroundStyle(.secondary)
            }
        }
        .font(.system(size: 11, weight: .medium))
        .fixedSize()
    }
}
