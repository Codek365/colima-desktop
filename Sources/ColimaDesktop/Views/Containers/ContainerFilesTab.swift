import AppKit
import ColimaDesktopCore
import SwiftUI

struct ContainerFilesTab: View {
    @Bindable var store: AppStore
    let container: ContainerSummary

    @State private var currentPath = "/"
    @State private var entries: [ContainerFileEntry] = []
    @State private var selectedEntry: ContainerFileEntry?
    @State private var filePreviewText: String?
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var exportNotice: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    navigateUp()
                } label: {
                    Image(systemName: "chevron.left")
                }
                .controlSize(.small)
                .disabled(currentPath == "/")

                pathBreadcrumbs

                Spacer()

                if let exportNotice {
                    Text(exportNotice)
                        .font(.caption)
                        .foregroundStyle(OrbColor.running)
                }

                Button {
                    Task { await loadDirectory(currentPath) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .controlSize(.small)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider()

            HSplitView {
                directoryList
                    .frame(minWidth: 260, idealWidth: 320)

                previewPane
                    .frame(minWidth: 280, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: container.id) {
            currentPath = "/"
            selectedEntry = nil
            filePreviewText = nil
            await loadDirectory("/")
        }
    }

    private var pathBreadcrumbs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 3) {
                Button("/") {
                    Task { await loadDirectory("/") }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))

                let segments = currentPath.split(separator: "/").map(String.init)
                ForEach(Array(segments.enumerated()), id: \.offset) { idx, seg in
                    Text("/")
                        .foregroundStyle(.tertiary)
                    Button(seg) {
                        let target = "/" + segments.prefix(idx + 1).joined(separator: "/")
                        Task { await loadDirectory(target) }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, design: .monospaced))
                }
            }
        }
    }

    private var directoryList: some View {
        Group {
            if isLoading && entries.isEmpty {
                ProgressView("Listing \(currentPath)…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorMessage, entries.isEmpty {
                EmptyDetailPlaceholder(
                    systemImage: "folder.badge.questionmark",
                    title: "Directory unreadable",
                    subtitle: errorMessage
                )
            } else {
                List(entries, selection: Binding(
                    get: { selectedEntry?.path },
                    set: { path in
                        if let entry = entries.first(where: { $0.path == path }) {
                            handleSelect(entry)
                        }
                    }
                )) { entry in
                    HStack(spacing: 8) {
                        Image(systemName: iconFor(entry))
                            .foregroundStyle(entry.isDirectory ? OrbColor.accentBlue : .secondary)
                            .frame(width: 16)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(entry.name)
                                .font(.system(size: 12, weight: entry.isDirectory ? .medium : .regular))
                                .lineLimit(1)
                            if let target = entry.linkTarget {
                                Text("→ \(target)")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer()
                        if !entry.isDirectory {
                            Text(ByteFormatter.formatBytes(entry.sizeBytes))
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.vertical, 2)
                    .tag(entry.path)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        if entry.isDirectory {
                            Task { await loadDirectory(entry.path) }
                        } else {
                            handleSelect(entry)
                        }
                    }
                    .contextMenu {
                        if entry.isDirectory {
                            Button("Open Directory") {
                                Task { await loadDirectory(entry.path) }
                            }
                        }
                        Button("Copy Path") {
                            store.copyToClipboard(entry.path)
                        }
                        Button("Save Copy to Mac…") {
                            exportEntry(entry)
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
    }

    @ViewBuilder
    private var previewPane: some View {
        if let entry = selectedEntry {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text(entry.path)
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .lineLimit(1)
                    Spacer()
                    BadgePill(text: entry.permissions, color: .secondary)
                    Button("Save to Mac…") {
                        exportEntry(entry)
                    }
                    .controlSize(.small)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                Divider()

                if entry.isDirectory {
                    VStack(spacing: 10) {
                        Image(systemName: "folder.fill")
                            .font(.system(size: 32))
                            .foregroundStyle(OrbColor.accentBlue)
                        Text(entry.name)
                            .font(.headline)
                        Button("Open Directory") {
                            Task { await loadDirectory(entry.path) }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let text = filePreviewText {
                    ScrollView {
                        Text(text.isEmpty ? "<empty file>" : text)
                            .font(.system(size: 11.5, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                    }
                    .background(OrbColor.terminalBg)
                } else {
                    ProgressView("Reading file…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        } else {
            EmptyDetailPlaceholder(
                systemImage: "doc.text.magnifyingglass",
                title: "Select a file or folder",
                subtitle: "Double-click a folder to open it, or select a file to preview and export via `docker cp`."
            )
        }
    }

    private func iconFor(_ entry: ContainerFileEntry) -> String {
        if entry.isDirectory { return "folder.fill" }
        if entry.isSymlink { return "link" }
        return "doc.text"
    }

    private func navigateUp() {
        guard currentPath != "/" else { return }
        let parent = (currentPath as NSString).deletingLastPathComponent
        Task { await loadDirectory(parent.isEmpty ? "/" : parent) }
    }

    private func loadDirectory(_ path: String) async {
        isLoading = true
        errorMessage = nil
        do {
            let list = try await store.dockerService.listDirectory(containerID: container.id, path: path)
            currentPath = path
            entries = list
            selectedEntry = nil
            filePreviewText = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func handleSelect(_ entry: ContainerFileEntry) {
        selectedEntry = entry
        filePreviewText = nil
        guard !entry.isDirectory else { return }

        Task {
            do {
                let text = try await store.dockerService.readTextFile(containerID: container.id, path: entry.path)
                filePreviewText = text
            } catch {
                filePreviewText = "Unable to preview file: \(error.localizedDescription)"
            }
        }
    }

    private func exportEntry(_ entry: ContainerFileEntry) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = entry.name
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            Task {
                do {
                    try await store.dockerService.exportPathFromContainer(
                        containerID: container.id,
                        containerPath: entry.path,
                        destinationURL: url
                    )
                    exportNotice = "Saved \(entry.name)"
                    try? await Task.sleep(for: .seconds(2))
                    exportNotice = nil
                } catch {
                    store.lastErrorBanner = error.localizedDescription
                }
            }
        }
    }
}
