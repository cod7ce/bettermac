import AppKit
import SmoothMacCore
import SwiftUI

private struct DockAnchorKey: PreferenceKey {
    static let defaultValue: [ActivePopover: CGFloat] = [:]
    static func reduce(value: inout [ActivePopover: CGFloat], nextValue: () -> [ActivePopover: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct AppIconAnchorKey: PreferenceKey {
    static let defaultValue: [String: CGFloat] = [:]
    static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

struct SmoothDockBarView: View {
    @ObservedObject var store: SmoothStore
    @State private var anchors: [ActivePopover: CGFloat] = [:]
    @State private var appAnchors: [String: CGFloat] = [:]

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            if store.isDockVisible {
                dockBar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.bottom, 12)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .coordinateSpace(name: "dockSpace")
        .onPreferenceChange(DockAnchorKey.self) { map in
            Task { @MainActor in
                anchors = map
            }
        }
        .onPreferenceChange(AppIconAnchorKey.self) { map in
            Task { @MainActor in
                appAnchors = map
            }
        }
        .animation(.spring(response: 0.26, dampingFraction: 0.86), value: store.isDockVisible)
    }

    private func anchorTracker(for popover: ActivePopover) -> some View {
        GeometryReader { geo in
            Color.clear.preference(
                key: DockAnchorKey.self,
                value: [popover: geo.frame(in: .named("dockSpace")).midX]
            )
        }
    }

    // MARK: - Modular Floating Glass Dock Bar

    private var dockBar: some View {
        HStack(spacing: 8) {
            clockPill
            spacesPill
            appsPill
            metricsPill
            calculatorPill
            trayPill
        }
        .foregroundStyle(store.theme.primaryText)
    }

    // 1. Clock & Settings Pill (Calendar + Gear icon side by side)
    private var clockPill: some View {
        HStack(spacing: 6) {
            Button {
                store.togglePopover(.clock, anchorX: anchors[.clock])
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: store.theme == .dark ? "moon.stars.fill" : "sun.max.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(store.theme == .dark ? Color(red: 0.65, green: 0.84, blue: 1.0) : .orange)
                    Text(store.timeString)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Rectangle()
                        .fill(store.theme.secondaryText.opacity(0.35))
                        .frame(width: 1, height: 14)
                    Text(store.dateString)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(store.theme.secondaryText)
                }
                .padding(.horizontal, 6)
                .frame(height: 46)
                .background(anchorTracker(for: .clock))
            }
            .buttonStyle(.plain)
            .help("Calendar & Clock")

            Rectangle()
                .fill(store.theme.secondaryText.opacity(0.28))
                .frame(width: 1, height: 18)

            Button {
                store.togglePopover(.settings, anchorX: anchors[.settings])
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(store.activePopover == .settings ? Color.accentColor : store.theme.secondaryText)
                        .frame(width: 30, height: 30)
                        .background(
                            store.activePopover == .settings ? store.theme.chipBackground : Color.clear,
                            in: Circle()
                        )
                    if store.availableUpdate != nil {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 7, height: 7)
                            .offset(x: -3, y: 3)
                    }
                }
                .background(anchorTracker(for: .settings))
            }
            .buttonStyle(.plain)
            .help(store.availableUpdate.map { "BetterMac Settings (v\($0.version) available)" } ?? "BetterMac Settings")
        }
        .padding(.horizontal, 8)
        .frame(height: 46)
        .fixedSize(horizontal: true, vertical: false)
        .liquidGlass(theme: store.theme, cornerRadius: 23)
    }

