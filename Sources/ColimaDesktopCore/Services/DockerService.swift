import Foundation

public struct DockerService: Sendable {
    public let dockerHost: String?

    public init(dockerHost: String? = nil) {
        self.dockerHost = dockerHost
    }

    private var env: [String: String] {
        guard let dockerHost, !dockerHost.isEmpty else { return [:] }
        return ["DOCKER_HOST": dockerHost]
    }

    public func isInstalled() -> Bool {
        CommandRunner.resolveExecutable("docker") != nil
    }

    // MARK: - Containers

    private struct RawContainerPS: Decodable {
        let ID: String?
        let Names: String?
        let Image: String?
        let Command: String?
        let CreatedAt: String?
        let State: String?
        let Status: String?
        let HealthStatus: String?
        let Ports: String?
        let Labels: String?
        let RunningFor: String?
        let Mounts: String?
        let Networks: String?
    }

    public func listContainers() async throws -> [ContainerSummary] {
        let result = try await CommandRunner.runChecked(
            "docker",
            args: ["ps", "-a", "--no-trunc", "--format", "json"],
            extraEnv: env,
            timeout: 15
        )
        let rawItems = try NDJSONDecoder.decodeLines(RawContainerPS.self, from: result.stdout)
        return rawItems.map { raw in
            ContainerSummary(
                id: raw.ID ?? UUID().uuidString,
                names: raw.Names ?? "",
                image: raw.Image ?? "",
                command: raw.Command ?? "",
                createdAt: raw.CreatedAt ?? "",
                state: ContainerLifecycleState(raw: raw.State ?? "unknown"),
                status: raw.Status ?? "",
                healthStatus: ContainerHealthState(raw: raw.HealthStatus),
                ports: PortMappingParser.parse(raw.Ports ?? ""),
                labels: DockerLabelParser.parse(raw.Labels ?? ""),
                runningFor: raw.RunningFor ?? "",
                mountsSummary: raw.Mounts ?? "",
                networksSummary: raw.Networks ?? ""
            )
        }
    }

