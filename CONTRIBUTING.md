# Contributing to Colima Desktop

Thank you for helping build an open-source, OrbStack-style desktop experience on top of Colima, Lima, and Docker.

## Ways to Contribute

- **Platform Testing & Bug Reports**: Test installers on Apple Silicon, Intel macOS, Windows 10/11 (WSL2), and Linux (`x86_64` and `arm64`) and report issues with OS version, `colima version`, and `docker version`.
- **High-Impact Areas**:
  - Kubernetes (`k3s` / `kubectl`) pod & service explorer inside Colima profiles.
  - Docker Compose `up` / `down` / `logs` directly from `compose.yaml` paths.
  - Signed & notarized macOS builds and Homebrew Cask formula.
  - Linux Wayland / X11 packaging and Windows WSL2 distro auto-selection.
  - Localization and accessibility polish.

## Development Setup

### 1. macOS Native SwiftUI (`Sources/`)
Requires macOS 14+ and Swift 6.0+ (Command Line Tools or Xcode):
```bash
swift build
swift run ColimaDesktopCheck --live
./scripts/bundle-app.sh
```

### 2. Cross-Platform Electron + React (`desktop/`)
Requires Node.js 20+:
```bash
cd desktop
npm install
npm test
npm run build
```

### 3. Showcase Website & AI Discovery Surfaces (`docs/`)
Keep `docs/llms.txt`, `docs/llms-full.txt`, and `docs/*.md` synchronized whenever you update public documentation or release links.

## Pull Request Guidelines

1. Keep pull requests focused and include verification output (`swift run ColimaDesktopCheck` and/or `cd desktop && npm test && npm run build`).
2. Write all code, comments, documentation, and commit messages in English.
3. Never commit private container names, local credentials, or `.build/` / `node_modules/` directories.
