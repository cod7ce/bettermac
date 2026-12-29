import AppKit
import SmoothMacCore
import SwiftUI
import UniformTypeIdentifiers

private struct NotchButtonFrameKey: PreferenceKey {
    static let defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

struct NotchMenuView: View {
    @ObservedObject var store: SmoothStore
    @State private var buttonFrames: [Int: CGRect] = [:]
    @State private var isHoveringNotch: Bool = false
    @State private var isDropTargeted: Bool = false
    @State private var isTopBarDropTargeted: Bool = false

    private let dropdownWidth: CGFloat = 270

    private var isSmartExpanded: Bool {
        isHoveringNotch || store.activeNotchMenuID != nil || store.activeNotchUtility != nil
    }

    var body: some View {
        GeometryReader { container in
            ZStack(alignment: .topLeading) {
                Group {
                    switch store.topBarStyle {
                    case .smartNotch:
                        smartNotchBar
                    case .threeIslands:
                        threeIslandBar
                    case .off:
                        EmptyView()
                    }
                }
                .frame(width: container.size.width, alignment: .top)
                .onDrop(of: [.fileURL, .plainText], isTargeted: $isTopBarDropTargeted) { providers in
                    handleDrop(providers: providers)
                }
                .onChange(of: isTopBarDropTargeted) { _, targeted in
                    if targeted {
                        store.openDropShelfForDrag()
                    }
                }

                // Anchored App Submenu Dropdown
                if let activeID = store.activeNotchMenuID, !store.activeSubMenuItems.isEmpty {
                    let anchorX = buttonFrames[activeID]?.minX ?? ((container.size.width - dropdownWidth) / 2)
                    let clampedX = min(max(12, anchorX), max(12, container.size.width - dropdownWidth - 12))

                    subMenuDropdown
                        .offset(x: clampedX, y: store.notchHeight + 6)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                }

                // Utility Dropdown (Apple Menu, Focus Timer, Scratchpad, Drop Shelf, Prayer Times, VPN, SSH/FTP)
                if let utility = store.activeNotchUtility {
                    let uWidth: CGFloat = {
                        switch utility {
                        case .appleMenu: return 230
                        case .remote: return 350
                        case .scratchpad, .prayer, .vpn: return 320
                        default: return 300
                        }
                    }()
                    let xPos: CGFloat = {
                        if utility == .appleMenu {
                            if store.topBarStyle == .threeIslands {
                                return 14
                            }
                            return (container.size.width / 2) - (store.notchWidth / 2) - uWidth - 10
                        }
                        if store.topBarStyle == .threeIslands && utility != .media {
                            return container.size.width - uWidth - 14
                        }
                        return (container.size.width - uWidth) / 2
                    }()

                    utilityDropdown(for: utility)
                        .frame(width: uWidth)
                        .offset(x: max(12, xPos), y: store.notchHeight + 6)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                }
            }
            .coordinateSpace(name: "notchSpace")
            .onPreferenceChange(NotchButtonFrameKey.self) { frames in
                Task { @MainActor in
                    buttonFrames = frames
                }
            }
            .animation(.spring(response: 0.24, dampingFraction: 0.84), value: isSmartExpanded)
            .animation(.spring(response: 0.20, dampingFraction: 0.86), value: store.activeNotchMenuID)
            .animation(.spring(response: 0.20, dampingFraction: 0.86), value: store.activeNotchUtility)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: - Mode 1: Smart Auto-Collapse Notch + Dynamic Island

    private var smartNotchBar: some View {
        HStack(spacing: 0) {
            // Left Wing (right-aligned flush to LEFT of camera)
            HStack(spacing: 0) {
                HStack(spacing: 4) {
                    appleLogoButton
                    if isSmartExpanded {
                        leftUtilityStrip
                        Divider()
                            .frame(height: 14)
                            .opacity(0.3)
                            .padding(.horizontal, 2)
                        ForEach(store.leftMenuItems) { item in
                            trackedMenuButton(item)
                        }
                    } else {
                        smartCompactLeft
                    }
                }
                .padding(.leading, 12)
                .padding(.trailing, 8)
                .frame(height: store.notchHeight)
                .background(barBackground)
                .clipShape(UnevenRoundedRectangle(
                    topLeadingRadius: 0,
                    bottomLeadingRadius: 16,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: 0,
                    style: .continuous
                ))
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(Color.white.opacity(store.theme == .dark ? 0.14 : 0.45))
                        .frame(height: 0.75)
                        .padding(.leading, 14)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)

            // Center Camera Notch Bridge (also accepts file drops directly onto camera!)
            Rectangle()
                .fill(Color.black)
                .frame(width: store.notchWidth + 12, height: store.notchHeight)
                .onDrop(of: [.fileURL, .plainText], isTargeted: $isDropTargeted) { providers in
                    handleDrop(providers: providers)
                }

            // Right Wing (left-aligned flush to RIGHT of camera)
            HStack(spacing: 0) {
                HStack(spacing: 4) {
                    if isSmartExpanded {
                        ForEach(store.rightMenuItems) { item in
                            trackedMenuButton(item)
                        }
                        Divider()
                            .frame(height: 14)
                            .opacity(0.3)
                            .padding(.horizontal, 2)
                        rightUtilityStrip
                    } else {
                        smartCompactRight
                    }
                }
                .padding(.leading, 8)
                .padding(.trailing, 12)
                .frame(height: store.notchHeight)
                .background(barBackground)
                .clipShape(UnevenRoundedRectangle(
                    topLeadingRadius: 0,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 16,
                    topTrailingRadius: 0,
                    style: .continuous
                ))
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(Color.white.opacity(store.theme == .dark ? 0.14 : 0.45))
                        .frame(height: 0.75)
                        .padding(.trailing, 14)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onHover { hovering in
            isHoveringNotch = hovering
        }
        .shadow(color: Color.black.opacity(0.30), radius: 10, x: 0, y: 4)
    }

    @ViewBuilder
    private var smartCompactLeft: some View {
        if store.timerRemaining > 0 {
            Button {
                store.toggleNotchUtility(.media)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "timer")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.orange)
                    Text(TimeFormatter.countdown(store.timerRemaining))
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(store.theme.primaryText)
                }
                .padding(.horizontal, 4)
            }
            .buttonStyle(.plain)
        } else {
            HStack(spacing: 6) {
                if let icon = store.activeAppIcon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 15, height: 15)
                }
                Text(store.activeAppName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(store.theme.primaryText)
                    .lineLimit(1)
            }
            .padding(.horizontal, 4)
        }
    }

