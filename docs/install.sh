#!/usr/bin/env bash
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "This installer supports macOS only." >&2
  exit 1
fi

VERSION="${COLIMA_DESKTOP_VERSION:-1.1.1}"
ARCH_RAW="$(uname -m)"
case "$ARCH_RAW" in
  arm64|aarch64) ARCH="arm64" ;;
  x86_64) ARCH="x86_64" ;;
  *)
    echo "Unsupported macOS architecture: $ARCH_RAW" >&2
    exit 1
    ;;
esac

ASSET="Colima-Desktop-Native-${VERSION}-macos-${ARCH}.zip"
BASE_URL="https://github.com/Codek365/colima-desktop/releases/download/v${VERSION}"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "==> Downloading ${ASSET} (v${VERSION})..."
curl -fsSL "${BASE_URL}/${ASSET}" -o "${TMP_DIR}/${ASSET}"
curl -fsSL "${BASE_URL}/SHA256SUMS.txt" -o "${TMP_DIR}/SHA256SUMS.txt"

echo "==> Verifying SHA-256 checksum..."
EXPECTED_SHA="$(awk -v file="$ASSET" '$2 == file { print $1 }' "${TMP_DIR}/SHA256SUMS.txt")"
if [[ -z "$EXPECTED_SHA" ]]; then
  echo "Checksum entry for ${ASSET} not found in SHA256SUMS.txt" >&2
  exit 1
fi
ACTUAL_SHA="$(shasum -a 256 "${TMP_DIR}/${ASSET}" | awk '{ print $1 }')"
if [[ "$EXPECTED_SHA" != "$ACTUAL_SHA" ]]; then
  echo "Checksum mismatch for ${ASSET}: expected ${EXPECTED_SHA}, got ${ACTUAL_SHA}" >&2
  exit 1
fi

echo "==> Extracting and verifying code signature..."
ditto -x -k "${TMP_DIR}/${ASSET}" "${TMP_DIR}/extract"
APP_SRC="${TMP_DIR}/extract/Colima Desktop.app"
xattr -cr "$APP_SRC"
codesign --verify --deep --strict "$APP_SRC"

DEST="/Applications/Colima Desktop.app"
echo "==> Installing to ${DEST}..."
pkill -x ColimaDesktop 2>/dev/null || true
if [[ -w "/Applications" ]]; then
  rm -rf "$DEST"
  ditto "$APP_SRC" "$DEST"
  xattr -cr "$DEST"
else
  sudo rm -rf "$DEST"
  sudo ditto "$APP_SRC" "$DEST"
  sudo xattr -cr "$DEST"
fi

codesign --verify --deep --strict "$DEST"
echo "✓ Installed Colima Desktop v${VERSION} (${ARCH}) to ${DEST}"
open "$DEST"
