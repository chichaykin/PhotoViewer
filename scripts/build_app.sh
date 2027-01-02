#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

CONFIG="debug"
if [[ "${1:-}" == "--release" ]]; then
    CONFIG="release"
elif [[ "${1:-}" == "--debug" ]]; then
    CONFIG="debug"
fi

echo "Building PhotoViewerApp ($CONFIG)..."
swift build -c "$CONFIG" --product PhotoViewerApp

BIN_PATH="$(swift build -c "$CONFIG" --show-bin-path)/PhotoViewerApp"
APP_DIR="$ROOT_DIR/build/PhotoViewer.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/PhotoViewerApp"
chmod +x "$MACOS_DIR/PhotoViewerApp"

ICON_SOURCE="$ROOT_DIR/Resources/AppIcon/AppIcon.icns"
if [[ ! -f "$ICON_SOURCE" ]]; then
    echo "Error: App icon not found at $ICON_SOURCE" >&2
    exit 1
fi
cp "$ICON_SOURCE" "$RESOURCES_DIR/AppIcon.icns"

ASSETS_CAR_SOURCE="$ROOT_DIR/Resources/AppIcon/Assets.car"
if [[ ! -f "$ASSETS_CAR_SOURCE" ]]; then
    echo "Error: Compiled asset catalog not found at $ASSETS_CAR_SOURCE" >&2
    exit 1
fi
cp "$ASSETS_CAR_SOURCE" "$RESOURCES_DIR/Assets.car"

cat > "$CONTENTS_DIR/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>ru</string>
    <key>CFBundleDisplayName</key>
    <string>PhotoViewer</string>
    <key>CFBundleExecutable</key>
    <string>PhotoViewerApp</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIconName</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>local.photoviewer.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>PhotoViewer</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>2</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Image</string>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>LSHandlerRank</key>
            <string>Alternate</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>public.image</string>
                <string>public.camera-raw-image</string>
            </array>
        </dict>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Folder</string>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>LSHandlerRank</key>
            <string>Alternate</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>public.folder</string>
            </array>
        </dict>
    </array>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$APP_DIR"
touch "$APP_DIR"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP_DIR" >/dev/null 2>&1 || true
mdimport "$APP_DIR" >/dev/null 2>&1 || true

echo "Created $APP_DIR"
