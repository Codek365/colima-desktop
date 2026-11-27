import ColimaDesktopCore
import SwiftUI

struct VolumesSplitView: View {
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
                        .foregroundStyle(OrbColor.amber)
                    TextField("Filter volumes…", text: $store.volumeSearchText)
                        .textFieldStyle(.plain)
                    if !store.volumeSearchText.isEmpty {
                        Button {
                            store.volumeSearchText = ""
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
                    Picker("Volume Filter", selection: $store.volumeFilter) {
                        ForEach(VolumeFilter.allCases) { f in
                            Text(f.rawValue).tag(f)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    Button("Prune") {
                        store.pruneVolumes()
                    }
                    .buttonStyle(.bordered)
                    .tint(OrbColor.amber)
                    .controlSize(.small)
                    .disabled(!store.isActiveProfileRunning || store.isOperationRunning)
                }
            }
            .padding(10)

            Rectangle()
                .fill(OrbSurface.border(colorScheme))
                .frame(height: 1)

            if !store.isActiveProfileRunning {
                EmptyDetailPlaceholder(
                    systemImage: "externaldrive.fill",
                    title: "Colima VM is stopped",
                    subtitle: "Start your Colima machine to inspect Docker volumes.",
                    accent: OrbColor.amber
                )
            } else if store.filteredVolumes.isEmpty {
                EmptyDetailPlaceholder(
                    systemImage: "externaldrive.fill",
                    title: "No volumes found",
                    subtitle: "No local Docker volumes match your filter.",
                    accent: OrbColor.amber
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(store.filteredVolumes) { volume in
                            let attached = store.containersMounting(volumeName: volume.name)
                            OrbSelectableRow(
                                isSelected: store.selectedVolume?.name == volume.name,
                                accent: OrbColor.amber,
                                onTap: { store.selectedVolumeName = volume.name }
                            ) {
                                HStack(spacing: 9) {
                                    OrbSquircleIcon(
                                        symbol: "externaldrive.fill",
                                        gradient: [OrbColor.amber, Color(red: 0.92, green: 0.35, blue: 0.05)],
                                        size: 26,
                                        dotState: attached.isEmpty ? nil : .running,
                                        dimmed: attached.isEmpty
                                    )
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(volume.shortDisplayName)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .lineLimit(1)
                                        HStack(spacing: 5) {
                                            Text(volume.driver)
                                                .foregroundStyle(OrbColor.amber)
                                            if let project = volume.composeProject {
                                                Text("• \(project)")
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        .font(.system(size: 10.5))
                                    }
                                    Spacer()
                                    if !attached.isEmpty {
                                        BadgePill(text: "\(attached.count) in use", color: OrbColor.emerald)
                                    } else if volume.isAnonymous {
                                        BadgePill(text: "anon", color: .secondary)
                                    }
                                }
                            }
                            .contextMenu {
                                Button("Copy Volume Name") {
                                    store.copyToClipboard(volume.name)
                                }
                                Button("Copy Mountpoint") {
                                    store.copyToClipboard(volume.mountpoint)
                                }
                                Divider()
                                Button("Delete Volume", role: .destructive) {
                                    Task { await store.removeVolume(volume, force: false) }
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
            if let volume = store.selectedVolume {
                let mountedBy = store.containersMounting(volumeName: volume.name)
                VStack(spacing: 0) {
                    OrbHeaderBanner(accent: OrbColor.amber) {
                        HStack(spacing: 12) {
                            OrbSquircleIcon(
                                symbol: "externaldrive.fill",
                                gradient: [OrbColor.amber, Color(red: 0.92, green: 0.35, blue: 0.05)],
                                size: 38,
                                dotState: mountedBy.isEmpty ? nil : .running
                            )
                            VStack(alignment: .leading, spacing: 3) {
                                Text(volume.name)
                                    .font(.system(size: 15, weight: .semibold, design: .monospaced))
                                    .textSelection(.enabled)
                                HStack(spacing: 6) {
                                    BadgePill(text: volume.driver, color: OrbColor.amber)
                                    BadgePill(text: volume.scope, color: .secondary)
                                    if let project = volume.composeProject {
                                        BadgePill(text: "stack: \(project)", color: OrbColor.purple)
                                    }
                                    if volume.isAnonymous {
                                        BadgePill(text: "Anonymous", color: OrbColor.warning)
                                    }
                                }
                            }
                            Spacer()
                            OrbIconActionButton(
                                systemImage: "trash.fill",
                                tint: OrbColor.rose,
                                size: 26,
                                disabled: !mountedBy.isEmpty
                            ) {
                                Task { await store.removeVolume(volume, force: false) }
                            }
                            .help(mountedBy.isEmpty ? "Delete volume" : "Detach containers first")
                        }
                    }

                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            OrbCard("Volume Details", icon: "info.circle.fill", iconTint: OrbColor.amber) {
                                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
                                    GridRow {
                                        Text("Mountpoint (VM)").foregroundStyle(.secondary).frame(width: 120, alignment: .leading)
                                        Text(volume.mountpoint).font(.system(size: 11.5, design: .monospaced)).textSelection(.enabled)
                                    }
                                    if let project = volume.composeProject {
                                        GridRow {
                                            Text("Compose Stack").foregroundStyle(.secondary)
                                            Text(project).font(.system(size: 12, weight: .semibold)).foregroundStyle(OrbColor.purple)
                                        }
                                    }
                                }
                                .font(.system(size: 12))
                            }

                            OrbCard("Mounted By Containers (\(mountedBy.count))", icon: "shippingbox.fill", iconTint: OrbColor.emerald) {
                                if mountedBy.isEmpty {
                                    Text("Not attached to any container")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                } else {
                                    ForEach(mountedBy) { c in
                                        HStack {
                                            StatusDotView(state: c.statusDotState, size: 7)
                                            Text(c.displayName)
                                                .font(.system(size: 12.5, weight: .medium))
                                            Spacer()
                                            Button("Open Container") {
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

                            if !volume.labels.isEmpty {
                                OrbCard("Labels", icon: "tag.fill", iconTint: OrbColor.purple) {
                                    ForEach(volume.labels.keys.sorted(), id: \.self) { k in
                                        HStack(alignment: .top) {
                                            Text(k)
                                                .font(.system(size: 11, design: .monospaced))
                                                .foregroundStyle(.secondary)
                                                .frame(width: 220, alignment: .leading)
                                            Text(volume.labels[k] ?? "")
                                                .font(.system(size: 11, design: .monospaced))
                                                .textSelection(.enabled)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(16)
                    }
                }
            } else {
                EmptyDetailPlaceholder(
                    systemImage: "externaldrive.fill",
                    title: "No volume selected",
                    subtitle: "Select a volume to inspect its mountpoint and attached containers.",
                    accent: OrbColor.amber
                )
            }
        }
        .background(OrbSurface.detailCanvas(colorScheme))
    }
}
