import ColimaDesktopCore
import SwiftUI

struct NetworksSplitView: View {
    @Bindable var store: AppStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HSplitView {
            listColumn
                .frame(minWidth: 310, idealWidth: 360, maxWidth: 460)

            detailColumn
                .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var listColumn: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(OrbColor.cyan)
                    TextField("Filter networks…", text: $store.networkSearchText)
                        .textFieldStyle(.plain)
                    if !store.networkSearchText.isEmpty {
                        Button {
                            store.networkSearchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(OrbSurface.card(colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(OrbSurface.border(colorScheme), lineWidth: 0.75)
                )

                HStack {
                    Text("\(store.filteredNetworks.count) networks")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Prune Unused") {
                        store.pruneNetworks()
                    }
                    .buttonStyle(.plain)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(OrbColor.amber)
                    .disabled(!store.isActiveProfileRunning || store.isOperationRunning)
                }
            }
            .padding(10)

            Rectangle()
                .fill(OrbSurface.border(colorScheme))
                .frame(height: 1)

            if !store.isActiveProfileRunning {
                EmptyDetailPlaceholder(
                    systemImage: "network",
                    title: "Colima VM is stopped",
                    subtitle: "Start your Colima machine to inspect Docker networks.",
                    accent: OrbColor.cyan
                )
            } else if store.filteredNetworks.isEmpty {
                EmptyDetailPlaceholder(
                    systemImage: "network",
                    title: "No networks found",
                    subtitle: "No Docker networks match your search.",
                    accent: OrbColor.cyan
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(store.filteredNetworks) { net in
                            OrbSelectableRow(
                                isSelected: store.selectedNetwork?.id == net.id,
                                accent: OrbColor.cyan,
                                onTap: { store.selectedNetworkID = net.id }
                            ) {
                                HStack(spacing: 9) {
                                    OrbSquircleIcon(
                                        symbol: "network",
                                        gradient: net.isBuiltIn
                                            ? [OrbColor.stopped, OrbColor.stopped.opacity(0.75)]
                                            : [OrbColor.cyan, OrbColor.accentBlue],
                                        size: 26,
                                        dimmed: net.isBuiltIn
                                    )
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(net.name)
                                            .font(.system(size: 12.5, weight: .semibold))
                                        HStack(spacing: 5) {
                                            Text(net.driver)
                                                .foregroundStyle(OrbColor.cyan)
                                            Text("• \(net.scope)")
                                                .foregroundStyle(.secondary)
                                            if let project = net.composeProject {
                                                Text("• \(project)")
                                                    .foregroundStyle(OrbColor.purple)
                                            }
                                        }
                                        .font(.system(size: 10.5))
                                    }
                                    Spacer()
                                    if net.isBuiltIn {
                                        BadgePill(text: "built-in", color: .secondary)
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
            if let network = store.selectedNetwork {
                NetworkDetailView(store: store, network: network)
            } else {
                EmptyDetailPlaceholder(
                    systemImage: "network",
                    title: "No network selected",
                    subtitle: "Select a network to view IPAM subnets, gateways, and attached containers.",
                    accent: OrbColor.cyan
                )
            }
        }
        .background(OrbSurface.detailCanvas(colorScheme))
    }
}

private struct NetworkDetailView: View {
    @Bindable var store: AppStore
    let network: NetworkSummary

    @State private var detail: NetworkInspectDetail?
    @State private var isLoading = false

    var body: some View {
        VStack(spacing: 0) {
            OrbHeaderBanner(accent: OrbColor.cyan) {
                HStack(spacing: 12) {
                    OrbSquircleIcon(
                        symbol: "network",
                        gradient: [OrbColor.cyan, OrbColor.accentBlue],
                        size: 38
                    )
                    VStack(alignment: .leading, spacing: 3) {
                        Text(network.name)
                            .font(.system(size: 16, weight: .semibold))
                        HStack(spacing: 6) {
                            BadgePill(text: network.driver, color: OrbColor.cyan)
                            BadgePill(text: network.scope, color: .secondary)
                            if let project = network.composeProject {
                                BadgePill(text: "stack: \(project)", color: OrbColor.purple)
                            }
                            if network.isInternal {
                                BadgePill(text: "internal", color: OrbColor.amber)
                            }
                        }
                    }
                    Spacer()
                    if !network.isBuiltIn {
                        OrbIconActionButton(systemImage: "trash.fill", tint: OrbColor.rose, size: 26) {
                            Task { await store.removeNetwork(network) }
                        }
                        .help("Delete network")
                    }
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if isLoading && detail == nil {
                        ProgressView("Inspecting network…")
                    } else if let detail {
                        OrbCard("IPAM & Routing", icon: "point.topleft.down.curvedto.point.bottomright.up.fill", iconTint: OrbColor.cyan) {
                            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                                GridRow {
                                    Text("Network ID").foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
                                    Text(String(detail.id.prefix(12))).font(.system(size: 12, design: .monospaced))
                                }
                                GridRow {
                                    Text("Subnets").foregroundStyle(.secondary)
                                    Text(detail.subnets.isEmpty ? "—" : detail.subnets.joined(separator: ", "))
                                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                                        .foregroundStyle(OrbColor.cyan)
                                }
                                GridRow {
                                    Text("Gateways").foregroundStyle(.secondary)
                                    Text(detail.gateways.isEmpty ? "—" : detail.gateways.joined(separator: ", "))
                                        .font(.system(size: 12, design: .monospaced))
                                }
                                GridRow {
                                    Text("Attachable").foregroundStyle(.secondary)
                                    Text(detail.attachable ? "Yes" : "No")
                                }
                            }
                            .font(.system(size: 12))
                        }

                        OrbCard("Connected Containers (\(detail.containers.count))", icon: "shippingbox.fill", iconTint: OrbColor.emerald) {
                            if detail.containers.isEmpty {
                                Text("No containers currently connected")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                VStack(spacing: 8) {
                                    ForEach(detail.containers) { c in
                                        HStack {
                                            Text(c.name)
                                                .font(.system(size: 12.5, weight: .medium))
                                            Spacer()
                                            if !c.ipv4Address.isEmpty {
                                                BadgePill(text: c.ipv4Address, color: OrbColor.cyan)
                                            }
                                            Button("Inspect") {
                                                store.selectedSection = .containers
                                                store.selectedContainerID = c.id
                                            }
                                            .buttonStyle(.bordered)
                                            .tint(OrbColor.indigoBright)
                                            .controlSize(.small)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
        .task(id: network.id) {
            isLoading = true
            detail = try? await store.dockerService.inspectNetwork(id: network.id)
            isLoading = false
        }
    }
}
