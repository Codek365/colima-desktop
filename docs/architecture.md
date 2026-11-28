# Technical Architecture

Source: https://codek365.github.io/colima-desktop/architecture.md
Last-Updated: 2026-11-28

Colima Desktop ships two synchronized desktop editions plus an MCP stdio server sharing consistent runtime conventions and parsing rules.

## 1. macOS Native SwiftUI Edition (`Sources/`)

- **CPTY (`Sources/CPTY`)**: Minimal C target using POSIX `forkpty` (`<util.h>`) and `ioctl(TIOCSWINSZ)` so embedded `docker exec -it` and `colima ssh` shells run inside a real controlling pseudo-terminal without Swift `Process` TTY deadlocks.
- **ColimaDesktopCore (`Sources/ColimaDesktopCore`)**:
  - `CommandRunner`: Asynchronous `Process` runner with enriched `PATH` (`/opt/homebrew/bin:/usr/local/bin:...`) for Finder-launched `.app` bundles and concurrent pipe draining prior to termination.
  - `DockerParsers`: Comma-safe Docker label parser (`com.docker.compose.depends_on=...`), dual-stack IPv4/IPv6 port deduplicator, BusyBox/POSIX `ls -lap` directory parser, and ANSI/OSC sequence processor.
  - `AppStore`: `@Observable` state store using dual-cadence polling (3s fast state for `colima list` + `docker ps`; 5s telemetry loop for `docker stats` sparklines and VM load/RAM/disk).
- **ColimaDesktop (`Sources/ColimaDesktop`)**: SwiftUI 3-pane workspace + `MenuBarExtra` popover + `MCPAgentSheet`.

## 2. Cross-Platform Edition (`desktop/`)

- **Zero Native C++ Addons**: Uses Node's built-in `child_process.spawn` with OS-appropriate `script` / WSL2 PTY wrappers, avoiding `node-gyp` cross-compilation failures on Windows ARM64 and Linux ARM64.
- **RuntimeBridge (`desktop/electron/runtime.ts`)**:
  - `darwin`: Executes `colima` and `docker` directly targeting `~/.colima/<profile>/docker.sock`.
  - `linux`: Supports `colima` CLI and falls back automatically to native Linux Docker Engine.
  - `win32`: Bridges commands into WSL2 via `wsl.exe -- sh -lc ...` with Windows `docker.exe` fallback.
- **Frontend (`desktop/src/`)**: React 18, TypeScript, Tailwind CSS, Lucide icons, and `@xterm/xterm`.

## 3. MCP Server & Agent CLI (`mcp/`)

- **SDK & Transport (`mcp/src/index.ts`)**: Built on `@modelcontextprotocol/server` v2 + `zod/v4` with strict `.strict()` input schemas, `outputSchema` / `structuredContent`, truthful tool annotations, 25,000-char response clamping, and MRTR elicitation + `confirm: true` fallback for `colima_prune_unused`.
- **Runtime Engine (`mcp/src/engine.ts`)**: Shares cross-platform CLI execution across macOS, Linux, and Windows WSL2 without mutating user shells or exposing arbitrary command execution.
- **Redaction (`mcp/src/redact.ts`)**: Strips sensitive env keys, embedded URL credentials, Bearer headers, and inline secret tokens before returning outputs to AI clients.
- **Standalone Distribution (`mcp/bin/colima-desktop-mcp.cjs`)**: Single-file `esbuild` bundle runnable directly via `npx -y github:Codek365/colima-desktop`.
