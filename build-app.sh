#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
BUILD_DIR="$(mktemp -d "${TMPDIR:-/tmp}/windowmover-build.XXXXXX")"
trap 'rm -rf -- "$BUILD_DIR"' EXIT
APP_DIR="$BUILD_DIR/WindowMover.app"
OUTPUT_DIR="$PROJECT_DIR/dist"
ARCH="$(uname -m)"
MIN_MACOS=10.15
# Apple Silicon macOS starts at 11.0.
if [[ "$ARCH" == arm64 ]]; then MIN_MACOS=11.0; fi

mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$PROJECT_DIR/windows.swift" "$BUILD_DIR/main.swift"
cp "$PROJECT_DIR/app/Info.plist" "$APP_DIR/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :LSMinimumSystemVersion $MIN_MACOS" "$APP_DIR/Contents/Info.plist"
swiftc -swift-version 5 -D WINDOW_MOVER_APP \
    -target "$ARCH-apple-macosx$MIN_MACOS" \
    -module-cache-path "$BUILD_DIR/module-cache" \
    "$BUILD_DIR/main.swift" \
    "$PROJECT_DIR/app/WindowModel.swift" \
    "$PROJECT_DIR/app/WindowActions.swift" \
    "$PROJECT_DIR/app/ConfigurationEditor.swift" \
    "$PROJECT_DIR/app/ConfigurationRunner.swift" \
    "$PROJECT_DIR/app/WindowMoverApp.swift" \
    -o "$APP_DIR/Contents/MacOS/WindowMover"
plutil -lint "$APP_DIR/Contents/Info.plist"
codesign --force --sign - --identifier local.jakubjanus.windowmover "$APP_DIR"
codesign --verify --strict "$APP_DIR"

mkdir -p "$OUTPUT_DIR"
# Only replace the generated app after compilation and verification succeed.
if [[ -e "$OUTPUT_DIR/WindowMover.app" ]]; then
    rm -rf -- "$OUTPUT_DIR/WindowMover.app"
fi
mv "$APP_DIR" "$OUTPUT_DIR/WindowMover.app"
printf 'Gotowe: %s\n' "$OUTPUT_DIR/WindowMover.app"
