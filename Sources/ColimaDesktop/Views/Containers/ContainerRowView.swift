import AppKit
import ColimaDesktopCore
import SwiftUI

struct ContainerRowView: View {
    @Bindable var store: AppStore
    let container: ContainerSummary
    let isSelected: Bool
    let indented: Bool

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false

    private var stats: ContainerStatsSample? {
        store.statsByContainerID[container.id]
    }

    private var visual: WorkloadVisual {
        WorkloadVisual.resolve(image: container.image, name: container.displayName)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 9) {
                OrbSquircleIcon(
                    symbol: visual.symbol,
                    gradient: visual.gradient,
                    size: 28,
                    dotState: container.statusDotState,
                    dimmed: !container.isRunning
                )

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(container.composeService ?? container.displayName)
                            .font(.system(size: 12.5, weight: .semibold))
                            .lineLimit(1)
                        if container.composeService != nil && container.displayName != container.composeService {
                            Text(container.displayName)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                    }

                    Text(container.image)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if isHovering || isSelected {
                    HStack(spacing: 4) {
                        OrbIconActionButton(
                            systemImage: container.isRunning ? "stop.fill" : "play.fill",
                            tint: container.isRunning ? OrbColor.rose : OrbColor.emerald,
                            size: 22
                        ) {
                            Task { await store.toggleContainer(container) }
                        }
                        .help(container.isRunning ? "Stop" : "Start")

                        if container.isRunning {
                            OrbIconActionButton(
                                systemImage: "terminal.fill",
                                tint: OrbColor.cyan,
                                size: 22
                            ) {
                                store.selectedContainerID = container.id
                                store.selectedContainerTab = .terminal
                            }
                            .help("Open Terminal")
                        }
                    }
                } else if container.isRunning, let stats {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(String(format: "%.1f%%", stats.cpuPercent))
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(OrbColor.emerald)
                        Text(stats.memUsageText.components(separatedBy: " / ").first ?? "")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(OrbColor.indigoBright)
                    }
                }
            }

            let publishedPorts = container.ports.filter(\.isPublished)
            if !publishedPorts.isEmpty {
                HStack(spacing: 4) {
                    ForEach(publishedPorts.prefix(4)) { mapping in
                        PortPillButton(mapping: mapping)
                    }
                    if publishedPorts.count > 4 {
                        Text("+\(publishedPorts.count - 4)")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(.leading, 37)
            }
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 9)
        .padding(.leading, indented ? 8 : 0)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(rowBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(
                    isSelected ? visual.accent.opacity(0.6) : (isHovering ? OrbSurface.border(colorScheme) : Color.clear),
                    lineWidth: isSelected ? 1.1 : 0.75
                )
        )
        .shadow(color: isSelected ? visual.accent.opacity(0.15) : .clear, radius: 5, x: 0, y: 2)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovering = hovering
        }
        .onTapGesture {
            store.selectedContainerID = container.id
        }
        .contextMenu {
            Button(container.isRunning ? "Stop" : "Start") {
                Task { await store.toggleContainer(container) }
            }
            Button("Restart") {
                Task { await store.performContainerAction(ids: [container.id], action: .restart) }
            }
            if container.isRunning || container.state == .paused {
                Button(container.state == .paused ? "Unpause" : "Pause") {
                    Task { await store.togglePause(container) }
                }
            }
            if container.isRunning {
                Divider()
                ForEach(TerminalLauncher.availableApps) { app in
                    Button("Open Shell in \(app.rawValue)") {
                        TerminalLauncher.openContainerShell(
                            containerID: container.id,
                            dockerHost: store.activeDockerHost,
                            preferred: app
                        )
                    }
                }
            }
            Divider()
            Button("Copy Container ID") {
                store.copyToClipboard(String(container.id.prefix(12)))
            }
            Button("Copy Container Name") {
                store.copyToClipboard(container.displayName)
            }
            Divider()
            Button("Delete Container", role: .destructive) {
                Task { await store.removeContainers([container.id]) }
            }
        }
    }

    private var rowBackground: AnyShapeStyle {
        if isSelected {
            return AnyShapeStyle(
                LinearGradient(
                    colors: [
                        visual.accent.opacity(colorScheme == .dark ? 0.24 : 0.14),
                        OrbColor.indigo.opacity(colorScheme == .dark ? 0.10 : 0.06)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        }
        if isHovering {
            return AnyShapeStyle(OrbSurface.cardElevated(colorScheme).opacity(0.85))
        }
        return AnyShapeStyle(Color.clear)
    }
}
