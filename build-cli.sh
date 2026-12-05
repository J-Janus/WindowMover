#!/bin/bash
set -euo pipefail
PROJECT_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
BUILD_DIR="$(mktemp -d "${TMPDIR:-/tmp}/windowmover-cli.XXXXXX")"
trap 'rm -rf -- "$BUILD_DIR"' EXIT
cp "$PROJECT_DIR/windows.swift" "$BUILD_DIR/main.swift"
swiftc -swift-version 5 -D WINDOW_MOVER_CLI \
    -module-cache-path "$BUILD_DIR/module-cache" \
    "$BUILD_DIR/main.swift" \
    "$PROJECT_DIR/app/WindowModel.swift" \
    "$PROJECT_DIR/app/WindowActions.swift" \
    -o "$BUILD_DIR/windowmover"
mkdir -p "$PROJECT_DIR/dist"
mv "$BUILD_DIR/windowmover" "$PROJECT_DIR/dist/windowmover"
printf 'Gotowe: %s\n' "$PROJECT_DIR/dist/windowmover"
