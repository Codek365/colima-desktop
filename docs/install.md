# Installation Guide

Source: https://codek365.github.io/colima-desktop/install.md
Last-Updated: 2026-11-28

## Prerequisites

Colima Desktop acts as a visual control plane over standard CLI tools rather than bundling a hidden proprietary VM.

### macOS
```bash
brew install colima docker
colima start
```
Then open **Colima Desktop** (Native SwiftUI `.dmg` recommended for minimal memory and ~3 MB disk size).

### Linux
Install Docker Engine (or Colima) and make sure your user can run `docker ps`:
```bash
# Option A: Native Docker Engine (Colima Desktop detects it automatically)
docker info

# Option B: Colima on Linux
colima start
```
Download `.AppImage`, `.deb`, or `.tar.gz` for `x86_64` or `arm64`:
```bash
# Debian / Ubuntu example
sudo dpkg -i Colima-Desktop-1.1.0-linux-amd64.deb
```

### Windows (WSL2)
Colima Desktop on Windows executes `colima` and `docker` transparently inside WSL2 via `wsl.exe`, and falls back to `docker.exe` if WSL2 is not configured:
```powershell
wsl --install
# Inside your WSL2 distro:
# install docker & colima, then run:
colima start
```
Run `Colima-Desktop-1.1.0-win-x64-setup.exe` (or `win-arm64-setup.exe` on Snapdragon / ARM64 Windows devices).

## MCP Server & Agent CLI (Node 20+)

Connect AI coding agents without cloning:
```bash
# Claude Code
claude mcp add colima-desktop -- npx -y github:Codek365/colima-desktop

# CLI runtime diagnostics
npx -y github:Codek365/colima-desktop diagnose --json
```

JSON configuration for Cursor, Windsurf, or Claude Desktop:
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

## Verifying Release Checksums
```bash
curl -fsSLO https://github.com/Codek365/colima-desktop/releases/download/v1.1.0/SHA256SUMS.txt
shasum -a 256 -c SHA256SUMS.txt --ignore-missing
```
