import AppKit
import SmoothMacCore
import SwiftUI

struct SmoothPopoverOverlayView: View {
    enum QuickSettingsPage { case main, wifi, bluetooth }

    @ObservedObject var store: SmoothStore
    @State private var searchQuery: String = ""
    @State private var calendarMonthOffset: Int = 0
    @State private var renamingSpaceID: Int? = nil
    @State private var renameDraft: String = ""
    @State var quickSettingsPage: QuickSettingsPage = .main
    @State var wifiPasswordTarget: String? = nil
    @State var wifiPasswordDraft: String = ""
    @State var calc = CalculatorEngine()
    @State var calcCopied: Bool = false
    @State var calcKeyMonitor: Any? = nil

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
        .environment(\.glassTintRGB, store.glassColor.resolvedRGB)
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

    var volumeSymbol: String {
        if store.metrics.isMuted || store.metrics.volumePercent == 0 {
            return "speaker.slash.fill"
        } else if store.metrics.volumePercent < 40 {
            return "speaker.wave.1.fill"
        } else if store.metrics.volumePercent < 75 {
            return "speaker.wave.2.fill"
        }
        return "speaker.wave.3.fill"
    }

    var batterySymbol: String {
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
            case .spaces:
                spacesPopover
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
            case .plugin:
                if let id = store.activePluginID, let plugin = store.plugins.plugin(for: id) {
                    PluginPopoverView(plugin: plugin, store: store) { store.closePopover() }
                }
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
        case .plugin:
            if let id = store.activePluginID, let w = store.plugins.plugin(for: id)?.manifest.popoverWidth {
                return CGFloat(min(max(w + 36, 260), 420))
            }
            return 340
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
            HStack(spacing: 8) {
                tempTile(title: "CPU Temp", celsius: store.metrics.cpuTempCelsius)
                tempTile(title: "GPU Temp", celsius: store.metrics.gpuTempCelsius)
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

    private func tempTile(title: String, celsius: Double?) -> some View {
        let color: Color = {
            guard let c = celsius else { return store.theme.secondaryText }
            if c >= 82 { return .red }
            if c >= 65 { return .orange }
            return Color(red: 0.42, green: 0.86, blue: 0.68)
        }()
        return HStack(spacing: 6) {
            Image(systemName: "thermometer.medium")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(store.theme.secondaryText)
                Text(celsius.map { "\(Int(round($0)))°C" } ?? "—")
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(color)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity)
        .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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

}

// MARK: - Subcomponents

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

