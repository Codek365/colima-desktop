import AppKit
import ColimaDesktopCore
import SwiftUI

struct ContainerInfoTab: View {
    @Bindable var store: AppStore
    let container: ContainerSummary

    @State private var inspect: ContainerInspect?
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var envSearch = ""
    @State private var revealSecrets = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if isLoading && inspect == nil {
                    ProgressView("Inspecting container…")
                        .frame(maxWidth: .infinity, minHeight: 200)
                } else if let errorMessage, inspect == nil {
                    EmptyDetailPlaceholder(
                        systemImage: "exclamationmark.triangle",
                        title: "Inspect failed",
                        subtitle: errorMessage
                    )
                } else if let inspect {
                    runtimeCard(inspect)
                    if !inspect.healthLogs.isEmpty {
                        healthCard(inspect)
                    }
                    envCard(inspect)
                    mountsCard(inspect)
                    networksCard(inspect)
                    labelsCard(inspect)
                }
            }
            .padding(16)
        }
        .task(id: container.id) {
            await loadInspect()
        }
    }

    private func loadInspect() async {
        isLoading = true
        errorMessage = nil
        do {
            inspect = try await store.dockerService.inspectContainer(id: container.id)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func runtimeCard(_ info: ContainerInspect) -> some View {
        OrbCard("Container Configuration", icon: "gearshape.fill", iconTint: OrbColor.indigoBright) {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                infoRow("Container ID", String(info.id.prefix(12)), copyable: info.id)
                infoRow("Image", info.imageName)
                infoRow("Command", ([info.path] + info.args).filter { !$0.isEmpty }.joined(separator: " "))
                infoRow("Working Dir", info.workingDir)
                infoRow("Restart Policy", info.restartPolicy)
                if info.pid > 0 {
                    infoRow("Host PID", String(info.pid))
                }
                if !info.isRunning {
                    infoRow("Exit Code", String(info.exitCode))
                }
                infoRow("Started At", info.startedAt)
            }
        }
    }

    private func healthCard(_ info: ContainerInspect) -> some View {
        OrbCard("Health Checks (\(info.healthStatus.rawValue))", icon: "heart.text.square.fill", iconTint: info.healthStatus == .healthy ? OrbColor.emerald : OrbColor.amber) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(info.healthLogs.suffix(5).reversed()) { log in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: log.exitCode == 0 ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(log.exitCode == 0 ? OrbColor.running : .red)
                            .font(.caption)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(log.output.isEmpty ? "Exit \(log.exitCode)" : log.output)
                                .font(.system(size: 11, design: .monospaced))
                                .textSelection(.enabled)
                            Text(log.end)
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }
        }
    }

    private func envCard(_ info: ContainerInspect) -> some View {
        let filtered = info.envVars.filter {
            let q = envSearch.trimmingCharacters(in: .whitespacesAndNewlines)
            if q.isEmpty { return true }
            return $0.key.localizedCaseInsensitiveContains(q) || $0.value.localizedCaseInsensitiveContains(q)
        }

        return OrbCard("Environment Variables (\(info.envVars.count))", icon: "list.bullet.rectangle.fill", iconTint: OrbColor.cyan) {
            HStack(spacing: 8) {
                TextField("Filter env vars…", text: $envSearch)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .frame(maxWidth: 240)
                Toggle("Reveal Secrets", isOn: $revealSecrets)
                    .toggleStyle(.checkbox)
                    .font(.caption)
                Spacer()
                Button("Copy .env") {
                    let text = info.envVars.map { "\($0.key)=\($0.value)" }.joined(separator: "\n")
                    store.copyToClipboard(text)
                }
                .controlSize(.small)
            }

            if filtered.isEmpty {
                Text("No matching variables")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 4) {
                    ForEach(filtered) { item in
                        HStack(alignment: .top, spacing: 10) {
                            Text(item.key)
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(OrbColor.accentBlue)
                                .frame(width: 200, alignment: .leading)
                                .textSelection(.enabled)
                            Text(item.isSensitive && !revealSecrets ? "••••••••••••" : item.value)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.primary)
                                .textSelection(.enabled)
                            Spacer()
                            Button {
                                store.copyToClipboard("\(item.key)=\(item.value)")
                            } label: {
                                Image(systemName: "doc.on.doc")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
    }

    private func mountsCard(_ info: ContainerInspect) -> some View {
        OrbCard("Mounts (\(info.mounts.count))", icon: "externaldrive.fill", iconTint: OrbColor.amber) {
            if info.mounts.isEmpty {
                Text("No mounts configured")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(info.mounts) { mount in
                        HStack(alignment: .center, spacing: 10) {
                            BadgePill(text: mount.type, color: mount.type == "bind" ? OrbColor.accentBlue : .secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(mount.destination)
                                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                Text(mount.name ?? mount.source)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            BadgePill(text: mount.rw ? "rw" : "ro", color: mount.rw ? OrbColor.running : .secondary)
                            if mount.type == "bind" && FileManager.default.fileExists(atPath: mount.source) {
                                Button {
                                    NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: mount.source)
                                } label: {
                                    Image(systemName: "folder")
                                }
                                .buttonStyle(.plain)
                                .help("Reveal host folder in Finder")
                            }
                        }
                    }
                }
            }
        }
    }

    private func networksCard(_ info: ContainerInspect) -> some View {
        OrbCard("Networks (\(info.networks.count))", icon: "network", iconTint: OrbColor.cyan) {
            if info.networks.isEmpty {
                Text("No attached networks")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 6) {
                    ForEach(info.networks) { net in
                        HStack {
                            Text(net.name)
                                .font(.system(size: 12, weight: .semibold))
                            Spacer()
                            if !net.ipAddress.isEmpty {
                                BadgePill(text: net.ipAddress, color: OrbColor.accentBlue)
                            }
                            if !net.gateway.isEmpty {
                                Text("gw \(net.gateway)")
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
            }
        }
    }

    private func labelsCard(_ info: ContainerInspect) -> some View {
        OrbCard("Labels (\(info.labels.count))", icon: "tag.fill", iconTint: OrbColor.purple) {
            if info.labels.isEmpty {
                Text("No labels")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(info.labels.keys.sorted(), id: \.self) { key in
                        HStack(alignment: .top, spacing: 8) {
                            Text(key)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .frame(width: 240, alignment: .leading)
                            Text(info.labels[key] ?? "")
                                .font(.system(size: 11, design: .monospaced))
                                .textSelection(.enabled)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func infoRow(_ label: String, _ value: String, copyable: String? = nil) -> some View {
        GridRow {
            Text(label)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 120, alignment: .leading)
            HStack(spacing: 6) {
                Text(value.isEmpty ? "—" : value)
                    .font(.system(size: 11.5, design: .monospaced))
                    .textSelection(.enabled)
                if let copyable {
                    Button {
                        store.copyToClipboard(copyable)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
