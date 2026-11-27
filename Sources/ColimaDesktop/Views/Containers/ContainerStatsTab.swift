import ColimaDesktopCore
import SwiftUI

struct ContainerStatsTab: View {
    @Bindable var store: AppStore
    let container: ContainerSummary

    private var stats: ContainerStatsSample? {
        store.statsByContainerID[container.id]
    }

    private var cpuHistory: [Double] {
        store.cpuHistoryByContainerID[container.id] ?? []
    }

    private var memHistory: [Double] {
        store.memHistoryByContainerID[container.id] ?? []
    }

    var body: some View {
        ScrollView {
            if !container.isRunning {
                EmptyDetailPlaceholder(
                    systemImage: "chart.xyaxis.line",
                    title: "Container is stopped",
                    subtitle: "Start '\(container.displayName)' to monitor live CPU, memory, network, and disk I/O.",
                    accent: OrbColor.emerald
                )
                .frame(minHeight: 340)
            } else if let stats {
                VStack(spacing: 14) {
                    HStack(spacing: 14) {
                        OrbCard("CPU Usage", icon: "cpu.fill", iconTint: OrbColor.emerald) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(String(format: "%.2f%%", stats.cpuPercent))
                                    .font(.system(size: 28, weight: .bold, design: .rounded))
                                    .foregroundStyle(OrbColor.emerald)
                                Spacer()
                                BadgePill(text: "PIDs: \(stats.pids)", color: OrbColor.emerald)
                            }
                            SparklineView(values: cpuHistory, maxValue: 100, tint: OrbColor.emerald)
                                .frame(height: 88)
                        }

                        OrbCard("Memory Usage", icon: "memorychip.fill", iconTint: OrbColor.indigoBright) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(String(format: "%.2f%%", stats.memPercent))
                                    .font(.system(size: 28, weight: .bold, design: .rounded))
                                    .foregroundStyle(OrbColor.indigoBright)
                                Spacer()
                                Text(stats.memUsageText)
                                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                            SparklineView(values: memHistory, maxValue: 100, tint: OrbColor.indigoBright)
                                .frame(height: 88)
                        }
                    }

                    HStack(spacing: 14) {
                        OrbCard("Network I/O", icon: "arrow.up.arrow.down.circle.fill", iconTint: OrbColor.cyan) {
                            Text(stats.netIO)
                                .font(.system(size: 18, weight: .semibold, design: .monospaced))
                                .foregroundStyle(OrbColor.cyan)
                            Text("Received / Transmitted")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        OrbCard("Block I/O", icon: "internaldrive.fill", iconTint: OrbColor.amber) {
                            Text(stats.blockIO)
                                .font(.system(size: 18, weight: .semibold, design: .monospaced))
                                .foregroundStyle(OrbColor.amber)
                            Text("Read / Written")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(16)
            } else {
                ProgressView("Sampling container stats…")
                    .frame(maxWidth: .infinity, minHeight: 240)
                    .onAppear {
                        Task { await store.refreshLiveMetrics() }
                    }
            }
        }
    }
}
