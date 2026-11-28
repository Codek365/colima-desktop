import ColimaDesktopCore
import SwiftUI

struct MainWindowView: View {
    @Bindable var store: AppStore
    @AppStorage("orbAppearanceMode") private var appearanceModeRaw: String = OrbAppearanceMode.orbDark.rawValue
    @State private var showingMCPSheet = false

    private var currentAppearanceMode: OrbAppearanceMode {
        OrbAppearanceMode(rawValue: appearanceModeRaw) ?? .orbDark
    }

    var body: some View {
        VStack(spacing: 0) {
            if !store.isColimaInstalled || !store.isDockerInstalled {
                MissingDependencyBanner(
                    colimaInstalled: store.isColimaInstalled,
                    dockerInstalled: store.isDockerInstalled
                )
            } else if let errorBanner = store.lastErrorBanner {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(OrbColor.amber)
                    Text(errorBanner)
                        .font(.caption)
                        .lineLimit(2)
                    Spacer()
                    Button("Dismiss") {
                        store.lastErrorBanner = nil
                    }
                    .buttonStyle(.plain)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(OrbColor.amber)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(OrbColor.amber.opacity(0.15))
            }

            NavigationSplitView {
                SidebarView(store: store)
                    .navigationSplitViewColumnWidth(min: 215, ideal: 232, max: 265)
            } detail: {
                sectionContent
            }

            if store.isOperationRunning || store.isOperationDrawerExpanded {
                OperationDrawerView(store: store)
            }
        }
        .preferredColorScheme(currentAppearanceMode.colorScheme)
        .tint(OrbColor.indigo)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if store.isOperationRunning {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                        Text(store.activeOperationTitle ?? "Running…")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(OrbColor.amber)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(OrbColor.amber.opacity(0.14))
                    .clipShape(Capsule())
                }

                Button {
                    showingMCPSheet = true
                } label: {
                    Label("AI MCP", systemImage: "sparkles")
                }
                .help("Connect AI coding agents via MCP")

                Menu {
                    ForEach(OrbAppearanceMode.allCases) { mode in
                        Button {
                            appearanceModeRaw = mode.rawValue
                        } label: {
                            HStack {
                                Label(mode.rawValue, systemImage: mode.systemImage)
                                if mode == currentAppearanceMode {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Label("Appearance", systemImage: currentAppearanceMode.systemImage)
                }
                .help("Switch theme (\(currentAppearanceMode.rawValue))")

                Button {
                    Task { await store.refreshAll() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .help("Refresh state (⌘R)")
            }
        }
        .onChange(of: store.selectedSection) { _, newSection in
            if newSection == .images || newSection == .volumes || newSection == .networks {
                Task { await store.refreshResources() }
            }
        }
        .sheet(isPresented: $store.showingNewMachineSheet) {
            MachineConfigSheet(
                store: store,
                initialConfig: ColimaMachineConfig(name: "dev", isExisting: false, cpus: 4, memoryGiB: 6, diskGiB: 60)
            )
            .preferredColorScheme(currentAppearanceMode.colorScheme)
        }
        .sheet(item: $store.editingMachineConfig) { config in
            MachineConfigSheet(store: store, initialConfig: config)
                .preferredColorScheme(currentAppearanceMode.colorScheme)
        }
        .sheet(isPresented: $store.showingPullImageSheet) {
            PullImageSheet(store: store)
                .preferredColorScheme(currentAppearanceMode.colorScheme)
        }
        .sheet(item: $store.runContainerTargetImage) { image in
            RunContainerSheet(store: store, preselectedImage: image.displayReference)
                .preferredColorScheme(currentAppearanceMode.colorScheme)
        }
        .sheet(isPresented: $store.showingRunCustomContainerSheet) {
            RunContainerSheet(store: store, preselectedImage: "")
                .preferredColorScheme(currentAppearanceMode.colorScheme)
        }
        .sheet(isPresented: $store.showingCleanUpSheet) {
            CleanUpSheet(store: store)
                .preferredColorScheme(currentAppearanceMode.colorScheme)
        }
        .sheet(isPresented: $showingMCPSheet) {
            MCPAgentSheet(store: store)
                .preferredColorScheme(currentAppearanceMode.colorScheme)
        }
    }

    @ViewBuilder
    private var sectionContent: some View {
        switch store.selectedSection {
        case .containers:
            ContainersSplitView(store: store)
        case .images:
            ImagesSplitView(store: store)
        case .volumes:
            VolumesSplitView(store: store)
        case .networks:
            NetworksSplitView(store: store)
        case .machines:
            MachinesSplitView(store: store)
        }
    }
}

extension ColimaMachineConfig: Identifiable {
    public var id: String { "\(isExisting)-\(name)" }
}

private struct MissingDependencyBanner: View {
    let colimaInstalled: Bool
    let dockerInstalled: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "wrench.and.screwdriver.fill")
                .foregroundStyle(OrbColor.rose)
            VStack(alignment: .leading, spacing: 2) {
                Text("Required CLI tools missing")
                    .font(.caption.weight(.semibold))
                Text("Colima: \(colimaInstalled ? "OK" : "Missing") • Docker CLI: \(dockerInstalled ? "OK" : "Missing"). Install via `brew install colima docker`.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(OrbColor.rose.opacity(0.15))
    }
}

private struct CleanUpSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var includeVolumes = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                OrbSquircleIcon(symbol: "sparkles", gradient: [OrbColor.amber, OrbColor.rose], size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Clean Up Docker Resources")
                        .font(.title3.weight(.semibold))
                    Text("Reclaim disk space inside Colima VM")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text("Remove stopped containers, dangling images, unused networks, and build cache via `docker system prune -f`.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if !store.diskUsage.items.isEmpty {
                OrbCard("Disk Breakdown", icon: "externaldrive.fill", iconTint: OrbColor.amber) {
                    VStack(spacing: 6) {
                        ForEach(store.diskUsage.items) { item in
                            HStack {
                                Text(item.type)
                                    .font(.caption.weight(.medium))
                                Spacer()
                                Text(item.size)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                BadgePill(text: item.reclaimable, color: OrbColor.amber)
                            }
                        }
                    }
                }
            }

            Toggle("Also remove unused local volumes (`--volumes`)", isOn: $includeVolumes)
                .font(.subheadline)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Clean Up") {
                    store.systemPrune(includeVolumes: includeVolumes)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 470)
    }
}
