import AppKit
import Foundation
import Observation

@MainActor
@Observable
public final class AppStore {
    // MARK: - Navigation & Filter State
    public var selectedSection: SidebarSection = .containers
    public var selectedProfileName: String = "default"

    public var selectedContainerID: String?
    public var selectedContainerTab: ContainerDetailTab = .logs
    public var containerSearchText: String = ""
    public var containerFilter: ContainerFilter = .all
    public var collapsedStacks: Set<String> = []

    public var selectedImageID: String?
    public var imageSearchText: String = ""

    public var selectedVolumeName: String?
    public var volumeSearchText: String = ""
    public var volumeFilter: VolumeFilter = .all

    public var selectedNetworkID: String?
    public var networkSearchText: String = ""

    public var selectedMachineName: String?
    public var selectedMachineTab: MachineDetailTab = .overview

    // MARK: - Domain Data
    public var isColimaInstalled = true
    public var isDockerInstalled = true
    public var profiles: [ColimaProfile] = []
    public var activeProfileStatus: ColimaStatusDetail?
    public var activeVMStats: ColimaVMStats?

    public var containers: [ContainerSummary] = []
    public var statsByContainerID: [String: ContainerStatsSample] = [:]
    public var cpuHistoryByContainerID: [String: [Double]] = [:]
    public var memHistoryByContainerID: [String: [Double]] = [:]

    public var images: [ImageSummary] = []
    public var volumes: [VolumeSummary] = []
    public var networks: [NetworkSummary] = []
    public var diskUsage = SystemDiskUsage()

    // MARK: - Operation Drawer & Feedback
    public var activeOperationTitle: String?
    public var isOperationRunning = false
    public var operationLogs: [String] = []
    public var isOperationDrawerExpanded = false
    public var lastOperationFailed = false
    public var lastErrorBanner: String?
    public var lastUpdatedAt: Date?

    // MARK: - Modal Triggers
    public var showingNewMachineSheet = false
    public var editingMachineConfig: ColimaMachineConfig?
    public var showingPullImageSheet = false
    public var runContainerTargetImage: ImageSummary?
    public var showingRunCustomContainerSheet = false
    public var showingCleanUpSheet = false

    private let colimaService = ColimaService()
    private var fastPollTask: Task<Void, Never>?
    private var metricsPollTask: Task<Void, Never>?
    private var activeOperationTask: Task<Void, Never>?

    public init() {
        isColimaInstalled = colimaService.isInstalled()
        isDockerInstalled = DockerService().isInstalled()
    }

    // MARK: - Derived Computations

    public var activeProfile: ColimaProfile? {
        profiles.first(where: { $0.name == selectedProfileName }) ?? profiles.first
    }

    public var isActiveProfileRunning: Bool {
        activeProfile?.isRunning == true
    }

    public var activeDockerHost: String? {
        guard let activeProfile, activeProfile.isRunning else { return nil }
        return colimaService.dockerSocketURI(for: activeProfile.name, status: activeProfileStatus)
    }

    public var dockerService: DockerService {
        DockerService(dockerHost: activeDockerHost)
    }

    public var runningContainersCount: Int {
        containers.filter(\.isRunning).count
    }

    public var filteredContainers: [ContainerSummary] {
        let query = containerSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return containers.filter { item in
            switch containerFilter {
            case .all: break
            case .running: if !item.isRunning { return false }
            case .stopped: if item.isRunning { return false }
            }
            guard !query.isEmpty else { return true }
            return item.displayName.lowercased().contains(query)
                || item.image.lowercased().contains(query)
                || (item.composeProject?.lowercased().contains(query) ?? false)
                || (item.composeService?.lowercased().contains(query) ?? false)
        }
    }

    public var groupedContainers: (stacks: [ComposeStackGroup], standalone: [ContainerSummary]) {
        ContainerGrouper.group(filteredContainers)
    }

    public var selectedContainer: ContainerSummary? {
        if let id = selectedContainerID, let match = containers.first(where: { $0.id == id }) {
            return match
        }
        return filteredContainers.first ?? containers.first
    }

