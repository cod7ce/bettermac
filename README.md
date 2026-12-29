<p align="center">
  <img src="logo_v2.png" alt="BetterMac Logo" width="96" />
</p>

<h1 align="center">BetterMac</h1>

<p align="center">
  <strong>Native Apple Silicon (macOS 15+) Floating Liquid Glass Dock, Smart Notch / 3-Island Top Bar, and Productivity Suite</strong><br/>
  Built with pure Swift 6, SwiftUI, and AppKit — lightweight, zero Electron bloat, and <strong>no SIP disable required</strong>.
</p>

<p align="center">
  <img src="docs/preview.jpg" alt="BetterMac Desktop Preview" width="100%" />
</p>

---

## Features

### Floating Liquid Glass Dock
- **Dark & Light Glass Themes:** Real-time vibrancy (`NSVisualEffectView`) with crisp specular rims and shadows.
- **Locked or Auto-Hide Mode:**
  - Reveal automatically when moving the cursor to the **bottom edge** of the screen.
  - Toggle anytime from any app with **`←` + `→`** pressed simultaneously.
- **Apps & App Launcher:**
  - Shows pinned + running macOS apps with live active/running indicators, click to focus or **restore minimized windows**, and right-click to Pin/Unpin/Quit.
  - Built-in **Show All Apps** search launcher anchored right above its button.
- **Hover Mini Window Preview:** Hover over any running app icon to preview its open windows (with live `ScreenCaptureKit` thumbnails), click a specific window to focus/unminimize it, or close it with `×`.
- **Clock & Mini Calendar:** Clean clock pill with a dedicated **Mini Calendar** popover (month navigation + Today jump).
- **Desktop Control (Spaces):**
  - Switch desktops (`‹` / `›` or click any desktop card), **add** or **delete** desktops, open Mission Control, and **rename** each desktop (persisted across sessions).
- **Apple Silicon Monitor:** Live **CPU %** and **RAM %** circular progress rings with quick access to Activity Monitor.
- **Calculator:** Built-in Liquid Glass calculator popover on the bottom dock with full keyboard typing (`0-9`, operators, `Enter`, `Backspace`, `Esc`, `⌘C`), expression preview, and 1-click Copy result.
- **Tray & Quick Settings:**
  - **Background Tray Icons (`^`):** Detects all running menu bar background apps (`kCGStatusWindowLevel`) so you can open or quit them even when the native macOS menu bar is hidden.
  - **Quick Settings:** Live Wi-Fi status, **connected Bluetooth devices** (with 1-click Connect/Disconnect), interactive Volume slider + mute, and Battery percentage/charging status.

### Smart Notch & 3-Island Top Bar
- **3 Switchable Styles** in BetterMac Settings:
  - **Smart Notch:** Compact pill seamlessly wrapping the MacBook camera notch; smoothly expands on hover to show active app menus and utilities without ever overlapping the camera.
  - **3-Island Glass:** Hyprland/SketchyBar-inspired 3 floating glass islands (Left: App Menus, Center: Dynamic Notch, Right: Network Speed + Utilities).
  - **Off:** Hide the custom top bar completely.
- **Apple Menu (``):** Quick access to *About This Mac, System Settings, App Store, Force Quit, Sleep, Restart, Shut Down, Lock Screen,* and *Log Out*.
- **Active App Menus:** Reads the frontmost app's real menu bar and opens anchored Liquid Glass submenus with keyboard shortcuts without triggering the native top bar.
- **Live Network Speed (`↓` / `↑`):** Real-time download/upload throughput via `getifaddrs`.
- **Drop Shelf:** Drag files onto the Top Bar to auto-open the shelf; toggle **Copy | Cut** per file and drag natively out to Finder or other apps.
- **Quick Scratchpad:** Persistent floating quick note synced to `UserDefaults`.
- **Focus Timer:** Built-in countdown presets (`5m`, `15m`, `25m`, `45m`) with live notch display.
- **Prayer Times (Optional):** Toggleable ON/OFF in Settings; live next-prayer countdown + 5-time schedule (Kemenag RI / Aladhan API) and city selector.
- **Screenshot (`⌘⇧4`) Switcher:** Choose **Desktop** or **Clipboard** target in Settings (syncs with macOS `com.apple.screencapture`) + 1-click Top Bar capture trigger.

