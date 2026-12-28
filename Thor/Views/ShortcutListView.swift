//
//  ShortcutListView.swift
//  Thor
//
//  SwiftUI 重写的快捷键列表
//

import SwiftUI

struct ShortcutListView: View {
    @ObservedObject private var manager = AppsManager.manager

    @State private var selection: URL?
    @State private var showDeleteConfirm = false

    var body: some View {
        VStack(spacing: 0) {
            List(selection: $selection) {
                ForEach(manager.selectedApps, id: \.appBundleURL) { app in
                    ShortcutRow(app: app)
                        .tag(app.appBundleURL)
                        .contextMenu {
                            Button("Clear Shortcut".localized()) {
                                AppsManager.manager.clearShortcut(app)
                            }
                            .disabled(app.shortcut == nil)
                            Divider()
                            Button("Delete".localized(), role: .destructive) {
                                selection = app.appBundleURL
                                showDeleteConfirm = true
                            }
                        }
                }
                .onMove(perform: move)
            }
            .alert("Delete this shortcut?", isPresented: $showDeleteConfirm) {
                Button("Cancel".localized(), role: .cancel) {}
                Button("Sure".localized(), role: .destructive) {
                    removeSelected()
                }
            }
            // 空状态：列表为空时给出引导，而不是一片空白
            .overlay {
                if manager.selectedApps.isEmpty {
                    emptyState
                }
            }

            Divider()

            HStack(spacing: 8) {
                Button(action: add) {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                }
                .buttonStyle(.plain)
                .help("Add App, File or Folder")

                Button(action: { showDeleteConfirm = true }) {
                    Image(systemName: "minus.circle.fill")
                        .font(.title2)
                }
                .buttonStyle(.plain)
                .help(Text("Delete Selected"))
                .disabled(selection == nil)

                Spacer()

                Text("\(manager.selectedApps.count)")
                    .foregroundStyle(.secondary)
                    .font(.callout)
                    .monospacedDigit()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }

    // MARK: Empty state

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "keyboard.badge.ellipsis")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("No shortcuts yet".localized())
                .font(.headline)
            Text("Add an app, file or folder to assign a shortcut".localized())
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Add".localized()) {
                add()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.return)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Actions

    private func add() {
        let panel = NSOpenPanel()
        panel.title = "Choose App, File or Folder".localized()
        panel.message = "Apps will be launched directly; files and folders will be opened with the default app.".localized()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowedContentTypes = []
        if let appDir = NSSearchPathForDirectoriesInDomains(.applicationDirectory, .localDomainMask, true).first {
            panel.directoryURL = URL(fileURLWithPath: appDir)
        }

        guard panel.runModal() == .OK, let url = panel.urls.first,
              let app = AppModel(url: url) else { return }

        AppsManager.manager.save(app, shortcut: nil)
    }

    private func removeSelected() {
        guard let url = selection,
              let index = manager.selectedApps.firstIndex(where: { $0.appBundleURL == url }) else { return }
        AppsManager.manager.delete(index)
        selection = nil
    }

    private func move(from source: IndexSet, to destination: Int) {
        AppsManager.manager.move(from: source, to: destination)
    }
}

// MARK: - Row

private struct ShortcutRow: View {
    let app: AppModel

    /// 订阅管理器以获取录制状态（与 ShortcutRecorder 同一数据源）
    @ObservedObject private var manager = AppsManager.manager

    private var isRecording: Bool {
        manager.recordingAppURL == app.appBundleURL
    }

    @State private var pulsing = false

    var body: some View {
        HStack(spacing: 12) {
            iconWithRecordingDot

            VStack(alignment: .leading, spacing: 1) {
                Text(app.appDisplayName)
                    .font(.body)
                    .lineLimit(1)
                if !app.isApplication {
                    Text(app.appBundleURL.deletingLastPathComponent().path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer(minLength: 8)

            if manager.registrationFailures.contains(app.appBundleURL) {
                Label("Unavailable", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .help("Could not register this shortcut. Choose another combination.")
            }
            ShortcutRecorder(app: app)
        }
        .padding(.vertical, 3)
    }

    /// 应用图标；录制中右上角显示蓝色脉冲圆点（macOS「进行中」语言）
    private var iconWithRecordingDot: some View {
        ShortcutIcon(app: app)
            .frame(width: 32, height: 32)
        .overlay(alignment: .topTrailing) {
            if isRecording {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 9, height: 9)
                    .overlay(Circle().stroke(Color.white, lineWidth: 1.2))
                    .scaleEffect(pulsing ? 1.2 : 0.85)
                    .opacity(pulsing ? 0.55 : 1)
                    .animation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: pulsing)
                    .onAppear { pulsing = true }
                    .onDisappear { pulsing = false }
            }
        }
    }
}

struct ShortcutIcon: View {
    let app: AppModel
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable()
            } else {
                Image(systemName: app.isApplication ? "app.dashed" : "doc")
                    .foregroundStyle(.secondary)
            }
        }
        .task(id: app.appBundleURL) {
            let result = await AppModel.loadIcon(for: app.appBundleURL)
            if !Task.isCancelled { image = result }
        }
    }
}