    // 2. Desktop / Spaces Control Pill
    private var spacesPill: some View {
        HStack(spacing: 2) {
            Button {
                store.switchDesktopPrevious()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(store.theme.secondaryText)
                    .frame(width: 24, height: 30)
            }
            .buttonStyle(.plain)
            .help("Previous Desktop (Ctrl + ←)")

            Button {
                store.refreshDesktopSpaces()
                store.togglePopover(.spaces, anchorX: anchors[.spaces])
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "rectangle.3.group")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(store.activePopover == .spaces ? Color.accentColor : store.theme.primaryText)
                    if let customName = store.currentDesktopName {
                        Text(customName)
                            .font(.system(size: 11.5, weight: .semibold))
                            .lineLimit(1)
                            .frame(maxWidth: 84, alignment: .leading)
                    }
                    Text("\(store.currentDesktopIndex)/\(store.desktopSpaces.count)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(store.currentDesktopName != nil ? store.theme.secondaryText : store.theme.primaryText)
                }
                .padding(.horizontal, 6)
                .frame(height: 30)
                .background(
                    store.activePopover == .spaces ? store.theme.chipBackground : Color.clear,
                    in: Capsule()
                )
                .background(anchorTracker(for: .spaces))
            }
            .buttonStyle(.plain)
            .help("Desktop Control")

            Button {
                store.switchDesktopNext()
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(store.theme.secondaryText)
                    .frame(width: 24, height: 30)
            }
            .buttonStyle(.plain)
            .help("Next Desktop (Ctrl + →)")
        }
        .padding(.horizontal, 6)
        .frame(height: 46)
        .fixedSize(horizontal: true, vertical: false)
        .liquidGlass(theme: store.theme, cornerRadius: 23)
    }

    // 3. Apps Pill (Launcher + Pinned & Running Mac Apps)
    private var appsPill: some View {
        HStack(spacing: 4) {
            Button {
                store.togglePopover(.launcher, anchorX: anchors[.launcher])
            } label: {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(store.activePopover == .launcher ? Color.accentColor : store.theme.primaryText)
                    .frame(width: 34, height: 34)
                    .background(
                        store.activePopover == .launcher ? store.theme.chipBackground : Color.clear,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .background(anchorTracker(for: .launcher))
            }
            .buttonStyle(.plain)
            .help("Show All Apps")

            Rectangle()
                .fill(store.theme.secondaryText.opacity(0.28))
                .frame(width: 1, height: 20)
                .padding(.horizontal, 2)

            ForEach(store.dockApps) { app in
                DockAppButton(
                    app: app,
                    theme: store.theme,
                    onTap: { store.activateOrLaunch(app) },
                    onHoverChanged: { hovering in
                        if hovering {
                            store.dockIconHoverEntered(app: app, anchorX: appAnchors[app.id])
                        } else {
                            store.dockIconHoverExited()
                        }
                    },
                    onTogglePin: { store.togglePin(app) },
                    onQuit: { store.quitApp(app) }
                )
                .background {
                    GeometryReader { geo in
                        Color.clear.preference(
                            key: AppIconAnchorKey.self,
                            value: [app.id: geo.frame(in: .named("dockSpace")).midX]
                        )
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 46)
        .liquidGlass(theme: store.theme, cornerRadius: 23)
    }

    // 4. M4 System Rings Pill (CPU & RAM, styled like Smooth's circular usage rings)
    private var metricsPill: some View {
        Button {
            store.togglePopover(.metrics, anchorX: anchors[.metrics])
        } label: {
            HStack(spacing: 10) {
                MetricRingLabel(
                    label: "CPU",
                    percent: store.metrics.cpuPercent,
                    color: Color(red: 0.42, green: 0.78, blue: 1.0),
                    theme: store.theme
                )
                MetricRingLabel(
                    label: "RAM",
                    percent: store.metrics.memoryPercent,
                    color: Color(red: 0.74, green: 0.56, blue: 1.0),
                    theme: store.theme
                )
            }
            .padding(.horizontal, 13)
            .frame(height: 46)
            .fixedSize(horizontal: true, vertical: false)
            .background(anchorTracker(for: .metrics))
            .liquidGlass(theme: store.theme, cornerRadius: 23)
        }
        .buttonStyle(.plain)
    }

    // 4.5 Calculator Pill
    private var calculatorPill: some View {
        Button {
            store.togglePopover(.calculator, anchorX: anchors[.calculator])
        } label: {
            Image(systemName: "plus.forwardslash.minus")
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(store.activePopover == .calculator ? Color.accentColor : store.theme.primaryText)
                .frame(width: 46, height: 46)
                .background(anchorTracker(for: .calculator))
                .liquidGlass(theme: store.theme, cornerRadius: 23)
        }
        .buttonStyle(.plain)
        .help("Calculator")
    }

    // 5. Tray & Quick Settings Pill (with Background Tray Chevron ^)
    private var trayPill: some View {
        HStack(spacing: 6) {
            Button {
                store.refreshTrayApps()
                store.togglePopover(.trayApps, anchorX: anchors[.trayApps])
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: store.activePopover == .trayApps ? "chevron.down" : "chevron.up")
                        .font(.system(size: 11, weight: .bold))
                    if !store.trayApps.isEmpty {
                        Text("\(store.trayApps.count)")
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(store.theme.secondaryText)
                    }
                }
                .padding(.horizontal, 7)
                .frame(height: 30)
                .background(
                    store.activePopover == .trayApps ? store.theme.chipBackground : Color.clear,
                    in: Capsule()
                )
                .background(anchorTracker(for: .trayApps))
            }
            .buttonStyle(.plain)
            .help("Background Tray Icons (\(store.trayApps.count))")

            Rectangle()
                .fill(store.theme.secondaryText.opacity(0.28))
                .frame(width: 1, height: 18)

            Button {
                store.togglePopover(.quickSettings, anchorX: anchors[.quickSettings])
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: store.metrics.wifiConnected ? "wifi" : "wifi.slash")
                        .font(.system(size: 13, weight: .semibold))
                    HStack(spacing: 3) {
                        Image(systemName: "wave.3.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(
                                !store.metrics.connectedBluetoothDevices.isEmpty
                                    ? Color(red: 0.35, green: 0.72, blue: 1.0)
                                    : (store.metrics.bluetoothOn ? store.theme.primaryText : store.theme.secondaryText.opacity(0.5))
                            )
                        if let firstBT = store.metrics.connectedBluetoothDevices.first {
                            Text(firstBT.name)
                                .font(.system(size: 11, weight: .medium))
                                .lineLimit(1)
                                .frame(maxWidth: 78, alignment: .leading)
                        }
                    }
                    .help("Bluetooth: \(store.metrics.bluetoothSummary)")
                    Image(systemName: volumeSymbol)
                        .font(.system(size: 13, weight: .semibold))
                    HStack(spacing: 4) {
                        Image(systemName: batterySymbol)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(store.metrics.isCharging ? Color.green : store.theme.primaryText)
                        Text("\(store.metrics.batteryPercent)%")
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    }
                }
                .padding(.horizontal, 6)
                .frame(height: 46)
                .background(anchorTracker(for: .quickSettings))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
        .frame(height: 46)
        .fixedSize(horizontal: true, vertical: false)
        .liquidGlass(theme: store.theme, cornerRadius: 23)
    }

    private var volumeSymbol: String {
        if store.metrics.isMuted || store.metrics.volumePercent == 0 {
            return "speaker.slash.fill"
        } else if store.metrics.volumePercent < 40 {
            return "speaker.wave.1.fill"
        } else if store.metrics.volumePercent < 75 {
            return "speaker.wave.2.fill"
        }
        return "speaker.wave.3.fill"
    }

    private var batterySymbol: String {
        if store.metrics.isCharging { return "battery.100.bolt" }
        switch store.metrics.batteryPercent {
        case 0..<15: return "battery.0"
        case 15..<40: return "battery.25"
        case 40..<65: return "battery.50"
        case 65..<90: return "battery.75"
        default: return "battery.100"
        }
    }
}


// MARK: - Subcomponents

private struct DockAppButton: View {
    let app: DockAppItem
    let theme: GlassTheme
    let onTap: () -> Void
    let onHoverChanged: (Bool) -> Void
    let onTogglePin: () -> Void
    let onQuit: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 2) {
                Image(nsImage: app.icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 28, height: 28)
                    .scaleEffect(isHovered ? 1.18 : 1.0)
                    .animation(.spring(response: 0.22, dampingFraction: 0.7), value: isHovered)

                Circle()
                    .fill(app.isActive ? Color.accentColor : (app.isRunning ? theme.primaryText.opacity(0.75) : Color.clear))
                    .frame(width: app.isActive ? 5 : 4, height: 4)
            }
            .frame(width: 36, height: 38)
            .background(
                app.isActive ? theme.chipBackground : Color.clear,
                in: RoundedRectangle(cornerRadius: 11, style: .continuous)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
            onHoverChanged(hovering)
        }
        .help(app.name)
        .contextMenu {
            Button(app.isPinned ? "Unpin from BetterMac" : "Pin to BetterMac", action: onTogglePin)
            if app.isRunning {
                Button("Quit \(app.name)", action: onQuit)
            }
        }
    }
}

private struct MetricRingLabel: View {
    let label: String
    let percent: Double
    let color: Color
    let theme: GlassTheme

    var body: some View {
        HStack(spacing: 5) {
            ZStack {
                Circle()
                    .stroke(theme.primaryText.opacity(0.18), lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: CGFloat(min(max(percent / 100.0, 0), 1)))
                    .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 17, height: 17)

            Text(label)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(theme.secondaryText)
            Text("\(Int(round(percent)))%")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
    }
}
