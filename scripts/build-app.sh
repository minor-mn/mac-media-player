#!/bin/bash
# SwiftPM でビルドし、build/MacMediaPlayer.app を組み立てる。
# 使い方: scripts/build-app.sh [release|debug]
set -euo pipefail

cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
APP="build/MacMediaPlayer.app"

swift build -c "$CONFIG"
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/MacMediaPlayer" "$APP/Contents/MacOS/MacMediaPlayer"
cp Support/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"

echo "Built $APP"
