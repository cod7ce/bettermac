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

    // 2. Jadwal Sholat Pill (right next to Clock)
    private var prayerPill: some View {
        Button {
            if store.prayerSchedule == nil {
                store.fetchPrayerTimes()
            }
            store.togglePopover(.prayer, anchorX: anchors[.prayer])
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "moon.haze.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(red: 0.42, green: 0.86, blue: 0.68))
                if let next = store.nextPrayerInfo {
                    Text(next.entry.name)
                        .font(.system(size: 12, weight: .semibold))
                    Text(next.entry.time)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(store.theme.secondaryText)
                } else {
                    Text("Prayer")
                        .font(.system(size: 12, weight: .semibold))
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 46)
            .fixedSize(horizontal: true, vertical: false)
            .background(anchorTracker(for: .prayer))
            .liquidGlass(theme: store.theme, cornerRadius: 23)
        }
        .buttonStyle(.plain)
        .help("Prayer Times (\(store.prayerCity))")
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

struct SmoothPopoverOverlayView: View {
    enum QuickSettingsPage { case main, wifi, bluetooth }

    @ObservedObject var store: SmoothStore
    @State private var searchQuery: String = ""
    @State private var calendarMonthOffset: Int = 0
    @State private var renamingSpaceID: Int? = nil
    @State private var renameDraft: String = ""
    @State private var quickSettingsPage: QuickSettingsPage = .main
    @State private var wifiPasswordTarget: String? = nil
    @State private var wifiPasswordDraft: String = ""
    @State private var calc = CalculatorEngine()
    @State private var calcCopied: Bool = false
    @State private var calcKeyMonitor: Any? = nil

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            if let popover = store.activePopover {
                popoverContent(for: popover)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .bottom)))
            }
        }
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .animation(.spring(response: 0.22, dampingFraction: 0.86), value: store.activePopover)
        .onChange(of: store.activePopover) { _, newValue in
            if newValue == .launcher {
                searchQuery = ""
            }
            if newValue != .spaces && renamingSpaceID != nil {
                renamingSpaceID = nil
                renameDraft = ""
            }
            if newValue != .quickSettings {
                quickSettingsPage = .main
                wifiPasswordTarget = nil
                wifiPasswordDraft = ""
                store.stopBluetoothScan()
            }
        }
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

    // MARK: - Glass Popovers

    @ViewBuilder
    private func popoverContent(for popover: ActivePopover) -> some View {
        Group {
            switch popover {
            case .clock:
                clockPopover
            case .settings:
                settingsPopover
            case .spaces:
                spacesPopover
            case .prayer:
                prayerPopover
            case .media:
                mediaPopover
            case .launcher:
                launcherPopover
            case .metrics:
                metricsPopover
            case .trayApps:
                trayAppsPopover
            case .quickSettings:
                quickSettingsPopover
            case .windowPreview:
                windowPreviewPopover
            case .calculator:
                calculatorPopover
            }
        }
        .foregroundStyle(store.theme.primaryText)
        .preferredColorScheme(store.theme == .dark ? .dark : .light)
        .padding(popover == .windowPreview ? 12 : 18)
        .frame(width: popoverWidth(for: popover))
        .liquidGlass(theme: store.theme, cornerRadius: popover == .windowPreview ? 20 : 24, emphasized: true)
    }

    private func popoverWidth(for popover: ActivePopover) -> CGFloat {
        switch popover {
        case .launcher, .trayApps:
            return 380
        case .windowPreview:
            let count = max(1, min(store.hoveredWindows.count, 4))
            return CGFloat(count) * 196 + 32
        case .calculator:
            return 270
        default:
            return 320
        }
    }

    private var windowPreviewPopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(store.hoveredAppName)
                    .font(.system(size: 12.5, weight: .semibold))
                Text("(\(store.hoveredWindows.count))")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(store.theme.secondaryText)
                Spacer()
                if !store.hasScreenCapturePermission {
                    Button("Live Thumbnails") {
                        store.requestScreenCapturePermission()
                    }
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .buttonStyle(.plain)
                    .help("Grant Screen Recording to show live window thumbnails")
                }
            }
            .padding(.horizontal, 4)

            HStack(spacing: 10) {
                ForEach(store.hoveredWindows.prefix(4)) { win in
                    MiniWindowCard(window: win, theme: store.theme) {
                        store.focusWindow(win)
                    } onClose: {
                        store.closeWindow(win)
                    }
                }
            }
        }
        .onHover { hovering in
            store.previewCardHoverChanged(hovering)
        }
    }

    private var clockPopover: some View {
        let displayMonth = Calendar.current.date(byAdding: .month, value: calendarMonthOffset, to: Date()) ?? Date()
        let cells = MiniCalendarHelper.daysGrid(for: displayMonth)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.timeString)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text(store.dateString)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(store.theme.secondaryText)
                }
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

            // Mini Calendar Card
            VStack(spacing: 8) {
                HStack {
                    Text(MiniCalendarHelper.monthTitle(for: displayMonth))
                        .font(.system(size: 13, weight: .semibold))
                    Spacer()
                    if calendarMonthOffset != 0 {
                        Button("Today") {
                            calendarMonthOffset = 0
                        }
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .buttonStyle(.plain)
                    }
                    HStack(spacing: 4) {
                        Button {
                            calendarMonthOffset -= 1
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 10.5, weight: .bold))
                                .frame(width: 22, height: 22)
                                .background(store.theme.chipBackground, in: Circle())
                        }
                        .buttonStyle(.plain)

                        Button {
                            calendarMonthOffset += 1
                        } label: {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10.5, weight: .bold))
                                .frame(width: 22, height: 22)
                                .background(store.theme.chipBackground, in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 4) {
                    ForEach(MiniCalendarHelper.weekdaySymbols, id: \.self) { day in
                        Text(day)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(store.theme.secondaryText)
                            .frame(maxWidth: .infinity)
                    }

                    ForEach(cells) { cell in
                        if let day = cell.day {
                            Text("\(day)")
                                .font(.system(size: 11.5, weight: cell.isToday ? .bold : .medium, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(cell.isToday ? .white : store.theme.primaryText)
                                .frame(width: 26, height: 24)
                                .background(
                                    cell.isToday ? Color.accentColor : Color.clear,
                                    in: Circle()
                                )
                        } else {
                            Color.clear.frame(width: 26, height: 24)
                        }
                    }
                }
            }
            .padding(12)
            .background(store.theme.chipBackground.opacity(0.75), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private var settingsPopover: some View {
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

    private var spacesPopover: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Desktop Control", systemImage: "rectangle.3.group")
                    .font(.system(size: 13.5, weight: .semibold))
                Spacer()
                Button {
                    store.addDesktopSpace()
                } label: {
                    Label("Add", systemImage: "plus")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.accentColor.opacity(0.28), in: Capsule())
                }
                .buttonStyle(.plain)
                .help("Add new Desktop")

                Button {
                    store.closePopover()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 22, height: 22)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 6) {
                ForEach(store.desktopSpaces) { space in
                    if renamingSpaceID == space.id {
                        HStack(spacing: 6) {
                            TextField(space.label, text: $renameDraft)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(store.theme.primaryText)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(
                                    store.theme == .dark ? Color.black.opacity(0.32) : Color.white.opacity(0.75),
                                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                )
                                .onSubmit {
                                    store.setDesktopName(renameDraft, for: space.id)
                                    renamingSpaceID = nil
                                    store.setPopoverKeyboardFocus(false)
                                }

                            Button {
                                store.setDesktopName(renameDraft, for: space.id)
                                renamingSpaceID = nil
                                store.setPopoverKeyboardFocus(false)
                            } label: {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 22, height: 22)
                                    .background(Color.accentColor, in: Circle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                renamingSpaceID = nil
                                store.setPopoverKeyboardFocus(false)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(store.theme.secondaryText)
                                    .frame(width: 22, height: 22)
                                    .background(store.theme.chipBackground, in: Circle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    } else {
                        HStack(spacing: 8) {
                            Button {
                                store.switchToDesktop(index: space.index)
                            } label: {
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(space.isCurrent ? Color.accentColor : store.theme.secondaryText.opacity(0.35))
                                        .frame(width: 7, height: 7)
                                    Text(store.desktopName(for: space))
                                        .font(.system(size: 12.5, weight: space.isCurrent ? .bold : .medium))
                                        .lineLimit(1)
                                    Spacer()
                                    if space.isCurrent {
                                        Text("Active")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                renamingSpaceID = space.id
                                renameDraft = store.desktopCustomNames[String(space.id)] ?? ""
                                store.setPopoverKeyboardFocus(true)
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(store.theme.secondaryText)
                                    .frame(width: 22, height: 22)
                                    .background(store.theme.chipBackground, in: Circle())
                            }
                            .buttonStyle(.plain)
                            .help("Rename \(store.desktopName(for: space))")

                            if store.desktopSpaces.count > 1 {
                                Button {
                                    store.deleteDesktopSpace(atIndex: space.index)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.red.opacity(0.85))
                                        .frame(width: 22, height: 22)
                                        .background(Color.red.opacity(0.14), in: Circle())
                                }
                                .buttonStyle(.plain)
                                .help("Delete \(store.desktopName(for: space))")
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            space.isCurrent ? store.theme.chipBackground : store.theme.chipBackground.opacity(0.45),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .overlay {
                            if space.isCurrent {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(Color.accentColor.opacity(0.55), lineWidth: 1)
                            }
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                Button {
                    store.switchDesktopPrevious()
                } label: {
                    Label("Prev", systemImage: "chevron.left")
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    store.switchDesktopNext()
                } label: {
                    HStack(spacing: 4) {
                        Text("Next")
                        Image(systemName: "chevron.right")
                    }
                    .font(.system(size: 11.5, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    store.openMissionControl()
                } label: {
                    Label("Arrange", systemImage: "macwindow.on.rectangle")
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("Open Mission Control to arrange desktops")
            }
        }
    }

    private var prayerPopover: some View {
        let cities = ["Jakarta", "Bandung", "Surabaya", "Yogyakarta", "Semarang", "Medan", "Bekasi", "Tangerang"]
        let nextInfo = store.nextPrayerInfo

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Prayer Times · \(store.prayerCity)", systemImage: "moon.haze.fill")
                        .font(.system(size: 13.5, weight: .semibold))
                    if let hijri = store.prayerSchedule?.hijriDate, !hijri.isEmpty {
                        Text(hijri)
                            .font(.system(size: 11))
                            .foregroundStyle(store.theme.secondaryText)
                    }
                }
                Spacer()
                Button {
                    store.fetchPrayerTimes()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 24, height: 24)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
                .help("Refresh")
            }

            if let next = nextInfo {
                HStack {
                    Text("Next: \(next.entry.name)")
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Text("in \(PrayerHelper.formatRemaining(next.remainingMinutes))")
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(red: 0.42, green: 0.86, blue: 0.68))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color(red: 0.20, green: 0.65, blue: 0.48).opacity(0.22), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            }

            if let entries = store.prayerSchedule?.entries {
                VStack(spacing: 5) {
                    ForEach(entries) { entry in
                        let isNext = (nextInfo?.entry.id == entry.id)
                        HStack {
                            Circle()
                                .fill(isNext ? Color(red: 0.42, green: 0.86, blue: 0.68) : store.theme.secondaryText.opacity(0.3))
                                .frame(width: 6, height: 6)
                            Text(entry.name)
                                .font(.system(size: 12.5, weight: isNext ? .bold : .medium))
                            Spacer()
                            Text(entry.time)
                                .font(.system(size: 12.5, weight: isNext ? .bold : .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(isNext ? Color(red: 0.42, green: 0.86, blue: 0.68) : store.theme.primaryText)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            isNext ? store.theme.chipBackground : store.theme.chipBackground.opacity(0.45),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                    }
                }
            } else if store.prayerLoading {
                HStack {
                    Spacer()
                    ProgressView().controlSize(.small)
                    Text("Loading schedule...")
                        .font(.system(size: 12))
                        .foregroundStyle(store.theme.secondaryText)
                    Spacer()
                }
                .padding(.vertical, 16)
            } else {
                Text("Failed to load schedule. Click refresh.")
                    .font(.system(size: 12))
                    .foregroundStyle(store.theme.secondaryText)
            }

            Divider().opacity(0.25)

            VStack(alignment: .leading, spacing: 6) {
                Text("Select City (Kemenag RI)")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(store.theme.secondaryText)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 4), spacing: 5) {
                    ForEach(cities, id: \.self) { city in
                        Button(city) {
                            store.setPrayerCity(city)
                        }
                        .font(.system(size: 10.5, weight: store.prayerCity == city ? .bold : .medium))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            store.prayerCity == city ? Color.accentColor.opacity(0.4) : store.theme.chipBackground,
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var mediaPopover: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.media.title)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    Text(store.media.artist)
                        .font(.system(size: 12))
                        .foregroundStyle(store.theme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                if !store.media.source.isEmpty {
                    Text(store.media.source)
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(store.theme.chipBackground, in: Capsule())
                }
            }

            HStack(spacing: 16) {
                Spacer()
                Button { store.mediaPrevious() } label: {
                    Image(systemName: "backward.fill").font(.system(size: 16))
                }.buttonStyle(.plain)

                Button { store.mediaPlayPause() } label: {
                    Image(systemName: store.media.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 32))
                }.buttonStyle(.plain)

                Button { store.mediaNext() } label: {
                    Image(systemName: "forward.fill").font(.system(size: 16))
                }.buttonStyle(.plain)
                Spacer()
            }

            Divider().opacity(0.25)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Quick Focus Timer")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(store.theme.secondaryText)
                    Spacer()
                    if store.timerRemaining > 0 {
                        Text(TimeFormatter.countdown(store.timerRemaining))
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.orange)
                    }
                }
                HStack(spacing: 6) {
                    ForEach([5, 15, 25], id: \.self) { mins in
                        Button("\(mins)m") {
                            store.startCountdown(minutes: mins)
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(store.theme.chipBackground, in: Capsule())
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    if store.timerRemaining > 0 {
                        Button("Reset") {
                            store.resetCountdown()
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.orange)
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var launcherPopover: some View {
        let matches = AppFilter.search(store.installedApps, query: searchQuery, limit: 12)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(store.theme.secondaryText)
                TextField("Search apps on Mac...", text: $searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .onSubmit {
                        if let first = matches.first {
                            store.launchApp(atPath: first.bundlePath)
                        }
                    }
                if !searchQuery.isEmpty {
                    Button { searchQuery = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(store.theme.secondaryText)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 10) {
                ForEach(matches) { app in
                    Button {
                        store.launchApp(atPath: app.bundlePath)
                    } label: {
                        VStack(spacing: 5) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: app.bundlePath))
                                .resizable()
                                .interpolation(.high)
                                .frame(width: 34, height: 34)
                            Text(app.name)
                                .font(.system(size: 11, weight: .medium))
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(store.theme.chipBackground.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var metricsPopover: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Apple Silicon Monitor")
                .font(.system(size: 15, weight: .semibold))
            VStack(spacing: 10) {
                metricRow(title: "CPU Usage", percent: store.metrics.cpuPercent, tint: Color(red: 0.42, green: 0.78, blue: 1.0))
                metricRow(title: "Memory Pressure", percent: store.metrics.memoryPercent, tint: Color(red: 0.74, green: 0.56, blue: 1.0))
            }
            Button {
                store.launchApp(atPath: "/System/Applications/Utilities/Activity Monitor.app")
            } label: {
                Label("Open Activity Monitor", systemImage: "waveform.path.ecg")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private func metricRow(title: String, percent: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(store.theme.secondaryText)
                Spacer()
                Text("\(Int(round(percent)))%")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(store.theme.chipBackground)
                    Capsule().fill(tint).frame(width: max(6, geo.size.width * CGFloat(percent / 100.0)))
                }
            }
            .frame(height: 7)
        }
    }

    private var trayAppsPopover: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Background Tray Icons (\(store.trayApps.count))")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Button {
                    store.refreshTrayApps()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 24, height: 24)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
                .help("Refresh")
            }

            if store.trayApps.isEmpty {
                Text("No background tray apps detected.")
                    .font(.system(size: 12))
                    .foregroundStyle(store.theme.secondaryText)
                    .padding(.vertical, 8)
            } else {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(store.trayApps) { item in
                            Button {
                                store.openTrayApp(item)
                            } label: {
                                VStack(spacing: 6) {
                                    Image(nsImage: item.icon)
                                        .resizable()
                                        .interpolation(.high)
                                        .frame(width: 30, height: 30)
                                    Text(item.name)
                                        .font(.system(size: 11, weight: .medium))
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .padding(.horizontal, 6)
                                .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .help("\(item.name) — click to open, right-click to Quit")
                            .contextMenu {
                                Button("Open \(item.name)") { store.openTrayApp(item) }
                                Button("Quit \(item.name)") { store.quitTrayApp(item) }
                            }
                        }
                    }
                }
                .frame(maxHeight: 240)
            }
        }
    }

    private var quickSettingsPopover: some View {
        Group {
            switch quickSettingsPage {
            case .main:
                quickSettingsMainView
            case .wifi:
                quickSettingsWiFiView
            case .bluetooth:
                quickSettingsBluetoothView
            }
        }
    }

    private var quickSettingsMainView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Quick Settings")
                .font(.system(size: 15, weight: .semibold))

            HStack(spacing: 10) {
                Button {
                    store.toggleMute()
                } label: {
                    Image(systemName: volumeSymbol)
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)

                Slider(
                    value: Binding(
                        get: { Double(store.metrics.volumePercent) },
                        set: { store.setVolume(Int($0)) }
                    ),
                    in: 0...100
                )

                Text("\(store.metrics.volumePercent)%")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .frame(width: 34, alignment: .trailing)
            }

            HStack(spacing: 8) {
                Button {
                    store.scanWiFiNetworks()
                    quickSettingsPage = .wifi
                } label: {
                    statusTile(
                        icon: store.metrics.wifiConnected ? "wifi" : "wifi.slash",
                        title: "Wi-Fi",
                        subtitle: store.metrics.wifiSSID,
                        active: store.metrics.wifiConnected,
                        showChevron: true
                    )
                }
                .buttonStyle(.plain)

                Button {
                    store.scanBluetoothDevices()
                    quickSettingsPage = .bluetooth
                } label: {
                    statusTile(
                        icon: "wave.3.right",
                        title: "Bluetooth",
                        subtitle: store.metrics.bluetoothSummary,
                        active: !store.metrics.connectedBluetoothDevices.isEmpty,
                        showChevron: true
                    )
                }
                .buttonStyle(.plain)
            }

            statusTile(
                icon: batterySymbol,
                title: "Battery",
                subtitle: store.metrics.isCharging ? "\(store.metrics.batteryPercent)% · Charging" : "\(store.metrics.batteryPercent)%",
                active: store.metrics.isCharging
            )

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
                    Label(store.nativeBarsHidden ? "Show macOS Bars" : "Hide macOS Bars", systemImage: store.nativeBarsHidden ? "eye" : "eye.slash")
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
        }
    }

    private var quickSettingsWiFiView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button {
                    wifiPasswordTarget = nil
                    wifiPasswordDraft = ""
                    store.setPopoverKeyboardFocus(false)
                    quickSettingsPage = .main
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 24, height: 24)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)

                Label("Wi-Fi", systemImage: store.wifiPoweredOn ? "wifi" : "wifi.slash")
                    .font(.system(size: 14, weight: .semibold))

                Spacer()

                Button {
                    store.scanWiFiNetworks()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 24, height: 24)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
                .help("Refresh Wi-Fi list")

                Button {
                    store.toggleWiFiPower()
                } label: {
                    Text(store.wifiPoweredOn ? "ON" : "OFF")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundStyle(store.wifiPoweredOn ? .white : store.theme.secondaryText)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(store.wifiPoweredOn ? Color.accentColor : store.theme.chipBackground, in: Capsule())
                }
                .buttonStyle(.plain)
            }

            if !store.wifiStatusMessage.isEmpty {
                Text(store.wifiStatusMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(store.theme.secondaryText)
                    .lineLimit(2)
            }

            if let pwdSSID = wifiPasswordTarget {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Password for \(pwdSSID)")
                        .font(.system(size: 11, weight: .semibold))
                    HStack(spacing: 6) {
                        SecureField("Wi-Fi password", text: $wifiPasswordDraft)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(
                                store.theme == .dark ? Color.black.opacity(0.32) : Color.white.opacity(0.75),
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )
                            .onSubmit {
                                store.connectWiFi(ssid: pwdSSID, password: wifiPasswordDraft)
                                wifiPasswordTarget = nil
                                wifiPasswordDraft = ""
                                store.setPopoverKeyboardFocus(false)
                            }
                        Button("Join") {
                            store.connectWiFi(ssid: pwdSSID, password: wifiPasswordDraft)
                            wifiPasswordTarget = nil
                            wifiPasswordDraft = ""
                            store.setPopoverKeyboardFocus(false)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
                .padding(8)
                .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if !store.wifiPoweredOn {
                Text("Wi-Fi is turned off.")
                    .font(.system(size: 12))
                    .foregroundStyle(store.theme.secondaryText)
                    .padding(.vertical, 10)
            } else if store.wifiScanning && store.wifiNetworks.isEmpty {
                HStack {
                    Spacer()
                    ProgressView().controlSize(.small)
                    Text("Scanning networks...")
                        .font(.system(size: 11.5))
                        .foregroundStyle(store.theme.secondaryText)
                    Spacer()
                }
                .padding(.vertical, 14)
            } else if store.wifiNetworks.isEmpty {
                Text("No Wi-Fi networks found.")
                    .font(.system(size: 12))
                    .foregroundStyle(store.theme.secondaryText)
                    .padding(.vertical, 10)
            } else {
                ScrollView {
                    VStack(spacing: 5) {
                        ForEach(store.wifiNetworks) { net in
                            HStack(spacing: 8) {
                                Button {
                                    if net.isKnown || !net.isSecured {
                                        store.connectWiFi(ssid: net.ssid)
                                    } else {
                                        wifiPasswordTarget = net.ssid
                                        wifiPasswordDraft = ""
                                        store.setPopoverKeyboardFocus(true)
                                    }
                                } label: {
                                    HStack(spacing: 7) {
                                        Image(systemName: "wifi")
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(net.isConnected ? Color.accentColor : store.theme.secondaryText)
                                        Text(net.ssid)
                                            .font(.system(size: 12, weight: net.isConnected ? .semibold : .regular))
                                            .lineLimit(1)
                                        if net.isSecured {
                                            Image(systemName: "lock.fill")
                                                .font(.system(size: 8.5))
                                                .foregroundStyle(store.theme.secondaryText.opacity(0.8))
                                        }
                                        Spacer()
                                        Text(net.isConnected ? "Connected" : (net.isKnown ? "Connect" : "Join"))
                                            .font(.system(size: 10.5, weight: .medium))
                                            .foregroundStyle(net.isConnected ? Color.accentColor : store.theme.secondaryText)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if !net.isConnected {
                                    Button {
                                        wifiPasswordTarget = net.ssid
                                        wifiPasswordDraft = ""
                                        store.setPopoverKeyboardFocus(true)
                                    } label: {
                                        Image(systemName: "key.fill")
                                            .font(.system(size: 9.5))
                                            .foregroundStyle(store.theme.secondaryText)
                                            .frame(width: 20, height: 20)
                                            .background(store.theme.chipBackground, in: Circle())
                                    }
                                    .buttonStyle(.plain)
                                    .help("Connect with password")
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                net.isConnected ? store.theme.chipBackground : store.theme.chipBackground.opacity(0.55),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                        }
                    }
                }
                .frame(maxHeight: 220)
            }

            Button {
                store.openWiFiSettings()
            } label: {
                Text("Wi-Fi Settings...")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(store.theme.chipBackground.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private var quickSettingsBluetoothView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button {
                    store.stopBluetoothScan()
                    quickSettingsPage = .main
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 24, height: 24)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)

                Label("Bluetooth", systemImage: "wave.3.right")
                    .font(.system(size: 14, weight: .semibold))

                Spacer()

                if store.bluetoothScanning {
                    ProgressView().controlSize(.small)
                }

                Button {
                    store.scanBluetoothDevices()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 24, height: 24)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
                .help("Scan nearby Bluetooth devices")
            }

            if !store.bluetoothStatusMessage.isEmpty {
                Text(store.bluetoothStatusMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(store.theme.secondaryText)
                    .lineLimit(2)
            }

            if !store.metrics.bluetoothOn {
                Text("Bluetooth is off.")
                    .font(.system(size: 12))
                    .foregroundStyle(store.theme.secondaryText)
                    .padding(.vertical, 12)
            } else if store.nearbyBluetoothDevices.isEmpty {
                HStack {
                    Spacer()
                    if store.bluetoothScanning {
                        Text("Scanning nearby devices...")
                            .font(.system(size: 11.5))
                            .foregroundStyle(store.theme.secondaryText)
                    } else {
                        Text("No nearby Bluetooth devices found.")
                            .font(.system(size: 12))
                            .foregroundStyle(store.theme.secondaryText)
                    }
                    Spacer()
                }
                .padding(.vertical, 14)
            } else {
                ScrollView {
                    VStack(spacing: 5) {
                        ForEach(store.nearbyBluetoothDevices) { dev in
                            Button {
                                store.toggleBluetoothDevice(dev)
                            } label: {
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(dev.isConnected ? Color(red: 0.35, green: 0.72, blue: 1.0) : store.theme.secondaryText.opacity(0.35))
                                        .frame(width: 7, height: 7)
                                    Text(dev.name)
                                        .font(.system(size: 12, weight: dev.isConnected ? .semibold : .regular))
                                        .lineLimit(1)
                                    Spacer()
                                    Text(dev.isConnected ? "Connected" : (dev.isPaired ? "Connect" : "Pair"))
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundStyle(dev.isConnected ? Color(red: 0.35, green: 0.72, blue: 1.0) : store.theme.secondaryText)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 220)
            }

            Button {
                store.openBluetoothSettings()
            } label: {
                Text("Bluetooth Settings...")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(store.theme.chipBackground.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private func statusTile(icon: String, title: String, subtitle: String, active: Bool, showChevron: Bool = false) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(active ? Color.accentColor : store.theme.primaryText)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 11.5, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(store.theme.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if showChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(store.theme.secondaryText)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var calculatorPopover: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 7), count: 4)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label("Calculator", systemImage: "plus.forwardslash.minus")
                    .font(.system(size: 13.5, weight: .semibold))
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(calc.display, forType: .string)
                    calcCopied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                        calcCopied = false
                    }
                } label: {
                    Image(systemName: calcCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(calcCopied ? Color.green : store.theme.secondaryText)
                        .frame(width: 24, height: 24)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
                .help("Copy result")

                Button {
                    store.closePopover()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .bold))
                        .frame(width: 24, height: 24)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .trailing, spacing: 2) {
                Text(calc.expression.isEmpty ? " " : calc.expression)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(store.theme.secondaryText)
                    .lineLimit(1)
                Text(calc.display)
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                store.theme == .dark ? Color.black.opacity(0.28) : Color.white.opacity(0.65),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )

            LazyVGrid(columns: columns, spacing: 7) {
                calcKey(calc.isAllClear ? "AC" : "C", style: .utility) { calc.clear() }
                calcKey("±", style: .utility) { calc.toggleSign() }
                calcKey("%", style: .utility) { calc.percent() }
                calcKey("÷", style: .op(calc.pendingOp == .divide)) { calc.selectOperator(.divide) }

                calcKey("7") { calc.inputDigit("7") }
                calcKey("8") { calc.inputDigit("8") }
                calcKey("9") { calc.inputDigit("9") }
                calcKey("×", style: .op(calc.pendingOp == .multiply)) { calc.selectOperator(.multiply) }

                calcKey("4") { calc.inputDigit("4") }
                calcKey("5") { calc.inputDigit("5") }
                calcKey("6") { calc.inputDigit("6") }
                calcKey("−", style: .op(calc.pendingOp == .subtract)) { calc.selectOperator(.subtract) }

                calcKey("1") { calc.inputDigit("1") }
                calcKey("2") { calc.inputDigit("2") }
                calcKey("3") { calc.inputDigit("3") }
                calcKey("+", style: .op(calc.pendingOp == .add)) { calc.selectOperator(.add) }

                calcKey("⌫", style: .utility) { calc.backspace() }
                calcKey("0") { calc.inputDigit("0") }
                calcKey(".") { calc.inputDecimal() }
                calcKey("=", style: .equals) { calc.evaluate() }
            }
        }
        .onAppear {
            installCalculatorKeyMonitor()
        }
        .onDisappear {
            removeCalculatorKeyMonitor()
        }
    }

    private func installCalculatorKeyMonitor() {
        removeCalculatorKeyMonitor()
        calcKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard store.activePopover == .calculator else { return event }
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            // Cmd+C copies the current calculator result
            if mods == .command, event.charactersIgnoringModifiers?.lowercased() == "c" {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(calc.display, forType: .string)
                calcCopied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    calcCopied = false
                }
                return nil
            }
            // Escape: clear if non-empty, or close popover if already AC
            if event.keyCode == 53 {
                if calc.isAllClear {
                    store.closePopover()
                } else {
                    calc.clearAll()
                }
                return nil
            }
            // Backspace (keyCode 51) or Forward Delete (117)
            if event.keyCode == 51 || event.keyCode == 117 {
                calc.backspace()
                return nil
            }
            // Return (36) or Numpad Enter (76)
            if event.keyCode == 36 || event.keyCode == 76 {
                calc.evaluate()
                return nil
            }
            if let chars = event.characters, !chars.isEmpty, calc.handleKey(chars) {
                return nil
            }
            return event
        }
    }

    private func removeCalculatorKeyMonitor() {
        if let monitor = calcKeyMonitor {
            NSEvent.removeMonitor(monitor)
            calcKeyMonitor = nil
        }
    }

    private enum CalcKeyStyle {
        case digit
        case utility
        case op(Bool)
        case equals
    }

    private func calcKey(_ title: String, style: CalcKeyStyle = .digit, action: @escaping () -> Void) -> some View {
        let bg: Color
        let fg: Color
        switch style {
        case .digit:
            bg = store.theme.chipBackground
            fg = store.theme.primaryText
        case .utility:
            bg = store.theme.chipBackground.opacity(store.theme == .dark ? 1.35 : 0.9)
            fg = store.theme.secondaryText
        case .op(let active):
            bg = active ? Color.white.opacity(0.9) : Color.orange.opacity(0.85)
            fg = active ? Color.orange : Color.white
        case .equals:
            bg = Color.accentColor
            fg = Color.white
        }

        return Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(fg)
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .background(bg, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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

private struct MiniWindowCard: View {
    let window: AppWindowPreview
    let theme: GlassTheme
    let onSelect: () -> Void
    let onClose: () -> Void

    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(nsImage: window.appIcon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 14, height: 14)
                Text(window.title)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 2)
                if window.axWindow != nil {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(theme.secondaryText)
                            .frame(width: 16, height: 16)
                            .background(theme.chipBackground, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .opacity(isHovered ? 1 : 0.45)
                }
            }

            Button(action: onSelect) {
                ZStack {
                    if let thumb = window.thumbnail {
                        Image(nsImage: thumb)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 172, height: 102)
                            .clipped()
                    } else {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(theme.chipBackground)
                            .frame(width: 172, height: 102)
                            .overlay {
                                VStack(spacing: 6) {
                                    Image(nsImage: window.appIcon)
                                        .resizable()
                                        .interpolation(.high)
                                        .frame(width: 34, height: 34)
                                    Text(window.title)
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundStyle(theme.secondaryText)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.center)
                                        .padding(.horizontal, 10)
                                }
                            }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            isHovered ? Color.accentColor : Color.white.opacity(0.16),
                            lineWidth: isHovered ? 1.5 : 0.75
                        )
                }
            }
            .buttonStyle(.plain)
        }
        .padding(7)
        .frame(width: 186)
        .background(
            isHovered ? theme.chipBackground : theme.chipBackground.opacity(0.55),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .onHover { isHovered = $0 }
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
