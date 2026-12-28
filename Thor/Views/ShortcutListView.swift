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
    @State private var pendingDeletion: URL?
    @State private var showDeleteConfirm = false
    @State private var searchText = ""

    private var query: String { searchText.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var visibleApps: [AppModel] {
        guard !query.isEmpty else { return manager.selectedApps }
        return manager.selectedApps.filter { app in
            app.appDisplayName.localizedCaseInsensitiveContains(query)
                || (app.shortcut?.description.localizedCaseInsensitiveContains(query) ?? false)
                || (!app.isApplication && app.appBundleURL.path.localizedCaseInsensitiveContains(query))
        }
    }

    private var selectedApp: AppModel? { visibleApps.first { $0.appBundleURL == selection } }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            List(selection: $selection) {
                ForEach(visibleApps, id: \.appBundleURL) { app in
                    ShortcutRow(app: app)
                        .tag(app.appBundleURL)
                        .contextMenu {
                            Button("Clear Shortcut".localized()) {
                                AppsManager.manager.clearShortcut(app)
                            }
                            .disabled(app.shortcut == nil)
                            Divider()
                            Button("Delete".localized(), role: .destructive) {
                                confirmDeletion(app)
                            }
                        }
                }
                // Reordering filtered indices would move the wrong items in
                // the full list. Only allow it when the entire list is shown.
                .onMove(perform: query.isEmpty ? move : nil)
            }
            .alert("Delete this shortcut?", isPresented: $showDeleteConfirm) {
                Button("Cancel".localized(), role: .cancel) { pendingDeletion = nil }
                Button("Sure".localized(), role: .destructive) { removePending() }
            } message: {
                Text("This removes the shortcut from Thors, not the app or file.")
            }
            .onChange(of: searchText) { _ in
                if selectedApp == nil { selection = nil }
            }
            // 空状态：列表为空时给出引导，而不是一片空白
            .overlay {
                if manager.selectedApps.isEmpty {
                    emptyState
                } else if visibleApps.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.title)
                            .foregroundStyle(.secondary)
                        Text("No matching shortcuts").font(.headline)
                        Button("Clear Search") { searchText = "" }
                            .buttonStyle(.borderless)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(nsColor: .windowBackgroundColor))
                }
            }

            Divider()

            HStack(spacing: 10) {
                Button {
                    if let app = selectedApp { confirmDeletion(app) }
                } label: {
                    Label("Delete Selected", systemImage: "minus.circle")
                }
                .disabled(selectedApp == nil)
                .help("Delete Selected")

                Spacer()

                Text(query.isEmpty
                     ? String(format: "%d shortcuts".localized(), manager.selectedApps.count)
                     : String(format: "%d of %d shortcuts".localized(), visibleApps.count, manager.selectedApps.count))
                    .foregroundStyle(.secondary)
                    .font(.callout)
                    .monospacedDigit()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    // MARK: Toolbar

    private var toolbar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search your shortcuts", text: $searchText)
                        .textFieldStyle(.plain)
                        .accessibilityLabel("Search your shortcuts")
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
                Button(action: add) {
                    Label("Add Shortcut", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .help("Add App, File or Folder")
            }
            Text("Click a shortcut on the right to record or edit it.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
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
        searchText = ""
        selection = app.appBundleURL
    }

    private func confirmDeletion(_ app: AppModel) {
        pendingDeletion = app.appBundleURL
        selection = app.appBundleURL
        showDeleteConfirm = true
    }

    private func removePending() {
        defer { pendingDeletion = nil }
        guard let url = pendingDeletion,
              let index = manager.selectedApps.firstIndex(where: { $0.appBundleURL == url }) else { return }
        AppsManager.manager.delete(index)
        if selection == url { selection = nil }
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: pulsing)
                    .onAppear { pulsing = !reduceMotion }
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
