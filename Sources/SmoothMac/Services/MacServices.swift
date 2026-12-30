import AppKit
import ApplicationServices
import Foundation
import SmoothMacCore

struct DockAppItem: Identifiable {
    let id: String
    let bundleIdentifier: String
    let name: String
    let bundleURL: URL?
    let icon: NSImage
    let isRunning: Bool
    let isActive: Bool
    let isPinned: Bool
}

struct TrayAppItem: Identifiable {
    let id: pid_t
    let pid: pid_t
    let bundleIdentifier: String
    let name: String
    let icon: NSImage
}

struct AppMenuItem: Identifiable {
    let id: Int
    let title: String
    let isAppName: Bool
    let axElement: AXUIElement?
}

struct AppSubMenuItem: Identifiable {
    let id: Int
    let title: String
    let shortcut: String
    let isSeparator: Bool
    let isEnabled: Bool
    let axElement: AXUIElement?
}

struct AppWindowPreview: Identifiable {
    let id: String
    let windowID: CGWindowID?
    let pid: pid_t
    let title: String
    let appIcon: NSImage
    var thumbnail: NSImage?
    let axWindow: AXUIElement?
}

// MARK: - Main App Store

@MainActor
final class SmoothStore: ObservableObject {
    @Published var theme: GlassTheme = .dark
    @Published var glassColor = GlassColorSettings()
    @Published var dockMode: DockMode = .pinned
    @Published var topBarStyle: TopBarStyle = .smartNotch
    @Published var isDockVisible: Bool = true
    @Published var activePopover: ActivePopover? = nil
    @Published var activePluginID: String? = nil
    @Published var popoverAnchorX: CGFloat? = nil
    @Published var hoveredAppName: String = ""
    @Published var hoveredAppBundleID: String = ""
    @Published var hoveredWindows: [AppWindowPreview] = []
    @Published var hasScreenCapturePermission: Bool = false
    @Published var dockApps: [DockAppItem] = []
    @Published var trayApps: [TrayAppItem] = []
    @Published var desktopSpaces: [DesktopSpace] = [DesktopSpace(id: 1, index: 1, isCurrent: true)]
    @Published var desktopCustomNames: [String: String] = [:]
    @Published var activeAppName: String = "Finder"
    @Published var activeAppIcon: NSImage? = nil
    @Published var leftMenuItems: [AppMenuItem] = []
    @Published var rightMenuItems: [AppMenuItem] = []
    @Published var activeNotchMenuID: Int? = nil
    @Published var activeNotchMenuTitle: String = ""
    @Published var activeSubMenuItems: [AppSubMenuItem] = []
    @Published var activeNotchUtility: NotchUtilityPanel? = nil
    @Published var notchWidth: CGFloat = 220
    @Published var notchHeight: CGFloat = 38
    @Published var networkDownSpeed: Double = 0
    @Published var networkUpSpeed: Double = 0
    @Published var scratchpadText: String = ""
    @Published var shelfItems: [ShelfItem] = []
    @Published var notificationHistory: [NotificationHistoryItem] = []
    @Published var topBarTooltip: String? = nil
    @Published var topBarTooltipX: CGFloat? = nil
    @Published var prayerCity: String = "Jakarta"
    @Published var prayerSchedule: PrayerSchedule? = nil
    @Published var prayerLoading: Bool = false
    @Published var nowMinutes: Int = 0
    @Published var installedApps: [LaunchableApp] = []
    @Published var metrics = SystemMetrics()
    @Published var wifiNetworks: [WiFiNetworkInfo] = []
    @Published var wifiScanning: Bool = false
    @Published var wifiStatusMessage: String = ""
    @Published var wifiPoweredOn: Bool = true
    @Published var nearbyBluetoothDevices: [BluetoothDeviceInfo] = []
    @Published var bluetoothScanning: Bool = false
    @Published var bluetoothStatusMessage: String = ""
    @Published var timeString: String = ""
    @Published var dateString: String = ""
    @Published var nativeBarsHidden: Bool = false
    @Published var topBarLocked: Bool = false
    @Published var launchAtLogin: Bool = false
    @Published var showPrayerTimes: Bool = true
    @Published var widgets = WidgetVisibility()
    @Published var screenshotTarget: ScreenshotTarget = .desktop
    @Published var isAccessibilityGranted: Bool = false
    @Published var accessibilityHint: String? = nil
    @Published var suppressPermissionsPrompt: Bool = false
    @Published var currentAppVersion: String = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.0.7"
    @Published var availableUpdate: AppUpdateInfo? = nil
    @Published var updateStatus: String = ""
    @Published var isCheckingUpdate: Bool = false
    @Published var isInstallingUpdate: Bool = false

