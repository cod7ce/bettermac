#!/usr/bin/env bash
set -euo pipefail

AUTO_YES=false
if [ "${1:-}" = "--yes" ] || [ "${1:-}" = "-y" ]; then
    AUTO_YES=true
fi

echo "========================================"
echo "        BetterMac Uninstaller"
echo "========================================"
echo ""
echo "This will:"
echo "  1. Quit BetterMac"
echo "  2. Restore native macOS Dock & Menu Bar"
echo "  3. Remove BetterMac.app from /Applications"
echo "  4. Remove BetterMac preferences, caches, and saved Keychain passwords"
echo "  5. Reset BetterMac Accessibility & Screen Recording permissions"
echo ""

if [ "$AUTO_YES" = false ]; then
    read -r -p "Continue uninstalling BetterMac? [y/N] " reply
    case "$reply" in
        [yY]|[yY][eE][sS]) ;;
        *)
            echo "Cancelled."
            exit 0
            ;;
    esac
fi

echo ""
echo "-> Stopping BetterMac..."
pkill -x BetterMac 2>/dev/null || true
pkill -x SmoothMac 2>/dev/null || true
sleep 0.5

echo "-> Restoring native macOS Dock & Menu Bar..."
defaults delete com.apple.dock autohide-delay 2>/dev/null || true
defaults write com.apple.dock autohide -bool false 2>/dev/null || true
defaults write NSGlobalDomain _HIHideMenuBar -bool false 2>/dev/null || true
osascript -e 'tell application "System Events" to set autohide menu bar of dock preferences to false' 2>/dev/null || true
killall Dock 2>/dev/null || true

echo "-> Removing app bundles..."
for app_path in \
    "/Applications/BetterMac.app" \
    "$HOME/Applications/BetterMac.app" \
    "/Applications/SmoothMac.app" \
    "$HOME/Applications/SmoothMac.app"; do
    if [ -d "$app_path" ]; then
        if rm -rf "$app_path" 2>/dev/null; then
            echo "   Removed $app_path"
        else
            echo "   Needs admin permission to remove $app_path..."
            sudo rm -rf "$app_path"
            echo "   Removed $app_path"
        fi
    fi
done

echo "-> Removing preferences, caches, and temp files..."
defaults delete com.bettermac.dock 2>/dev/null || true
defaults delete com.smoothmac.dock 2>/dev/null || true
rm -f "$HOME/Library/Preferences/com.bettermac.dock.plist" \
      "$HOME/Library/Preferences/com.smoothmac.dock.plist"
rm -rf "$HOME/Library/Caches/com.bettermac.dock" \
       "$HOME/Library/Caches/com.smoothmac.dock" \
       "$HOME/Library/Application Support/BetterMac" \
       "$HOME/Library/Application Support/SmoothMac" \
       "${TMPDIR:-/tmp}/SmoothMacSSH" \
       "${TMPDIR:-/tmp}/SmoothMacVPN" \
       "${TMPDIR:-/tmp}/BetterMac"*

echo "-> Removing saved Keychain entries (VPN & SSH/FTP)..."
for svc in "com.smoothmac.dock.vpn" "com.smoothmac.dock.remote"; do
    while security delete-generic-password -s "$svc" >/dev/null 2>&1; do :; done
done

echo "-> Resetting macOS permissions..."
tccutil reset Accessibility com.bettermac.dock >/dev/null 2>&1 || true
tccutil reset ScreenCapture com.bettermac.dock >/dev/null 2>&1 || true

echo ""
echo "BetterMac has been completely uninstalled."
echo "Note: Encrypted SSH & VPN backups in ~/Documents/BetterMac/ were preserved."
