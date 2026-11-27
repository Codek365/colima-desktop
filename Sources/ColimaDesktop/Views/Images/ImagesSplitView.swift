import ColimaDesktopCore
import SwiftUI

struct ImagesSplitView: View {
    @Bindable var store: AppStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HSplitView {
            listColumn
                .frame(minWidth: 310, idealWidth: 365, maxWidth: 460)

            detailColumn
                .frame(minWidth: 440, maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var listColumn: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(OrbColor.purple)
                        TextField("Filter images…", text: $store.imageSearchText)
                            .textFieldStyle(.plain)
                        if !store.imageSearchText.isEmpty {
                            Button {
                                store.imageSearchText = ""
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

                    Button {
                        store.showingPullImageSheet = true
                    } label: {
                        Label("Pull", systemImage: "arrow.down.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OrbColor.purple)
                    .controlSize(.small)
                    .disabled(!store.isActiveProfileRunning)
                }

                HStack {
                    Text("\(store.filteredImages.count) images")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Prune Unused") {
                        store.pruneImages(allUnused: false)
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
                    systemImage: "square.stack.3d.up.fill",
                    title: "Colima VM is stopped",
                    subtitle: "Start your Colima machine to inspect and manage Docker images.",
                    accent: OrbColor.purple
                )
            } else if store.filteredImages.isEmpty {
                EmptyDetailPlaceholder(
                    systemImage: "square.stack.3d.up.fill",
                    title: "No images found",
                    subtitle: "Pull an image to get started.",
                    accent: OrbColor.purple
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(store.filteredImages) { image in
                            let visual = WorkloadVisual.resolve(image: image.repository, name: image.tag)
                            OrbSelectableRow(
                                isSelected: store.selectedImage?.id == image.id,
                                accent: OrbColor.purple,
                                onTap: { store.selectedImageID = image.id }
                            ) {
                                HStack(spacing: 9) {
                                    OrbSquircleIcon(
                                        symbol: visual.symbol,
                                        gradient: visual.gradient,
                                        size: 28,
                                        dotState: image.isInUse ? .running : nil,
                                        dimmed: !image.isInUse
                                    )

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(image.displayReference)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .lineLimit(1)
                                        HStack(spacing: 6) {
                                            Text(image.size)
                                                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                                .foregroundStyle(OrbColor.purple)
                                            Text("•")
                                                .foregroundStyle(.tertiary)
                                            Text(image.createdSince)
                                                .font(.system(size: 10.5))
                                                .foregroundStyle(.secondary)
                                        }
                                    }

                                    Spacer()

                                    if image.isInUse {
                                        BadgePill(text: "In Use", color: OrbColor.emerald)
                                    }
                                }
                            }
                            .contextMenu {
                                Button("Run Container…") {
                                    store.runContainerTargetImage = image
                                }
                                Button("Copy Image Reference") {
                                    store.copyToClipboard(image.displayReference)
                                }
                                Divider()
                                Button("Delete Image", role: .destructive) {
                                    Task { await store.removeImage(image, force: false) }
                                }
                                Button("Force Delete", role: .destructive) {
                                    Task { await store.removeImage(image, force: true) }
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
            if let image = store.selectedImage {
                ImageDetailView(store: store, image: image)
            } else {
                EmptyDetailPlaceholder(
                    systemImage: "square.stack.3d.up.fill",
                    title: "No image selected",
                    subtitle: "Select an image to view layers, tags, or launch a container.",
                    accent: OrbColor.purple
                )
            }
        }
        .background(OrbSurface.detailCanvas(colorScheme))
    }
}

private struct ImageDetailView: View {
    @Bindable var store: AppStore
    let image: ImageSummary

    @State private var layers: [ImageHistoryLayer] = []
    @State private var isLoading = false

    private var visual: WorkloadVisual {
        WorkloadVisual.resolve(image: image.repository, name: image.tag)
    }

    var body: some View {
        VStack(spacing: 0) {
            OrbHeaderBanner(accent: OrbColor.purple) {
                HStack(spacing: 12) {
                    OrbSquircleIcon(
                        symbol: visual.symbol,
                        gradient: visual.gradient,
                        size: 38,
                        dotState: image.isInUse ? .running : nil
                    )
                    VStack(alignment: .leading, spacing: 3) {
                        Text(image.displayReference)
                            .font(.system(size: 16, weight: .semibold))
                        HStack(spacing: 8) {
                            BadgePill(text: image.size, color: OrbColor.purple)
                            BadgePill(
                                text: image.isInUse ? "In Use (\(image.containersCount))" : "Unused",
                                color: image.isInUse ? OrbColor.emerald : .secondary
                            )
                            Text(image.imageID)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    Spacer()

                    Button {
                        store.runContainerTargetImage = image
                    } label: {
                        Label("Run…", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OrbColor.emerald)
                    .controlSize(.small)

                    OrbIconActionButton(systemImage: "trash.fill", tint: OrbColor.rose, size: 24) {
                        Task { await store.removeImage(image, force: image.isInUse) }
                    }
                    .help("Delete image")
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    OrbCard("Image Details", icon: "info.circle.fill", iconTint: OrbColor.purple) {
                        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                            GridRow {
                                Text("Repository").foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
                                Text(image.repository).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                            }
                            GridRow {
                                Text("Tag").foregroundStyle(.secondary)
                                Text(image.tag).font(.system(size: 12, design: .monospaced)).foregroundStyle(OrbColor.cyan)
                            }
                            GridRow {
                                Text("Created").foregroundStyle(.secondary)
                                Text("\(image.createdSince) (\(image.createdAt))").font(.system(size: 12))
                            }
                            GridRow {
                                Text("Disk Size").foregroundStyle(.secondary)
                                Text(image.size).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(OrbColor.purple)
                            }
                        }
                        .font(.system(size: 12))
                    }

                    OrbCard("Image Layers (\(layers.count))", icon: "square.3.layers.3d", iconTint: OrbColor.indigoBright) {
                        if isLoading {
                            ProgressView("Loading layer history…")
                        } else if layers.isEmpty {
                            Text("No layer history available")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            VStack(spacing: 8) {
                                ForEach(layers) { layer in
                                    HStack(alignment: .top, spacing: 10) {
                                        Text(layer.size)
                                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(OrbColor.cyan)
                                            .frame(width: 68, alignment: .trailing)
                                        Text(layer.createdBy)
                                            .font(.system(size: 11, design: .monospaced))
                                            .textSelection(.enabled)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    Divider()
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
        .task(id: image.id) {
            isLoading = true
            layers = (try? await store.dockerService.imageHistory(id: image.imageID)) ?? []
            isLoading = false
        }
    }
}

struct PullImageSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var reference = "alpine:latest"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                OrbSquircleIcon(symbol: "arrow.down.circle.fill", gradient: [OrbColor.purple, OrbColor.magenta], size: 32)
                Text("Pull Docker Image")
                    .font(.title3.weight(.semibold))
            }
            Text("Enter an image reference such as `nginx:alpine`, `postgres:17`, or `ghcr.io/org/app:tag`.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            TextField("Image reference", text: $reference)
                .textFieldStyle(.roundedBorder)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Pull Image") {
                    store.pullImage(reference: reference)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(OrbColor.purple)
                .disabled(reference.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 440)
    }
}

struct RunContainerSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var imageRef: String
    @State private var containerName = ""
    @State private var portsText = ""
    @State private var envText = ""
    @State private var commandText = ""
    @State private var errorMessage: String?
    @State private var isSubmitting = false

    init(store: AppStore, preselectedImage: String) {
        self.store = store
        _imageRef = State(initialValue: preselectedImage)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                OrbSquircleIcon(symbol: "play.fill", gradient: [OrbColor.emerald, OrbColor.cyan], size: 32)
                Text("Run New Container")
                    .font(.title3.weight(.semibold))
            }

            Form {
                TextField("Image", text: $imageRef, prompt: Text("e.g. nginx:alpine"))
                TextField("Name (optional)", text: $containerName, prompt: Text("e.g. my-nginx"))
                TextField("Ports (comma-separated)", text: $portsText, prompt: Text("e.g. 8080:80, 8443:443"))
                TextField("Env vars (comma-separated)", text: $envText, prompt: Text("e.g. NODE_ENV=development, PORT=3000"))
                TextField("Command (optional)", text: $commandText, prompt: Text("e.g. sleep 3600"))
            }
            .formStyle(.grouped)

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(OrbColor.rose)
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Run Container") {
                    submit()
                }
                .buttonStyle(.borderedProminent)
                .tint(OrbColor.emerald)
                .disabled(isSubmitting || imageRef.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 480)
    }

    private func submit() {
        isSubmitting = true
        errorMessage = nil
        let ports = portsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        let envs = envText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        let image = imageRef.trimmingCharacters(in: .whitespacesAndNewlines)

        Task {
            do {
                let id = try await store.dockerService.runContainer(
                    image: image,
                    name: containerName.isEmpty ? nil : containerName,
                    ports: ports,
                    envVars: envs,
                    detach: true,
                    command: commandText.isEmpty ? nil : commandText
                )
                await store.refreshFastState()
                await store.refreshResources()
                store.selectedSection = .containers
                store.selectedContainerID = id
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
            isSubmitting = false
        }
    }
}
