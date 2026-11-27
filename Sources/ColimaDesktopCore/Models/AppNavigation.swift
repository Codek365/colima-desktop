import Foundation

public enum SidebarSection: String, CaseIterable, Identifiable, Hashable, Sendable {
    case containers
    case images
    case volumes
    case networks
    case machines

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .containers: return "Containers"
        case .images: return "Images"
        case .volumes: return "Volumes"
        case .networks: return "Networks"
        case .machines: return "Machines"
        }
    }

    public var systemImage: String {
        switch self {
        case .containers: return "shippingbox"
        case .images: return "square.stack.3d.up"
        case .volumes: return "externaldrive"
        case .networks: return "network"
        case .machines: return "cpu"
        }
    }
}

public enum ContainerFilter: String, CaseIterable, Identifiable, Hashable, Sendable {
    case all = "All"
    case running = "Running"
    case stopped = "Stopped"

    public var id: String { rawValue }
}

public enum VolumeFilter: String, CaseIterable, Identifiable, Hashable, Sendable {
    case all = "All"
    case named = "Named"
    case anonymous = "Anonymous"

    public var id: String { rawValue }
}

public enum ContainerDetailTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case logs = "Logs"
    case terminal = "Terminal"
    case info = "Info"
    case stats = "Stats"
    case files = "Files"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .logs: return "doc.text"
        case .terminal: return "terminal"
        case .info: return "info.circle"
        case .stats: return "chart.xyaxis.line"
        case .files: return "folder"
        }
    }
}

public enum MachineDetailTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case overview = "Overview"
    case terminal = "SSH Terminal"
    case config = "Config YAML"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .overview: return "gauge.with.dots.needle.33percent"
        case .terminal: return "terminal"
        case .config: return "doc.plaintext"
        }
    }
}
