import AppKit
import ColimaDesktopCore
import SwiftUI

struct ContainerDetailView: View {
    @Bindable var store: AppStore
    let container: ContainerSummary

    @Environment(\.colorScheme) private var colorScheme
    @State private var showingDeleteConfirm = false

    private var visual: WorkloadVisual {
        WorkloadVisual.resolve(image: container.image, name: container.displayName)
    }

    var body: some View {
        VStack(spacing: 0) {
            OrbHeaderBanner(accent: visual.accent) {
                headerContent
            }

            tabBar
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(OrbSurface.listColumn(colorScheme))

            Rectangle()
                .fill(OrbSurface.border(colorScheme))
                .frame(height: 1)

            tabContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(OrbSurface.detailCanvas(colorScheme))
        }
        .confirmationDialog(
            "Delete container '\(container.displayName)'?",
            isPresented: $showingDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                Task { await store.removeContainers([container.id]) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the container (\(String(container.id.prefix(12)))). Named volumes are preserved.")
        }
    }

    private var headerContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                OrbSquircleIcon(
                    symbol: visual.symbol,
                    gradient: visual.gradient,
                    size: 38,
                    dotState: container.statusDotState,
                    dimmed: !container.isRunning
                )

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(container.displayName)
                            .font(.system(size: 16, weight: .semibold))
                        BadgePill(
                            text: container.state.rawValue.capitalized,
                            color: container.isRunning ? OrbColor.emerald : .secondary
                        )
                        if container.healthStatus != .none {
                            BadgePill(
                                text: container.healthStatus.rawValue,
                                color: container.healthStatus == .healthy ? OrbColor.emerald : OrbColor.amber
                            )
                        }
                        if let project = container.composeProject {
                            BadgePill(text: "stack: \(project)", color: OrbColor.purple)
                        }
                    }
                    HStack(spacing: 6) {
                        Text(container.image)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text("•")
                            .foregroundStyle(.tertiary)
                        Text(container.status)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                HStack(spacing: 6) {
                    Button {
                        Task { await store.toggleContainer(container) }
                    } label: {
                        Label(container.isRunning ? "Stop" : "Start", systemImage: container.isRunning ? "stop.fill" : "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(container.isRunning ? OrbColor.rose : OrbColor.emerald)
                    .controlSize(.small)

                    Button {
                        Task { await store.performContainerAction(ids: [container.id], action: .restart) }
                    } label: {
                        Label("Restart", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .tint(OrbColor.amber)
                    .controlSize(.small)

                    Menu {
                        ForEach(TerminalLauncher.availableApps) { app in
                            Button("Shell in \(app.rawValue)") {
                                TerminalLauncher.openContainerShell(
                                    containerID: container.id,
                                    dockerHost: store.activeDockerHost,
                                    preferred: app
                                )
                            }
                        }
                    } label: {
                        Image(systemName: "terminal.fill")
                    }
                    .controlSize(.small)
                    .disabled(!container.isRunning)
                    .help("Open shell in external terminal")

                    OrbIconActionButton(systemImage: "trash.fill", tint: OrbColor.rose, size: 24) {
                        showingDeleteConfirm = true
                    }
                    .help("Delete container")
                }
            }

            if !container.ports.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(container.ports) { mapping in
                            PortPillButton(mapping: mapping)
                        }
                    }
                }
            }
        }
    }

    private var tabBar: some View {
        HStack(spacing: 6) {
            ForEach(ContainerDetailTab.allCases) { tab in
                let isSelected = store.selectedContainerTab == tab
                Button {
                    store.selectedContainerTab = tab
                } label: {
                    Label(tab.rawValue, systemImage: tab.systemImage)
                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5.5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(
                                    isSelected
                                        ? AnyShapeStyle(LinearGradient(colors: [OrbColor.indigo, OrbColor.accentBlue], startPoint: .leading, endPoint: .trailing))
                                        : AnyShapeStyle(Color.clear)
                                )
                        )
                        .foregroundStyle(isSelected ? Color.white : .secondary)
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Text(String(container.id.prefix(12)))
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(OrbColor.indigoBright)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(OrbColor.indigo.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .onTapGesture {
                    store.copyToClipboard(String(container.id.prefix(12)))
                }
                .help("Click to copy short ID")
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch store.selectedContainerTab {
        case .logs:
            ContainerLogsTab(store: store, container: container)
        case .terminal:
            if container.isRunning {
                EmbeddedTerminalView(
                    sessionKey: "\(container.id)-\(store.activeDockerHost ?? "")",
                    makeSession: {
                        PTYSession.containerExec(containerID: container.id, dockerHost: store.activeDockerHost)
                    },
                    onPopOutExternal: { app in
                        TerminalLauncher.openContainerShell(
                            containerID: container.id,
                            dockerHost: store.activeDockerHost,
                            preferred: app
                        )
                    }
                )
            } else {
                EmptyDetailPlaceholder(
                    systemImage: "terminal.fill",
                    title: "Container is not running",
                    subtitle: "Start '\(container.displayName)' to attach an interactive shell.",
                    accent: OrbColor.cyan
                )
            }
        case .info:
            ContainerInfoTab(store: store, container: container)
        case .stats:
            ContainerStatsTab(store: store, container: container)
        case .files:
            if container.isRunning {
                ContainerFilesTab(store: store, container: container)
            } else {
                EmptyDetailPlaceholder(
                    systemImage: "folder.fill",
                    title: "Container is stopped",
                    subtitle: "Start '\(container.displayName)' to browse and export container files.",
                    accent: OrbColor.amber
                )
            }
        }
    }
}
