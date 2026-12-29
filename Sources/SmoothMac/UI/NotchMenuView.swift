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
    @State var isDropTargeted: Bool = false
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

