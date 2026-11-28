#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${1:-1.1.1}"
ARCH_MODE="${2:-all}"

if [[ "$VERSION" == --* ]]; then
  ARCH_MODE="${VERSION#--arch=}"
  VERSION="1.1.1"
fi
if [[ "$ARCH_MODE" == "--arch" ]]; then
  ARCH_MODE="${3:-all}"
fi

APP_NAME="Colima Desktop"
BUNDLE_ID="com.colimadesktop.app"
RELEASES_DIR="$ROOT_DIR/dist/releases"
STAGE_DIR="$ROOT_DIR/dist/stage"
ICONSET_DIR="$STAGE_DIR/AppIcon.iconset"
ICNS_PATH="$STAGE_DIR/AppIcon.icns"

cd "$ROOT_DIR"
rm -rf "$STAGE_DIR"
mkdir -p "$RELEASES_DIR" "$STAGE_DIR"

echo "==> Generating AppIcon.icns..."
swift "$ROOT_DIR/scripts/generate-icon.swift" "$ICONSET_DIR"
iconutil -c icns "$ICONSET_DIR" -o "$ICNS_PATH"

build_arch() {
  local arch="$1"
  echo "==> Building Swift binary for $arch..."
  swift build -c release --arch "$arch" --product ColimaDesktop
}

ARM_BIN="$ROOT_DIR/.build/arm64-apple-macosx/release/ColimaDesktop"
X64_BIN="$ROOT_DIR/.build/x86_64-apple-macosx/release/ColimaDesktop"
UNI_BIN="$STAGE_DIR/ColimaDesktop-universal"

case "$ARCH_MODE" in
  arm64)
    build_arch arm64
    TARGETS=("arm64")
    ;;
  x86_64)
    build_arch x86_64
    TARGETS=("x86_64")
    ;;
  universal)
    build_arch arm64
    build_arch x86_64
    lipo -create "$ARM_BIN" "$X64_BIN" -output "$UNI_BIN"
    TARGETS=("universal")
    ;;
  all)
    build_arch arm64
    build_arch x86_64
    lipo -create "$ARM_BIN" "$X64_BIN" -output "$UNI_BIN"
    TARGETS=("arm64" "x86_64" "universal")
    ;;
  *)
    echo "Unknown arch mode: $ARCH_MODE (expected arm64|x86_64|universal|all)" >&2
    exit 1
    ;;
esac

package_target() {
  local arch="$1"
  local bin_path=""
  case "$arch" in
    arm64) bin_path="$ARM_BIN" ;;
    x86_64) bin_path="$X64_BIN" ;;
    universal) bin_path="$UNI_BIN" ;;
  esac

  echo "==> Packaging $arch ($bin_path)..."
  echo "    lipo archs: $(lipo -archs "$bin_path")"

  local work_dir="$STAGE_DIR/$arch"
  local app_dir="$work_dir/$APP_NAME.app"
  local contents_dir="$app_dir/Contents"
  local macos_dir="$contents_dir/MacOS"
  local resources_dir="$contents_dir/Resources"
  local dmg_src="$work_dir/dmg-src"

  rm -rf "$work_dir"
  mkdir -p "$macos_dir" "$resources_dir" "$dmg_src"

  cp "$bin_path" "$macos_dir/ColimaDesktop"
  chmod +x "$macos_dir/ColimaDesktop"
  cp "$ICNS_PATH" "$resources_dir/AppIcon.icns"

  cat > "$contents_dir/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>ColimaDesktop</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
</dict>
</plist>
EOF

  xattr -cr "$app_dir"
  codesign --force --deep --sign - --identifier "$BUNDLE_ID" "$app_dir"
  plutil -lint "$contents_dir/Info.plist" >/dev/null
  codesign --verify --deep --strict "$app_dir"

  local zip_out="$RELEASES_DIR/Colima-Desktop-Native-$VERSION-macos-$arch.zip"
  local dmg_out="$RELEASES_DIR/Colima-Desktop-Native-$VERSION-macos-$arch.dmg"
  rm -f "$zip_out" "$dmg_out"

  ditto -c -k --sequesterRsrc --keepParent "$app_dir" "$zip_out"

  ditto "$app_dir" "$dmg_src/$APP_NAME.app"
  ln -s /Applications "$dmg_src/Applications"
  cat > "$dmg_src/README - Apple Silicon Gatekeeper.txt" <<'NOTE'
Colima Desktop is open-source software (MIT) signed ad-hoc without a paid Apple Developer ID.

On Apple Silicon Macs (macOS 15 to macOS 27), downloading a DMG in Safari or Chrome adds Apple's com.apple.quarantine attribute, which can cause macOS to say:
  "Colima Desktop" is damaged and can't be opened.

Fix after dragging Colima Desktop.app into /Applications:
  xattr -cr "/Applications/Colima Desktop.app"

Or install cleanly without quarantine (SHA-256 verified):
  curl -fsSL https://codek365.github.io/colima-desktop/install.sh | bash
NOTE
  codesign --verify --deep --strict "$dmg_src/$APP_NAME.app"
  hdiutil create -volname "$APP_NAME" -srcfolder "$dmg_src" -ov -format UDZO "$dmg_out" >/dev/null
  codesign --force --sign - "$dmg_out"

  echo "✓ $zip_out"
  echo "✓ $dmg_out"
}

for target in "${TARGETS[@]}"; do
  package_target "$target"
done

ls -lh "$RELEASES_DIR"
