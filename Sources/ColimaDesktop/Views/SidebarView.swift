import ColimaDesktopCore
import SwiftUI

struct SidebarView: View {
    @Bindable var store: AppStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            activeMachineCard
                .padding(.horizontal, 10)
                .padding(.top, 10)
                .padding(.bottom, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        sectionHeader("DOCKER")
                        sidebarNavRow(
                            .containers,
                            badge: store.runningContainersCount > 0 ? "\(store.runningContainersCount)" : nil,
                            badgeTint: OrbColor.emerald
                        )
                        sidebarNavRow(
                            .images,
                            badge: store.images.isEmpty ? nil : "\(store.images.count)",
                            badgeTint: OrbColor.purple
                        )
                        sidebarNavRow(
                            .volumes,
                            badge: store.volumes.isEmpty ? nil : "\(store.volumes.count)",
                            badgeTint: OrbColor.amber
                        )
                        sidebarNavRow(
                            .networks,
                            badge: store.networks.isEmpty ? nil : "\(store.networks.count)",
                            badgeTint: OrbColor.cyan
                        )
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        sectionHeader("COLIMA")
                        sidebarNavRow(
                            .machines,
                            badge: store.profiles.isEmpty ? nil : "\(store.profiles.count)",
                            badgeTint: OrbColor.emerald
                        )
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
            }

            Rectangle()
                .fill(OrbSurface.border(colorScheme))
                .frame(height: 1)