    // Quick countdown timer (Dynamic Island style)
    @Published var timerRemaining: Int = 0
    @Published var timerRunning: Bool = false

    let pinnedKey = "SmoothMac.pinnedBundleIDs"
    private let themeKey = "SmoothMac.theme"
    private let glassColorKey = "BetterMac.glassColor"
    private let dockModeKey = "SmoothMac.dockMode"
    private let topBarStyleKey = "SmoothMac.topBarStyle"
    private let scratchpadKey = "SmoothMac.scratchpad"
    private let notificationsKey = "BetterMac.notificationHistory"
    let prayerCityKey = "SmoothMac.prayerCity"
    private let showPrayerKey = "BetterMac.showPrayerTimes"
    private let widgetsKey = "BetterMac.widgetVisibility"
    private let screenshotTargetKey = "BetterMac.screenshotTarget"
    private let suppressPermissionsKey = "BetterMac.suppressPermissionsPrompt"
    private let lastVersionKey = "BetterMac.lastLaunchedVersion"
    let skippedUpdateKey = "BetterMac.skippedUpdateVersion"
    var promptedUpdateVersion: String?
    let desktopNamesKey = "SmoothMac.desktopNames"
    let launchAtLoginInitKey = "SmoothMac.launchAtLoginInitialized"
    var pinnedBundleIDs: [String] = []
    private let cpuMonitor = CPUMonitor()
    private let thermalMonitor = ThermalMonitor()
    private let netMonitor = NetworkSpeedMonitor()
    let topEdgeGuard = TopEdgeGuard()
    let bluetoothScanner = BluetoothScanner()
    private var globalChordMonitor: GlobalArrowChordMonitor?
    var hoverOpenTask: Task<Void, Never>?
    var hoverCloseTask: Task<Void, Never>?
    var isPointerInPreviewCard: Bool = false
    var isPointerOnDockIcon: Bool = false
    var onDockVisibilityChanged: ((Bool) -> Void)?
    var onDockPopoverChanged: ((Bool) -> Void)?
    var onNotchMenuChanged: ((Bool) -> Void)?
    var onNotchStyleChanged: ((TopBarStyle) -> Void)?
    let vpn = VPNController()
    let remote = RemoteController()
    let plugins = PluginController()
    var onNotchKeyboardFocusChanged: ((Bool) -> Void)?
    var onLauncherFocusChanged: ((Bool) -> Void)?
    var onOpenPermissionsWindow: (() -> Void)?
    var onOpenSettingsWindow: (() -> Void)?
    var onUpdateAvailable: ((AppUpdateInfo) -> Void)?
    private var pollTimer: Timer?
    private var clockTimer: Timer?
    var updateTimer: Timer?
    let probeQueue = DispatchQueue(label: "com.smoothmac.probes", qos: .utility)

