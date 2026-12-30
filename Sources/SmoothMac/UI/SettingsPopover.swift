import AppKit
import SmoothMacCore
import SwiftUI

struct SettingsWindowView: View {
    enum Category: String, CaseIterable, Identifiable {
        case appearance = "Appearance"
        case dock = "Dock"
        case topBar = "Top Bar"
        case plugins = "Plugins"
        case system = "System"
        case updates = "Updates"

        var id: String { rawValue }
        var icon: String {
            switch self {
            case .appearance: return "paintbrush.fill"
            case .dock: return "dock.rectangle"
            case .topBar: return "menubar.rectangle"
            case .plugins: return "puzzlepiece.extension.fill"
            case .system: return "gearshape.2.fill"
            case .updates: return "arrow.down.circle.fill"
            }
        }
    }

    @ObservedObject var store: SmoothStore
    let close: () -> Void
    @State private var selected: Category = .appearance

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 8) {
                Label("BetterMac Settings", systemImage: "gearshape.fill")
                    .font(.system(size: 14.5, weight: .bold))
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 24, height: 24)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Divider().opacity(0.22)

            HStack(spacing: 0) {
                // Left Category Sidebar
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Category.allCases) { cat in
                        Button {
                            selected = cat
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: cat.icon)
                                    .font(.system(size: 12, weight: .semibold))
                                    .frame(width: 18)
                                Text(cat.rawValue)
                                    .font(.system(size: 12.5, weight: selected == cat ? .semibold : .medium))
                                Spacer()
                                if cat == .system && store.hasMissingPermissions {
                                    Circle().fill(.orange).frame(width: 6, height: 6)
                                } else if cat == .updates && store.availableUpdate != nil {
                                    Circle().fill(.green).frame(width: 6, height: 6)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                selected == cat ? Color.accentColor.opacity(0.32) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()

                    Button {
                        store.restoreAndQuit()
                    } label: {
                        Label("Back to macOS Default", systemImage: "arrow.uturn.backward.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.orange)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("Restore native macOS Dock & Menu Bar and exit BetterMac")
                }
                .padding(10)
                .frame(width: 168)

                Divider().opacity(0.22)

                // Right Category Content
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        switch selected {
                        case .appearance:
                            appearanceSection
                        case .dock:
                            dockSection
                        case .topBar:
                            topBarSection
                        case .plugins:
                            PluginsSettingsSection(plugins: store.plugins, theme: store.theme)
                        case .system:
                            systemSection
                        case .updates:
                            updatesSection
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(width: 556, height: 436)
        .foregroundStyle(store.theme.primaryText)
        .preferredColorScheme(store.theme == .dark ? .dark : .light)
        .liquidGlass(theme: store.theme, cornerRadius: 22, emphasized: true)
        .padding(12)
        .environment(\.glassTintRGB, store.glassColor.resolvedRGB)
    }

    // MARK: - Appearance

    private var appearanceSection: some View {
        Group {
            sectionTitle("Glass Theme")
            HStack(spacing: 6) {
                ForEach(GlassTheme.allCases, id: \.self) { t in
                    Button {
                        if store.theme != t { store.toggleTheme() }
                    } label: {
                        Label(t.label, systemImage: t == .dark ? "moon.fill" : "sun.max.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                store.theme == t ? Color.accentColor.opacity(0.38) : store.theme.chipBackground,
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            sectionTitle("Glass Color Palette")
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(GlassTintPreset.selectablePresets, id: \.self) { preset in
                        let isSelected = store.glassColor.preset == preset
                        Button {
                            store.setGlassPreset(preset)
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(swatchColor(for: preset))
                                    .frame(width: 24, height: 24)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(Color.white.opacity(isSelected ? 0.95 : 0.28), lineWidth: isSelected ? 2.2 : 1)
                                    )
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundStyle(preset == .neutral && store.theme == .light ? .black : .white)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .help(preset.label)
                    }
                    Spacer(minLength: 0)
                }

                HStack(spacing: 8) {
                    Text("Custom Glass Tint")
                        .font(.system(size: 11.5, weight: .medium))
                    if store.glassColor.preset == .custom {
                        Text("Active")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.18), in: Capsule())
                    }
                    Spacer()
                    Button {
                        openNativeColorPanel()
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color(
                                    red: store.glassColor.customRGB.r,
                                    green: store.glassColor.customRGB.g,
                                    blue: store.glassColor.customRGB.b
                                ))
                                .frame(width: 14, height: 14)
                                .overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
                            Text("Pick Color...")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(store.theme.chipBackground, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
            .background(store.theme.chipBackground.opacity(0.65), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            sectionTitle("Top Bar Style")
            HStack(spacing: 6) {
                ForEach(TopBarStyle.allCases, id: \.self) { style in
                    Button(style.label) {
                        store.setTopBarStyle(style)
                    }
                    .font(.system(size: 11.5, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        store.topBarStyle == style ? Color.accentColor.opacity(0.38) : store.theme.chipBackground,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .buttonStyle(.plain)
                }
            }

            sectionTitle("Native macOS Integration")
            settingRow(
                icon: store.nativeBarsHidden ? "arrow.uturn.backward" : "eye.slash",
                title: store.nativeBarsHidden ? "Restore Native macOS Bars" : "Hide Native macOS Bars",
                badge: store.nativeBarsHidden ? "Hidden" : "Visible",
                active: store.nativeBarsHidden
            ) {
                store.setNativeBarsHidden(!store.nativeBarsHidden)
            }
        }
    }

    // MARK: - Dock

    private var dockSection: some View {
        Group {
            sectionTitle("Dock Behavior")
            settingRow(
                icon: store.dockMode == .pinned ? "pin.fill" : "eye.slash.fill",
                title: store.dockMode.label,
                badge: "← + →",
                active: store.dockMode == .autoHide
            ) {
                store.toggleDockMode()
            }

            sectionTitle("Dock Modules")
            widgetToggle("Clock & Calendar", icon: "calendar.badge.clock", keyPath: \.dockClock)
            widgetToggle("Desktop / Spaces", icon: "rectangle.3.group", keyPath: \.dockSpaces)
            widgetToggle("CPU, RAM & Temp Monitor", icon: "cpu", keyPath: \.dockMetrics)
            widgetToggle("Calculator", icon: "plus.forwardslash.minus", keyPath: \.dockCalculator)
            widgetToggle("Tray & Quick Settings", icon: "slider.horizontal.3", keyPath: \.dockTray)
        }
    }

    // MARK: - Top Bar

    private var topBarSection: some View {
        Group {
            sectionTitle("Top Bar Tools")
            widgetToggle("Network Speed", icon: "arrow.up.arrow.down", keyPath: \.topBarNetworkSpeed)
            widgetToggle("Prayer Times", icon: "moon.haze.fill", keyPath: \.topBarPrayer)
            widgetToggle("SSL VPN", icon: "lock.shield", keyPath: \.topBarVPN)
            widgetToggle("SSH & SFTP / FTP", icon: "terminal", keyPath: \.topBarRemote)
            widgetToggle("Screenshot (⌘⇧4)", icon: "camera.viewfinder", keyPath: \.topBarScreenshot)
            widgetToggle("Focus Timer", icon: "timer", keyPath: \.topBarTimer)
            widgetToggle("Quick Scratchpad", icon: "note.text", keyPath: \.topBarScratchpad)
            widgetToggle("Drop Shelf", icon: "tray.and.arrow.down.fill", keyPath: \.topBarDropShelf)
            widgetToggle("Notifications History", icon: "bell.fill", keyPath: \.topBarNotifications)

            sectionTitle("Screenshot (⌘⇧4) Save To")
            HStack(spacing: 6) {
                ForEach(ScreenshotTarget.allCases, id: \.self) { target in
                    Button {
                        store.setScreenshotTarget(target)
                    } label: {
                        Label(target.label, systemImage: target == .desktop ? "macwindow" : "doc.on.clipboard")
                            .font(.system(size: 11.5, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(
                                store.screenshotTarget == target ? Color.accentColor.opacity(0.38) : store.theme.chipBackground,
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            settingRow(
                icon: store.topBarLocked ? "lock.fill" : "lock.open",
                title: store.topBarLocked ? "Unlock Top Bar Hover" : "Lock Top Bar (No Hover Drop)",
                badge: store.topBarLocked ? "Locked" : "Off",
                active: store.topBarLocked
            ) {
                store.toggleTopBarLock()
            }

            if let hint = store.accessibilityHint {
                Text(hint)
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - System

    private var systemSection: some View {
        Group {
            sectionTitle("Startup")
            settingRow(
                icon: store.launchAtLogin ? "bolt.fill" : "bolt.slash",
                title: "Start at Login (Auto-Boot)",
                badge: store.launchAtLogin ? "ON" : "OFF",
                active: store.launchAtLogin,
                accent: .green
            ) {
                store.toggleLaunchAtLogin()
            }

            sectionTitle("macOS Permissions")
            Button {
                store.openPermissionsWindow()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: store.hasMissingPermissions ? "hand.raised.shield.fill" : "checkmark.shield.fill")
                        .foregroundStyle(store.hasMissingPermissions ? .orange : .green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.hasMissingPermissions ? "Permissions (Action Needed)" : "All Permissions Allowed")
                            .font(.system(size: 12, weight: .semibold))
                        Text("Review Accessibility, Screen Recording, and Automation")
                            .font(.system(size: 10.5))
                            .foregroundStyle(store.theme.secondaryText)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(store.theme.secondaryText)
                }
                .padding(10)
                .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)

            if !store.isAccessibilityGranted {
                Button {
                    store.requestAccessibilityPermission()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text("Accessibility not granted — shortcuts & menus need it")
                            .font(.system(size: 11, weight: .medium))
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(9)
                    .background(Color.orange.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Updates

    private var updatesSection: some View {
        Group {
            sectionTitle("Software Update")
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: store.availableUpdate != nil ? "arrow.down.circle.fill" : "checkmark.seal.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(store.availableUpdate != nil ? Color.green : store.theme.secondaryText)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("BetterMac v\(store.currentAppVersion)")
                            .font(.system(size: 13, weight: .semibold))
                        Text(store.updateStatus.isEmpty ? "Checks GitHub Releases daily" : store.updateStatus)
                            .font(.system(size: 11))
                            .foregroundStyle(store.availableUpdate != nil ? Color.green : store.theme.secondaryText)
                    }
                    Spacer()
                    if store.isCheckingUpdate || store.isInstallingUpdate {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Check Now") {
                            store.checkForUpdates(manual: true)
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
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
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isInstallingUpdate)
                }
            }
            .padding(12)
            .background(store.theme.chipBackground.opacity(0.65), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private func swatchColor(for preset: GlassTintPreset) -> Color {
        if let c = preset.rgb {
            return Color(red: c.r, green: c.g, blue: c.b)
        }
        return store.theme == .dark ? Color(red: 0.14, green: 0.18, blue: 0.28) : Color(white: 0.90)
    }

    private func openNativeColorPanel() {
        let c = store.glassColor.customRGB
        let initial = NSColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 1)
        ColorPanelBridge.shared.open(initial: initial) { [weak store] rgb in
            store?.setCustomGlassColor(rgb)
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(store.theme.secondaryText)
    }

    private func widgetToggle(_ title: String, icon: String, keyPath: WritableKeyPath<WidgetVisibility, Bool>) -> some View {
        HStack(spacing: 8) {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .medium))
            Spacer()
            Toggle("", isOn: Binding(
                get: { store.widgets[keyPath: keyPath] },
                set: { val in store.updateWidgets { $0[keyPath: keyPath] = val } }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(store.theme.chipBackground.opacity(0.65), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private func settingRow(
        icon: String,
        title: String,
        badge: String,
        active: Bool,
        accent: Color = .accentColor,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack {
                Label(title, systemImage: icon)
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Text(badge)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(active ? accent : store.theme.secondaryText)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                active ? accent.opacity(0.22) : store.theme.chipBackground,
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
        }
        .buttonStyle(.plain)
    }
}

@MainActor
private final class ColorPanelBridge: NSObject {
    static let shared = ColorPanelBridge()
    private var onChange: ((GlassRGB) -> Void)?

    func open(initial: NSColor, onChange: @escaping (GlassRGB) -> Void) {
        self.onChange = onChange
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        panel.isContinuous = true
        panel.level = .floating
        panel.color = initial
        panel.setTarget(self)
        panel.setAction(#selector(colorChanged(_:)))
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    @objc private func colorChanged(_ sender: NSColorPanel) {
        let ns = sender.color.usingColorSpace(.sRGB) ?? sender.color
        onChange?(GlassRGB(
            r: Double(ns.redComponent),
            g: Double(ns.greenComponent),
            b: Double(ns.blueComponent)
        ))
    }
}

private struct PluginsSettingsSection: View {
    @ObservedObject var plugins: PluginController
    let theme: GlassTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Text("Custom Plugins (~/Documents/BetterMac/plugins)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.secondaryText)
                Spacer()
            }

            HStack(spacing: 6) {
                Button {
                    plugins.openPluginsFolder()
                } label: {
                    Label("Open Folder", systemImage: "folder")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(theme.chipBackground, in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    plugins.createSamplePlugin()
                } label: {
                    Label("+ Sample", systemImage: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.accentColor.opacity(0.28), in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    plugins.reload()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .background(theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
                .help("Reload Plugins")
            }

            if plugins.plugins.isEmpty {
                VStack(spacing: 6) {
                    Text("No plugins installed yet.")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Click + Sample to try a hybrid HTML/JSON plugin, or connect BetterMac MCP (mcp/bettermac-mcp.py) to let your AI create plugins automatically.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.secondaryText)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(14)
                .background(theme.chipBackground.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                ForEach(plugins.plugins) { plugin in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Image(systemName: plugin.manifest.icon)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 22)
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 5) {
                                    Text(plugin.manifest.name)
                                        .font(.system(size: 12, weight: .semibold))
                                    Text(plugin.manifest.placement.label)
                                        .font(.system(size: 9.5, weight: .bold))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(theme.chipBackground, in: Capsule())
                                    if plugin.popoverURL != nil {
                                        Text("HTML")
                                            .font(.system(size: 9.5, weight: .bold))
                                            .foregroundStyle(.green)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Color.green.opacity(0.16), in: Capsule())
                                    }
                                }
                                if let cmd = plugin.manifest.command, !cmd.isEmpty {
                                    Text(cmd)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(theme.secondaryText)
                                        .lineLimit(1)
                                }
                            }
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { plugin.isEnabled },
                                set: { plugins.setEnabled($0, for: plugin.id) }
                            ))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)

                            Button {
                                plugins.deletePlugin(plugin.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.red.opacity(0.85))
                                    .frame(width: 22, height: 22)
                            }
                            .buttonStyle(.plain)
                            .help("Delete plugin")
                        }
                    }
                    .padding(10)
                    .background(theme.chipBackground.opacity(0.65), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
            }
        }
    }
}
