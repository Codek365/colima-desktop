import AppKit
import CPTY
import Foundation
import Observation

@MainActor
@Observable
public final class PTYSession {
    public private(set) var attributedContent = NSAttributedString()
    public private(set) var isRunning = false
    public private(set) var exitCode: Int32?
    public private(set) var errorMessage: String?

    private final class PTYHandle: @unchecked Sendable {
        var masterFD: Int32 = -1
        var childPID: pid_t = -1

        deinit {
            if childPID > 0 {
                cpty_terminate(childPID)
            }
            if masterFD >= 0 {
                close(masterFD)
            }
        }
    }

    private let handle = PTYHandle()
    private var readSource: DispatchSourceRead?
    private var exitMonitorTimer: Timer?
    private var rawBuffer = ""
    private var currentRows: UInt16 = 28
    private var currentCols: UInt16 = 100

    private let maxCharacterBuffer = 160_000

    public init() {}

    deinit {}

    public static func containerExec(containerID: String, dockerHost: String?) -> PTYSession {
        let session = PTYSession()
        var extraEnv: [String: String] = ["TERM": "xterm-256color"]
        if let dockerHost, !dockerHost.isEmpty {
            extraEnv["DOCKER_HOST"] = dockerHost
        }
        let shellCmd = "if command -v bash >/dev/null 2>&1; then exec bash; else exec sh; fi"
        session.start(
            executable: "docker",
            args: ["exec", "-it", containerID, "/bin/sh", "-c", shellCmd],
            extraEnv: extraEnv
        )
        return session
    }

    public static func colimaSSH(profile: String) -> PTYSession {
        let session = PTYSession()
        session.start(
            executable: "colima",
            args: ["ssh", "-p", profile],
            extraEnv: ["TERM": "xterm-256color"]
        )
        return session
    }

    public func start(executable: String, args: [String], extraEnv: [String: String] = [:]) {
        stop()
        rawBuffer = ""
        attributedContent = NSAttributedString(string: "")
        exitCode = nil
        errorMessage = nil

        guard let resolvedPath = CommandRunner.resolveExecutable(executable) else {
            errorMessage = "Executable '\(executable)' not found in PATH."
            return
        }

        let envDict = CommandRunner.enrichedEnvironment(extra: extraEnv)
        let argvStrings = [resolvedPath] + args
        let envStrings = envDict.map { "\($0.key)=\($0.value)" }

        let cArgv = argvStrings.map { strdup($0) } + [nil]
        let cEnvp = envStrings.map { strdup($0) } + [nil]

        defer {
            cArgv.forEach { if let p = $0 { free(p) } }
            cEnvp.forEach { if let p = $0 { free(p) } }
        }

        var outFD: Int32 = -1
        let pid = cpty_spawn(resolvedPath, cArgv, cEnvp, currentRows, currentCols, &outFD)
        if pid < 0 || outFD < 0 {
            errorMessage = "Failed to spawn PTY session (errno: \(errno))."
            return
        }

        self.handle.childPID = pid
        self.handle.masterFD = outFD
        self.isRunning = true

        let flags = fcntl(outFD, F_GETFL)
        if flags >= 0 {
            _ = fcntl(outFD, F_SETFL, flags | O_NONBLOCK)
        }

        let source = DispatchSource.makeReadSource(fileDescriptor: outFD, queue: DispatchQueue.global(qos: .userInteractive))
        source.setEventHandler { [weak self] in
            var buffer = [UInt8](repeating: 0, count: 8192)
            let bytesRead = read(outFD, &buffer, buffer.count)
            if bytesRead > 0 {
                let data = Data(buffer[..<bytesRead])
                let text = String(decoding: data, as: UTF8.self)
                DispatchQueue.main.async {
                    self?.appendOutput(text)
                }
            } else if bytesRead == 0 {
                DispatchQueue.main.async {
                    self?.handleEOF()
                }
            }
        }
        source.setCancelHandler {
            if outFD >= 0 {
                close(outFD)
            }
        }
        self.readSource = source
        source.resume()

        let timer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkChildExit()
            }
        }
        self.exitMonitorTimer = timer
    }

    public func send(_ text: String) {
        guard handle.masterFD >= 0, isRunning else { return }
        let bytes = Array(text.utf8)
        sendBytes(bytes)
    }

    public func sendBytes(_ bytes: [UInt8]) {
        let fd = handle.masterFD
        guard fd >= 0, isRunning, !bytes.isEmpty else { return }
        bytes.withUnsafeBytes { rawPtr in
            guard let base = rawPtr.baseAddress else { return }
            _ = write(fd, base, bytes.count)
        }
    }

    public func resize(rows: UInt16, cols: UInt16) {
        let clampedRows = max(10, rows)
        let clampedCols = max(20, cols)
        guard clampedRows != currentRows || clampedCols != currentCols else { return }
        currentRows = clampedRows
        currentCols = clampedCols
        if handle.masterFD >= 0 {
            _ = cpty_resize(handle.masterFD, clampedRows, clampedCols)
        }
    }

    public func stop() {
        exitMonitorTimer?.invalidate()
        exitMonitorTimer = nil

        if let source = readSource {
            source.cancel()
            readSource = nil
        } else if handle.masterFD >= 0 {
            close(handle.masterFD)
        }
        handle.masterFD = -1

        if handle.childPID > 0 {
            cpty_terminate(handle.childPID)
            var code: Int32 = 0
            _ = cpty_poll_exit(handle.childPID, &code)
            handle.childPID = -1
        }
        isRunning = false
    }

    private func checkChildExit() {
        guard handle.childPID > 0 else { return }
        var code: Int32 = 0
        let status = cpty_poll_exit(handle.childPID, &code)
        if status == 1 {
            exitCode = code
            isRunning = false
            handle.childPID = -1
            exitMonitorTimer?.invalidate()
            exitMonitorTimer = nil
            appendOutput("\n[Process exited with status \(code)]\n")
        }
    }

    private func handleEOF() {
        checkChildExit()
        if isRunning {
            isRunning = false
        }
    }

    private func appendOutput(_ chunk: String) {
        let normalized = ANSIParser.stripControlSequences(chunk)
            .replacingOccurrences(of: "\r\n", with: "\n")

        if normalized.contains("\u{1b}[2J") {
            let parts = normalized.components(separatedBy: "\u{1b}[2J")
            rawBuffer = ""
            processCharacters(parts.last ?? "")
        } else {
            processCharacters(normalized)
        }

        if rawBuffer.count > maxCharacterBuffer {
            let trimStart = rawBuffer.index(rawBuffer.endIndex, offsetBy: -maxCharacterBuffer)
            rawBuffer = String(rawBuffer[trimStart...])
        }

        attributedContent = ANSIParser.attributedString(from: rawBuffer)
    }

    private func processCharacters(_ text: String) {
        for ch in text {
            switch ch {
            case "\u{08}", "\u{7f}":
                if let last = rawBuffer.last, last != "\n" {
                    rawBuffer.removeLast()
                }
            case "\u{07}":
                continue
            case "\r":
                if let lastNewline = rawBuffer.lastIndex(of: "\n") {
                    let afterNewline = rawBuffer.index(after: lastNewline)
                    rawBuffer.removeSubrange(afterNewline...)
                } else {
                    rawBuffer.removeAll(keepingCapacity: true)
                }
            default:
                rawBuffer.append(ch)
            }
        }
    }
}
