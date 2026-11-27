import Foundation

public enum ByteFormatter {
    public static func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .binary
        formatter.allowedUnits = [.useBytes, .useKB, .useMB, .useGB, .useTB]
        return formatter.string(fromByteCount: bytes)
    }

    public static func formatGiB(_ bytes: Int64) -> String {
        let gib = Double(bytes) / 1_073_741_824.0
        if gib >= 10 {
            return String(format: "%.0f GiB", gib)
        }
        return String(format: "%.1f GiB", gib)
    }

    /// Parses strings like `"14.09GB"`, `"48.92MiB"`, `"3.871GB (27%)"`, `"109.5MB"`.
    public static func parseHumanBytes(_ raw: String) -> Double {
        let firstToken = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: " ")
            .first
            .map(String.init) ?? ""
        guard !firstToken.isEmpty else { return 0 }

        var numericPart = ""
        var unitPart = ""
        for ch in firstToken {
            if (ch.isNumber || ch == ".") && unitPart.isEmpty {
                numericPart.append(ch)
            } else {
                unitPart.append(ch)
            }
        }
        guard let value = Double(numericPart) else { return 0 }

        switch unitPart.lowercased() {
        case "b": return value
        case "kb": return value * 1_000
        case "kib": return value * 1_024
        case "mb": return value * 1_000_000
        case "mib": return value * 1_048_576
        case "gb": return value * 1_000_000_000
        case "gib": return value * 1_073_741_824
        case "tb": return value * 1_000_000_000_000
        case "tib": return value * 1_099_511_627_776
        default: return value
        }
    }
}

public enum DockerLabelParser {
    private static let nextKeyRegex = try! NSRegularExpression(
        pattern: ",(?=[A-Za-z0-9][A-Za-z0-9._/-]*=)",
        options: []
    )

    /// Parses comma-separated `key=value` Docker labels safely even when values contain commas
    /// (for example `com.docker.compose.depends_on=relay:service_started:false,core:service_started:false`).
    public static func parse(_ raw: String) -> [String: String] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [:] }

        let ns = trimmed as NSString
        let matches = nextKeyRegex.matches(in: trimmed, options: [], range: NSRange(location: 0, length: ns.length))

        var segments: [String] = []
        var lastIndex = 0
        for match in matches {
            let range = match.range
            if range.location >= lastIndex {
                let sub = ns.substring(with: NSRange(location: lastIndex, length: range.location - lastIndex))
                segments.append(sub)
                lastIndex = range.location + range.length
            }
        }
        if lastIndex <= ns.length {
            segments.append(ns.substring(from: lastIndex))
        }

        var result: [String: String] = [:]
        for segment in segments {
            guard let eqIndex = segment.firstIndex(of: "=") else { continue }
            let key = String(segment[..<eqIndex]).trimmingCharacters(in: .whitespaces)
            let value = String(segment[segment.index(after: eqIndex)...])
            if !key.isEmpty {
                result[key] = value
            }
        }
        return result
    }
}

public enum PortMappingParser {
    /// Parses `docker ps` Ports field (e.g., `0.0.0.0:5433->5432/tcp, [::]:5433->5432/tcp, 33060/tcp`)
    /// and deduplicates identical IPv4/IPv6 published mappings.
    public static func parse(_ raw: String) -> [PortMapping] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var parsed: [PortMapping] = []
        var seenPublishedKeys = Set<String>()
        var seenUnpublishedKeys = Set<String>()

