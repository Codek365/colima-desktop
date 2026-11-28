# Colima Desktop

Source: https://codek365.github.io/colima-desktop/
Last-Updated: 2026-11-28

Colima Desktop is a fast, MIT-licensed desktop GUI and MCP server inspired by OrbStack and powered by open-source Colima, Lima, and Docker. It ships as a lightweight native macOS SwiftUI app (Apple Silicon arm64, Intel x86_64, Universal), a cross-platform Electron + React edition for Windows (x64, ARM64 via WSL2), macOS, and Linux (x64, ARM64), and a zero-config MCP stdio server + Agent CLI.

## Why Colima Desktop

- **100% Open Source (MIT)**: Free for personal, team, and commercial engineering environments without proprietary license restrictions.
- **Colima + Lima + Docker Core**: Preserves standard CLI workflows (`colima`, `docker`, `docker compose`) and reads directly from `~/.colima/<profile>/docker.sock`.
- **OrbStack-Style Ergonomics**: Compose stack grouping, workload-aware icons, clickable localhost port pills, live streaming logs, embedded PTY shells, resource sparklines, and container filesystem browsing.
- **AI-Native MCP Integration**: Connect Claude Code, Cursor, Windsurf, or Claude Desktop via `npx -y github:Codek365/colima-desktop` with redacted diagnostics and safe lifecycle controls.
- **Small Footprint on macOS**: The native SwiftUI build weighs ~3.0 MB (arm64 DMG) and ~4.2 MB (Universal DMG).

## Core Capabilities

1. **Containers & Compose Stacks**: Groups containers by `com.docker.compose.project`, shows health checks and published ports, and provides one-click stack start, stop, and restart.
2. **Live Logs, Terminal & Telemetry**: Streams `docker logs -f` with search and ANSI color parsing, launches interactive shells (`forkpty` on macOS Native, `@xterm/xterm` cross-platform), and charts live CPU/Memory sparklines.
3. **Container Filesystem & Inspect**: Browse container directories, preview text configs, copy `.env` values with secret masking, and export files with `docker cp`.
4. **Images, Volumes & Networks**: Pull images with progress streaming, inspect Dockerfile layer history, launch new containers, trace volume mounts, inspect IPAM subnets, and prune unused data.
5. **Colima VM Machines & AI MCP Onboarding**: Create and configure profiles (CPU, RAM, Disk, Kubernetes k3s), edit `colima.yaml`, and copy one-click MCP server configs.

## Connect AI Coding Agents (MCP)

```bash
claude mcp add colima-desktop -- npx -y github:Codek365/colima-desktop
```

## Comparison Summary

| Feature | Colima Desktop | Docker Desktop | OrbStack |
| --- | --- | --- | --- |
| License | MIT (Open Source) | Proprietary (Paid for commercial) | Proprietary (Paid for commercial) |
| Core Engine | Colima + Lima + Docker CLI | Docker VM | Custom macOS VM |
| Platforms | macOS, Windows (WSL2), Linux | macOS, Windows, Linux | macOS only |
| Native macOS DMG Size | ~2.9 MB (arm64) | 500+ MB | ~35 MB |
| Compose Stack Grouping | Yes | Yes | Yes |
| Built-in PTY Terminal & File Browser | Yes | Yes | Yes |
| Built-in MCP Server (stdio) | Yes | Partial | No |

## Downloads (v1.1.1)

- macOS Apple Silicon Fix (`"Colima Desktop" is damaged and can't be opened` from browser quarantine): `xattr -cr "/Applications/Colima Desktop.app"`
- macOS One-Line Installer (SHA-256 verified, zero Gatekeeper quarantine): `curl -fsSL https://codek365.github.io/colima-desktop/install.sh | bash`
- Release Page: https://github.com/Codek365/colima-desktop/releases/tag/v1.1.1
- Source Repository: https://github.com/Codek365/colima-desktop
- Checksums: https://github.com/Codek365/colima-desktop/releases/download/v1.1.1/SHA256SUMS.txt

### macOS Native SwiftUI
- Universal (Apple Silicon + Intel): https://github.com/Codek365/colima-desktop/releases/download/v1.1.1/Colima-Desktop-Native-1.1.1-macos-universal.dmg
- Apple Silicon (arm64): https://github.com/Codek365/colima-desktop/releases/download/v1.1.1/Colima-Desktop-Native-1.1.1-macos-arm64.dmg
- Intel (x86_64): https://github.com/Codek365/colima-desktop/releases/download/v1.1.1/Colima-Desktop-Native-1.1.1-macos-x86_64.dmg

### macOS Cross-Platform
- Apple Silicon (arm64): https://github.com/Codek365/colima-desktop/releases/download/v1.1.1/Colima-Desktop-1.1.1-mac-arm64.dmg
- Intel (x64): https://github.com/Codek365/colima-desktop/releases/download/v1.1.1/Colima-Desktop-1.1.1-mac-x64.dmg

### Windows
- x64 Installer: https://github.com/Codek365/colima-desktop/releases/download/v1.1.1/Colima-Desktop-1.1.1-win-x64-setup.exe
- ARM64 Installer: https://github.com/Codek365/colima-desktop/releases/download/v1.1.1/Colima-Desktop-1.1.1-win-arm64-setup.exe

### Linux
- x86_64 AppImage: https://github.com/Codek365/colima-desktop/releases/download/v1.1.1/Colima-Desktop-1.1.1-linux-x86_64.AppImage
- amd64 DEB: https://github.com/Codek365/colima-desktop/releases/download/v1.1.1/Colima-Desktop-1.1.1-linux-amd64.deb
- ARM64 AppImage: https://github.com/Codek365/colima-desktop/releases/download/v1.1.1/Colima-Desktop-1.1.1-linux-arm64.AppImage
- ARM64 DEB: https://github.com/Codek365/colima-desktop/releases/download/v1.1.1/Colima-Desktop-1.1.1-linux-arm64.deb

## Community & Support

- Report bugs or request features: https://github.com/Codek365/colima-desktop/issues
- Contributing guide: https://github.com/Codek365/colima-desktop/blob/main/CONTRIBUTING.md