    @ViewBuilder
    private var smartCompactRight: some View {
        if store.timerRemaining > 0 {
            Button {
                store.toggleCountdown()
            } label: {
                Image(systemName: store.timerRunning ? "pause.fill" : "play.fill")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.orange)
                    .frame(width: 22, height: 22)
                    .background(store.theme.chipBackground, in: Circle())
            }
            .buttonStyle(.plain)
        }

        Text("↓ \(SpeedFormatter.format(bytesPerSecond: store.networkDownSpeed))")
            .font(.system(size: 10.5, weight: .medium, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(store.theme.secondaryText)
            .padding(.horizontal, 4)

        if store.showPrayerTimes {
            prayerTopButton
        }
    }

    private var prayerTopButton: some View {
        Button {
            if store.prayerSchedule == nil {
                store.fetchPrayerTimes()
            }
            store.toggleNotchUtility(.prayer)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "moon.haze.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color(red: 0.42, green: 0.86, blue: 0.68))
                if let next = store.nextPrayerInfo {
                    Text(next.entry.name)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(store.theme.primaryText)
                    Text(next.entry.time)
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(store.theme.secondaryText)
                } else {
                    Text("Prayer")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(store.theme.primaryText)
                }
            }
            .padding(.horizontal, 7)
            .frame(height: 24)
            .fixedSize(horizontal: true, vertical: false)
            .background(
                store.activeNotchUtility == .prayer ? store.theme.chipBackground : Color.clear,
                in: Capsule()
            )
        }
        .buttonStyle(.plain)
        .help("Prayer Times (\(store.prayerCity))")
    }

    // MARK: - Mode 2: 3-Island Floating Glass Top Bar (Hyprland / SketchyBar style)

