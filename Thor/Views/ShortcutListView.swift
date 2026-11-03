//
//  ShortcutListView.swift
//  Thor
//
//  SwiftUI 重写的快捷键列表
//

import SwiftUI
import MASShortcut

struct ShortcutListView: View {
    @ObservedObject private var manager = AppsManager.manager

    @State private var selection: URL?
    @State private var showDeleteConfirm = false

    var body: some View {
        VStack(spacing: 0) {
            List(selection: $selection) {                ForEach(manager.selectedApps, id: \.appBundleURL) { app in
                    ShortcutRow(app: app)
                        .tag(app.appBundleURL)
                        .contextMenu {
                            Button("Clear Shortcut") {
                                AppsManager.manager.clearShortcut(app)
                            }
                            .disabled(app.shortcut == nil)
                            Divider()
                            Button("Delete", role: .destructive) {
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
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .onAppear {
            // 临时诊断：记录每次鼠标按下是否到达本视图（定位「点击被吞」问题）
            NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
                let path = "/tmp/thors_recorder.log"
                if !FileManager.default.fileExists(atPath: path) {
                    FileManager.default.createFile(atPath: path, contents: Data())
                }
                if let fh = FileHandle(forWritingAtPath: path) {
                    let line = "\(Date()) [Mouse] leftMouseDown location=\(event.locationInWindow) window=\(event.window?.title ?? "nil")\n"
                    fh.seekToEndOfFile()
                    fh.write(line.data(using: .utf8) ?? Data())
                    fh.closeFile()
                }
                return event
            }
        }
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

    var body: some View {
        HStack(spacing: 12) {
            if let icon = app.icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 32, height: 32)
            } else {
                Image(systemName: app.isApplication ? "app.dashed" : "doc")
                    .font(.title2)
                    .frame(width: 32, height: 32)
                    .foregroundStyle(.secondary)
            }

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

            ShortcutRecorder(app: app)
        }
        .padding(.vertical, 3)
    }
}
