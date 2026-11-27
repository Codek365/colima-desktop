import AppKit
import Foundation

public enum ExternalTerminalApp: String, CaseIterable, Identifiable, Sendable {
    case terminalApp = "Terminal.app"
    case cmux = "cmux"

    public var id: String { rawValue }
}

public enum TerminalLauncher {
    public static var availableApps: [ExternalTerminalApp] {
        var apps: [ExternalTerminalApp] = [.terminalApp]
        if FileManager.default.fileExists(atPath: "/Applications/cmux.app") {
            apps.insert(.cmux, at: 0)
        }
        return apps
    }

    public static func openContainerShell(
        containerID: String,
        dockerHost: String?,
        preferred: ExternalTerminalApp = .terminalApp
    ) {
        let hostPrefix: String
        if let dockerHost, !dockerHost.isEmpty {
            hostPrefix = "DOCKER_HOST='\(dockerHost)' "
        } else {
            hostPrefix = ""
        }
        let command = "\(hostPrefix)docker exec -it \(containerID) /bin/sh -c 'if command -v bash >/dev/null 2>&1; then exec bash; else exec sh; fi'"
        openCommand(command, preferred: preferred)
    }

    public static func openColimaSSH(profile: String, preferred: ExternalTerminalApp = .terminalApp) {
        openCommand("colima ssh -p \(profile)", preferred: preferred)
    }

    public static func openCommand(_ command: String, preferred: ExternalTerminalApp = .terminalApp) {
        if preferred == .cmux && FileManager.default.fileExists(atPath: "/Applications/cmux.app") {
            // Put command on clipboard and open cmux reliably; also attempt cmux CLI if available
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(command, forType: .string)

            let cmuxCLI = "/Applications/cmux.app/Contents/Resources/bin/cmux"
            if FileManager.default.isExecutableFile(atPath: cmuxCLI) {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: cmuxCLI)
                proc.arguments = ["new-surface"]
                try? proc.run()
            }
            NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications/cmux.app"))
            return
        }

        let escaped = command
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        tell application "Terminal"
            activate
            do script "\(escaped)"
        end tell
        """
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", script]
        try? proc.run()
    }
}
