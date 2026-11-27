# Colima Desktop

**OrbStack-style desktop UI powered by open-source Colima, Lima & Docker** — available for **macOS (Apple Silicon `arm64`, Intel `x86_64`, Universal)**, **Windows (`x64`, `arm64`)**, and **Linux (`x64`, `arm64`)**.

## Features
- **OrbStack Dark & Light Themes**: Deep slate `#0E111A` aesthetic, workload-aware gradient squircle icons (Postgres, Redis, Nginx, Cloudflare, Python, Web, etc.), and live VM telemetry.
- **Containers & Compose Stacks**: Grouped by `com.docker.compose.project` with stack start/stop/restart, clickable localhost HTTP/TCP port pills, live streaming logs, interactive in-app terminal (`CPTY` on macOS Native / `@xterm/xterm` on Cross-Platform), inspect/env/mount viewer with secret masking, CPU/RAM sparklines, and container file browser with export.
- **Images, Volumes & Networks**: Pull images with streaming progress, launch containers, inspect image layers, trace volume container attachments, inspect IPAM subnets, and prune unused data.
- **Colima Machines**: Manage profiles, adjust CPU / Memory / Disk / Kubernetes, open `colima ssh`, and edit `colima.yaml`.
  - **macOS**: Direct native SwiftUI (`Colima Desktop Native`) or Cross-Platform edition with Colima + Docker CLI.
  - **Linux**: Supports `colima` CLI or falls back automatically to native Linux Docker Engine.
  - **Windows**: Seamlessly bridges `colima` & `docker` inside **WSL2** (`wsl.exe`), with fallback to Windows Docker CLI.

## Downloads

Download installers for every platform from [**GitHub Releases**](https://github.com/Codek365/colima-desktop/releases):

| Platform | Architecture | Packages |
| --- | --- | --- |
| **macOS (Native SwiftUI)** | Apple Silicon (`arm64`), Intel (`x86_64`), Universal | `.dmg`, `.zip` |
| **macOS (Cross-Platform)** | Apple Silicon (`arm64`), Intel (`x64`) | `.dmg`, `.zip` |
| **Windows** | `x64`, `arm64` | `-setup.exe`, `.zip` |
| **Linux** | `x64`, `arm64` | `.AppImage`, `.deb`, `.tar.gz` |

## Local Development

### macOS Native SwiftUI (`Sources/`)
```bash
swift build && swift run ColimaDesktopCheck --live
./scripts/build-macos-release.sh 1.0.0
make install
```

### Cross-Platform Edition (`desktop/`)
```bash
cd desktop
npm install
npm test
npm run build
```
