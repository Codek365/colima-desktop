import ColimaDesktopCore
import SwiftUI

struct MCPAgentSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var copiedKey: String?

    private var npxAvailable: Bool {
        CommandRunner.resolveExecutable("npx") != nil
    }

    private var nodeAvailable: Bool {
        CommandRunner.resolveExecutable("node") != nil
    }

    private let claudeCommand = "claude mcp add colima-desktop -- npx -y github:Codek365/colima-desktop"
    private let cliDiagnoseCommand = "npx -y github:Codek365/colima-desktop diagnose --json"
    private let mcpJsonConfig = """
    {
      "mcpServers": {
        "colima-desktop": {
          "command": "npx",
          "args": ["-y", "github:Codek365/colima-desktop"]
        }
      }
    }
    """

    private let toolList: [(name: String, summary: String, badge: String, tint: Color)] = [
        ("colima_diagnose_runtime", "Check Colima VM profiles, Docker daemon, context, and socket health", "Read-only", OrbColor.emerald),
        ("colima_list_stacks_and_ports", "List Compose stacks, containers, and published localhost URLs", "Read-only", OrbColor.emerald),
        ("colima_diagnose_container", "Inspect state, OOM/exit code, mounts, redacted env vars, and logs", "Read-only", OrbColor.emerald),
        ("colima_tail_logs", "Tail redacted container, Colima VM, or Docker event logs", "Read-only", OrbColor.emerald),
        ("colima_manage_lifecycle", "Start, stop, or restart a Colima VM profile or container", "Safe action", OrbColor.cyan),
        ("colima_prune_unused", "Clean unused Docker artifacts with explicit confirmation gating", "Confirmed", OrbColor.amber)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                OrbSquircleIcon(
                    symbol: "sparkles",
                    gradient: [OrbColor.indigo, OrbColor.purple],
                    size: 36,
                    dotState: npxAvailable ? .running : .stopped
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connect AI Agent (MCP)")
                        .font(.title3.weight(.semibold))
                    Text("Expose Colima VM & container diagnostics over Model Context Protocol (stdio)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                BadgePill(
                    text: npxAvailable ? "Node/npx ready" : "Node.js needed",
                    color: npxAvailable ? OrbColor.emerald : OrbColor.amber
                )
            }

            if !npxAvailable || !nodeAvailable {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(OrbColor.amber)
                    Text("Install Node.js 20+ (e.g. brew install node) so MCP clients can run npx -y github:Codek365/colima-desktop.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(10)
                .background(OrbColor.amber.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            copyCard(
                id: "claude",
                title: "Claude Code (One-Line CLI)",
                code: claudeCommand
            )

            copyCard(
                id: "json",
                title: "Cursor / Claude Desktop / Windsurf (mcpServers JSON)",
                code: mcpJsonConfig
            )

            copyCard(
                id: "cli",
                title: "Terminal / Agent CLI Diagnostics",
                code: cliDiagnoseCommand
            )

            VStack(alignment: .leading, spacing: 6) {
                Text("Available MCP Tools (Redacted & Safe by Default)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                ForEach(toolList, id: \.name) { item in
                    HStack(spacing: 8) {
                        Text(item.name)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(OrbColor.indigoBright)
                        Text(item.summary)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        BadgePill(text: item.badge, color: item.tint)
                    }
                }
            }
            .padding(10)
            .background(Color.primary.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            HStack {
                Text("Env secrets, tokens, and URL credentials are automatically redacted server-side.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 600)
    }

    private func copyCard(id: String, title: String, code: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    store.copyToClipboard(code)
                    copiedKey = id
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        if copiedKey == id { copiedKey = nil }
                    }
                } label: {
                    Label(copiedKey == id ? "Copied" : "Copy", systemImage: copiedKey == id ? "checkmark" : "doc.on.doc")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            Text(code)
                .font(.system(size: 11, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(9)
                .background(Color.black.opacity(0.24))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}
