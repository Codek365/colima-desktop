# Colima Desktop

[![Website](https://img.shields.io/badge/Website-codek365.github.io-10B981?style=flat-square)](https://codek365.github.io/colima-desktop/)
[![llms.txt](https://img.shields.io/badge/AI_Discovery-llms.txt-6366F1?style=flat-square)](https://codek365.github.io/colima-desktop/llms.txt)
[![Release](https://img.shields.io/github/v/release/Codek365/colima-desktop?style=flat-square&color=06B6D4)](https://github.com/Codek365/colima-desktop/releases/tag/v1.1.1)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue?style=flat-square)](LICENSE)

**An OrbStack-style desktop UI and MCP server powered by open-source Colima, Lima, and Docker** across **macOS (Apple Silicon `arm64`, Intel `x86_64`, Universal)**, **Windows (`x64`, `arm64` via WSL2)**, and **Linux (`x64`, `arm64`)**.

![Colima Desktop Containers and Live Logs](docs/assets/showcase-containers.png)

## Screenshots

<table>
  <tr>
    <td width="50%">
      <strong>Live Telemetry &amp; Sparklines</strong><br>
      <img src="docs/assets/showcase-stats.png" alt="Live CPU, memory, network I/O, and block I/O sparklines">
    </td>
    <td width="50%">
      <strong>Images &amp; Layer History</strong><br>
      <img src="docs/assets/showcase-images.png" alt="Docker images and Dockerfile layer breakdown">
    </td>
  </tr>
  <tr>
    <td width="50%">
      <strong>Colima VM &amp; YAML Config</strong><br>
      <img src="docs/assets/showcase-machines.png" alt="Colima VM profile configuration and colima.yaml editor">
    </td>
    <td width="50%">
      <strong>Why Colima Desktop?</strong><br>
      <ul>
        <li><strong>100% MIT Open Source</strong>: free for personal and commercial teams.</li>
        <li><strong>Zero Lock-In</strong>: keeps standard <code>colima</code> and <code>docker</code> CLI workflows.</li>
        <li><strong>~2.9 MB macOS Native</strong>: ultra-lightweight SwiftUI + POSIX PTY app.</li>
        <li><strong>Cross-Platform</strong>: Windows (WSL2), Linux, and macOS builds included.</li>
      </ul>
    </td>
  </tr>
</table>

## Features

- **Containers & Compose Stacks**: Automatically groups services by `com.docker.compose.project` with one-click stack Start / Stop / Restart, deduplicated HTTP & TCP port pills, and live streaming `docker logs -f`.
- **Embedded Interactive Terminal**: Real POSIX `forkpty` shell (`CPTY`) on macOS Native and `@xterm/xterm` cross-platform for `docker exec -it` and `colima ssh`.
- **Telemetry, Inspect & Files**: Real-time CPU/memory sparklines, environment variable viewer with secret masking, container directory browser, and `docker cp` file export.
- **Images, Volumes & Networks**: Streaming `docker pull`, Dockerfile layer inspection, container launcher, volume mount cross-referencing, IPAM subnet viewer, and safe pruning.
- **Colima VM Machines**: Manage profiles, adjust CPU / Memory / Disk / Kubernetes (k3s), and edit `colima.yaml` directly.

## Comparison

| Feature | Colima Desktop | Docker Desktop | OrbStack |
| --- | --- | --- | --- |
| **License** | **MIT (Open Source)** | Proprietary | Proprietary |
| **Core Engine** | **Colima + Lima + Docker** | Custom VM | Custom macOS VM |
| **Platforms** | **macOS, Windows (WSL2), Linux** | macOS, Windows, Linux | macOS only |
| **macOS Native DMG Size** | **~2.9 MB (arm64) / 4.2 MB (Universal)** | 500+ MB | ~35 MB |

## AI Agent Integration (MCP) & LLM Discovery

Connect AI coding agents directly to Colima VM profiles, Compose stacks, published ports, and redacted logs over Model Context Protocol (`stdio`), or run diagnostics from your terminal (requires Node.js 20+):

```bash
# Claude Code one-line setup
claude mcp add colima-desktop -- npx -y github:Codek365/colima-desktop

# Direct CLI runtime diagnostics
npx -y github:Codek365/colima-desktop diagnose --json
```

Generic `mcpServers` JSON (Cursor, Windsurf, Claude Desktop):

```json
{
  "mcpServers": {
    "colima-desktop": {
      "command": "npx",
      "args": ["-y", "github:Codek365/colima-desktop"]
    }
  }
}
```

Tools exposed (`colima_diagnose_runtime`, `colima_list_stacks_and_ports`, `colima_diagnose_container`, `colima_tail_logs`, `colima_manage_lifecycle`, `colima_prune_unused`) include automatic server-side secret redaction, no container shell execution tool, and confirmation-gated pruning.

Machine-readable documentation ([llmstxt.org](https://llmstxt.org/)):

- Showcase Website: https://codek365.github.io/colima-desktop/
- `llms.txt`: https://codek365.github.io/colima-desktop/llms.txt (also in repo at [`llms.txt`](llms.txt))
- `llms-full.txt`: https://codek365.github.io/colima-desktop/llms-full.txt (also in repo at [`llms-full.txt`](llms-full.txt))
- Markdown Twins: [`index.html.md`](docs/index.html.md), [`install.md`](docs/install.md), [`architecture.md`](docs/architecture.md)

## Downloads

Download verified installers for all platforms plus `colima-desktop-mcp.cjs` from [**GitHub Releases (v1.1.1)**](https://github.com/Codek365/colima-desktop/releases/tag/v1.1.1).

> [!IMPORTANT]
> **macOS Apple Silicon (M1-M4 / macOS 15-27)**: Because open-source builds are ad-hoc signed without a paid Apple Developer ID, browser downloads carry Apple's `com.apple.quarantine` flag and show `"Colima Desktop" is damaged and can't be opened`. Fix it immediately after dragging the app into `/Applications`:
> ```bash
> xattr -cr "/Applications/Colima Desktop.app"
> ```
> Or install cleanly from Terminal without browser quarantine:
> ```bash
> curl -fsSL https://codek365.github.io/colima-desktop/install.sh | bash
> ```
> Or via Homebrew Cask:
> ```bash
> brew install --cask https://raw.githubusercontent.com/Codek365/colima-desktop/main/Casks/colima-desktop.rb
> ```

| Platform | Architecture | Packages |
| --- | --- | --- |
| **macOS (Native SwiftUI)** | Apple Silicon (`arm64`), Intel (`x86_64`), Universal | `.dmg`, `.zip` |
| **macOS (Cross-Platform)** | Apple Silicon (`arm64`), Intel (`x64`) | `.dmg`, `.zip` |
| **Windows (WSL2)** | `x64`, `arm64` | `-setup.exe`, `.zip` |
| **Linux** | `x64` (`amd64`), `arm64` | `.AppImage`, `.deb`, `.tar.gz` |

## Local Development

### macOS Native SwiftUI (`Sources/`)
```bash
swift build && swift run ColimaDesktopCheck --live
./scripts/build-macos-release.sh 1.1.1
make install
```

### Cross-Platform Edition (`desktop/`)
```bash
cd desktop
npm install
npm test
npm run build
```

### MCP Server (`mcp/`)
```bash
cd mcp
npm install
npm test
```

## Contributing & Community

Contributions, bug reports, platform testing (Apple Silicon, Intel Mac, WSL2, Ubuntu/Debian/Fedora), and pull requests are warmly welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) or [open an issue](https://github.com/Codek365/colima-desktop/issues). If Colima Desktop saves you time, please consider starring the repository!