### Developer Tools Built In
- **Multi-VPN SSL (`openfortivpn`):**
  - Save, edit, and delete multiple FortiGate SSL VPN profiles stored encrypted (**AES-256-GCM**) in `~/Documents/BetterMac/vpn_profiles.enc` so profiles survive reinstalls.
  - Supports **concurrent multi-VPN tunnels**, **SSO/SAML**, and **interactive Email OTP** right after clicking Connect.
- **SSH & SFTP / FTP Client:**
  - Unified **SSH / SFTP** config per server (plus pure **FTP**), organized into **collapsible WindTerm-style groups** (collapsed by default, auto-expanded on search), stored encrypted (**AES-256-GCM**) in `~/Documents/BetterMac/ssh_profiles.enc` so profiles survive reinstalls.
  - 1-click **Import** from **WindTerm** (`~/.wind/profiles/.../user.sessions`) and **`~/.ssh/config`**.
  - **SSH** opens directly in **Terminal.app** with auto-login (`SSH_ASKPASS_REQUIRE=force` + `StrictHostKeyChecking=accept-new`).
  - **SFTP / FTP** mini file browser using native `/usr/bin/sftp` & `curl` with Upload and `NSSavePanel` Download location picker.

### System Integration (No SIP Disable Required)
- **Hide / Restore Native macOS Bars:** 1-click auto-hide for macOS Dock (`autohide-delay`) and Menu Bar, plus safe **Restore Defaults** on Quit.
- **Lock Top Bar Hover:** Optional HID-level cursor guard to prevent the native menu bar from dropping on top-edge hover.
- **Start at Login (Auto-Boot):** Native `SMAppService.mainApp` registration toggle in Settings.
- **In-App Auto-Update:** Automatically checks GitHub Releases for newer versions (`arm64` & `x86_64`) and updates in-place with 1-click **Update & Relaunch**.

---

## Requirements
- **macOS 15.0+ (Sequoia)** on **Apple Silicon (`arm64`)**
- Swift 6 toolchain (`xcode-select --install`)
- Optional for SSL VPN: `brew install openfortivpn`

## Build, Test & Package

```bash
# Run unit tests
swift test

# Build BetterMac.app (arm64 release)
./build.sh

# Build BetterMac.app + BetterMac-0.0.6-arm64.dmg installer (add --intel for x86_64)
./build.sh --dmg

# Uninstall BetterMac & restore native macOS Dock/Menu Bar
./uninstall.sh
```

## Permissions Used
| Permission | Used For |
| --- | --- |
| **Accessibility** | Active app menus in Notch, Lock Top Bar, Desktop add/delete, unminimizing Dock windows |
| **Screen Recording** *(optional)* | Live thumbnails in Hover Mini Window Preview |
| **Bluetooth** *(optional)* | Showing connected Bluetooth device names in Tray & Quick Settings |
| **Automation** *(optional)* | Launching SSH in Terminal, Apple Menu power dialogs |

---

## Support

If you find BetterMac useful, consider supporting development (buat langganan AI 😂):

[![Support me on Trakteer](https://img.shields.io/badge/Trakteer-Support%20BetterMac-BE1E2D?style=for-the-badge&logo=buymeacoffee&logoColor=white)](https://trakteer.id/ginanjar_setiawan)

---

## License

Copyright © 2026 gibsmon

BetterMac is free software licensed under the **GNU General Public License v3.0 (GPL-3.0)**. See the [LICENSE](LICENSE) file for the full license text.
