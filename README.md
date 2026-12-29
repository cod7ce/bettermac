# bettermac

Native Apple Silicon (`arm64`, macOS 15+) floating Liquid Glass dock, Smart Notch / 3-Island Top Bar, and productivity utilities for macOS — no SIP disable required.

## Features
- **Floating Liquid Glass Dock** (Dark & Light Glass, Locked or Auto-Hide with `← + →` / bottom-edge reveal)
- **Smart Notch & 3-Island Top Bar** with Apple Menu (``), active app menus, live network speed, Focus Timer, Quick Scratchpad, and Copy/Cut Drop Shelf
- **Desktop Control (Spaces):** switch, add, delete, and rename desktops
- **Hover Mini Window Preview** (`ScreenCaptureKit` live thumbnails)
- **Background Tray Icons (`^`)** & **Quick Settings** (Wi-Fi, Bluetooth devices, Volume, Battery)
- **Multi-VPN SSL (`openfortivpn`)** with per-profile Keychain passwords & interactive email OTP
- **SSH & SFTP / FTP Client** with collapsible WindTerm-style groups, WindTerm/`~/.ssh/config` import, auto-login via `SSH_ASKPASS`, and native SFTP/FTP file browser
- **Prayer Times** (optional Top Bar toggle) & **Screenshot (`⌘⇧4`)** Desktop/Clipboard switcher

## Build & Run
```bash
swift test
./build.sh          # builds BetterMac.app
./build.sh --dmg    # builds BetterMac.app + BetterMac-0.1.0-arm64.dmg
```
