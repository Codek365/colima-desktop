import Foundation

public struct PortMapping: Identifiable, Hashable, Sendable {
    public var id: String {
        "\(hostIP ?? ""):\(hostPort.map(String.init) ?? "")->\(containerPort)/\(proto)"
    }

    public let hostIP: String?
    public let hostPort: Int?
    public let containerPort: Int
    public let proto: String

    public init(hostIP: String? = nil, hostPort: Int? = nil, containerPort: Int, proto: String = "tcp") {
        self.hostIP = hostIP
        self.hostPort = hostPort
        self.containerPort = containerPort
        self.proto = proto
    }

    public var isPublished: Bool {
        hostPort != nil
    }

    public var displayBadge: String {
        if let hostPort {
            if hostPort == containerPort {
                return ":\(hostPort)/\(proto)"
            }
            return ":\(hostPort) → \(containerPort)"
        }
        return "\(containerPort)/\(proto)"
    }

    private static let nonHTTPPorts: Set<Int> = [22, 25, 53, 389, 636, 1433, 1521, 3306, 3307, 5432, 5433, 5672, 6379, 6380, 9200, 11211, 27017, 33060]

    public var isLikelyHTTP: Bool {
        guard proto.lowercased() == "tcp", let hostPort else { return false }
        if Self.nonHTTPPorts.contains(hostPort) || Self.nonHTTPPorts.contains(containerPort) {
            return false
        }
        if hostPort == 80 || hostPort == 443 || containerPort == 80 || containerPort == 443 {
            return true
        }
        let httpRanges = [3000...3999, 4000...4999, 5000...5199, 8000...8999, 9000...9099]
        return httpRanges.contains { $0.contains(hostPort) || $0.contains(containerPort) }
    }

    public var localhostURL: URL? {
        guard let hostPort else { return nil }
        let scheme = (hostPort == 443 || containerPort == 443) ? "https" : "http"
        return URL(string: "\(scheme)://localhost:\(hostPort)")
    }
}

public enum ContainerLifecycleState: String, Hashable, Sendable {
    case running
    case exited
    case paused
    case restarting
    case created
    case dead
    case unknown

    public init(raw: String) {
        self = ContainerLifecycleState(rawValue: raw.lowercased()) ?? .unknown
    }
}

public enum ContainerHealthState: String, Hashable, Sendable {
    case healthy
    case unhealthy
    case starting
    case none

    public init(raw: String?) {
        switch (raw ?? "").lowercased() {
        case "healthy": self = .healthy
        case "unhealthy": self = .unhealthy
        case "starting": self = .starting
        default: self = .none
        }
    }
}

public struct ContainerSummary: Identifiable, Hashable, Sendable {
    public let id: String
    public let names: String
    public let image: String
    public let command: String
    public let createdAt: String
    public let state: ContainerLifecycleState
    public let status: String
    public let healthStatus: ContainerHealthState
    public let ports: [PortMapping]
    public let labels: [String: String]
    public let runningFor: String
    public let mountsSummary: String
    public let networksSummary: String

    public init(
        id: String,
        names: String,
        image: String,
        command: String,
        createdAt: String,
        state: ContainerLifecycleState,
        status: String,
        healthStatus: ContainerHealthState,
        ports: [PortMapping],
        labels: [String: String],
        runningFor: String,
        mountsSummary: String,
        networksSummary: String
    ) {
        self.id = id
        self.names = names
        self.image = image
        self.command = command
        self.createdAt = createdAt
        self.state = state
        self.status = status
        self.healthStatus = healthStatus
        self.ports = ports
        self.labels = labels
        self.runningFor = runningFor
        self.mountsSummary = mountsSummary
        self.networksSummary = networksSummary
    }

    public var displayName: String {
        let primary = names.split(separator: ",").first.map(String.init) ?? names
        return primary.hasPrefix("/") ? String(primary.dropFirst()) : primary
    }

    public var isRunning: Bool {
        state == .running
    }

