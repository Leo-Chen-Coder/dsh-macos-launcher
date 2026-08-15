#!/bin/bash
# Build and ad-hoc sign both macOS app bundles.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
MAIN_APP="$ROOT_DIR/DeepSeek Harness.app"
STOP_APP="$ROOT_DIR/DSH Stop.app"

command -v clang >/dev/null 2>&1 || {
  echo "error: clang is required (install Xcode Command Line Tools)" >&2
  exit 1
}
command -v codesign >/dev/null 2>&1 || {
  echo "error: codesign is required" >&2
  exit 1
}

cp "$ROOT_DIR/dsh-app.sh" "$MAIN_APP/Contents/Resources/dsh-app.sh"
cp "$ROOT_DIR/dsh-idle-exit.mjs" "$MAIN_APP/Contents/Resources/dsh-idle-exit.mjs"
cp "$ROOT_DIR/native-Info.plist" "$MAIN_APP/Contents/Info.plist"
chmod 755 "$MAIN_APP/Contents/Resources/dsh-app.sh"
chmod 644 "$MAIN_APP/Contents/Resources/dsh-idle-exit.mjs"

clang -arch arm64 -arch x86_64 -mmacosx-version-min=12.0 \
  "$ROOT_DIR/stop.c" -o "$STOP_APP/Contents/MacOS/stop"
clang -arch arm64 -arch x86_64 -mmacosx-version-min=12.0 \
  -framework Cocoa -framework WebKit "$ROOT_DIR/native-app.m" \
  -o "$MAIN_APP/Contents/MacOS/app_mode_loader"

xattr -cr "$MAIN_APP" "$STOP_APP"
codesign --force --deep --sign - "$STOP_APP"
codesign --force --deep --sign - "$MAIN_APP"
codesign --verify --deep --strict --verbose=2 "$STOP_APP"
codesign --verify --deep --strict --verbose=2 "$MAIN_APP"

echo "build: pass"