            sidebarFooter
                .padding(10)
        }
        .background(OrbSurface.sidebar(colorScheme))
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10.5, weight: .bold, design: .rounded))
            .tracking(0.8)
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 8)
            .padding(.top, 4)
            .padding(.bottom, 2)
    }

    @ViewBuilder
    private func sidebarNavRow(_ section: SidebarSection, badge: String? = nil, badgeTint: Color) -> some View {
        let isSelected = store.selectedSection == section
        SidebarNavButton(
            section: section,
            badge: badge,
            badgeTint: badgeTint,
            isSelected: isSelected
        ) {
            store.selectedSection = section
        }
    }

    private var activeMachineCard: some View {
        let running = store.isActiveProfileRunning
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                OrbSquircleIcon(
                    symbol: "cpu.fill",
                    gradient: running ? [OrbColor.emerald, OrbColor.cyan] : [OrbColor.stopped, OrbColor.stopped.opacity(0.7)],
                    size: 28,
                    dotState: store.isOperationRunning ? .starting : (running ? .running : .stopped),
                    dimmed: !running
                )

                VStack(alignment: .leading, spacing: 1) {
                    if store.profiles.count > 1 {
                        Picker("", selection: $store.selectedProfileName) {
                            ForEach(store.profiles) { p in
                                Text(p.name).tag(p.name)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .controlSize(.small)
                        .onChange(of: store.selectedProfileName) { _, _ in
                            Task { await store.refreshAll() }
                        }
                    } else {
                        Text(store.activeProfile?.name ?? "default")
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                    }

                    Text(store.isOperationRunning ? "Working…" : (running ? "Running" : "Stopped"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(store.isOperationRunning ? OrbColor.amber : (running ? OrbColor.emerald : .secondary))
                }

                Spacer()

                if let profile = store.activeProfile {
                    HStack(spacing: 4) {
                        OrbIconActionButton(
                            systemImage: profile.isRunning ? "stop.fill" : "play.fill",
                            tint: profile.isRunning ? OrbColor.rose : OrbColor.emerald,
                            size: 23,
                            disabled: store.isOperationRunning
                        ) {
                            if profile.isRunning {
                                store.stopProfile(profile.name)
                            } else {
                                store.startProfile(profile.name)
                            }
                        }
                        .help(profile.isRunning ? "Stop Colima VM" : "Start Colima VM")

                        if profile.isRunning {
                            OrbIconActionButton(
                                systemImage: "arrow.clockwise",
                                tint: OrbColor.amber,
                                size: 23,
                                disabled: store.isOperationRunning
                            ) {
                                store.restartProfile(profile.name)
                            }
                            .help("Restart Colima VM")
                        }
                    }
                }
            }

            if let profile = store.activeProfile {
                HStack(spacing: 5) {
                    BadgePill(text: profile.runtime, color: OrbColor.indigoBright)
                    BadgePill(text: profile.arch, color: OrbColor.purple)
                    if let mount = store.activeProfileStatus?.mountType {
                        BadgePill(text: mount, color: OrbColor.cyan)
                    }
                }
            } else {
                Text("No Colima machine found")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let vm = store.activeVMStats, running {
                VStack(spacing: 6) {
                    VStack(spacing: 3) {
                        HStack {
                            Text("CPU Load")
                            Spacer()
                            Text(String(format: "%.2f / %dc", vm.load1, vm.cpuCores))
                                .foregroundStyle(OrbColor.emerald)
                        }
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        ResourceBarView(ratio: vm.cpuUtilizationRatio, tint: OrbColor.emerald, height: 4.5)
                    }

                    VStack(spacing: 3) {
                        HStack {
                            Text("RAM")
                            Spacer()
                            Text("\(ByteFormatter.formatGiB(vm.memUsedBytes)) / \(ByteFormatter.formatGiB(vm.memTotalBytes))")
                                .foregroundStyle(OrbColor.indigoBright)
                        }
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        ResourceBarView(ratio: vm.memoryUtilizationRatio, tint: OrbColor.indigo, height: 4.5)
                    }
                }
            }
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: running
                            ? [OrbColor.emerald.opacity(colorScheme == .dark ? 0.14 : 0.10), OrbSurface.card(colorScheme)]
                            : [OrbSurface.card(colorScheme), OrbSurface.card(colorScheme)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(running ? OrbColor.emerald.opacity(0.32) : OrbSurface.border(colorScheme), lineWidth: 1)
        )
    }

    private var sidebarFooter: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !store.operationLogs.isEmpty {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        store.isOperationDrawerExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        if store.isOperationRunning {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: store.lastOperationFailed ? "exclamationmark.circle.fill" : "terminal.fill")
                                .foregroundStyle(store.lastOperationFailed ? OrbColor.rose : OrbColor.cyan)
                        }
                        Text(store.activeOperationTitle ?? "Task Output")
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: store.isOperationDrawerExpanded ? "chevron.down" : "chevron.up")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(OrbSurface.card(colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7)
                            .stroke(OrbSurface.border(colorScheme), lineWidth: 0.75)
                    )
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                Image(systemName: "internaldrive.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(OrbColor.amber)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Reclaimable")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    Text(store.diskUsage.reclaimableSummary)
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(OrbColor.amber)
                }
                Spacer()
                Button("Clean Up") {
                    store.showingCleanUpSheet = true
                }
                .buttonStyle(.bordered)
                .tint(OrbColor.amber)
                .controlSize(.small)
                .disabled(!store.isActiveProfileRunning || store.isOperationRunning)
            }
            .padding(9)
            .background(OrbSurface.card(colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .overlay(
                RoundedRectangle(cornerRadius: 9)
                    .stroke(OrbSurface.border(colorScheme), lineWidth: 0.75)
            )
        }
    }
}

private struct SidebarNavButton: View {
    let section: SidebarSection
    let badge: String?
    let badgeTint: Color
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                OrbSquircleIcon.forSection(section, size: 22)

                Text(section.title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? .primary : .secondary)

                Spacer()

                if let badge {
                    Text(badge)
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundStyle(badgeTint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 1.5)
                        .background(badgeTint.opacity(0.16))
                        .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(rowFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isSelected ? OrbColor.indigo.opacity(0.45) : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
    }

    private var rowFill: AnyShapeStyle {
        if isSelected {
            return AnyShapeStyle(
                LinearGradient(
                    colors: [
                        OrbColor.indigo.opacity(colorScheme == .dark ? 0.25 : 0.14),
                        OrbColor.accentBlue.opacity(colorScheme == .dark ? 0.12 : 0.07)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        }
        if isHovering {
            return AnyShapeStyle(OrbSurface.cardElevated(colorScheme).opacity(0.75))
        }
        return AnyShapeStyle(Color.clear)
    }
}