    public var composeProject: String? {
        let value = labels["com.docker.compose.project"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (value?.isEmpty == false) ? value : nil
    }

    public var composeService: String? {
        let value = labels["com.docker.compose.service"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (value?.isEmpty == false) ? value : nil
    }

    public var composeWorkingDir: String? {
        let value = labels["com.docker.compose.project.working_dir"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (value?.isEmpty == false) ? value : nil
    }
}

public struct ComposeStackGroup: Identifiable, Hashable, Sendable {
    public var id: String { name }
    public let name: String
    public let workingDir: String?
    public let containers: [ContainerSummary]

    public init(name: String, workingDir: String?, containers: [ContainerSummary]) {
        self.name = name
        self.workingDir = workingDir
        self.containers = containers
    }

    public var runningCount: Int {
        containers.filter(\.isRunning).count
    }

    public var isAllRunning: Bool {
        !containers.isEmpty && runningCount == containers.count
    }

    public var isPartiallyRunning: Bool {
        runningCount > 0 && runningCount < containers.count
    }
}

public struct ContainerHealthLogEntry: Identifiable, Hashable, Sendable {
    public var id: String { "\(start)-\(exitCode)" }
    public let start: String
    public let end: String
    public let exitCode: Int
    public let output: String
}

public struct ContainerMountDetail: Identifiable, Hashable, Sendable {
    public var id: String { "\(type)-\(source)-\(destination)" }
    public let type: String
    public let name: String?
    public let source: String
    public let destination: String
    public let rw: Bool
    public let mode: String
}

public struct ContainerNetworkAttachment: Identifiable, Hashable, Sendable {
    public var id: String { name }
    public let name: String
    public let ipAddress: String
    public let gateway: String
    public let macAddress: String
    public let aliases: [String]
}

public struct ContainerEnvVar: Identifiable, Hashable, Sendable {
    public var id: String { "\(key)=\(value)" }
    public let key: String
    public let value: String

    public var isSensitive: Bool {
        let upper = key.uppercased()
        return upper.contains("PASSWORD")
            || upper.contains("SECRET")
            || upper.contains("TOKEN")
            || upper.contains("API_KEY")
            || upper.contains("PRIVATE_KEY")
            || upper.hasSuffix("_KEY")
    }
}

public struct ContainerInspect: Hashable, Sendable {
    public let id: String
    public let name: String
    public let imageName: String
    public let created: String
    public let path: String
    public let args: [String]
    public let stateStatus: String
    public let isRunning: Bool
    public let pid: Int
    public let exitCode: Int
    public let startedAt: String
    public let finishedAt: String
    public let healthStatus: ContainerHealthState
    public let healthLogs: [ContainerHealthLogEntry]
    public let restartPolicy: String
    public let envVars: [ContainerEnvVar]
    public let workingDir: String
    public let mounts: [ContainerMountDetail]
    public let networks: [ContainerNetworkAttachment]
    public let ports: [PortMapping]
    public let labels: [String: String]
}

public struct ContainerStatsSample: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let cpuPercent: Double
    public let memUsageText: String
    public let memPercent: Double
    public let netIO: String
    public let blockIO: String
    public let pids: Int
    public let timestamp: Date

    public init(
        id: String,
        name: String,
        cpuPercent: Double,
        memUsageText: String,
        memPercent: Double,
        netIO: String,
        blockIO: String,
        pids: Int,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.cpuPercent = cpuPercent
        self.memUsageText = memUsageText
        self.memPercent = memPercent
        self.netIO = netIO
        self.blockIO = blockIO
        self.pids = pids
        self.timestamp = timestamp
    }
}

public struct ContainerFileEntry: Identifiable, Hashable, Sendable {
    public var id: String { path }
    public let name: String
    public let path: String
    public let isDirectory: Bool
    public let isSymlink: Bool
    public let linkTarget: String?
    public let permissions: String
    public let sizeBytes: Int64
    public let modifiedText: String

    public init(
        name: String,
        path: String,
        isDirectory: Bool,
        isSymlink: Bool,
        linkTarget: String? = nil,
        permissions: String,
        sizeBytes: Int64,
        modifiedText: String
    ) {
        self.name = name
        self.path = path
        self.isDirectory = isDirectory
        self.isSymlink = isSymlink
        self.linkTarget = linkTarget
        self.permissions = permissions
        self.sizeBytes = sizeBytes
        self.modifiedText = modifiedText
    }
}

public struct ImageSummary: Identifiable, Hashable, Codable, Sendable {
    public var id: String { "\(imageID)-\(repository)-\(tag)" }
    public let imageID: String
    public let repository: String
    public let tag: String
    public let size: String
    public let createdSince: String
    public let createdAt: String
    public let containersCount: Int

    public var displayReference: String {
        if repository == "<none>" && tag == "<none>" {
            return "<dangling> (\(imageID.prefix(12)))"
        }
        return tag.isEmpty || tag == "<none>" ? repository : "\(repository):\(tag)"
    }

    public var isInUse: Bool {
        containersCount > 0
    }

    private enum CodingKeys: String, CodingKey {
        case imageID = "ID"
        case repository = "Repository"
        case tag = "Tag"
        case size = "Size"
        case createdSince = "CreatedSince"
        case createdAt = "CreatedAt"
        case containers = "Containers"
    }

    public init(
        imageID: String,
        repository: String,
        tag: String,
        size: String,
        createdSince: String,
        createdAt: String,
        containersCount: Int
    ) {
        self.imageID = imageID
        self.repository = repository
        self.tag = tag
        self.size = size
        self.createdSince = createdSince
        self.createdAt = createdAt
        self.containersCount = containersCount
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        imageID = try c.decodeIfPresent(String.self, forKey: .imageID) ?? ""
        repository = try c.decodeIfPresent(String.self, forKey: .repository) ?? "<none>"
        tag = try c.decodeIfPresent(String.self, forKey: .tag) ?? "<none>"
        size = try c.decodeIfPresent(String.self, forKey: .size) ?? "0B"
        createdSince = try c.decodeIfPresent(String.self, forKey: .createdSince) ?? ""
        createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt) ?? ""
        let countStr = try c.decodeIfPresent(String.self, forKey: .containers) ?? "0"
        containersCount = Int(countStr.trimmingCharacters(in: .whitespaces)) ?? 0
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(imageID, forKey: .imageID)
        try c.encode(repository, forKey: .repository)
        try c.encode(tag, forKey: .tag)
        try c.encode(size, forKey: .size)
        try c.encode(createdSince, forKey: .createdSince)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(String(containersCount), forKey: .containers)
    }
}

public struct ImageHistoryLayer: Identifiable, Hashable, Codable, Sendable {
    public var id: String { "\(createdSince)-\(size)-\(createdBy)" }
    public let layerID: String
    public let createdBy: String
    public let createdSince: String
    public let size: String
    public let comment: String