    init() {
        Self.migrateLegacyDefaultsIfNeeded()
        if let savedTheme = UserDefaults.standard.string(forKey: themeKey),
           let parsed = GlassTheme(rawValue: savedTheme) {
            self.theme = parsed
        }
        if let colorData = UserDefaults.standard.data(forKey: glassColorKey),
           let savedColor = try? JSONDecoder().decode(GlassColorSettings.self, from: colorData) {
            self.glassColor = savedColor
        }
        if let savedMode = UserDefaults.standard.string(forKey: dockModeKey),
           let parsedMode = DockMode(rawValue: savedMode) {
            self.dockMode = parsedMode
            self.isDockVisible = true
        }
        if let savedStyle = UserDefaults.standard.string(forKey: topBarStyleKey),
           let parsedStyle = TopBarStyle(rawValue: savedStyle) {
            self.topBarStyle = parsedStyle
        }
        self.scratchpadText = UserDefaults.standard.string(forKey: scratchpadKey) ?? ""
        if let notifData = UserDefaults.standard.data(forKey: notificationsKey),
           let savedNotifs = try? JSONDecoder().decode([NotificationHistoryItem].self, from: notifData) {
            self.notificationHistory = savedNotifs
        }
        if let savedCity = UserDefaults.standard.string(forKey: prayerCityKey), !savedCity.isEmpty {
            self.prayerCity = savedCity
        }
        if let widgetData = UserDefaults.standard.data(forKey: widgetsKey),
           let savedWidgets = try? JSONDecoder().decode(WidgetVisibility.self, from: widgetData) {
            self.widgets = savedWidgets
            self.showPrayerTimes = savedWidgets.topBarPrayer
        } else if UserDefaults.standard.object(forKey: showPrayerKey) != nil {
            let legacyPrayer = UserDefaults.standard.bool(forKey: showPrayerKey)
            self.showPrayerTimes = legacyPrayer
            self.widgets.topBarPrayer = legacyPrayer
        }
        if let savedTarget = UserDefaults.standard.string(forKey: screenshotTargetKey),
           let parsedTarget = ScreenshotTarget(rawValue: savedTarget) {
            self.screenshotTarget = parsedTarget
        }
        self.suppressPermissionsPrompt = UserDefaults.standard.bool(forKey: suppressPermissionsKey)
        if let savedNames = UserDefaults.standard.dictionary(forKey: desktopNamesKey) as? [String: String] {
            self.desktopCustomNames = savedNames
        }
        if let savedPins = UserDefaults.standard.stringArray(forKey: pinnedKey), !savedPins.isEmpty {
            self.pinnedBundleIDs = savedPins
        } else {
            self.pinnedBundleIDs = [
                "com.apple.finder",
                "com.apple.Safari",
                "com.apple.Terminal",
                "com.apple.Notes",
                "com.apple.systempreferences"
            ]
        }

        updateClock()
        refreshPermissions()
        resetStalePermissionsIfUpdated()
        refreshApps()
        loadInstalledApps()
        setupWorkspaceObservers()
        setupArrowChordMonitor()
        setupLaunchAtLogin()
        startTimers()
        pollSystemState()
        refreshDesktopSpaces()
        if showPrayerTimes {
            fetchPrayerTimes()
        }
        scheduleAutoUpdateChecks()
    }

    var hasMissingPermissions: Bool {
        !isAccessibilityGranted || !hasScreenCapturePermission
    }

    func refreshPermissions() {
        let ax = AXIsProcessTrusted()
        if isAccessibilityGranted != ax { isAccessibilityGranted = ax }
        let sc = CGPreflightScreenCaptureAccess()
        if hasScreenCapturePermission != sc { hasScreenCapturePermission = sc }
    }

    func setSuppressPermissionsPrompt(_ suppress: Bool) {
        suppressPermissionsPrompt = suppress
        UserDefaults.standard.set(suppress, forKey: suppressPermissionsKey)
    }

    private func resetStalePermissionsIfUpdated() {
        let lastVersion = UserDefaults.standard.string(forKey: lastVersionKey)
        guard lastVersion != currentAppVersion else { return }
        UserDefaults.standard.set(currentAppVersion, forKey: lastVersionKey)

        guard hasMissingPermissions else { return }
        // Ad-hoc builds change CDHash on update, leaving stale TCC entries that look enabled but fail.
        let resetAX = !isAccessibilityGranted
        let resetSC = !hasScreenCapturePermission
        let bundleID = Bundle.main.bundleIdentifier ?? "com.bettermac.dock"
        setSuppressPermissionsPrompt(false)
        probeQueue.async {
            if resetAX {
                _ = SystemProbes.runProcess("/usr/bin/tccutil", ["reset", "Accessibility", bundleID])
            }
            if resetSC {
                _ = SystemProbes.runProcess("/usr/bin/tccutil", ["reset", "ScreenCapture", bundleID])
            }
        }
    }

    func openPermissionsWindow() {
        closePopover()
        onOpenPermissionsWindow?()
    }

    func openSettingsWindow() {
        closePopover()
        onOpenSettingsWindow?()
    }

    func requestAccessibilityPermission() {
        let opts = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        refreshPermissions()
    }

    func openScreenCaptureSettings() {
        _ = CGRequestScreenCaptureAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
        refreshPermissions()
    }

    func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    func toggleShowPrayerTimes() {
        updateWidgets { $0.topBarPrayer.toggle() }
    }