    private var threeIslandBar: some View {
        HStack(spacing: 0) {
            // Left Island: Apple Menu + Active App Menus
            HStack(spacing: 2) {
                appleLogoButton
                ForEach(store.leftMenuItems + store.rightMenuItems) { item in
                    trackedMenuButton(item)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .liquidGlass(theme: store.theme, cornerRadius: 15, emphasized: true)
            .padding(.leading, 12)
            .padding(.top, 4)
            .frame(maxWidth: .infinity, alignment: .leading)

            // Center Island: Hardware Camera Notch Dynamic Island
            HStack(spacing: 0) {
                HStack {
                    smartCompactLeft
                }
                .padding(.leading, 12)
                .padding(.trailing, 8)
                .frame(height: store.notchHeight)
                .background(barBackground)
                .clipShape(UnevenRoundedRectangle(
                    topLeadingRadius: 0,
                    bottomLeadingRadius: 16,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: 0,
                    style: .continuous
                ))

                Rectangle()
                    .fill(Color.black)
                    .frame(width: store.notchWidth + 8, height: store.notchHeight)
                    .onDrop(of: [.fileURL, .plainText], isTargeted: $isDropTargeted) { providers in
                        handleDrop(providers: providers)
                    }

                HStack {
                    Button {
                        store.toggleNotchUtility(.media)
                    } label: {
                        Image(systemName: "timer")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(store.timerRemaining > 0 ? .orange : store.theme.primaryText)
                            .frame(width: 24, height: 24)
                            .background(store.theme.chipBackground, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Focus Timer")
                }
                .padding(.leading, 8)
                .padding(.trailing, 12)
                .frame(height: store.notchHeight)
                .background(barBackground)
                .clipShape(UnevenRoundedRectangle(
                    topLeadingRadius: 0,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 16,
                    topTrailingRadius: 0,
                    style: .continuous
                ))
            }

            // Right Island: Network Speed + Scratchpad + Drop Shelf + Media/Timer
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Text("↓ \(SpeedFormatter.format(bytesPerSecond: store.networkDownSpeed))")
                    Text("↑ \(SpeedFormatter.format(bytesPerSecond: store.networkUpSpeed))")
                }
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(store.theme.secondaryText)

                Divider().frame(height: 14).opacity(0.3)

                utilityIconStrip
            }
            .padding(.horizontal, 12)
            .frame(height: 30)
            .liquidGlass(theme: store.theme, cornerRadius: 15, emphasized: true)
            .padding(.trailing, 12)
            .padding(.top, 4)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var appleLogoButton: some View {
        Button {
            store.toggleNotchUtility(.appleMenu)
        } label: {
            Image(systemName: "apple.logo")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(store.activeNotchUtility == .appleMenu ? Color.accentColor : store.theme.primaryText)
                .frame(width: 26, height: 24)
                .background(
                    store.activeNotchUtility == .appleMenu ? store.theme.chipBackground : Color.clear,
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
        }
        .buttonStyle(.plain)
        .help("Mac Menu (About, Sleep, Restart, Shut Down)")
    }

    // MARK: - Shared Utility Strip (Split evenly left & right)

    private var leftUtilityStrip: some View {
        HStack(spacing: 4) {
            if store.showPrayerTimes {
                prayerTopButton
            }
            VPNButton(vpn: store.vpn, selected: store.activeNotchUtility == .vpn, theme: store.theme) {
                store.toggleNotchUtility(.vpn)
            }
            utilityButton(icon: "terminal", utility: .remote, badge: nil, help: "SSH & FTP Client")
        }
    }

    private var rightUtilityStrip: some View {
        HStack(spacing: 4) {
            Button {
                store.takeInteractiveScreenshot()
            } label: {
                Image(systemName: "camera.viewfinder")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(store.theme.primaryText)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .help("Screenshot ⌘⇧4 (\(store.screenshotTarget.label))")
            utilityButton(icon: "timer", utility: .media, badge: store.timerRemaining > 0 ? TimeFormatter.countdown(store.timerRemaining) : nil, help: "Focus Timer")
            utilityButton(icon: "note.text", utility: .scratchpad, badge: store.scratchpadText.isEmpty ? nil : "•", help: "Quick Scratchpad")
            utilityButton(icon: "tray.and.arrow.down.fill", utility: .dropShelf, badge: store.shelfItems.isEmpty ? nil : "\(store.shelfItems.count)", help: "Drop Shelf")
        }
    }

    private var utilityIconStrip: some View {
        HStack(spacing: 4) {
            leftUtilityStrip
            rightUtilityStrip
        }
    }

    private func utilityButton(icon: String, utility: NotchUtilityPanel, badge: String?, help: String) -> some View {
        Button {
            store.toggleNotchUtility(utility)
        } label: {
            HStack(spacing: 2) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .semibold))
                if let badge {
                    Text(badge)
                        .font(.system(size: 9.5, weight: .bold))
                }
            }
            .foregroundStyle(store.activeNotchUtility == utility ? Color.accentColor : store.theme.primaryText)
            .padding(.horizontal, 6)
            .frame(height: 24)
            .background(
                store.activeNotchUtility == utility ? store.theme.chipBackground : Color.clear,
                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
            )
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func trackedMenuButton(_ item: AppMenuItem) -> some View {
        NotchMenuButton(
            item: item,
            isSelected: store.activeNotchMenuID == item.id,
            theme: store.theme
        ) {
            store.triggerMenuItem(item)
        }
        .background {
            GeometryReader { geo in
                Color.clear.preference(
                    key: NotchButtonFrameKey.self,
                    value: [item.id: geo.frame(in: .named("notchSpace"))]
                )
            }
        }
    }

    // MARK: - Dropdowns

    private var subMenuDropdown: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(store.activeNotchMenuTitle)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(store.theme.secondaryText)
                Spacer()
                Button {
                    store.closeNotchMenu()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(store.theme.secondaryText)
                        .frame(width: 18, height: 18)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 4)

            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(store.activeSubMenuItems) { sub in
                        if sub.isSeparator {
                            Divider()
                                .opacity(0.25)
                                .padding(.vertical, 4)
                                .padding(.horizontal, 8)
                        } else {
                            SubMenuRow(item: sub, theme: store.theme) {
                                store.executeSubMenuItem(sub)
                            }
                        }
                    }
                }
            }
            .frame(maxHeight: 310)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 8)
        .frame(width: dropdownWidth)
        .foregroundStyle(store.theme.primaryText)
        .liquidGlass(theme: store.theme, cornerRadius: 18, emphasized: true)
    }

    @ViewBuilder
    private func utilityDropdown(for utility: NotchUtilityPanel) -> some View {
        Group {
            switch utility {
            case .appleMenu:
                appleMenuCard
            case .media:
                notchMediaCard
            case .scratchpad:
                scratchpadCard
            case .dropShelf:
                dropShelfCard
            case .prayer:
                prayerCard
            case .vpn:
                VPNCard(vpn: store.vpn, theme: store.theme) { store.closeNotchMenu() }
            case .remote:
                RemoteCard(remote: store.remote, theme: store.theme) { store.closeNotchMenu() }
            }
        }
        .padding(14)
        .foregroundStyle(store.theme.primaryText)
        .preferredColorScheme(store.theme == .dark ? .dark : .light)
        .liquidGlass(theme: store.theme, cornerRadius: 20, emphasized: true)
    }

    private var appleMenuCard: some View {
        VStack(alignment: .leading, spacing: 2) {
            appleMenuItem("About This Mac", icon: "info.circle") { store.openAboutThisMac() }
            appleMenuItem("System Settings...", icon: "gearshape") { store.openSystemSettings() }
            appleMenuItem("App Store...", icon: "bag") { store.openAppStore() }

            Divider().opacity(0.25).padding(.vertical, 4)

            appleMenuItem("Force Quit...", icon: "xmark.octagon", shortcut: "⌥⌘⎋") { store.openForceQuit() }

            Divider().opacity(0.25).padding(.vertical, 4)

            appleMenuItem("Sleep", icon: "moon") { store.sleepMac() }
            appleMenuItem("Restart...", icon: "arrow.counterclockwise") { store.restartMac() }
            appleMenuItem("Shut Down...", icon: "power") { store.shutDownMac() }

            Divider().opacity(0.25).padding(.vertical, 4)

            appleMenuItem("Lock Screen", icon: "lock", shortcut: "⌃⌘Q") { store.lockScreen() }
            appleMenuItem("Log Out...", icon: "rectangle.portrait.and.arrow.right") { store.logOutMac() }
        }
    }

    private func appleMenuItem(_ title: String, icon: String, shortcut: String = "", action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(store.theme.secondaryText)
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 12.5, weight: .regular))
                Spacer()
                if !shortcut.isEmpty {
                    Text(shortcut)
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(store.theme.secondaryText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var prayerCard: some View {
        let cities = ["Jakarta", "Bandung", "Surabaya", "Yogyakarta", "Semarang", "Medan", "Bekasi", "Tangerang"]
        let nextInfo = store.nextPrayerInfo

        return VStack(alignment: .leading, spacing: 11) {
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
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 22, height: 22)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
                .help("Refresh")

                Button {
                    store.closeNotchMenu()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 22, height: 22)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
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
                .padding(.vertical, 6)
                .background(Color(red: 0.20, green: 0.65, blue: 0.48).opacity(0.22), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            }

            if let entries = store.prayerSchedule?.entries {
                VStack(spacing: 4) {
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
                        .padding(.vertical, 5)
                        .background(
                            isNext ? store.theme.chipBackground : store.theme.chipBackground.opacity(0.45),
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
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
                .padding(.vertical, 12)
            } else {
                Text("Failed to load schedule. Click refresh.")
                    .font(.system(size: 12))
                    .foregroundStyle(store.theme.secondaryText)
            }

            Divider().opacity(0.25)

            VStack(alignment: .leading, spacing: 5) {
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

    private var notchMediaCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Focus Timer", systemImage: "timer")
                    .font(.system(size: 13.5, weight: .semibold))
                Spacer()
                Button {
                    store.closeNotchMenu()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 20, height: 20)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
            }

            HStack {
                Spacer()
                Text(TimeFormatter.countdown(store.timerRemaining))
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(store.timerRemaining > 0 ? .orange : store.theme.primaryText)
                Spacer()
            }
            .padding(.vertical, 4)

            HStack(spacing: 6) {
                ForEach([5, 15, 25, 45], id: \.self) { mins in
                    Button("\(mins)m") {
                        store.startCountdown(minutes: mins)
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(store.theme.chipBackground, in: Capsule())
                    .buttonStyle(.plain)
                }
            }

            if store.timerRemaining > 0 {
                HStack(spacing: 8) {
                    Button {
                        store.toggleCountdown()
                    } label: {
                        Label(store.timerRunning ? "Pause" : "Resume", systemImage: store.timerRunning ? "pause.fill" : "play.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(Color.orange.opacity(0.28), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        store.resetCountdown()
                    } label: {
                        Text("Reset")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var scratchpadCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Quick Scratchpad", systemImage: "note.text")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                if !store.scratchpadText.isEmpty {
                    Button("Clear") {
                        store.updateScratchpad("")
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.orange)
                    .buttonStyle(.plain)
                }
                Button {
                    store.closeNotchMenu()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 20, height: 20)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
            }

            TextEditor(
                text: Binding(
                    get: { store.scratchpadText },
                    set: { store.updateScratchpad($0) }
                )
            )
            .font(.system(size: 12.5))
            .scrollContentBackground(.hidden)
            .padding(8)
            .frame(height: 170)
            .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private var dropShelfCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Drop Shelf (\(store.shelfItems.count))", systemImage: "tray.and.arrow.down.fill")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                if !store.shelfItems.isEmpty {
                    Button("Clear") { store.clearShelf() }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.orange)
                        .buttonStyle(.plain)
                }
                Button {
                    store.closeNotchMenu()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 20, height: 20)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 6) {
                if store.shelfItems.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "arrow.down.doc")
                            .font(.system(size: 20))
                            .foregroundStyle(store.theme.secondaryText)
                        Text("Drag & drop files or text here")
                            .font(.system(size: 11.5))
                            .foregroundStyle(store.theme.secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 86)
                } else {
                    ScrollView {
                        VStack(spacing: 5) {
                            ForEach(store.shelfItems) { item in
                                HStack(spacing: 7) {
                                    // Native AppKit drag handle supporting real Finder Copy & Cut/Move
                                    NativeDragHandle(
                                        item: item,
                                        textColor: NSColor(store.theme.primaryText),
                                        onMovedOut: {
                                            store.removeShelfItem(item)
                                        },
                                        onClick: {
                                            store.openShelfItem(item)
                                        }
                                    )
                                    .frame(height: 24)
                                    .frame(maxWidth: .infinity)

                                    if item.filePath != nil {
                                        Button {
                                            store.toggleShelfItemMode(item)
                                        } label: {
                                            HStack(spacing: 1) {
                                                Text("Copy")
                                                    .font(.system(size: 9.5, weight: .bold))
                                                    .foregroundStyle(item.transferMode == .copy ? .white : store.theme.secondaryText.opacity(0.65))
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 3)
                                                    .background(
                                                        item.transferMode == .copy ? Color.accentColor : Color.clear,
                                                        in: Capsule()
                                                    )
                                                Text("Cut")
                                                    .font(.system(size: 9.5, weight: .bold))
                                                    .foregroundStyle(item.transferMode == .cut ? .white : store.theme.secondaryText.opacity(0.65))
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 3)
                                                    .background(
                                                        item.transferMode == .cut ? Color.orange : Color.clear,
                                                        in: Capsule()
                                                    )
                                            }
                                            .padding(2)
                                            .background(store.theme.chipBackground, in: Capsule())
                                            .animation(.easeInOut(duration: 0.16), value: item.transferMode)
                                        }
                                        .buttonStyle(.plain)
                                        .help("Toggle drag mode: Copy or Cut (Move)")
                                    }

                                    Button {
                                        store.removeShelfItem(item)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 9.5, weight: .bold))
                                            .foregroundStyle(store.theme.secondaryText)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .help("Drag file to Finder/Folder/App (\(item.transferMode.label) mode), or click to open")
                            }
                        }
                    }
                    .frame(maxHeight: 160)
                }
            }
            .padding(8)
            .background(
                isDropTargeted ? Color.accentColor.opacity(0.22) : store.theme.chipBackground.opacity(0.5),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        isDropTargeted ? Color.accentColor : Color.white.opacity(0.14),
                        style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                    )
            }
            .onDrop(of: [.fileURL, .plainText], isTargeted: $isDropTargeted) { providers in
                handleDrop(providers: providers)
            }
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { data, _ in
                    if let urlData = data as? Data, let url = URL(dataRepresentation: urlData, relativeTo: nil) {
                        Task { @MainActor in
                            store.addShelfFile(url: url)
                            if store.activeNotchUtility != .dropShelf {
                                store.toggleNotchUtility(.dropShelf)
                            }
                        }
                    } else if let url = data as? URL {
                        Task { @MainActor in
                            store.addShelfFile(url: url)
                            if store.activeNotchUtility != .dropShelf {
                                store.toggleNotchUtility(.dropShelf)
                            }
                        }
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                accepted = true
                provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { data, _ in
                    if let str = data as? String {
                        Task { @MainActor in
                            store.addShelfText(str)
                        }
                    } else if let raw = data as? Data, let str = String(data: raw, encoding: .utf8) {
                        Task { @MainActor in
                            store.addShelfText(str)
                        }
                    }
                }
            }
        }
        return accepted
    }