    public var filteredImages: [ImageSummary] {
        let query = imageSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return images }
        return images.filter {
            $0.displayReference.lowercased().contains(query)
                || $0.imageID.lowercased().contains(query)
        }
    }

    public var selectedImage: ImageSummary? {
        if let id = selectedImageID, let match = images.first(where: { $0.id == id }) {
            return match
        }
        return filteredImages.first ?? images.first
    }

    public var filteredVolumes: [VolumeSummary] {
        let query = volumeSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return volumes.filter { vol in
            switch volumeFilter {
            case .all: break
            case .named: if vol.isAnonymous { return false }
            case .anonymous: if !vol.isAnonymous { return false }
            }
            guard !query.isEmpty else { return true }
            return vol.name.lowercased().contains(query)
                || (vol.composeProject?.lowercased().contains(query) ?? false)
        }
    }

    public var selectedVolume: VolumeSummary? {
        if let name = selectedVolumeName, let match = volumes.first(where: { $0.name == name }) {
            return match
        }
        return filteredVolumes.first ?? volumes.first
    }

    public var filteredNetworks: [NetworkSummary] {
        let query = networkSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return networks }
        return networks.filter {
            $0.name.lowercased().contains(query)
                || $0.driver.lowercased().contains(query)
                || ($0.composeProject?.lowercased().contains(query) ?? false)
        }
    }

    public var selectedNetwork: NetworkSummary? {
        if let id = selectedNetworkID, let match = networks.first(where: { $0.id == id }) {
            return match
        }
        return filteredNetworks.first ?? networks.first
    }

    public var selectedMachine: ColimaProfile? {
        if let name = selectedMachineName, let match = profiles.first(where: { $0.name == name }) {
            return match
        }
        return activeProfile ?? profiles.first
    }

    // MARK: - Monitoring Lifecycle

    public func startMonitoring() {
        guard fastPollTask == nil else { return }

        Task {
            await refreshAll()
        }

        fastPollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                if Task.isCancelled { break }
                await self?.refreshFastState()
            }
        }

        metricsPollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                if Task.isCancelled { break }
                await self?.refreshLiveMetrics()
            }
        }
    }

    public func stopMonitoring() {
        fastPollTask?.cancel()
        fastPollTask = nil
        metricsPollTask?.cancel()
        metricsPollTask = nil
    }

    public func refreshAll() async {
        isColimaInstalled = colimaService.isInstalled()
        isDockerInstalled = DockerService().isInstalled()
        await refreshFastState()
        await refreshResources()
        await refreshLiveMetrics()
    }

    public func refreshFastState() async {
        guard isColimaInstalled else { return }
        do {
            let fetchedProfiles = try await colimaService.listProfiles()
            self.profiles = fetchedProfiles
            if !fetchedProfiles.contains(where: { $0.name == selectedProfileName }),
               let first = fetchedProfiles.first {
                selectedProfileName = first.name
            }
            if selectedMachineName == nil {
                selectedMachineName = selectedProfileName
            }

            if let active = activeProfile, active.isRunning {
                let status = try? await colimaService.status(profile: active.name)
                self.activeProfileStatus = status

                let service = DockerService(dockerHost: colimaService.dockerSocketURI(for: active.name, status: status))
                let fetchedContainers = try await service.listContainers()
                self.containers = fetchedContainers

                if let currentID = selectedContainerID, !fetchedContainers.contains(where: { $0.id == currentID }) {
                    selectedContainerID = fetchedContainers.first?.id
                } else if selectedContainerID == nil {
                    selectedContainerID = fetchedContainers.first(where: \.isRunning)?.id ?? fetchedContainers.first?.id
                }
            } else {
                self.activeProfileStatus = nil
                self.activeVMStats = nil
                self.containers = []
                self.statsByContainerID = [:]
            }
            self.lastUpdatedAt = Date()
            self.lastErrorBanner = nil
        } catch {
            self.lastErrorBanner = error.localizedDescription
        }
    }

    public func refreshResources() async {
        guard isActiveProfileRunning else {
            images = []
            volumes = []
            networks = []
            diskUsage = SystemDiskUsage()
            return
        }

        let service = dockerService
        async let imgsTask = service.listImages()
        async let volsTask = service.listVolumes()
        async let netsTask = service.listNetworks()
        async let dfTask = service.diskUsage()

        do {
            let (imgs, vols, nets, df) = try await (imgsTask, volsTask, netsTask, dfTask)
            self.images = imgs
            self.volumes = vols
            self.networks = nets
            self.diskUsage = df

            if selectedImageID == nil || !imgs.contains(where: { $0.id == selectedImageID }) {
                selectedImageID = imgs.first?.id
            }
            if selectedVolumeName == nil || !vols.contains(where: { $0.name == selectedVolumeName }) {
                selectedVolumeName = vols.first?.name
            }
            if selectedNetworkID == nil || !nets.contains(where: { $0.id == selectedNetworkID }) {
                selectedNetworkID = nets.first?.id
            }
        } catch {
            self.lastErrorBanner = error.localizedDescription
        }
    }

    public func refreshLiveMetrics() async {
        guard let active = activeProfile, active.isRunning else { return }
        let service = dockerService

        async let statsSnapshot = try? service.fetchStatsSnapshot()
        async let vmStats = try? colimaService.vmStats(profile: active.name)

        let (samples, vm) = await (statsSnapshot, vmStats)
        if let vm {
            self.activeVMStats = vm
        }
        if let samples {
            var nextStats: [String: ContainerStatsSample] = [:]
            for sample in samples {
                nextStats[sample.id] = sample

                var cpuHist = cpuHistoryByContainerID[sample.id] ?? []
                cpuHist.append(sample.cpuPercent)
                if cpuHist.count > 30 { cpuHist.removeFirst(cpuHist.count - 30) }
                cpuHistoryByContainerID[sample.id] = cpuHist

                var memHist = memHistoryByContainerID[sample.id] ?? []
                memHist.append(sample.memPercent)
                if memHist.count > 30 { memHist.removeFirst(memHist.count - 30) }
                memHistoryByContainerID[sample.id] = memHist
            }
            self.statsByContainerID = nextStats
        }
    }

    // MARK: - Container Actions

    public func toggleContainer(_ container: ContainerSummary) async {
        await performContainerAction(
            ids: [container.id],
            action: container.isRunning ? .stop : .start
        )
    }

    public enum ContainerActionKind {
        case start, stop, restart
    }

    public func performContainerAction(ids: [String], action: ContainerActionKind) async {
        let service = dockerService
        do {
            switch action {
            case .start: try await service.startContainers(ids)
            case .stop: try await service.stopContainers(ids)
            case .restart: try await service.restartContainers(ids)
            }
            await refreshFastState()
            await refreshLiveMetrics()
        } catch {
            lastErrorBanner = error.localizedDescription
        }
    }

    public func togglePause(_ container: ContainerSummary) async {
        do {
            if container.state == .paused {
                try await dockerService.unpauseContainer(id: container.id)
            } else {
                try await dockerService.pauseContainer(id: container.id)
            }
            await refreshFastState()
        } catch {
            lastErrorBanner = error.localizedDescription
        }
    }

    public func removeContainers(_ ids: [String], force: Bool = true) async {
        do {
            try await dockerService.removeContainers(ids, force: force)
            await refreshFastState()
            await refreshResources()
        } catch {
            lastErrorBanner = error.localizedDescription
        }
    }

    public func toggleStackCollapse(_ stackName: String) {
        if collapsedStacks.contains(stackName) {
            collapsedStacks.remove(stackName)
        } else {
            collapsedStacks.insert(stackName)
        }
    }

    public func performStackAction(_ stack: ComposeStackGroup, action: ContainerActionKind) async {
        let ids = stack.containers.map(\.id)
        await performContainerAction(ids: ids, action: action)
    }

    public func removeStack(_ stack: ComposeStackGroup) async {
        let ids = stack.containers.map(\.id)
        await removeContainers(ids, force: true)
    }

    // MARK: - Image / Volume / Network Actions

    public func pullImage(reference: String) {
        let trimmed = reference.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let stream = dockerService.pullImage(reference: trimmed)
        runStreamingOperation(title: "Pulling \(trimmed)", stream: stream) { [weak self] in
            await self?.refreshResources()
        }
    }

    public func removeImage(_ image: ImageSummary, force: Bool = false) async {
        do {
            let target = image.displayReference.hasPrefix("<dangling>") ? image.imageID : image.displayReference
            try await dockerService.removeImages([target], force: force)
            await refreshResources()
        } catch {
            lastErrorBanner = error.localizedDescription
        }
    }

    public func pruneImages(allUnused: Bool = false) {
        runStreamingOperation(title: "Pruning unused images", stream: dockerService.pruneImages(allUnused: allUnused)) { [weak self] in
            await self?.refreshResources()
        }
    }

    public func removeVolume(_ volume: VolumeSummary, force: Bool = false) async {
        do {
            try await dockerService.removeVolumes([volume.name], force: force)
            await refreshResources()
        } catch {
            lastErrorBanner = error.localizedDescription
        }
    }

    public func pruneVolumes() {
        runStreamingOperation(title: "Pruning unused volumes", stream: dockerService.pruneVolumes()) { [weak self] in
            await self?.refreshResources()
        }
    }

    public func removeNetwork(_ network: NetworkSummary) async {
        do {
            try await dockerService.removeNetworks([network.id])
            await refreshResources()
        } catch {
            lastErrorBanner = error.localizedDescription
        }
    }

    public func pruneNetworks() {
        runStreamingOperation(title: "Pruning unused networks", stream: dockerService.pruneNetworks()) { [weak self] in
            await self?.refreshResources()
        }
    }

    public func systemPrune(includeVolumes: Bool) {
        runStreamingOperation(
            title: includeVolumes ? "Cleaning up system & volumes" : "Cleaning up unused Docker data",
            stream: dockerService.systemPrune(includeVolumes: includeVolumes)
        ) { [weak self] in
            await self?.refreshAll()
        }
    }

    // MARK: - Colima Machine Actions

    public func startProfile(_ profileName: String) {
        selectedProfileName = profileName
        runStreamingOperation(title: "Starting Colima (\(profileName))", stream: colimaService.quickStart(profile: profileName)) { [weak self] in
            await self?.refreshAll()
        }
    }

    public func stopProfile(_ profileName: String, force: Bool = false) {
        runStreamingOperation(title: "Stopping Colima (\(profileName))", stream: colimaService.stop(profile: profileName, force: force)) { [weak self] in
            await self?.refreshAll()
        }
    }

    public func restartProfile(_ profileName: String) {
        selectedProfileName = profileName
        runStreamingOperation(title: "Restarting Colima (\(profileName))", stream: colimaService.restart(profile: profileName)) { [weak self] in
            await self?.refreshAll()
        }
    }

    public func applyMachineConfig(_ config: ColimaMachineConfig, restartIfRunning: Bool = true) {
        let targetName = config.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "default" : config.name.trimmingCharacters(in: .whitespacesAndNewlines)
        selectedProfileName = targetName
        selectedMachineName = targetName

        let wasRunning = profiles.first(where: { $0.name == targetName })?.isRunning == true
        if config.isExisting && wasRunning && restartIfRunning {
            let stream = AsyncThrowingStream<String, Error> { continuation in
                let task = Task {
                    do {
                        continuation.yield("Stopping \(targetName) to apply updated VM resources...")
                        for try await line in self.colimaService.stop(profile: targetName, force: false) {
                            continuation.yield(line)
                        }
                        continuation.yield("Starting \(targetName) with updated configuration...")
                        for try await line in self.colimaService.start(config: config) {
                            continuation.yield(line)
                        }
                        continuation.finish()
                    } catch {
                        continuation.finish(throwing: error)
                    }
                }
                continuation.onTermination = { _ in task.cancel() }
            }
            runStreamingOperation(title: "Updating Colima (\(targetName))", stream: stream) { [weak self] in
                await self?.refreshAll()
            }
        } else {
            let title = config.isExisting ? "Starting Colima (\(targetName))" : "Creating Colima (\(targetName))"
            runStreamingOperation(title: title, stream: colimaService.start(config: config)) { [weak self] in
                await self?.refreshAll()
            }
        }
    }

    public func deleteProfile(_ profileName: String) {
        runStreamingOperation(title: "Deleting Colima (\(profileName))", stream: colimaService.delete(profile: profileName)) { [weak self] in
            await self?.refreshAll()
        }
    }

    // MARK: - Streaming Operation Runner

    public func runStreamingOperation(
        title: String,
        stream: AsyncThrowingStream<String, Error>,
        onComplete: (@MainActor () async -> Void)? = nil
    ) {
        activeOperationTask?.cancel()
        activeOperationTitle = title
        isOperationRunning = true
        lastOperationFailed = false
        operationLogs = ["▶ \(title)"]
        isOperationDrawerExpanded = true

        activeOperationTask = Task { [weak self] in
            guard let self else { return }
            do {
                for try await line in stream {
                    let clean = ANSIParser.stripANSI(line).trimmingCharacters(in: .newlines)
                    if !clean.isEmpty {
                        self.operationLogs.append(clean)
                        if self.operationLogs.count > 500 {
                            self.operationLogs.removeFirst(self.operationLogs.count - 500)
                        }
                    }
                }
                self.operationLogs.append("✓ Completed: \(title)")
                self.isOperationRunning = false
                if let onComplete {
                    await onComplete()
                }
            } catch is CancellationError {
                self.operationLogs.append("◼ Cancelled: \(title)")
                self.isOperationRunning = false
            } catch {
                self.operationLogs.append("✕ Error: \(error.localizedDescription)")
                self.lastOperationFailed = true
                self.isOperationRunning = false
                self.lastErrorBanner = error.localizedDescription
            }
        }
    }

    public func cancelActiveOperation() {
        activeOperationTask?.cancel()
        activeOperationTask = nil
        isOperationRunning = false
    }

    public func containersMounting(volumeName: String) -> [ContainerSummary] {
        containers.filter { container in
            container.mountsSummary.split(separator: ",").contains {
                $0.trimmingCharacters(in: .whitespaces) == volumeName
            }
        }
    }

    public func copyToClipboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