    public func inspectContainer(id: String) async throws -> ContainerInspect {
        let result = try await CommandRunner.runChecked(
            "docker",
            args: ["inspect", id],
            extraEnv: env,
            timeout: 15
        )
        guard let data = result.stdout.data(using: .utf8),
              let array = try JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let obj = array.first else {
            throw CommandError.nonZeroExit(command: "docker inspect \(id)", exitCode: 1, stderr: "Empty inspect response", stdout: "")
        }

        let state = obj["State"] as? [String: Any] ?? [:]
        let health = state["Health"] as? [String: Any] ?? [:]
        let rawHealthLogs = health["Log"] as? [[String: Any]] ?? []
        let healthLogs = rawHealthLogs.map { item in
            ContainerHealthLogEntry(
                start: item["Start"] as? String ?? "",
                end: item["End"] as? String ?? "",
                exitCode: item["ExitCode"] as? Int ?? 0,
                output: (item["Output"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }

        let config = obj["Config"] as? [String: Any] ?? [:]
        let hostConfig = obj["HostConfig"] as? [String: Any] ?? [:]
        let restartPolicyObj = hostConfig["RestartPolicy"] as? [String: Any] ?? [:]
        let restartPolicyName = restartPolicyObj["Name"] as? String ?? "no"

        let envList = config["Env"] as? [String] ?? []
        let envVars = envList.map { line -> ContainerEnvVar in
            if let eq = line.firstIndex(of: "=") {
                return ContainerEnvVar(key: String(line[..<eq]), value: String(line[line.index(after: eq)...]))
            }
            return ContainerEnvVar(key: line, value: "")
        }.sorted { $0.key.localizedCaseInsensitiveCompare($1.key) == .orderedAscending }

        let rawMounts = obj["Mounts"] as? [[String: Any]] ?? []
        let mounts = rawMounts.map { m in
            ContainerMountDetail(
                type: m["Type"] as? String ?? "bind",
                name: m["Name"] as? String,
                source: m["Source"] as? String ?? "",
                destination: m["Destination"] as? String ?? "",
                rw: m["RW"] as? Bool ?? true,
                mode: m["Mode"] as? String ?? ""
            )
        }

        let networkSettings = obj["NetworkSettings"] as? [String: Any] ?? [:]
        let rawNetworks = networkSettings["Networks"] as? [String: [String: Any]] ?? [:]
        let networks = rawNetworks.keys.sorted().map { netName -> ContainerNetworkAttachment in
            let info = rawNetworks[netName] ?? [:]
            return ContainerNetworkAttachment(
                name: netName,
                ipAddress: info["IPAddress"] as? String ?? "",
                gateway: info["Gateway"] as? String ?? "",
                macAddress: info["MacAddress"] as? String ?? "",
                aliases: info["Aliases"] as? [String] ?? []
            )
        }

        var ports: [PortMapping] = []
        if let rawPorts = networkSettings["Ports"] as? [String: Any] {
            for (containerPortProto, bindingsAny) in rawPorts {
                let parts = containerPortProto.split(separator: "/")
                guard let cPort = parts.first.flatMap({ Int($0) }) else { continue }
                let proto = parts.count > 1 ? String(parts[1]) : "tcp"
                if let bindings = bindingsAny as? [[String: Any]], !bindings.isEmpty {
                    var seenHostPorts = Set<Int>()
                    for b in bindings {
                        let hostIP = b["HostIp"] as? String
                        let hostPort = (b["HostPort"] as? String).flatMap { Int($0) }
                        if let hp = hostPort, !seenHostPorts.contains(hp) {
                            seenHostPorts.insert(hp)
                            ports.append(PortMapping(hostIP: hostIP, hostPort: hp, containerPort: cPort, proto: proto))
                        }
                    }
                } else {
                    ports.append(PortMapping(hostIP: nil, hostPort: nil, containerPort: cPort, proto: proto))
                }
            }
        }
        ports.sort { ($0.hostPort ?? $0.containerPort) < ($1.hostPort ?? $1.containerPort) }

        let rawName = obj["Name"] as? String ?? id
        let cleanName = rawName.hasPrefix("/") ? String(rawName.dropFirst()) : rawName

        return ContainerInspect(
            id: obj["Id"] as? String ?? id,
            name: cleanName,
            imageName: config["Image"] as? String ?? "",
            created: obj["Created"] as? String ?? "",
            path: obj["Path"] as? String ?? "",
            args: obj["Args"] as? [String] ?? [],
            stateStatus: state["Status"] as? String ?? "unknown",
            isRunning: state["Running"] as? Bool ?? false,
            pid: state["Pid"] as? Int ?? 0,
            exitCode: state["ExitCode"] as? Int ?? 0,
            startedAt: state["StartedAt"] as? String ?? "",
            finishedAt: state["FinishedAt"] as? String ?? "",
            healthStatus: ContainerHealthState(raw: health["Status"] as? String),
            healthLogs: healthLogs,
            restartPolicy: restartPolicyName.isEmpty ? "no" : restartPolicyName,
            envVars: envVars,
            workingDir: config["WorkingDir"] as? String ?? "/",
            mounts: mounts,
            networks: networks,
            ports: ports,
            labels: config["Labels"] as? [String: String] ?? [:]
        )
    }

    public func startContainers(_ ids: [String]) async throws {
        guard !ids.isEmpty else { return }
        _ = try await CommandRunner.runChecked("docker", args: ["start"] + ids, extraEnv: env, timeout: 60)
    }

    public func stopContainers(_ ids: [String]) async throws {
        guard !ids.isEmpty else { return }
        _ = try await CommandRunner.runChecked("docker", args: ["stop"] + ids, extraEnv: env, timeout: 60)
    }

    public func restartContainers(_ ids: [String]) async throws {
        guard !ids.isEmpty else { return }
        _ = try await CommandRunner.runChecked("docker", args: ["restart"] + ids, extraEnv: env, timeout: 60)
    }

    public func pauseContainer(id: String) async throws {
        _ = try await CommandRunner.runChecked("docker", args: ["pause", id], extraEnv: env, timeout: 20)
    }

    public func unpauseContainer(id: String) async throws {
        _ = try await CommandRunner.runChecked("docker", args: ["unpause", id], extraEnv: env, timeout: 20)
    }

    public func removeContainers(_ ids: [String], force: Bool = true, removeVolumes: Bool = false) async throws {
        guard !ids.isEmpty else { return }
        var args = ["rm"]
        if force { args.append("-f") }
        if removeVolumes { args.append("-v") }
        args.append(contentsOf: ids)
        _ = try await CommandRunner.runChecked("docker", args: args, extraEnv: env, timeout: 45)
    }

    public func streamLogs(id: String, tail: Int = 400, timestamps: Bool = false) -> AsyncThrowingStream<String, Error> {
        var args = ["logs", "-f", "--tail", String(tail)]
        if timestamps {
            args.append("--timestamps")
        }
        args.append(id)
        return CommandRunner.stream("docker", args: args, extraEnv: env)
    }

    private struct RawStatsRow: Decodable {
        let ID: String?
        let Container: String?
        let Name: String?
        let CPUPerc: String?
        let MemUsage: String?
        let MemPerc: String?
        let NetIO: String?
        let BlockIO: String?
        let PIDs: String?
    }

    public func fetchStatsSnapshot() async throws -> [ContainerStatsSample] {
        let result = try await CommandRunner.runChecked(
            "docker",
            args: ["stats", "--no-stream", "--no-trunc", "--format", "json"],
            extraEnv: env,
            timeout: 12
        )
        let rows = try NDJSONDecoder.decodeLines(RawStatsRow.self, from: result.stdout)
        let now = Date()
        return rows.map { row in
            let containerID = (row.Container?.isEmpty == false) ? row.Container! : (row.ID ?? "")
            return ContainerStatsSample(
                id: containerID,
                name: row.Name ?? containerID,
                cpuPercent: StatsParser.parsePercent(row.CPUPerc ?? "0%"),
                memUsageText: row.MemUsage ?? "0B / 0B",
                memPercent: StatsParser.parsePercent(row.MemPerc ?? "0%"),
                netIO: row.NetIO ?? "0B / 0B",
                blockIO: row.BlockIO ?? "0B / 0B",
                pids: Int((row.PIDs ?? "0").trimmingCharacters(in: .whitespaces)) ?? 0,
                timestamp: now
            )
        }
    }

    // MARK: - Container Filesystem

    public func listDirectory(containerID: String, path: String) async throws -> [ContainerFileEntry] {
        let escaped = shellSingleQuote(path)
        let result = try await CommandRunner.runChecked(
            "docker",
            args: ["exec", containerID, "/bin/sh", "-c", "ls -lap \(escaped)"],
            extraEnv: env,
            timeout: 15
        )
        return ContainerLsParser.parse(result.stdout, parentDirectory: path)
    }

    public func readTextFile(containerID: String, path: String, maxBytes: Int = 131_072) async throws -> String {
        let escaped = shellSingleQuote(path)
        let result = try await CommandRunner.runChecked(
            "docker",
            args: ["exec", containerID, "/bin/sh", "-c", "head -c \(maxBytes) \(escaped)"],
            extraEnv: env,
            timeout: 15
        )
        return result.stdout
    }

    public func exportPathFromContainer(containerID: String, containerPath: String, destinationURL: URL) async throws {
        _ = try await CommandRunner.runChecked(
            "docker",
            args: ["cp", "\(containerID):\(containerPath)", destinationURL.path],
            extraEnv: env,
            timeout: 120
        )
    }

    // MARK: - Images

    public func listImages() async throws -> [ImageSummary] {
        let result = try await CommandRunner.runChecked(
            "docker",
            args: ["images", "--format", "json"],
            extraEnv: env,
            timeout: 15
        )
        return try NDJSONDecoder.decodeLines(ImageSummary.self, from: result.stdout)
    }

    public func imageHistory(id: String) async throws -> [ImageHistoryLayer] {
        let result = try await CommandRunner.runChecked(
            "docker",
            args: ["history", "--no-trunc", "--format", "json", id],
            extraEnv: env,
            timeout: 15
        )
        return try NDJSONDecoder.decodeLines(ImageHistoryLayer.self, from: result.stdout)
    }

    public func pullImage(reference: String) -> AsyncThrowingStream<String, Error> {
        CommandRunner.stream("docker", args: ["pull", reference], extraEnv: env)
    }

    public func runContainer(
        image: String,
        name: String?,
        ports: [String],
        envVars: [String],
        detach: Bool = true,
        command: String? = nil
    ) async throws -> String {
        var args = ["run"]
        if detach { args.append("-d") }
        if let name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            args += ["--name", name.trimmingCharacters(in: .whitespacesAndNewlines)]
        }
        for port in ports {
            let trimmed = port.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                args += ["-p", trimmed]
            }
        }
        for envVar in envVars {
            let trimmed = envVar.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                args += ["-e", trimmed]
            }
        }
        args.append(image)
        if let command, !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            args += ["/bin/sh", "-c", command]
        }
        let result = try await CommandRunner.runChecked("docker", args: args, extraEnv: env, timeout: 60)
        return result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func removeImages(_ ids: [String], force: Bool = false) async throws {
        guard !ids.isEmpty else { return }
        var args = ["rmi"]
        if force { args.append("-f") }
        args.append(contentsOf: ids)
        _ = try await CommandRunner.runChecked("docker", args: args, extraEnv: env, timeout: 45)
    }

