import AppKit
import ColimaDesktopCore
import SwiftUI

struct ContainersSplitView: View {
    @Bindable var store: AppStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HSplitView {
            containerListColumn
                .frame(minWidth: 320, idealWidth: 375, maxWidth: 470)

            detailColumn
                .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var containerListColumn: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(OrbColor.indigoBright)
                        TextField("Filter containers or stacks…", text: $store.containerSearchText)
                            .textFieldStyle(.plain)
                        if !store.containerSearchText.isEmpty {
                            Button {
                                store.containerSearchText = ""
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

                    OrbIconActionButton(
                        systemImage: "plus",
                        tint: OrbColor.indigoBright,
                        size: 28,
                        disabled: !store.isActiveProfileRunning
                    ) {
                        store.showingRunCustomContainerSheet = true
                    }
                    .help("Run a container")
                }

                Picker("Filter", selection: $store.containerFilter) {
                    ForEach(ContainerFilter.allCases) { filter in
                        Text(filterLabel(filter)).tag(filter)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            .padding(10)

            Rectangle()
                .fill(OrbSurface.border(colorScheme))
                .frame(height: 1)

            if !store.isActiveProfileRunning {
                EmptyDetailPlaceholder(
                    systemImage: "power.circle.fill",
                    title: "Colima VM is stopped",
                    subtitle: "Start your Colima machine from the sidebar or Machines tab to view and manage containers.",
                    accent: OrbColor.emerald
                )
            } else {
                let grouped = store.groupedContainers
                if grouped.stacks.isEmpty && grouped.standalone.isEmpty {
                    EmptyDetailPlaceholder(
                        systemImage: "shippingbox.fill",
                        title: "No containers match",
                        subtitle: store.containers.isEmpty ? "Pull an image or run a container to get started." : "Try clearing your search or status filter.",
                        accent: OrbColor.indigo
                    )
                } else {
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(grouped.stacks) { stack in
                                ComposeStackSection(store: store, stack: stack)
                            }

                            if !grouped.standalone.isEmpty {
                                if !grouped.stacks.isEmpty {
                                    HStack(spacing: 6) {
                                        Text("STANDALONE")
                                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                            .tracking(0.8)
                                            .foregroundStyle(.tertiary)
                                        Rectangle()
                                            .fill(OrbSurface.border(colorScheme))
                                            .frame(height: 1)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.top, 6)
                                }

                                ForEach(grouped.standalone) { container in
                                    ContainerRowView(
                                        store: store,
                                        container: container,
                                        isSelected: store.selectedContainer?.id == container.id,
                                        indented: false
                                    )
                                }
                            }
                        }
                        .padding(8)
                    }
                }
            }
        }
        .background(OrbSurface.listColumn(colorScheme))
    }

    @ViewBuilder
    private var detailColumn: some View {
        Group {
            if let container = store.selectedContainer {
                ContainerDetailView(store: store, container: container)
            } else {
                EmptyDetailPlaceholder(
                    systemImage: "shippingbox.fill",
                    title: "No container selected",
                    subtitle: "Select a container on the left to inspect logs, open an interactive shell, or browse files.",
                    accent: OrbColor.indigo
                )
            }
        }
        .background(OrbSurface.detailCanvas(colorScheme))
    }

    private func filterLabel(_ filter: ContainerFilter) -> String {
        switch filter {
        case .all: return "All (\(store.containers.count))"
        case .running: return "Running (\(store.runningContainersCount))"
        case .stopped: return "Stopped (\(store.containers.count - store.runningContainersCount))"
        }
    }
}

private struct ComposeStackSection: View {
    @Bindable var store: AppStore
    let stack: ComposeStackGroup

    @Environment(\.colorScheme) private var colorScheme

    private var isCollapsed: Bool {
        store.collapsedStacks.contains(stack.name)
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 7) {
                Button {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        store.toggleStackCollapse(stack.name)
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 11)

                        OrbSquircleIcon(
                            symbol: "square.stack.3d.down.right.fill",
                            gradient: stack.runningCount > 0
                                ? [OrbColor.indigo, OrbColor.purple]
                                : [OrbColor.stopped, OrbColor.stopped.opacity(0.75)],
                            size: 22,
                            dimmed: stack.runningCount == 0
                        )

                        Text(stack.name)
                            .font(.system(size: 12.5, weight: .semibold))

                        BadgePill(
                            text: "\(stack.runningCount)/\(stack.containers.count)",
                            color: stack.runningCount > 0 ? OrbColor.emerald : .secondary
                        )
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                HStack(spacing: 4) {
                    OrbIconActionButton(
                        systemImage: stack.runningCount > 0 ? "stop.fill" : "play.fill",
                        tint: stack.runningCount > 0 ? OrbColor.rose : OrbColor.emerald,
                        size: 21
                    ) {
                        Task {
                            await store.performStackAction(stack, action: stack.runningCount > 0 ? .stop : .start)
                        }
                    }
                    .help(stack.runningCount > 0 ? "Stop stack" : "Start stack")

                    OrbIconActionButton(
                        systemImage: "arrow.clockwise",
                        tint: OrbColor.amber,
                        size: 21
                    ) {
                        Task { await store.performStackAction(stack, action: .restart) }
                    }
                    .help("Restart stack")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(OrbSurface.card(colorScheme).opacity(0.65))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(OrbSurface.border(colorScheme), lineWidth: 0.75)
            )
            .contentShape(Rectangle())
            .contextMenu {
                Button("Start Stack") {
                    Task { await store.performStackAction(stack, action: .start) }
                }
                Button("Stop Stack") {
                    Task { await store.performStackAction(stack, action: .stop) }
                }
                Button("Restart Stack") {
                    Task { await store.performStackAction(stack, action: .restart) }
                }
                if let workingDir = stack.workingDir {
                    Divider()
                    Button("Reveal Project Folder in Finder") {
                        NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: workingDir)
                    }
                }
                Divider()
                Button("Delete Stack Containers", role: .destructive) {
                    Task { await store.removeStack(stack) }
                }
            }

            if !isCollapsed {
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(stack.runningCount > 0 ? OrbColor.indigo.opacity(0.45) : OrbSurface.border(colorScheme))
                        .frame(width: 2)
                        .padding(.vertical, 4)
                        .padding(.leading, 13)
                        .padding(.trailing, 6)

                    VStack(spacing: 3) {
                        ForEach(stack.containers) { container in
                            ContainerRowView(
                                store: store,
                                container: container,
                                isSelected: store.selectedContainer?.id == container.id,
                                indented: false
                            )
                        }
                    }
                }
            }
        }
        .padding(.bottom, 4)
    }
}
