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

# Persian UI font (IRANYekanX FaNum, proprietary): copied from a local licensed copy, never
# committed. Without it the app falls back to the system font for Persian.
PERSIAN_FONT_DIR="${HAVA_PERSIAN_FONT_DIR:-$HOME/Projects/OTHERS/FONTS/IRANYekanX(Pro)/Farsi numerals}"
PERSIAN_FONT_LICENSE="${HAVA_PERSIAN_FONT_LICENSE:-$PERSIAN_FONT_DIR/../FontLicense.txt}"
if [[ -d "$PERSIAN_FONT_DIR" ]]; then
    mkdir -p "$RESOURCES_DIR/Fonts"
    for weight in Light Regular Medium DemiBold Bold Heavy Black; do
        src="$PERSIAN_FONT_DIR/IRANYekanXFaNum-$weight.ttf"
        [[ -f "$src" ]] && cp "$src" "$RESOURCES_DIR/Fonts/"
    done
    [[ -f "$PERSIAN_FONT_LICENSE" ]] && cp "$PERSIAN_FONT_LICENSE" "$RESOURCES_DIR/Fonts/FontLicense.txt"
    echo "Bundled Persian font from $PERSIAN_FONT_DIR"
else
    echo "warning: Persian font folder not found ($PERSIAN_FONT_DIR); Persian UI uses the system font." >&2
fi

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