    private var barBackground: some View {
        ZStack {
            VisualEffectBlur(
                material: store.theme == .dark ? .hudWindow : .popover,
                appearanceName: store.theme == .dark ? .vibrantDark : .vibrantLight
            )
            (store.theme == .dark
                ? Color.black.opacity(0.84)
                : Color.white.opacity(0.80))
        }
    }
}

private struct NotchMenuButton: View {
    let item: AppMenuItem
    let isSelected: Bool
    let theme: GlassTheme
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(item.title)
                .font(.system(size: 12, weight: item.isAppName ? .bold : .medium))
                .foregroundStyle(theme.primaryText)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    (isSelected || isHovered) ? theme.chipBackground : Color.clear,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct SubMenuRow: View {
    let item: AppSubMenuItem
    let theme: GlassTheme
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(item.title)
                    .font(.system(size: 12.5, weight: .regular))
                    .foregroundStyle(item.isEnabled ? theme.primaryText : theme.secondaryText.opacity(0.45))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 8)
                if !item.shortcut.isEmpty {
                    Text(item.shortcut)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(theme.secondaryText.opacity(item.isEnabled ? 0.85 : 0.4))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                (isHovered && item.isEnabled) ? Color.accentColor.opacity(0.32) : Color.clear,
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
        }
        .buttonStyle(.plain)
        .disabled(!item.isEnabled)
        .onHover { isHovered = $0 }
    }
}