        for part in trimmed.split(separator: ",") {
            let item = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !item.isEmpty else { continue }

            let protoParts = item.split(separator: "/", maxSplits: 1)
            let proto = protoParts.count > 1 ? String(protoParts[1]) : "tcp"
            let endpoint = String(protoParts[0])

            if let arrowRange = endpoint.range(of: "->") {
                let hostSide = String(endpoint[..<arrowRange.lowerBound])
                let containerSide = String(endpoint[arrowRange.upperBound...])

                let containerPortStr = containerSide.split(separator: "-").first.map(String.init) ?? containerSide
                guard let containerPort = Int(containerPortStr) else { continue }

                var hostIP: String?
                var hostPort: Int?
                if let lastColon = hostSide.lastIndex(of: ":") {
                    hostIP = String(hostSide[..<lastColon])
                    let portPart = String(hostSide[hostSide.index(after: lastColon)...])
                    let firstPort = portPart.split(separator: "-").first.map(String.init) ?? portPart
                    hostPort = Int(firstPort)
                } else {
                    hostPort = Int(hostSide)
                }

                let dedupKey = "\(hostPort ?? -1)->\(containerPort)/\(proto)"
                if !seenPublishedKeys.contains(dedupKey) {
                    seenPublishedKeys.insert(dedupKey)
                    parsed.append(PortMapping(hostIP: hostIP, hostPort: hostPort, containerPort: containerPort, proto: proto))
                }
            } else {
                let firstPort = endpoint.split(separator: "-").first.map(String.init) ?? endpoint
                guard let containerPort = Int(firstPort) else { continue }
                let dedupKey = "\(containerPort)/\(proto)"
                if !seenUnpublishedKeys.contains(dedupKey) {
                    seenUnpublishedKeys.insert(dedupKey)
                    parsed.append(PortMapping(hostIP: nil, hostPort: nil, containerPort: containerPort, proto: proto))
                }
            }
        }

        // Published ports first, sorted by hostPort then containerPort
        return parsed.sorted { lhs, rhs in
            if lhs.isPublished != rhs.isPublished {
                return lhs.isPublished && !rhs.isPublished
            }
            return (lhs.hostPort ?? lhs.containerPort) < (rhs.hostPort ?? rhs.containerPort)
        }
    }
}

public enum StatsParser {
    public static func parsePercent(_ raw: String) -> Double {
        let cleaned = raw
            .replacingOccurrences(of: "%", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return Double(cleaned) ?? 0.0
    }

    public static func parseVMStats(from rawOutput: String) -> ColimaVMStats? {
        let lines = rawOutput
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else { return nil }

        var load1 = 0.0, load5 = 0.0, load15 = 0.0
        var memTotalKB: Int64 = 0
        var memAvailableKB: Int64 = 0
        var memFreeKB: Int64 = 0
        var diskTotal: Int64 = 0
        var diskUsed: Int64 = 0
        var cpuCores = 1

        for line in lines {
            if line.hasPrefix("MemTotal:") {
                memTotalKB = extractFirstInt64(line) ?? 0
            } else if line.hasPrefix("MemAvailable:") {
                memAvailableKB = extractFirstInt64(line) ?? 0
            } else if line.hasPrefix("MemFree:") {
                memFreeKB = extractFirstInt64(line) ?? 0
            } else if line.hasPrefix("/dev/") {
                let cols = line.split(whereSeparator: \.isWhitespace).map(String.init)
                if cols.count >= 4 {
                    diskTotal = Int64(cols[1]) ?? diskTotal
                    diskUsed = Int64(cols[2]) ?? diskUsed
                }
            } else if let nproc = Int(line), nproc > 0, nproc <= 256 {
                cpuCores = nproc
            } else {
                let parts = line.split(whereSeparator: \.isWhitespace).map(String.init)
                if parts.count >= 5,
                   let l1 = Double(parts[0]),
                   let l5 = Double(parts[1]),
                   let l15 = Double(parts[2]),
                   parts[3].contains("/") {
                    load1 = l1
                    load5 = l5
                    load15 = l15
                }
            }
        }

        let totalMemBytes = memTotalKB * 1024
        let availKB = memAvailableKB > 0 ? memAvailableKB : memFreeKB
        let usedMemBytes = max(0, (memTotalKB - availKB) * 1024)

        return ColimaVMStats(
            load1: load1,
            load5: load5,
            load15: load15,
            cpuCores: cpuCores,
            memTotalBytes: totalMemBytes,
            memUsedBytes: usedMemBytes,
            diskTotalBytes: diskTotal,
            diskUsedBytes: diskUsed
        )
    }

    private static func extractFirstInt64(_ text: String) -> Int64? {
        let digits = text.split(whereSeparator: { !$0.isNumber }).first
        return digits.flatMap { Int64($0) }
    }
}

public enum ContainerLsParser {
    /// Parses POSIX/BusyBox `ls -lap <dir>` output reliably across Debian, Alpine, and Ubuntu images.
    public static func parse(_ raw: String, parentDirectory: String) -> [ContainerFileEntry] {
        let normalizedParent = parentDirectory == "/" ? "/" : (parentDirectory.hasSuffix("/") ? String(parentDirectory.dropLast()) : parentDirectory)
        var entries: [ContainerFileEntry] = []

        for rawLine in raw.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .newlines)
            guard !line.isEmpty, !line.hasPrefix("total ") else { continue }

