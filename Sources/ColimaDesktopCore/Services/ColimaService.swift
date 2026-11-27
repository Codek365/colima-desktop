import Foundation

public struct ColimaService: Sendable {
    public init() {}

    public func isInstalled() -> Bool {
        CommandRunner.resolveExecutable("colima") != nil
    }

    public func listProfiles() async throws -> [ColimaProfile] {
        let result = try await CommandRunner.runChecked("colima", args: ["list", "--json"], timeout: 15)
        let profiles = try NDJSONDecoder.decodeLines(ColimaProfile.self, from: result.stdout)
        return profiles.sorted { lhs, rhs in
            if lhs.name == "default" { return true }
            if rhs.name == "default" { return false }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    public func status(profile: String) async throws -> ColimaStatusDetail {
        let args = ["status", "-p", profile, "--json"]
        let result = try await CommandRunner.runChecked("colima", args: args, timeout: 15)
        let combined = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? result.stderr
            : result.stdout
        guard let data = combined.data(using: .utf8) else {
            return ColimaStatusDetail()
        }
        return try JSONDecoder().decode(ColimaStatusDetail.self, from: data)
    }

    public func vmStats(profile: String) async throws -> ColimaVMStats? {
        let probeScript = "cat /proc/loadavg; grep -E '^(MemTotal|MemFree|MemAvailable):' /proc/meminfo; df -B1 / | tail -n 1; nproc"
        let result = try await CommandRunner.run(
            "colima",
            args: ["ssh", "-p", profile, "--", "sh", "-c", probeScript],
            timeout: 10
        )
        guard result.isSuccess else { return nil }
        return StatsParser.parseVMStats(from: result.stdout)
    }

    public func dockerSocketURI(for profile: String, status: ColimaStatusDetail?) -> String? {
        if let socket = status?.dockerSocket, !socket.isEmpty {
            return socket
        }
        let candidate = "\(NSHomeDirectory())/.colima/\(profile)/docker.sock"
        if FileManager.default.fileExists(atPath: candidate) {
            return "unix://\(candidate)"
        }
        return nil
    }

    public func configYAMLURL(for profile: String) -> URL {
        URL(fileURLWithPath: "\(NSHomeDirectory())/.colima/\(profile)/colima.yaml")
    }

    public func readConfigYAML(profile: String) throws -> String {
        let url = configYAMLURL(for: profile)
        return try String(contentsOf: url, encoding: .utf8)
    }

    public func writeConfigYAML(profile: String, content: String) throws {
        let url = configYAMLURL(for: profile)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
    }

    public func start(config: ColimaMachineConfig) -> AsyncThrowingStream<String, Error> {
        CommandRunner.stream("colima", args: config.buildStartArguments())
    }

    public func quickStart(profile: String) -> AsyncThrowingStream<String, Error> {
        CommandRunner.stream("colima", args: ["start", "-p", profile])
    }

    public func stop(profile: String, force: Bool = false) -> AsyncThrowingStream<String, Error> {
        var args = ["stop", "-p", profile]
        if force { args.append("--force") }
        return CommandRunner.stream("colima", args: args)
    }

    public func restart(profile: String) -> AsyncThrowingStream<String, Error> {
        CommandRunner.stream("colima", args: ["restart", "-p", profile])
    }

    public func delete(profile: String) -> AsyncThrowingStream<String, Error> {
        CommandRunner.stream("colima", args: ["delete", "-p", profile, "--force"])
    }

    public func pruneCache() -> AsyncThrowingStream<String, Error> {
        CommandRunner.stream("colima", args: ["prune", "--force"])
    }
}
