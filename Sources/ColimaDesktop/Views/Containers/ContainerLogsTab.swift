import ColimaDesktopCore
import SwiftUI

struct ContainerLogsTab: View {
    @Bindable var store: AppStore
    let container: ContainerSummary

    @State private var lines: [String] = []
    @State private var searchText = ""
    @State private var showTimestamps = false
    @State private var autoScroll = true
    @State private var streamTask: Task<Void, Never>?
    @State private var errorMessage: String?

    private var filteredLines: [String] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return lines }
        return lines.filter { $0.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search logs…", text: $searchText)
                        .textFieldStyle(.plain)
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color(NSColor.controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .frame(maxWidth: 260)

                Toggle("Timestamps", isOn: $showTimestamps)
                    .toggleStyle(.checkbox)
                    .font(.caption)

                Toggle("Follow", isOn: $autoScroll)
                    .toggleStyle(.checkbox)
                    .font(.caption)

                Spacer()

                Text("\(filteredLines.count) lines")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.tertiary)

                Button("Copy") {
                    store.copyToClipboard(filteredLines.joined(separator: "\n"))
                }
                .controlSize(.small)

                Button("Clear") {
                    lines.removeAll()
                }
                .controlSize(.small)

                Button {
                    restartStream()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .controlSize(.small)
                .help("Reload logs")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)

            Divider()

            if let errorMessage, lines.isEmpty {
                EmptyDetailPlaceholder(
                    systemImage: "doc.text",
                    title: "Unable to read logs",
                    subtitle: errorMessage
                )
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(filteredLines.enumerated()), id: \.offset) { idx, line in
                                Text(AttributedString(ANSIParser.attributedString(from: line)))
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(idx)
                            }
                        }
                        .padding(12)
                    }
                    .background(OrbColor.terminalBg)
                    .onChange(of: filteredLines.count) { _, newCount in
                        if autoScroll && newCount > 0 {
                            proxy.scrollTo(newCount - 1, anchor: .bottom)
                        }
                    }
                }
            }
        }
        .onAppear {
            restartStream()
        }
        .onChange(of: container.id) { _, _ in
            restartStream()
        }
        .onChange(of: showTimestamps) { _, _ in
            restartStream()
        }
        .onDisappear {
            streamTask?.cancel()
            streamTask = nil
        }
    }

    private func restartStream() {
        streamTask?.cancel()
        lines.removeAll()
        errorMessage = nil
        let targetID = container.id
        let service = store.dockerService
        let timestamps = showTimestamps

        streamTask = Task {
            do {
                for try await line in service.streamLogs(id: targetID, tail: 500, timestamps: timestamps) {
                    if Task.isCancelled { break }
                    lines.append(line)
                    if lines.count > 4000 {
                        lines.removeFirst(lines.count - 4000)
                    }
                }
            } catch is CancellationError {
                // Normal on switch/close
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