    func updateWidgets(_ mutate: (inout WidgetVisibility) -> Void) {
        var next = widgets
        mutate(&next)
        widgets = next
        showPrayerTimes = next.topBarPrayer
        UserDefaults.standard.set(showPrayerTimes, forKey: showPrayerKey)
        if let data = try? JSONEncoder().encode(next) {
            UserDefaults.standard.set(data, forKey: widgetsKey)
        }
        if !next.topBarPrayer && activeNotchUtility == .prayer {
            closeNotchMenu()
        } else if next.topBarPrayer && prayerSchedule == nil {
            fetchPrayerTimes()
        }
    }

    func setScreenshotTarget(_ target: ScreenshotTarget) {
        screenshotTarget = target
        UserDefaults.standard.set(target.rawValue, forKey: screenshotTargetKey)
        probeQueue.async {
            if target == .clipboard {
                _ = SystemProbes.runProcess("/usr/bin/defaults", ["write", "com.apple.screencapture", "target", "clipboard"])
            } else {
                _ = SystemProbes.runProcess("/usr/bin/defaults", ["write", "com.apple.screencapture", "target", "file"])
                _ = SystemProbes.runProcess("/usr/bin/defaults", ["write", "com.apple.screencapture", "location", NSHomeDirectory() + "/Desktop"])
            }
            _ = SystemProbes.runProcess("/usr/bin/killall", ["SystemUIServer"])
        }
    }

    func takeInteractiveScreenshot() {
        closeNotchMenu()
        closePopover()
        let target = screenshotTarget
        probeQueue.async {
            if target == .clipboard {
                _ = SystemProbes.runProcess("/usr/sbin/screencapture", ["-i", "-c"])
            } else {
                let df = DateFormatter()
                df.dateFormat = "yyyy-MM-dd-HH.mm.ss"
                let file = NSHomeDirectory() + "/Desktop/Screenshot-\(df.string(from: Date())).png"
                _ = SystemProbes.runProcess("/usr/sbin/screencapture", ["-i", file])
            }
        }
    }

    func toggleDockMode() {
        dockMode = (dockMode == .pinned) ? .autoHide : .pinned
        UserDefaults.standard.set(dockMode.rawValue, forKey: dockModeKey)
        if dockMode == .pinned {
            setDockVisible(true)
        } else {
            // Keep visible briefly so user sees the mode changed; pressing <- + -> or clicking outside hides it
            setDockVisible(true)
        }
    }

    func setDockVisible(_ visible: Bool) {
        if !visible {
            activePopover = nil
            onDockPopoverChanged?(false)
            onLauncherFocusChanged?(false)
        }
        isDockVisible = visible
        onDockVisibilityChanged?(visible)
    }

    func toggleDockVisibility() {
        setDockVisible(!isDockVisible)
    }

    func setTopBarStyle(_ style: TopBarStyle) {
        topBarStyle = style
        UserDefaults.standard.set(style.rawValue, forKey: topBarStyleKey)
        closeNotchMenu()
        onNotchStyleChanged?(style)
    }

    func openDropShelfForDrag() {
        guard activeNotchUtility != .dropShelf else { return }
        activeNotchMenuID = nil
        activeNotchMenuTitle = ""
        activeSubMenuItems = []
        activeNotchUtility = .dropShelf
        onNotchKeyboardFocusChanged?(false)
        onNotchMenuChanged?(true)
    }

    func toggleNotchUtility(_ utility: NotchUtilityPanel) {
        setTopBarTooltip(nil)
        if activeNotchUtility == utility {
            closeNotchMenu()
        } else {
            activeNotchMenuID = nil
            activeNotchMenuTitle = ""
            activeSubMenuItems = []
            activeNotchUtility = utility
            if utility == .notifications {
                markAllNotificationsRead()
            }
            onNotchMenuChanged?(true)
            onNotchKeyboardFocusChanged?(utility == .scratchpad || utility == .vpn || utility == .remote)
        }
    }

    var unreadNotificationCount: Int {
        notificationHistory.reduce(0) { $0 + ($1.isRead ? 0 : 1) }
    }

