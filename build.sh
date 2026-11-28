#!/usr/bin/env zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT_DIR"

CONFIGURATION="${1:-release}"
BUILD_DIR="$ROOT_DIR/build"
APP_DIR="$BUILD_DIR/Hava.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
INSTALL_DIR="$HOME/Applications"

echo "Building Hava ($CONFIGURATION, x86_64)..."
swift build -c "$CONFIGURATION" --arch x86_64 --product HavaApp
BIN_DIR="$(swift build -c "$CONFIGURATION" --arch x86_64 --show-bin-path)"

echo "Generating app icon..."
ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"
rm -rf "$ICONSET_DIR"
swift "$ROOT_DIR/Scripts/generate_icon.swift" "$ICONSET_DIR" "$ROOT_DIR/Resources"
iconutil -c icns "$ICONSET_DIR" -o "$BUILD_DIR/AppIcon.icns"

echo "Assembling Hava.app..."
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_DIR/HavaApp" "$MACOS_DIR/Hava"
chmod +x "$MACOS_DIR/Hava"
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
cp "$BUILD_DIR/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"

# Copy localized resources
cp -R "$ROOT_DIR/Resources/en.lproj" "$RESOURCES_DIR/en.lproj"
cp -R "$ROOT_DIR/Resources/fa.lproj" "$RESOURCES_DIR/fa.lproj"

# Copy SwiftPM resource bundle into Contents/Resources for relocatable .app execution
if [[ -d "$BIN_DIR/Hava_HavaCore.bundle" ]]; then
    cp -R "$BIN_DIR/Hava_HavaCore.bundle" "$RESOURCES_DIR/Hava_HavaCore.bundle"
fi

echo "Signing Hava.app (ad-hoc)..."
codesign --force --deep --sign - "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"

echo "Installing to $INSTALL_DIR/Hava.app..."
mkdir -p "$INSTALL_DIR"
rm -rf "$INSTALL_DIR/Hava.app"
cp -R "$APP_DIR" "$INSTALL_DIR/Hava.app"

echo "Installed: $INSTALL_DIR/Hava.app"
