#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

APP_NAME="CleanLock"
BUNDLE_ID="com.maxk.CleanLock"
BUILD_DIR="$SCRIPT_DIR/build"
APP_BUNDLE="$SCRIPT_DIR/${APP_NAME}.app"
ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"

echo "==> Preparing build directories..."
rm -rf "$BUILD_DIR" "$APP_BUNDLE"
mkdir -p "$BUILD_DIR"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

echo "==> Generating AppIcon.icns..."
swift "$SCRIPT_DIR/Scripts/generate_icon.swift" "$ICONSET_DIR"
iconutil -c icns "$ICONSET_DIR" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns"

echo "==> Compiling Swift sources..."
swiftc \
    -O \
    -parse-as-library \
    -framework Cocoa \
    -framework SwiftUI \
    -framework ApplicationServices \
    -framework Carbon \
    -framework IOKit \
    "$SCRIPT_DIR"/Sources/*.swift \
    -o "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

echo "==> Copying Info.plist..."
cp "$SCRIPT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

echo "==> Signing ${APP_NAME}.app..."
codesign --force --deep --sign - --identifier "$BUNDLE_ID" "$APP_BUNDLE"

rm -rf "$BUILD_DIR"
echo "==> Done! Built: $APP_BUNDLE"
