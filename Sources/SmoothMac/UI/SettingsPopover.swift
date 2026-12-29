import SmoothMacCore
import SwiftUI

extension SmoothPopoverOverlayView {
    var settingsPopover: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("BetterMac Settings", systemImage: "gearshape.fill")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Button {
                    store.closePopover()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 24, height: 24)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
            }

            Divider().opacity(0.25)

            // Top Bar Style Switcher
            VStack(alignment: .leading, spacing: 6) {
                Text("Top Bar Style")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(store.theme.secondaryText)
                HStack(spacing: 6) {
                    ForEach(TopBarStyle.allCases, id: \.self) { style in
                        Button(style.label) {
                            store.setTopBarStyle(style)
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            store.topBarStyle == style ? Color.accentColor.opacity(0.4) : store.theme.chipBackground,
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 8) {
                Button {
                    store.toggleTheme()
                } label: {
                    Label(store.theme.label, systemImage: store.theme == .dark ? "moon.fill" : "sun.max.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    store.setNativeBarsHidden(!store.nativeBarsHidden)
                } label: {
                    Label(
                        store.nativeBarsHidden ? "Restore macOS" : "Hide Native Bars",
                        systemImage: store.nativeBarsHidden ? "arrow.uturn.backward" : "eye.slash"
                    )
                    .font(.system(size: 12, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        store.nativeBarsHidden ? Color.accentColor.opacity(0.35) : store.theme.chipBackground,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
            }

            Button {
                store.toggleDockMode()
            } label: {
                HStack {
                    Label(
                        store.dockMode.label,
                        systemImage: store.dockMode == .pinned ? "pin.fill" : "eye.slash.fill"
                    )
                    .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Text("← + →")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(store.theme.secondaryText)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    store.dockMode == .autoHide ? Color.accentColor.opacity(0.35) : store.theme.chipBackground,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
            }
            .buttonStyle(.plain)

            // Screenshot Target (Cmd+Shift+4)
            VStack(alignment: .leading, spacing: 6) {
                Text("Screenshot (⌘⇧4) Save To")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(store.theme.secondaryText)
                HStack(spacing: 6) {
                    ForEach(ScreenshotTarget.allCases, id: \.self) { target in
                        Button {
                            store.setScreenshotTarget(target)
                        } label: {
                            Label(target.label, systemImage: target == .desktop ? "macwindow" : "doc.on.clipboard")
                                .font(.system(size: 11, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(
                                    store.screenshotTarget == target ? Color.accentColor.opacity(0.4) : store.theme.chipBackground,
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Button {
                store.toggleShowPrayerTimes()
            } label: {
                HStack {
                    Label(
                        "Prayer Times (Top Bar)",
                        systemImage: store.showPrayerTimes ? "moon.haze.fill" : "moon.haze"
                    )
                    .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Text(store.showPrayerTimes ? "ON" : "OFF")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(store.showPrayerTimes ? Color(red: 0.42, green: 0.86, blue: 0.68) : store.theme.secondaryText)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    store.showPrayerTimes ? Color(red: 0.20, green: 0.65, blue: 0.48).opacity(0.20) : store.theme.chipBackground,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
            }
            .buttonStyle(.plain)

            Button {
                store.toggleLaunchAtLogin()
            } label: {
                HStack {
                    Label(
                        "Start at Login (Auto-Boot)",
                        systemImage: store.launchAtLogin ? "bolt.fill" : "bolt.slash"
                    )
                    .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Text(store.launchAtLogin ? "ON" : "OFF")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(store.launchAtLogin ? Color.green : store.theme.secondaryText)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    store.launchAtLogin ? Color.green.opacity(0.20) : store.theme.chipBackground,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
            }
            .buttonStyle(.plain)

            Button {
                store.toggleTopBarLock()
            } label: {
                Label(
                    store.topBarLocked ? "Unlock Top Bar Hover" : "Lock Top Bar (No Hover Drop)",
                    systemImage: store.topBarLocked ? "lock.fill" : "lock.open"
                )
                .font(.system(size: 12, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(
                    store.topBarLocked ? Color.accentColor.opacity(0.35) : store.theme.chipBackground,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
            }
            .buttonStyle(.plain)

            // Software Update (GitHub Releases Auto-Updater)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: store.availableUpdate != nil ? "arrow.down.circle.fill" : "checkmark.seal.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(store.availableUpdate != nil ? Color.green : store.theme.secondaryText)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("BetterMac v\(store.currentAppVersion)")
                            .font(.system(size: 11.5, weight: .semibold))
                        if !store.updateStatus.isEmpty {
                            Text(store.updateStatus)
                                .font(.system(size: 10.5))
                                .foregroundStyle(store.availableUpdate != nil ? Color.green : store.theme.secondaryText)
                                .lineLimit(2)
                        }
                    }
                    Spacer()
                    if store.isCheckingUpdate || store.isInstallingUpdate {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Check") {
                            store.checkForUpdates(manual: true)
                        }
                        .font(.system(size: 10.5, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(store.theme.chipBackground, in: Capsule())
                        .buttonStyle(.plain)
                    }
                }

                if let update = store.availableUpdate {
                    Button {
                        store.installAvailableUpdate()
                    } label: {
                        Label(
                            store.isInstallingUpdate ? "Updating..." : "Update to v\(update.version) & Relaunch",
                            systemImage: "arrow.triangle.2.circlepath"
                        )
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isInstallingUpdate)
                }
            }
            .padding(10)
            .background(store.theme.chipBackground.opacity(0.65), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            if !store.isAccessibilityGranted {
                Button {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                        NSWorkspace.shared.open(url)
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text("Accessibility not granted — shortcuts & menus need it")
                            .font(.system(size: 11, weight: .medium))
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(Color.orange.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            if let hint = store.accessibilityHint {
                Text(hint)
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                store.openPermissionsWindow()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: store.hasMissingPermissions ? "hand.raised.shield.fill" : "checkmark.shield.fill")
                        .foregroundStyle(store.hasMissingPermissions ? .orange : .green)
                    Text(store.hasMissingPermissions ? "Permissions (Action Needed)" : "Permissions")
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(store.theme.secondaryText)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                store.restoreAndQuit()
            } label: {
                Label("Quit BetterMac (Restore Defaults)", systemImage: "power")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.red.opacity(0.9))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

}
