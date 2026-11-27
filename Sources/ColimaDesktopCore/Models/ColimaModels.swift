import Foundation

public struct ColimaProfile: Identifiable, Hashable, Codable, Sendable {
    public var id: String { name }
    public let name: String
    public let status: String
    public let arch: String
    public let cpus: Int
    public let memory: Int64
    public let disk: Int64
    public let runtime: String
    public let address: String?

    public init(
        name: String,
        status: String,
        arch: String,
        cpus: Int,
        memory: Int64,
        disk: Int64,
        runtime: String,
        address: String? = nil
    ) {
        self.name = name
        self.status = status
        self.arch = arch
        self.cpus = cpus
        self.memory = memory
        self.disk = disk
        self.runtime = runtime
        self.address = address
    }

    public var isRunning: Bool {
        status.lowercased() == "running"
    }

    public var memoryGiB: Double {
        Double(memory) / 1_073_741_824.0
    }

    public var diskGiB: Double {
        Double(disk) / 1_073_741_824.0
    }

    private enum CodingKeys: String, CodingKey {
        case name, status, arch, cpus, memory, disk, runtime, address
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? "default"
        status = try container.decodeIfPresent(String.self, forKey: .status) ?? "Stopped"
        arch = try container.decodeIfPresent(String.self, forKey: .arch) ?? "x86_64"
        cpus = try container.decodeIfPresent(Int.self, forKey: .cpus) ?? 2
        memory = try container.decodeIfPresent(Int64.self, forKey: .memory) ?? 0
        disk = try container.decodeIfPresent(Int64.self, forKey: .disk) ?? 0
        runtime = try container.decodeIfPresent(String.self, forKey: .runtime) ?? "docker"
        address = try container.decodeIfPresent(String.self, forKey: .address)
    }
}

public struct ColimaStatusDetail: Codable, Hashable, Sendable {
    public let displayName: String?
    public let driver: String?
    public let arch: String?
    public let runtime: String?
    public let mountType: String?
    public let dockerSocket: String?
    public let containerdSocket: String?
    public let kubernetes: Bool
    public let cpu: Int?
    public let memory: Int64?
    public let disk: Int64?

    public init(
        displayName: String? = nil,
        driver: String? = nil,
        arch: String? = nil,
        runtime: String? = nil,
        mountType: String? = nil,
        dockerSocket: String? = nil,
        containerdSocket: String? = nil,
        kubernetes: Bool = false,
        cpu: Int? = nil,
        memory: Int64? = nil,
        disk: Int64? = nil
    ) {
        self.displayName = displayName
        self.driver = driver
        self.arch = arch
        self.runtime = runtime
        self.mountType = mountType
        self.dockerSocket = dockerSocket
        self.containerdSocket = containerdSocket
        self.kubernetes = kubernetes
        self.cpu = cpu
        self.memory = memory
        self.disk = disk
    }

    private enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
        case driver
        case arch
        case runtime
        case mountType = "mount_type"
        case dockerSocket = "docker_socket"
        case containerdSocket = "containerd_socket"
        case kubernetes
        case cpu
        case memory
        case disk
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName)
        driver = try container.decodeIfPresent(String.self, forKey: .driver)
        arch = try container.decodeIfPresent(String.self, forKey: .arch)
        runtime = try container.decodeIfPresent(String.self, forKey: .runtime)
        mountType = try container.decodeIfPresent(String.self, forKey: .mountType)
        dockerSocket = try container.decodeIfPresent(String.self, forKey: .dockerSocket)
        containerdSocket = try container.decodeIfPresent(String.self, forKey: .containerdSocket)
        kubernetes = try container.decodeIfPresent(Bool.self, forKey: .kubernetes) ?? false
        cpu = try container.decodeIfPresent(Int.self, forKey: .cpu)
        memory = try container.decodeIfPresent(Int64.self, forKey: .memory)
        disk = try container.decodeIfPresent(Int64.self, forKey: .disk)
    }
}

public struct ColimaVMStats: Hashable, Sendable {
    public let load1: Double
    public let load5: Double
    public let load15: Double
    public let cpuCores: Int
    public let memTotalBytes: Int64
    public let memUsedBytes: Int64
    public let diskTotalBytes: Int64
    public let diskUsedBytes: Int64

