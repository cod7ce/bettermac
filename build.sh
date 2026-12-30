#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

ARCH="arm64"
MAKE_DMG=false

while [ $# -gt 0 ]; do
    case "$1" in
        --dmg) MAKE_DMG=true ;;
        --arch)
            ARCH="${2:-arm64}"
            shift
            ;;
        --intel) ARCH="x86_64" ;;
        --universal) ARCH="universal" ;;
    esac
    shift
done

echo "Building BetterMac ($ARCH release)..."
if [ "$ARCH" = "universal" ]; then
    swift build -c release --arch arm64 --arch x86_64
    BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
    BIN_PATH="$BIN_DIR/BetterMac"
else
    swift build -c release --arch "$ARCH"
    BIN_DIR="$(swift build -c release --arch "$ARCH" --show-bin-path)"
    BIN_PATH="$BIN_DIR/BetterMac"
fi

APP_DIR="BetterMac.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/BetterMac"

# Build AppIcon.icns from logo_v2.png (fallback: logo.jpeg)
LOGO_SRC=""
if [ -f "logo_v2.png" ]; then
    LOGO_SRC="logo_v2.png"
elif [ -f "logo.jpeg" ]; then
    LOGO_SRC="logo.jpeg"
fi
if [ -n "$LOGO_SRC" ]; then
    ICONSET=$(mktemp -d)/AppIcon.iconset
    mkdir -p "$ICONSET"
    for sz in 16 32 64 128 256 512; do
        sips -s format png -z "$sz" "$sz" "$LOGO_SRC" --out "$ICONSET/icon_${sz}x${sz}.png" >/dev/null
        dbl=$((sz * 2))
        sips -s format png -z "$dbl" "$dbl" "$LOGO_SRC" --out "$ICONSET/icon_${sz}x${sz}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICONSET" -o "$APP_DIR/Contents/Resources/AppIcon.icns"
    rm -rf "$(dirname "$ICONSET")"
fi

cat > "$APP_DIR/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>BetterMac</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.bettermac.dock</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>BetterMac</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.0.7</string>
    <key>CFBundleVersion</key>
    <string>7</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSAppleEventsUsageDescription</key>
    <string>BetterMac uses Apple Events to open SSH sessions in Terminal and toggle macOS Menu Bar auto-hide.</string>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>BetterMac displays connected Bluetooth devices in the dock tray and quick settings.</string>
</dict>
</plist>
EOF

codesign --force --deep --sign - "$APP_DIR" >/dev/null 2>&1 || true
touch "$APP_DIR"

echo "Built $PWD/$APP_DIR successfully."

# Package drag-and-drop macOS installer DMG only when --dmg is explicitly passed
if [ "$MAKE_DMG" = true ]; then
    DMG_NAME="BetterMac-0.0.7-${ARCH}.dmg"
    STAGING_DIR=$(mktemp -d)
    cp -R "$APP_DIR" "$STAGING_DIR/"
    ln -s /Applications "$STAGING_DIR/Applications"
    if [ -f "uninstall.sh" ]; then
        cp "uninstall.sh" "$STAGING_DIR/Uninstall BetterMac.command"
        chmod +x "$STAGING_DIR/Uninstall BetterMac.command"
    fi

    rm -f "$DMG_NAME"
    hdiutil create \
        -volname "BetterMac" \
        -srcfolder "$STAGING_DIR" \
        -ov \
        -format UDZO \
        "$DMG_NAME" >/dev/null

    rm -rf "$STAGING_DIR"
    echo "Built $PWD/$DMG_NAME successfully."
fi
