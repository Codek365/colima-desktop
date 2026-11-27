# Technical Architecture

Source: https://codek365.github.io/colima-desktop/architecture.md
Last-Updated: 2026-11-27

Colima Desktop ships two synchronized editions sharing the same domain models, parsers, and OrbStack-inspired visual system.

## 1. macOS Native SwiftUI Edition (`Sources/`)

- **CPTY (`Sources/CPTY`)**: Minimal C target using POSIX `forkpty` (`<util.h>`) and `ioctl(TIOCSWINSZ)` so embedded `docker exec -it` and `colima ssh` shells run inside a real controlling pseudo-terminal without Swift `Process` TTY deadlocks.
- **ColimaDesktopCore (`Sources/ColimaDesktopCore`)**:
  - `CommandRunner`: Asynchronous `Process` runner with enriched `PATH` (`/opt/homebrew/bin:/usr/local/bin:...`) for Finder-launched `.app` bundles and concurrent pipe draining prior to termination.
  - `DockerParsers`: Comma-safe Docker label parser (`com.docker.compose.depends_on=...`), dual-stack IPv4/IPv6 port deduplicator, BusyBox/POSIX `ls -lap` directory parser, and ANSI/OSC sequence processor.
  - `AppStore`: `@Observable` state store using dual-cadence polling (3s fast state for `colima list` + `docker ps`; 5s telemetry loop for `docker stats` sparklines and VM load/RAM/disk).
- **ColimaDesktop (`Sources/ColimaDesktop`)**: SwiftUI 3-pane workspace + `MenuBarExtra` popover.

## 2. Cross-Platform Edition (`desktop/`)

- **Zero Native C++ Addons**: Uses Node's built-in `child_process.spawn` with OS-appropriate `script` / WSL2 PTY wrappers, avoiding `node-gyp` cross-compilation failures on Windows ARM64 and Linux ARM64.
- **RuntimeBridge (`desktop/electron/runtime.ts`)**:
  - `darwin`: Executes `colima` and `docker` directly targeting `~/.colima/<profile>/docker.sock`.
  - `linux`: Supports `colima` CLI and falls back automatically to native Linux Docker Engine.
  - `win32`: Bridges commands into WSL2 via `wsl.exe -- sh -lc ...` with Windows `docker.exe` fallback.
- **Frontend (`desktop/src/`)**: React 18, TypeScript, Tailwind CSS, Lucide icons, and `@xterm/xterm`.
