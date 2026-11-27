import ColimaDesktopCore
import SwiftUI

struct MachineDetailView: View {
    @Bindable var store: AppStore
    let machine: ColimaProfile

    @Environment(\.colorScheme) private var colorScheme
    @State private var machineStatus: ColimaStatusDetail?
    @State private var yamlContent = ""
    @State private var yamlStatusNote: String?
    @State private var showingDeleteConfirm = false

    private let colimaService = ColimaService()

    var body: some View {
        VStack(spacing: 0) {
            OrbHeaderBanner(accent: machine.isRunning ? OrbColor.emerald : OrbColor.indigo) {
                headerContent
            }

            HStack(spacing: 6) {
                ForEach(MachineDetailTab.allCases) { tab in
                    let isSelected = store.selectedMachineTab == tab
                    Button {
                        store.selectedMachineTab = tab
                    } label: {
                        Label(tab.rawValue, systemImage: tab.systemImage)
                            .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5.5)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(
                                        isSelected
                                            ? AnyShapeStyle(LinearGradient(colors: [OrbColor.emerald, OrbColor.cyan], startPoint: .leading, endPoint: .trailing))
                                            : AnyShapeStyle(Color.clear)
                                    )
                            )
                            .foregroundStyle(isSelected ? Color.white : .secondary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(OrbSurface.listColumn(colorScheme))

            Rectangle()
                .fill(OrbSurface.border(colorScheme))
                .frame(height: 1)

            tabBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(OrbSurface.detailCanvas(colorScheme))
        }
        .task(id: "\(machine.name)-\(machine.status)") {
            if machine.isRunning {
                machineStatus = try? await colimaService.status(profile: machine.name)
            } else {
                machineStatus = nil
            }
            yamlContent = (try? colimaService.readConfigYAML(profile: machine.name)) ?? ""
            yamlStatusNote = nil
        }
        .confirmationDialog(
            "Delete Colima machine '\(machine.name)'?",
            isPresented: $showingDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete Machine & Disk", role: .destructive) {
                store.deleteProfile(machine.name)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This tears down the Lima VM and all container/image data inside '\(machine.name)'.")
        }
    }

    private var headerContent: some View {
        HStack(spacing: 12) {
            OrbSquircleIcon(
                symbol: "cpu.fill",
                gradient: machine.isRunning ? [OrbColor.emerald, OrbColor.cyan] : [OrbColor.stopped, OrbColor.stopped.opacity(0.75)],
                size: 38,
                dotState: machine.isRunning ? .running : .stopped,
                dimmed: !machine.isRunning
            )
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(machine.name)
                        .font(.system(size: 16, weight: .semibold))
                    BadgePill(text: machine.status, color: machine.isRunning ? OrbColor.emerald : .secondary)
                    BadgePill(text: machine.runtime, color: OrbColor.indigoBright)
                    BadgePill(text: machine.arch, color: OrbColor.purple)
                }
                Text("\(machine.cpus) vCPU • \(ByteFormatter.formatGiB(machine.memory)) Memory • \(ByteFormatter.formatGiB(machine.disk)) Disk")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 6) {
                Button {
                    if machine.isRunning {
                        store.stopProfile(machine.name)
                    } else {
                        store.startProfile(machine.name)
                    }
                } label: {
                    Label(machine.isRunning ? "Stop" : "Start", systemImage: machine.isRunning ? "stop.fill" : "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(machine.isRunning ? OrbColor.rose : OrbColor.emerald)
                .controlSize(.small)
                .disabled(store.isOperationRunning)

                if machine.isRunning {
                    Button {
                        store.restartProfile(machine.name)
                    } label: {
                        Label("Restart", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .tint(OrbColor.amber)
                    .controlSize(.small)
                    .disabled(store.isOperationRunning)
                }

                Button("Configure…") {
                    store.editingMachineConfig = ColimaMachineConfig.fromProfile(machine, status: machineStatus)
                }
                .controlSize(.small)
                .disabled(store.isOperationRunning)

                OrbIconActionButton(
                    systemImage: "trash.fill",
                    tint: OrbColor.rose,
                    size: 24,
                    disabled: store.isOperationRunning
                ) {
                    showingDeleteConfirm = true
                }
                .help("Delete machine")
            }
        }
    }

    @ViewBuilder
    private var tabBody: some View {
        switch store.selectedMachineTab {
        case .overview:
            overviewTab
        case .terminal:
            if machine.isRunning {
                EmbeddedTerminalView(
                    sessionKey: "colima-ssh-\(machine.name)",
                    makeSession: {
                        PTYSession.colimaSSH(profile: machine.name)
                    },
                    onPopOutExternal: { app in
                        TerminalLauncher.openColimaSSH(profile: machine.name, preferred: app)
                    }
                )
            } else {
                EmptyDetailPlaceholder(
                    systemImage: "terminal.fill",
                    title: "Machine is stopped",
                    subtitle: "Start '\(machine.name)' to open an interactive SSH session into the VM.",
                    accent: OrbColor.cyan
                )
            }
        case .config:
            configYAMLTab
        }
    }

    private var overviewTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                OrbCard("Virtual Machine Specs", icon: "cpu.fill", iconTint: OrbColor.emerald) {
                    Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                        specRow("Driver", machineStatus?.driver ?? "Lima / macOS Virtualization")
                        specRow("Architecture", machine.arch)
                        specRow("Runtime", machine.runtime)
                        specRow("Mount Type", machineStatus?.mountType ?? "virtiofs")
                        specRow("Kubernetes", (machineStatus?.kubernetes == true) ? "Enabled (k3s)" : "Disabled")
                        if let socket = colimaService.dockerSocketURI(for: machine.name, status: machineStatus) {
                            GridRow {
                                Text("Docker Socket").foregroundStyle(.secondary).frame(width: 120, alignment: .leading)
                                HStack(spacing: 8) {
                                    Text(socket)
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(OrbColor.cyan)
                                        .textSelection(.enabled)
                                    Button("Copy export") {
                                        store.copyToClipboard("export DOCKER_HOST=\"\(socket)\"")
                                    }
                                    .controlSize(.mini)
                                }
                            }
                        }
                    }
                    .font(.system(size: 12))
                }

                if machine.isRunning,
                   machine.name == store.selectedProfileName,
                   let vm = store.activeVMStats {
                    OrbCard("Live VM Telemetry", icon: "gauge.with.dots.needle.67percent", iconTint: OrbColor.indigoBright) {
                        VStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("CPU Load Average")
                                        .font(.system(size: 12, weight: .medium))
                                    Spacer()
                                    Text(String(format: "%.2f, %.2f, %.2f (%d cores)", vm.load1, vm.load5, vm.load15, vm.cpuCores))
                                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                        .foregroundStyle(OrbColor.emerald)
                                }
                                ResourceBarView(ratio: vm.cpuUtilizationRatio, tint: OrbColor.emerald, height: 7)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("Guest Memory")
                                        .font(.system(size: 12, weight: .medium))
                                    Spacer()
                                    Text("\(ByteFormatter.formatGiB(vm.memUsedBytes)) / \(ByteFormatter.formatGiB(vm.memTotalBytes))")
                                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                        .foregroundStyle(OrbColor.indigoBright)
                                }
                                ResourceBarView(ratio: vm.memoryUtilizationRatio, tint: OrbColor.indigo, height: 7)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("Root Disk")
                                        .font(.system(size: 12, weight: .medium))
                                    Spacer()
                                    Text("\(ByteFormatter.formatGiB(vm.diskUsedBytes)) / \(ByteFormatter.formatGiB(vm.diskTotalBytes))")
                                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                        .foregroundStyle(OrbColor.amber)
                                }
                                ResourceBarView(ratio: vm.diskUtilizationRatio, tint: OrbColor.amber, height: 7)
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    private var configYAMLTab: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(colimaService.configYAMLURL(for: machine.name).path)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
                if let yamlStatusNote {
                    Text(yamlStatusNote)
                        .font(.caption)
                        .foregroundStyle(OrbColor.emerald)
                }
                Button("Save") {
                    saveYAML(andRestart: false)
                }
                .controlSize(.small)

                Button("Save & Restart") {
                    saveYAML(andRestart: true)
                }
                .buttonStyle(.borderedProminent)
                .tint(OrbColor.emerald)
                .controlSize(.small)
                .disabled(store.isOperationRunning)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider()

            TextEditor(text: $yamlContent)
                .font(.system(size: 12, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(OrbColor.terminalBg)
                .foregroundStyle(Color(white: 0.91))
        }
    }

    private func saveYAML(andRestart: Bool) {
        do {
            try colimaService.writeConfigYAML(profile: machine.name, content: yamlContent)
            yamlStatusNote = "Saved"
            if andRestart {
                store.restartProfile(machine.name)
            }
        } catch {
            store.lastErrorBanner = error.localizedDescription
        }
    }

    @ViewBuilder
    private func specRow(_ title: String, _ value: String) -> some View {
        GridRow {
            Text(title).foregroundStyle(.secondary).frame(width: 120, alignment: .leading)
            Text(value).font(.system(size: 12, design: .monospaced))
        }
    }
}