    func recordNotification(appName: String, title: String, body: String = "") {
        let isOpen = (activeNotchUtility == .notifications)
        let item = NotificationHistoryItem(appName: appName, title: title, body: body, isRead: isOpen)
        let updated = NotificationHistoryHelper.append(item, to: notificationHistory)
        guard updated != notificationHistory else { return }
        notificationHistory = updated
        persistNotifications()
    }

    func markAllNotificationsRead() {
        var changed = false
        for idx in notificationHistory.indices where !notificationHistory[idx].isRead {
            notificationHistory[idx].isRead = true
            changed = true
        }
        if changed { persistNotifications() }
    }

    func removeNotification(_ id: UUID) {
        notificationHistory.removeAll { $0.id == id }
        persistNotifications()
    }

    func clearNotifications() {
        notificationHistory.removeAll()
        persistNotifications()
    }

    private func persistNotifications() {
        if let data = try? JSONEncoder().encode(notificationHistory) {
            UserDefaults.standard.set(data, forKey: notificationsKey)
        }
    }

    func setTopBarTooltip(_ text: String?, x: CGFloat? = nil) {
        let normalized = (text?.isEmpty == false) ? text : nil
        guard topBarTooltip != normalized || topBarTooltipX != x else { return }
        topBarTooltip = normalized
        topBarTooltipX = x
        onNotchMenuChanged?(activeNotchMenuID != nil || activeNotchUtility != nil || normalized != nil)
    }

    func updateScratchpad(_ text: String) {
        scratchpadText = text
        UserDefaults.standard.set(text, forKey: scratchpadKey)
    }

    func addShelfFile(url: URL) {
        let item = ShelfItem(title: url.lastPathComponent, filePath: url.path)
        if !shelfItems.contains(where: { $0.filePath == url.path }) {
            shelfItems.insert(item, at: 0)
        }
    }

    func addShelfText(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let preview = String(trimmed.prefix(40))
        shelfItems.insert(ShelfItem(title: preview, text: trimmed), at: 0)
    }

