import Foundation

public struct CommandResult: Sendable {
    public let exitCode: Int32
    public let stdout: String
    public let stderr: String

    public var isSuccess: Bool {
        exitCode == 0
    }

    public var combinedOutput: String {
        [stdout, stderr]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
}

public enum CommandError: LocalizedError, Sendable {
    case executableNotFound(String)
    case nonZeroExit(command: String, exitCode: Int32, stderr: String, stdout: String)
    case timedOut(command: String, seconds: TimeInterval)

    public var errorDescription: String? {
        switch self {
        case .executableNotFound(let name):
            return "Executable '\(name)' was not found in PATH."
        case .nonZeroExit(let command, let exitCode, let stderr, let stdout):
            let detail = stderr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                : stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            if detail.isEmpty {
                return "`\(command)` exited with status \(exitCode)."
            }
            return "`\(command)` failed (\(exitCode)): \(detail)"
        case .timedOut(let command, let seconds):
            return "`\(command)` timed out after \(Int(seconds))s."
        }
    }
}

public enum CommandRunner {
    public static func enrichedEnvironment(extra: [String: String] = [:]) -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        let home = NSHomeDirectory()
        let preferredPaths = [
            "/opt/homebrew/bin",
            "/opt/homebrew/sbin",
            "/usr/local/bin",
            "/usr/local/sbin",
            "\(home)/.local/bin",
            "\(home)/.docker/bin",
            "/usr/bin",
            "/bin",
            "/usr/sbin",
            "/sbin"
        ]
        let existing = (env["PATH"] ?? "").split(separator: ":").map(String.init)
        var merged: [String] = []
        var seen = Set<String>()
        for entry in preferredPaths + existing {
            if !entry.isEmpty && !seen.contains(entry) {
                seen.insert(entry)
                merged.append(entry)
            }
        }
        env["PATH"] = merged.joined(separator: ":")
        if env["HOME"] == nil {
            env["HOME"] = home
        }
        for (k, v) in extra {
            env[k] = v
        }
        return env
    }

    public static func resolveExecutable(_ name: String) -> String? {
        if name.contains("/") {
            return FileManager.default.isExecutableFile(atPath: name) ? name : nil
        }
        let env = enrichedEnvironment()
        let pathDirs = (env["PATH"] ?? "").split(separator: ":").map(String.init)
        for dir in pathDirs {
            let candidate = URL(fileURLWithPath: dir).appendingPathComponent(name).path
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    public static func run(
        _ executable: String,
        args: [String],
        extraEnv: [String: String] = [:],
        timeout: TimeInterval = 30
    ) async throws -> CommandResult {
        guard let resolvedPath = resolveExecutable(executable) else {
            throw CommandError.executableNotFound(executable)
        }

        let commandDisplay = ([executable] + args).joined(separator: " ")

        final class RunStateBox: @unchecked Sendable {
            let lock = NSLock()
            var finished = false
            var stdoutData = Data()
            var stderrData = Data()
        }

        return try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: resolvedPath)
            process.arguments = args
            process.environment = enrichedEnvironment(extra: extraEnv)

            let stdoutPipe = Pipe()
            let stderrPipe = Pipe()
            process.standardOutput = stdoutPipe
            process.standardError = stderrPipe
            process.standardInput = FileHandle.nullDevice

            let state = RunStateBox()
            let group = DispatchGroup()

            group.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                state.lock.lock()
                state.stdoutData = data
                state.lock.unlock()
                group.leave()
            }

            group.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                let data = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                state.lock.lock()
                state.stderrData = data
                state.lock.unlock()
                group.leave()
            }

            let timeoutWorkItem = DispatchWorkItem {
                state.lock.lock()
                let alreadyDone = state.finished
                if !alreadyDone {
                    state.finished = true
                }
                state.lock.unlock()
                if !alreadyDone {
                    if process.isRunning {
                        process.terminate()
                    }
                    continuation.resume(throwing: CommandError.timedOut(command: commandDisplay, seconds: timeout))
                }
            }

