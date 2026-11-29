#!/bin/bash
#
# Build "NTFS Driver.app" from source with the Command Line Tools (no Xcode).
# Usage: scripts/build-app.sh [output-dir]   (default: ./build)

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
OUT=${1:-"$ROOT/build"}
APP="$OUT/NTFS Driver.app"

step() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }

step "Compiling the menu bar app"
swift build -c release --package-path "$ROOT/App" 2>&1 | grep -vE "search path .* not found" || true
BIN_DIR=$(swift build -c release --package-path "$ROOT/App" --show-bin-path)
[[ -x "$BIN_DIR/NTFSDriver" ]] || { echo "build failed" >&2; exit 1; }

step "Assembling $(basename "$APP")"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/scripts" "$APP/Contents/Resources/helper" "$APP/Contents/Resources/patches"
cp "$BIN_DIR/NTFSDriver" "$APP/Contents/MacOS/NTFSDriver"
cp "$ROOT/App/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/App/Resources/AppIcon.icns" "$APP/Contents/Resources/"
for lproj in "$ROOT"/App/Resources/*.lproj; do
  plutil -lint "$lproj/Localizable.strings" >/dev/null
  cp -R "$lproj" "$APP/Contents/Resources/"
done

# The app carries its own installer so "Install in Terminal" works offline
# from the bundle, exactly as it does from a git checkout.
cp "$ROOT/scripts/install.sh" "$ROOT/scripts/uninstall.sh" "$ROOT/scripts/build-ntfs3g.sh" \
   "$ROOT/scripts/reset-journal.sh" "$APP/Contents/Resources/scripts/"
cp "$ROOT/helper/ntfsdriver-helper" "$APP/Contents/Resources/helper/"
cp "$ROOT"/patches/*.patch "$APP/Contents/Resources/patches/"
chmod 755 "$APP/Contents/Resources/scripts/"*.sh "$APP/Contents/Resources/helper/ntfsdriver-helper"

step "Signing (ad hoc)"
codesign --force --deep --sign - "$APP" >/dev/null 2>&1

step "Built $APP"