    func openShelfItem(_ item: ShelfItem) {
        if let path = item.filePath {
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        } else if let text = item.text {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
    }

    func removeShelfItem(_ item: ShelfItem) {
        shelfItems.removeAll { $0.id == item.id }
    }

    func toggleShelfItemMode(_ item: ShelfItem) {
        guard let idx = shelfItems.firstIndex(where: { $0.id == item.id }) else { return }
        shelfItems[idx].transferMode = (shelfItems[idx].transferMode == .copy) ? .cut : .copy
    }

    func clearShelf() {
        shelfItems.removeAll()
    }

    func handleOutsideClick() {
        if activePopover != nil {
            closePopover()
        }
        // Keep Drop Shelf open when clicking in Finder/other apps so user can drag files into it
        if activeNotchMenuID != nil || (activeNotchUtility != nil && activeNotchUtility != .dropShelf) {
            closeNotchMenu()
        }
        if dockMode == .autoHide && isDockVisible {
            setDockVisible(false)
        }
    }

    func closeNotchMenu() {
        activeNotchMenuID = nil
        activeNotchMenuTitle = ""
        activeSubMenuItems = []
        activeNotchUtility = nil
        topBarTooltip = nil
        topBarTooltipX = nil
        onNotchKeyboardFocusChanged?(false)
        onNotchMenuChanged?(false)
    }

    private func setupArrowChordMonitor() {
        isAccessibilityGranted = AXIsProcessTrusted()
        let monitor = GlobalArrowChordMonitor { [weak self] in
            self?.toggleDockVisibility()
        }
        monitor.start()
        self.globalChordMonitor = monitor
    }

    func toggleTheme() {
        theme = (theme == .dark) ? .light : .dark
        UserDefaults.standard.set(theme.rawValue, forKey: themeKey)
    }

    func setGlassPreset(_ preset: GlassTintPreset) {
        glassColor.preset = preset
        persistGlassColor()
    }

    func setCustomGlassColor(_ rgb: GlassRGB) {
        glassColor.preset = .custom
        glassColor.customRGB = rgb
        persistGlassColor()
    }

    private func persistGlassColor() {
        if let data = try? JSONEncoder().encode(glassColor) {
            UserDefaults.standard.set(data, forKey: glassColorKey)
        }
    }

    func togglePopover(_ target: ActivePopover, anchorX: CGFloat? = nil) {
        if activePopover == target {
            activePopover = nil
        } else {
            popoverAnchorX = anchorX
            activePopover = target
        }
        onDockPopoverChanged?(activePopover != nil)
        onLauncherFocusChanged?(activePopover == .launcher || activePopover == .calculator || activePopover == .plugin)
    }

    func triggerDockPlugin(_ plugin: LoadedPlugin, anchorX: CGFloat? = nil) {
        if plugin.popoverURL != nil || (plugin.manifest.onClick?.isEmpty ?? true) {
            if activePopover == .plugin && activePluginID == plugin.id {
                closePopover()
            } else {
                activePluginID = plugin.id
                popoverAnchorX = anchorX
                activePopover = .plugin
                onDockPopoverChanged?(true)
                onLauncherFocusChanged?(true)
            }
        } else {
            plugins.runAction(for: plugin)
        }
    }

    func triggerTopBarPlugin(_ plugin: LoadedPlugin) {
        if plugin.popoverURL != nil || (plugin.manifest.onClick?.isEmpty ?? true) {
            if activeNotchUtility == .plugin && activePluginID == plugin.id {
                closeNotchMenu()
            } else {
                activePluginID = plugin.id
                toggleNotchUtility(.plugin)
                onNotchKeyboardFocusChanged?(true)
            }
        } else {
            plugins.runAction(for: plugin)
        }
    }

    func closePopover() {
        activePopover = nil
        onDockPopoverChanged?(false)
        onLauncherFocusChanged?(false)
    }

    // MARK: - Timer

    func startCountdown(minutes: Int) {
        timerRemaining = minutes * 60
        timerRunning = true
    }

    func toggleCountdown() {
        if timerRemaining > 0 {
            timerRunning.toggle()
        }
    }

    func resetCountdown() {
        timerRunning = false
        timerRemaining = 0
    }

    // MARK: - Polling

    private func startTimers() {
        clockTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.updateClock()
                if self.timerRunning && self.timerRemaining > 0 {
                    self.timerRemaining -= 1
                    if self.timerRemaining == 0 {
                        self.timerRunning = false
                        NSSound.beep()
                        self.recordNotification(appName: "BetterMac", title: "Focus Timer Finished", body: "Time's up! Take a short break.")
                    }
                }
            }
        }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pollSystemState()
            }
        }
    }

    private static let timeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm"
        return df
    }()

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "EEE, d MMM"
        return df
    }()

    private func updateClock() {
        let now = Date()
        let nextTime = Self.timeFormatter.string(from: now)
        if timeString != nextTime { timeString = nextTime }

        let nextDate = Self.dateFormatter.string(from: now)
        if dateString != nextDate { dateString = nextDate }

        let comps = Calendar.current.dateComponents([.hour, .minute], from: now)
        let nextMins = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        if nowMinutes != nextMins { nowMinutes = nextMins }
    }

    func pollSystemState() {
        let monitor = cpuMonitor
        let thermal = thermalMonitor
        let net = netMonitor
        probeQueue.async { [weak self] in
            let cpu = monitor.samplePercent()
            let temps = thermal.sample()
            let mem = SystemProbes.memoryPercent()
            let bat = SystemProbes.batteryInfo()
            let wifi = SystemProbes.wifiInfo()
            let bt = SystemProbes.bluetoothInfo()
            let vol = SystemProbes.volumeInfo()
            let speed = net.sample()

            let updated = SystemMetrics(
                cpuPercent: cpu,
                memoryPercent: mem,
                cpuTempCelsius: temps.cpu,
                gpuTempCelsius: temps.gpu,
                batteryPercent: bat.percent,
                isCharging: bat.charging,
                wifiConnected: wifi.connected,
                wifiSSID: wifi.ssid,
                bluetoothOn: bt.on,
                bluetoothDevices: bt.devices,
                volumePercent: vol.percent,
                isMuted: vol.muted
            )

            Task { @MainActor [weak self] in
                self?.metrics = updated
                self?.networkDownSpeed = speed.down
                self?.networkUpSpeed = speed.up
                self?.refreshTrayApps()
                self?.refreshActiveAppMenus()
                self?.refreshDesktopSpaces()
                self?.captureMacOSNotificationBanners()
                // Retry starting global chord tap in case Accessibility was just granted
                self?.refreshPermissions()
                self?.globalChordMonitor?.start()
            }
        }
    }
}
