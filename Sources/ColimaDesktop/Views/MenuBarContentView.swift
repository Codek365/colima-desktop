import AppKit
import ColimaDesktopCore
import SwiftUI

struct MenuBarContentView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("orbAppearanceMode") private var appearanceModeRaw: String = OrbAppearanceMode.orbDark.rawValue

    private var currentAppearanceMode: OrbAppearanceMode {
        OrbAppearanceMode(rawValue: appearanceModeRaw) ?? .orbDark
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 9) {
                OrbSquircleIcon(
                    symbol: "shippingbox.fill",
                    gradient: [OrbColor.accentBlue, OrbColor.indigo],
                    size: 30,
                    dotState: store.isOperationRunning ? .starting : (store.isActiveProfileRunning ? .running : .stopped)
                )
                VStack(alignment: .leading, spacing: 1) {
                    Text("Colima Desktop")
                        .font(.system(size: 13, weight: .semibold))
                    Text(statusSubtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(store.isActiveProfileRunning ? OrbColor.emerald : .secondary)
                }
                Spacer()
                if let profile = store.activeProfile {
                    OrbIconActionButton(
                        systemImage: profile.isRunning ? "stop.fill" : "play.fill",
                        tint: profile.isRunning ? OrbColor.rose : OrbColor.emerald,
                        size: 26,
                        disabled: store.isOperationRunning
                    ) {
                        if profile.isRunning {
                            store.stopProfile(profile.name)
                        } else {
                            store.startProfile(profile.name)
                        }
                    }
                    .help(profile.isRunning ? "Stop Colima" : "Start Colima")
                }
            }

            if store.profiles.count > 1 {
                Picker("Profile", selection: $store.selectedProfileName) {
                    ForEach(store.profiles) { profile in
                        Text(profile.name).tag(profile.name)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .onChange(of: store.selectedProfileName) { _, _ in
                    Task { await store.refreshAll() }
                }
            }

            if let vm = store.activeVMStats, store.isActiveProfileRunning {
                VStack(spacing: 6) {
                    HStack {
                        Text("Load \(String(format: "%.2f", vm.load1))")
                            .foregroundStyle(OrbColor.emerald)
                        Spacer()
                        Text("RAM \(ByteFormatter.formatGiB(vm.memUsedBytes)) / \(ByteFormatter.formatGiB(vm.memTotalBytes))")
                            .foregroundStyle(OrbColor.indigoBright)
                    }
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    ResourceBarView(ratio: vm.memoryUtilizationRatio, tint: OrbColor.indigo, height: 4.5)
                }
                .padding(8)
                .background(OrbSurface.card(colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(OrbSurface.border(colorScheme), lineWidth: 0.75)
                )
            }

            Divider()

            // Running Containers
            if !store.isActiveProfileRunning {
                Text("Colima VM is stopped.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 8)
            } else {
                let running = store.containers.filter(\.isRunning)
                if running.isEmpty {
                    Text("No running containers")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 8)
                } else {
                    Text("Running Containers (\(running.count))")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)

                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(running.prefix(10)) { container in
                                let visual = WorkloadVisual.resolve(image: container.image, name: container.displayName)
                                HStack(spacing: 8) {
                                    OrbSquircleIcon(
                                        symbol: visual.symbol,
                                        gradient: visual.gradient,
                                        size: 24,
                                        dotState: container.statusDotState
                                    )
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(container.displayName)
                                            .font(.system(size: 12, weight: .medium))
                                            .lineLimit(1)
                                        Text(container.image)
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    if let httpPort = container.ports.first(where: \.isLikelyHTTP),
                                       let url = httpPort.localhostURL {
                                        Button {
                                            NSWorkspace.shared.open(url)
                                        } label: {
                                            Text(":\(httpPort.hostPort ?? httpPort.containerPort)")
                                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(OrbColor.cyan.opacity(0.16))
                                                .foregroundStyle(OrbColor.cyan)
                                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    OrbIconActionButton(systemImage: "stop.fill", tint: OrbColor.rose, size: 22) {
                                        Task { await store.toggleContainer(container) }
                                    }
                                    .help("Stop container")
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                    .frame(maxHeight: 220)
                }
            }

            Divider()

            HStack {
                Button("Open Colima Desktop") {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                }
                .buttonStyle(.borderedProminent)
                .tint(OrbColor.indigo)
                .controlSize(.small)

                Spacer()

                Button("Quit") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 335)
        .background(OrbSurface.sidebar(colorScheme))
        .preferredColorScheme(currentAppearanceMode.colorScheme)
    }

    private var statusSubtitle: String {
        guard let profile = store.activeProfile else {
            return store.isColimaInstalled ? "No Colima machine" : "Colima CLI missing"
        }
        if store.isOperationRunning {
            return store.activeOperationTitle ?? "Working…"
        }
        return "\(profile.name) • \(profile.status) • \(profile.runtime)"
    }
}