    public init(
        load1: Double,
        load5: Double,
        load15: Double,
        cpuCores: Int,
        memTotalBytes: Int64,
        memUsedBytes: Int64,
        diskTotalBytes: Int64,
        diskUsedBytes: Int64
    ) {
        self.load1 = load1
        self.load5 = load5
        self.load15 = load15
        self.cpuCores = max(cpuCores, 1)
        self.memTotalBytes = memTotalBytes
        self.memUsedBytes = memUsedBytes
        self.diskTotalBytes = diskTotalBytes
        self.diskUsedBytes = diskUsedBytes
    }

    public var cpuUtilizationRatio: Double {
        min(max(load1 / Double(max(cpuCores, 1)), 0.0), 1.0)
    }

    public var memoryUtilizationRatio: Double {
        guard memTotalBytes > 0 else { return 0 }
        return min(max(Double(memUsedBytes) / Double(memTotalBytes), 0.0), 1.0)
    }

    public var diskUtilizationRatio: Double {
        guard diskTotalBytes > 0 else { return 0 }
        return min(max(Double(diskUsedBytes) / Double(diskTotalBytes), 0.0), 1.0)
    }
}

public struct ColimaMachineConfig: Hashable, Sendable {
    public var name: String
    public var isExisting: Bool
    public var cpus: Int
    public var memoryGiB: Double
    public var diskGiB: Int
    public var minDiskGiB: Int
    public var arch: String
    public var runtime: String
    public var vmType: String
    public var mountType: String
    public var kubernetes: Bool
    public var networkAddress: Bool

    public init(
        name: String = "",
        isExisting: Bool = false,
        cpus: Int = 2,
        memoryGiB: Double = 4,
        diskGiB: Int = 60,
        minDiskGiB: Int = 10,
        arch: String = "x86_64",
        runtime: String = "docker",
        vmType: String = "vz",
        mountType: String = "virtiofs",
        kubernetes: Bool = false,
        networkAddress: Bool = false
    ) {
        self.name = name
        self.isExisting = isExisting
        self.cpus = max(1, cpus)
        self.memoryGiB = max(1, memoryGiB)
        self.minDiskGiB = max(10, minDiskGiB)
        self.diskGiB = max(self.minDiskGiB, diskGiB)
        self.arch = arch
        self.runtime = runtime
        self.vmType = vmType
        self.mountType = mountType
        self.kubernetes = kubernetes
        self.networkAddress = networkAddress
    }

    public static func fromProfile(_ profile: ColimaProfile, status: ColimaStatusDetail? = nil) -> ColimaMachineConfig {
        let currentDiskGiB = max(10, Int(round(profile.diskGiB)))
        let currentMemGiB = max(1.0, (profile.memoryGiB * 2.0).rounded() / 2.0)
        return ColimaMachineConfig(
            name: profile.name,
            isExisting: true,
            cpus: max(1, profile.cpus),
            memoryGiB: currentMemGiB,
            diskGiB: currentDiskGiB,
            minDiskGiB: currentDiskGiB,
            arch: profile.arch,
            runtime: profile.runtime,
            vmType: (status?.driver?.lowercased().contains("qemu") == true) ? "qemu" : "vz",
            mountType: status?.mountType ?? "virtiofs",
            kubernetes: status?.kubernetes ?? false,
            networkAddress: profile.address != nil && !(profile.address?.isEmpty ?? true)
        )
    }

    /// Generates `colima start` CLI arguments respecting Colima's immutability constraints.
    public func buildStartArguments() -> [String] {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var args = ["start"]
        if !trimmedName.isEmpty && trimmedName != "default" {
            args.append(trimmedName)
        } else if isExisting && trimmedName == "default" {
            args.append("default")
        }

        let effectiveDisk = max(minDiskGiB, diskGiB)
        let memFormatted: String
        if memoryGiB.rounded() == memoryGiB {
            memFormatted = String(Int(memoryGiB))
        } else {
            memFormatted = String(format: "%.1f", memoryGiB)
        }

        args += [
            "--cpus", String(max(1, cpus)),
            "--memory", memFormatted,
            "--disk", String(effectiveDisk),
            "--save-config"
        ]

        if kubernetes {
            args.append("--kubernetes")
        }

        if !isExisting {
            args += [
                "--arch", arch,
                "--runtime", runtime,
                "--vm-type", vmType,
                "--mount-type", mountType
            ]
            if networkAddress {
                args.append("--network-address")
            }
        }

        return args
    }
}