    public func pruneImages(allUnused: Bool = false) -> AsyncThrowingStream<String, Error> {
        var args = ["image", "prune", "-f"]
        if allUnused { args.append("-a") }
        return CommandRunner.stream("docker", args: args, extraEnv: env)
    }

    // MARK: - Volumes

    private struct RawVolumeLS: Decodable {
        let Driver: String?
        let Labels: String?
        let Mountpoint: String?
        let Name: String?
        let Scope: String?
        let Size: String?
    }

    public func listVolumes() async throws -> [VolumeSummary] {
        let result = try await CommandRunner.runChecked(
            "docker",
            args: ["volume", "ls", "--format", "json"],
            extraEnv: env,
            timeout: 15
        )
        let rows = try NDJSONDecoder.decodeLines(RawVolumeLS.self, from: result.stdout)
        return rows.map { row in
            VolumeSummary(
                name: row.Name ?? "",
                driver: row.Driver ?? "local",
                scope: row.Scope ?? "local",
                mountpoint: row.Mountpoint ?? "",
                labels: DockerLabelParser.parse(row.Labels ?? ""),
                sizeText: row.Size ?? "N/A"
            )
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public func removeVolumes(_ names: [String], force: Bool = false) async throws {
        guard !names.isEmpty else { return }
        var args = ["volume", "rm"]
        if force { args.append("-f") }
        args.append(contentsOf: names)
        _ = try await CommandRunner.runChecked("docker", args: args, extraEnv: env, timeout: 30)
    }

    public func pruneVolumes() -> AsyncThrowingStream<String, Error> {
        CommandRunner.stream("docker", args: ["volume", "prune", "-f"], extraEnv: env)
    }

    // MARK: - Networks

    private struct RawNetworkLS: Decodable {
        let ID: String?
        let Name: String?
        let Driver: String?
        let Scope: String?
        let IPv4: String?
        let IPv6: String?
        let Internal: String?
        let CreatedAt: String?
        let Labels: String?
    }

    public func listNetworks() async throws -> [NetworkSummary] {
        let result = try await CommandRunner.runChecked(
            "docker",
            args: ["network", "ls", "--no-trunc", "--format", "json"],
            extraEnv: env,
            timeout: 15
        )
        let rows = try NDJSONDecoder.decodeLines(RawNetworkLS.self, from: result.stdout)
        return rows.map { row in
            NetworkSummary(
                id: row.ID ?? "",
                name: row.Name ?? "",
                driver: row.Driver ?? "bridge",
                scope: row.Scope ?? "local",
                ipv4: (row.IPv4 ?? "true").lowercased() == "true",
                ipv6: (row.IPv6 ?? "false").lowercased() == "true",
                isInternal: (row.Internal ?? "false").lowercased() == "true",
                createdAt: row.CreatedAt ?? "",
                labels: DockerLabelParser.parse(row.Labels ?? "")
            )
        }.sorted { lhs, rhs in
            if lhs.isBuiltIn != rhs.isBuiltIn { return !lhs.isBuiltIn && rhs.isBuiltIn }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    public func inspectNetwork(id: String) async throws -> NetworkInspectDetail {
        let result = try await CommandRunner.runChecked(
            "docker",
            args: ["network", "inspect", id],
            extraEnv: env,
            timeout: 15
        )
        guard let data = result.stdout.data(using: .utf8),
              let array = try JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let obj = array.first else {
            throw CommandError.nonZeroExit(command: "docker network inspect \(id)", exitCode: 1, stderr: "Empty inspect response", stdout: "")
        }

        let ipam = obj["IPAM"] as? [String: Any] ?? [:]
        let configs = ipam["Config"] as? [[String: Any]] ?? []
        let subnets = configs.compactMap { $0["Subnet"] as? String }
        let gateways = configs.compactMap { $0["Gateway"] as? String }

        let rawContainers = obj["Containers"] as? [String: [String: Any]] ?? [:]
        let containers = rawContainers.keys.sorted().map { cid -> NetworkAttachedContainer in
            let info = rawContainers[cid] ?? [:]
            return NetworkAttachedContainer(
                id: cid,
                name: info["Name"] as? String ?? cid,
                ipv4Address: info["IPv4Address"] as? String ?? "",
                ipv6Address: info["IPv6Address"] as? String ?? "",
                macAddress: info["MacAddress"] as? String ?? ""
            )
        }

        return NetworkInspectDetail(
            id: obj["Id"] as? String ?? id,
            name: obj["Name"] as? String ?? id,
            driver: obj["Driver"] as? String ?? "",
            scope: obj["Scope"] as? String ?? "local",
            isInternal: obj["Internal"] as? Bool ?? false,
            attachable: obj["Attachable"] as? Bool ?? false,
            subnets: subnets,
            gateways: gateways,
            containers: containers,
            options: obj["Options"] as? [String: String] ?? [:],
            labels: obj["Labels"] as? [String: String] ?? [:]
        )
    }

    public func removeNetworks(_ ids: [String]) async throws {
        guard !ids.isEmpty else { return }
        _ = try await CommandRunner.runChecked("docker", args: ["network", "rm"] + ids, extraEnv: env, timeout: 30)
    }

    public func pruneNetworks() -> AsyncThrowingStream<String, Error> {
        CommandRunner.stream("docker", args: ["network", "prune", "-f"], extraEnv: env)
    }

    // MARK: - System Disk Usage & Prune

    public func diskUsage() async throws -> SystemDiskUsage {
        let result = try await CommandRunner.runChecked(
            "docker",
            args: ["system", "df", "--format", "json"],
            extraEnv: env,
            timeout: 20
        )
        let items = try NDJSONDecoder.decodeLines(SystemDiskUsageItem.self, from: result.stdout)
        return SystemDiskUsage(items: items)
    }

    public func systemPrune(includeVolumes: Bool = false) -> AsyncThrowingStream<String, Error> {
        var args = ["system", "prune", "-f"]
        if includeVolumes {
            args.append("--volumes")
        }
        return CommandRunner.stream("docker", args: args, extraEnv: env)
    }

    private func shellSingleQuote(_ value: String) -> String {
        let escaped = value.replacingOccurrences(of: "'", with: "'\"'\"'")
        return "'\(escaped)'"
    }
}