            process.terminationHandler = { proc in
                group.notify(queue: DispatchQueue.global(qos: .userInitiated)) {
                    timeoutWorkItem.cancel()
                    state.lock.lock()
                    let alreadyDone = state.finished
                    if !alreadyDone {
                        state.finished = true
                    }
                    let outData = state.stdoutData
                    let errData = state.stderrData
                    state.lock.unlock()
                    guard !alreadyDone else { return }

                    let out = String(data: outData, encoding: .utf8) ?? ""
                    let err = String(data: errData, encoding: .utf8) ?? ""
                    continuation.resume(
                        returning: CommandResult(exitCode: proc.terminationStatus, stdout: out, stderr: err)
                    )
                }
            }

            do {
                try process.run()
                if timeout > 0 {
                    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: timeoutWorkItem)
                }
            } catch {
                timeoutWorkItem.cancel()
                state.lock.lock()
                let alreadyDone = state.finished
                if !alreadyDone {
                    state.finished = true
                }
                state.lock.unlock()
                if !alreadyDone {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    public static func runChecked(
        _ executable: String,
        args: [String],
        extraEnv: [String: String] = [:],
        timeout: TimeInterval = 30
    ) async throws -> CommandResult {
        let result = try await run(executable, args: args, extraEnv: extraEnv, timeout: timeout)
        guard result.isSuccess else {
            throw CommandError.nonZeroExit(
                command: ([executable] + args).joined(separator: " "),
                exitCode: result.exitCode,
                stderr: result.stderr,
                stdout: result.stdout
            )
        }
        return result
    }

    public static func stream(
        _ executable: String,
        args: [String],
        extraEnv: [String: String] = [:]
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            guard let resolvedPath = resolveExecutable(executable) else {
                continuation.finish(throwing: CommandError.executableNotFound(executable))
                return
            }

            let process = Process()
            process.executableURL = URL(fileURLWithPath: resolvedPath)
            process.arguments = args
            process.environment = enrichedEnvironment(extra: extraEnv)

            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            process.standardInput = FileHandle.nullDevice

            let bufferQueue = DispatchQueue(label: "com.colimadesktop.stream.\(UUID().uuidString)")
            var lineBuffer = Data()
            var recentStderr: [String] = []

            func emitData(_ data: Data) {
                guard !data.isEmpty else { return }
                lineBuffer.append(data)
                while let newlineRange = lineBuffer.firstRange(of: Data([0x0A])) {
                    var chunk = lineBuffer.subdata(in: lineBuffer.startIndex..<newlineRange.lowerBound)
                    lineBuffer.removeSubrange(lineBuffer.startIndex...newlineRange.lowerBound)
                    if chunk.last == 0x0D {
                        chunk.removeLast()
                    }
                    if let line = String(data: chunk, encoding: .utf8) {
                        recentStderr.append(line)
                        if recentStderr.count > 20 {
                            recentStderr.removeFirst()
                        }
                        continuation.yield(line)
                    }
                }
            }

            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if data.isEmpty {
                    handle.readabilityHandler = nil
                    return
                }
                bufferQueue.async {
                    emitData(data)
                }
            }

            process.terminationHandler = { proc in
                pipe.fileHandleForReading.readabilityHandler = nil
                let remaining = pipe.fileHandleForReading.readDataToEndOfFile()
                bufferQueue.async {
                    if !remaining.isEmpty {
                        emitData(remaining)
                    }
                    if !lineBuffer.isEmpty, let tail = String(data: lineBuffer, encoding: .utf8), !tail.isEmpty {
                        recentStderr.append(tail)
                        continuation.yield(tail)
                        lineBuffer.removeAll()
                    }
                    if proc.terminationStatus == 0 {
                        continuation.finish()
                    } else {
                        let cmd = ([executable] + args).joined(separator: " ")
                        let summary = recentStderr.suffix(6).joined(separator: "\n")
                        continuation.finish(
                            throwing: CommandError.nonZeroExit(
                                command: cmd,
                                exitCode: proc.terminationStatus,
                                stderr: summary,
                                stdout: ""
                            )
                        )
                    }
                }
            }

            continuation.onTermination = { _ in
                pipe.fileHandleForReading.readabilityHandler = nil
                if process.isRunning {
                    process.terminate()
                }
            }

            do {
                try process.run()
            } catch {
                pipe.fileHandleForReading.readabilityHandler = nil
                continuation.finish(throwing: error)
            }
        }
    }
}