// MARK: - Native AppKit Drag Source for Real Finder Copy & Cut/Move

private struct NativeDragHandle: NSViewRepresentable {
    let item: ShelfItem
    let textColor: NSColor
    let onMovedOut: () -> Void
    let onClick: () -> Void

    func makeNSView(context: Context) -> DraggableShelfNSView {
        let view = DraggableShelfNSView()
        view.configure(item: item, textColor: textColor, onMovedOut: onMovedOut, onClick: onClick)
        return view
    }

    func updateNSView(_ nsView: DraggableShelfNSView, context: Context) {
        nsView.configure(item: item, textColor: textColor, onMovedOut: onMovedOut, onClick: onClick)
    }
}

private final class DraggableShelfNSView: NSView, NSDraggingSource {
    private var item: ShelfItem?
    private var onMovedOut: (() -> Void)?
    private var onClick: (() -> Void)?
    private var mouseDownPoint: NSPoint = .zero
    private var didStartDrag = false

    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        iconView.imageScaling = .scaleProportionallyDown
        iconView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        addSubview(iconView)
        addSubview(titleLabel)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 18),
            iconView.heightAnchor.constraint(equalToConstant: 18),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 7),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) { nil }

    func configure(item: ShelfItem, textColor: NSColor, onMovedOut: @escaping () -> Void, onClick: @escaping () -> Void) {
        self.item = item
        self.onMovedOut = onMovedOut
        self.onClick = onClick
        titleLabel.stringValue = item.title
        titleLabel.textColor = textColor
        if let path = item.filePath {
            iconView.image = NSWorkspace.shared.icon(forFile: path)
        } else {
            iconView.image = NSImage(systemSymbolName: "doc.text", accessibilityDescription: nil)
        }
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownPoint = convert(event.locationInWindow, from: nil)
        didStartDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard !didStartDrag, let item else { return }
        let current = convert(event.locationInWindow, from: nil)
        if hypot(current.x - mouseDownPoint.x, current.y - mouseDownPoint.y) < 3 { return }
        didStartDrag = true

        let writer: any NSPasteboardWriting
        let dragImage: NSImage
        if let path = item.filePath {
            let url = URL(fileURLWithPath: path)
            writer = url as NSURL
            dragImage = NSWorkspace.shared.icon(forFile: path)
            dragImage.size = NSSize(width: 36, height: 36)
        } else if let text = item.text {
            writer = text as NSString
            dragImage = NSImage(systemSymbolName: "doc.text", accessibilityDescription: nil) ?? NSImage()
            dragImage.size = NSSize(width: 28, height: 28)
        } else {
            return
        }

        let dragItem = NSDraggingItem(pasteboardWriter: writer)
        dragItem.setDraggingFrame(NSRect(x: current.x - 18, y: current.y - 18, width: 36, height: 36), contents: dragImage)
        beginDraggingSession(with: [dragItem], event: event, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        if !didStartDrag {
            onClick?()
        }
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        guard let item else { return .copy }
        if item.filePath != nil && item.transferMode == .cut {
            return .move
        }
        return [.copy, .generic]
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        if operation == .move, let path = item?.filePath, !FileManager.default.fileExists(atPath: path) {
            DispatchQueue.main.async { [weak self] in
                self?.onMovedOut?()
            }
        } else if operation == .move && item?.transferMode == .cut {
            DispatchQueue.main.async { [weak self] in
                self?.onMovedOut?()
            }
        }
    }
}