    private enum CodingKeys: String, CodingKey {
        case layerID = "ID"
        case createdBy = "CreatedBy"
        case createdSince = "CreatedSince"
        case size = "Size"
        case comment = "Comment"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        layerID = try c.decodeIfPresent(String.self, forKey: .layerID) ?? "<missing>"
        createdBy = try c.decodeIfPresent(String.self, forKey: .createdBy) ?? ""
        createdSince = try c.decodeIfPresent(String.self, forKey: .createdSince) ?? ""
        size = try c.decodeIfPresent(String.self, forKey: .size) ?? "0B"
        comment = try c.decodeIfPresent(String.self, forKey: .comment) ?? ""
    }
}

public struct VolumeSummary: Identifiable, Hashable, Sendable {
    public var id: String { name }
    public let name: String
    public let driver: String
    public let scope: String
    public let mountpoint: String
    public let labels: [String: String]
    public let sizeText: String

    public var composeProject: String? {
        let val = labels["com.docker.compose.project"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (val?.isEmpty == false) ? val : nil
    }

    public var isAnonymous: Bool {
        if labels["com.docker.volume.anonymous"] != nil {
            return true
        }
        return name.count == 64 && name.allSatisfy(\.isHexDigit)
    }

    public var shortDisplayName: String {
        isAnonymous ? String(name.prefix(12)) + "…" : name
    }
}

public struct NetworkSummary: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let driver: String
    public let scope: String
    public let ipv4: Bool
    public let ipv6: Bool
    public let isInternal: Bool
    public let createdAt: String
    public let labels: [String: String]

    public var isBuiltIn: Bool {
        ["bridge", "host", "none"].contains(name)
    }

    public var composeProject: String? {
        let val = labels["com.docker.compose.project"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (val?.isEmpty == false) ? val : nil
    }
}

public struct NetworkAttachedContainer: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let ipv4Address: String
    public let ipv6Address: String
    public let macAddress: String
}

public struct NetworkInspectDetail: Hashable, Sendable {
    public let id: String
    public let name: String
    public let driver: String
    public let scope: String
    public let isInternal: Bool
    public let attachable: Bool
    public let subnets: [String]
    public let gateways: [String]
    public let containers: [NetworkAttachedContainer]
    public let options: [String: String]
    public let labels: [String: String]
}

public struct SystemDiskUsageItem: Identifiable, Hashable, Codable, Sendable {
    public var id: String { type }
    public let type: String
    public let totalCount: String
    public let active: String
    public let size: String
    public let reclaimable: String

    private enum CodingKeys: String, CodingKey {
        case type = "Type"
        case totalCount = "TotalCount"
        case active = "Active"
        case size = "Size"
        case reclaimable = "Reclaimable"
    }
}

public struct SystemDiskUsage: Hashable, Sendable {
    public let items: [SystemDiskUsageItem]

    public init(items: [SystemDiskUsageItem] = []) {
        self.items = items
    }

    public var reclaimableSummary: String {
        let total = items.reduce(0.0) { partial, item in
            partial + ByteFormatter.parseHumanBytes(item.reclaimable)
        }
        guard total > 0 else { return "0 B" }
        return ByteFormatter.formatBytes(Int64(total))
    }

    public var totalSizeSummary: String {
        let total = items.reduce(0.0) { partial, item in
            partial + ByteFormatter.parseHumanBytes(item.size)
        }
        guard total > 0 else { return "0 B" }
        return ByteFormatter.formatBytes(Int64(total))
    }
}