            // Tokenize first 8 whitespace-separated fields (perms links owner group size month day time_or_year name...)
            var tokens: [String] = []
            var idx = line.startIndex
            while tokens.count < 8 && idx < line.endIndex {
                while idx < line.endIndex && line[idx].isWhitespace {
                    idx = line.index(after: idx)
                }
                guard idx < line.endIndex else { break }
                let start = idx
                while idx < line.endIndex && !line[idx].isWhitespace {
                    idx = line.index(after: idx)
                }
                tokens.append(String(line[start..<idx]))
            }

            guard tokens.count == 8 else { continue }
            while idx < line.endIndex && line[idx].isWhitespace {
                idx = line.index(after: idx)
            }
            guard idx < line.endIndex else { continue }

            let permissions = tokens[0]
            let sizeBytes = Int64(tokens[4]) ?? 0
            let modifiedText = "\(tokens[5]) \(tokens[6]) \(tokens[7])"
            var rawName = String(line[idx...])

            let isDirectory = permissions.hasPrefix("d")
            let isSymlink = permissions.hasPrefix("l")
            var linkTarget: String?

            if isSymlink, let arrowRange = rawName.range(of: " -> ") {
                linkTarget = String(rawName[arrowRange.upperBound...])
                rawName = String(rawName[..<arrowRange.lowerBound])
            }

            if isDirectory && rawName.hasSuffix("/") && rawName.count > 1 {
                rawName.removeLast()
            }

            if rawName == "." || rawName == ".." || rawName.isEmpty {
                continue
            }

            let fullPath = normalizedParent == "/" ? "/\(rawName)" : "\(normalizedParent)/\(rawName)"
            entries.append(
                ContainerFileEntry(
                    name: rawName,
                    path: fullPath,
                    isDirectory: isDirectory,
                    isSymlink: isSymlink,
                    linkTarget: linkTarget,
                    permissions: permissions,
                    sizeBytes: sizeBytes,
                    modifiedText: modifiedText
                )
            )
        }

        return entries.sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory {
                return lhs.isDirectory && !rhs.isDirectory
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }
}

public enum ContainerGrouper {
    public static func group(_ containers: [ContainerSummary]) -> (stacks: [ComposeStackGroup], standalone: [ContainerSummary]) {
        var grouped: [String: [ContainerSummary]] = [:]
        var standalone: [ContainerSummary] = []

        for container in containers {
            if let project = container.composeProject {
                grouped[project, default: []].append(container)
            } else {
                standalone.append(container)
            }
        }

        let stacks = grouped.keys.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }.map { project -> ComposeStackGroup in
            let items = (grouped[project] ?? []).sorted {
                if $0.isRunning != $1.isRunning {
                    return $0.isRunning && !$1.isRunning
                }
                return ($0.composeService ?? $0.displayName).localizedCaseInsensitiveCompare($1.composeService ?? $1.displayName) == .orderedAscending
            }
            let workingDir = items.compactMap(\.composeWorkingDir).first
            return ComposeStackGroup(name: project, workingDir: workingDir, containers: items)
        }

        let sortedStandalone = standalone.sorted {
            if $0.isRunning != $1.isRunning {
                return $0.isRunning && !$1.isRunning
            }
            return $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }

        return (stacks, sortedStandalone)
    }
}
