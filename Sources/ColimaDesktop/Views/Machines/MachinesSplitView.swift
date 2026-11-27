import ColimaDesktopCore
import SwiftUI

struct MachinesSplitView: View {
    @Bindable var store: AppStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HSplitView {
            listColumn
                .frame(minWidth: 290, idealWidth: 335, maxWidth: 430)

            detailColumn
                .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var listColumn: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Colima Machines")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Button {
                    store.showingNewMachineSheet = true
                } label: {
                    Label("New", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .tint(OrbColor.emerald)
                .controlSize(.small)
            }
            .padding(12)

            Rectangle()
                .fill(OrbSurface.border(colorScheme))
                .frame(height: 1)

            if store.profiles.isEmpty {
                EmptyDetailPlaceholder(
                    systemImage: "cpu.fill",
                    title: "No Colima machines",
                    subtitle: "Create a Colima VM profile to run Docker or Containerd on macOS.",
                    accent: OrbColor.emerald
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(store.profiles) { profile in
                            OrbSelectableRow(
                                isSelected: store.selectedMachine?.name == profile.name,
                                accent: profile.isRunning ? OrbColor.emerald : OrbColor.indigo,
                                onTap: { store.selectedMachineName = profile.name }
                            ) {
                                HStack(spacing: 9) {
                                    OrbSquircleIcon(
                                        symbol: "cpu.fill",
                                        gradient: profile.isRunning
                                            ? [OrbColor.emerald, OrbColor.cyan]
                                            : [OrbColor.stopped, OrbColor.stopped.opacity(0.75)],
                                        size: 28,
                                        dotState: profile.isRunning ? .running : .stopped,
                                        dimmed: !profile.isRunning
                                    )
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(profile.name)
                                                .font(.system(size: 13, weight: .semibold))
                                            if profile.name == store.selectedProfileName {
                                                BadgePill(text: "Active", color: OrbColor.indigoBright)
                                            }
                                        }
                                        Text("\(profile.cpus) CPU • \(ByteFormatter.formatGiB(profile.memory)) RAM • \(ByteFormatter.formatGiB(profile.disk)) Disk")
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    BadgePill(text: profile.runtime, color: OrbColor.cyan)
                                }
                            }
                            .contextMenu {
                                if profile.isRunning {
                                    Button("Set as Active Context") {
                                        store.selectedProfileName = profile.name
                                        Task { await store.refreshAll() }
                                    }
                                    Button("Restart") {
                                        store.restartProfile(profile.name)
                                    }
                                    Button("Stop") {
                                        store.stopProfile(profile.name)
                                    }
                                } else {
                                    Button("Start") {
                                        store.startProfile(profile.name)
                                    }
                                }
                                Button("Configure…") {
                                    let status = profile.name == store.selectedProfileName ? store.activeProfileStatus : nil
                                    store.editingMachineConfig = ColimaMachineConfig.fromProfile(profile, status: status)
                                }
                                if profile.name != "default" {
                                    Divider()
                                    Button("Delete Machine", role: .destructive) {
                                        store.deleteProfile(profile.name)
                                    }
                                }
                            }
                        }
                    }
                    .padding(8)
                }
            }
        }
        .background(OrbSurface.listColumn(colorScheme))
    }

    @ViewBuilder
    private var detailColumn: some View {
        Group {
            if let machine = store.selectedMachine {
                MachineDetailView(store: store, machine: machine)
            } else {
                EmptyDetailPlaceholder(
                    systemImage: "cpu.fill",
                    title: "No machine selected",
                    subtitle: "Select a Colima profile or click New to provision a virtual machine.",
                    accent: OrbColor.emerald
                )
            }
        }
        .background(OrbSurface.detailCanvas(colorScheme))
    }
}
