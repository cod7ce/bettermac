import Foundation

public enum GlassTheme: String, CaseIterable, Sendable {
    case dark
    case light

    public var label: String {
        switch self {
        case .dark: return "Dark Glass"
        case .light: return "Light Glass"
        }
    }
}

public struct GlassRGB: Codable, Equatable, Sendable {
    public let r: Double
    public let g: Double
    public let b: Double

    public init(r: Double, g: Double, b: Double) {
        self.r = min(max(r, 0), 1)
        self.g = min(max(g, 0), 1)
        self.b = min(max(b, 0), 1)
    }
}

public enum GlassTintPreset: String, CaseIterable, Codable, Equatable, Sendable {
    case neutral
    case ocean
    case emerald
    case violet
    case rose
    case amber
    case teal
    case graphite
    case custom

    public static var selectablePresets: [GlassTintPreset] {
        [.neutral, .ocean, .emerald, .violet, .rose, .amber, .teal, .graphite]
    }

    public var label: String {
        switch self {
        case .neutral: return "Default"
        case .ocean: return "Ocean"
        case .emerald: return "Emerald"
        case .violet: return "Violet"
        case .rose: return "Rose"
        case .amber: return "Amber"
        case .teal: return "Teal"
        case .graphite: return "Graphite"
        case .custom: return "Custom"
        }
    }

    public var rgb: GlassRGB? {
        switch self {
        case .neutral, .custom: return nil
        case .ocean: return GlassRGB(r: 0.16, g: 0.48, b: 0.96)
        case .emerald: return GlassRGB(r: 0.14, g: 0.72, b: 0.48)
        case .violet: return GlassRGB(r: 0.56, g: 0.34, b: 0.96)
        case .rose: return GlassRGB(r: 0.92, g: 0.28, b: 0.48)
        case .amber: return GlassRGB(r: 0.94, g: 0.62, b: 0.16)
        case .teal: return GlassRGB(r: 0.12, g: 0.72, b: 0.78)
        case .graphite: return GlassRGB(r: 0.42, g: 0.45, b: 0.50)
        }
    }
}

public struct GlassColorSettings: Codable, Equatable, Sendable {
    public var preset: GlassTintPreset = .neutral
    public var customRGB: GlassRGB = GlassRGB(r: 0.20, g: 0.48, b: 0.96)

    public init(preset: GlassTintPreset = .neutral, customRGB: GlassRGB = GlassRGB(r: 0.20, g: 0.48, b: 0.96)) {
        self.preset = preset
        self.customRGB = customRGB
    }

    public var resolvedRGB: GlassRGB? {
        switch preset {
        case .neutral: return nil
        case .custom: return customRGB
        default: return preset.rgb
        }
    }
}

public enum DockMode: String, CaseIterable, Sendable {
    case pinned
    case autoHide

    public var label: String {
        switch self {
        case .pinned: return "Dock: Locked"
        case .autoHide: return "Dock: Auto-Hide"
        }
    }
}

public enum TopBarStyle: String, CaseIterable, Sendable {
    case smartNotch
    case threeIslands
    case off

    public var label: String {
        switch self {
        case .smartNotch: return "Smart Notch"
        case .threeIslands: return "3-Island Glass"
        case .off: return "Off"
        }
    }
}

public enum ScreenshotTarget: String, CaseIterable, Sendable {
    case desktop
    case clipboard

    public var label: String {
        switch self {
        case .desktop: return "Desktop"
        case .clipboard: return "Clipboard"
        }
    }
}

public struct WidgetVisibility: Codable, Equatable, Sendable {
    // Dock modules
    public var dockClock: Bool = true
    public var dockSpaces: Bool = true
    public var dockMetrics: Bool = true
    public var dockCalculator: Bool = true
    public var dockTray: Bool = true

    // Top Bar tools
    public var topBarNetworkSpeed: Bool = true
    public var topBarPrayer: Bool = true
    public var topBarVPN: Bool = true
    public var topBarRemote: Bool = true
    public var topBarScreenshot: Bool = true
    public var topBarTimer: Bool = true
    public var topBarScratchpad: Bool = true
    public var topBarDropShelf: Bool = true
    public var topBarNotifications: Bool = true

    public init() {}
}

public enum NotchUtilityPanel: String, Equatable, Sendable {
    case appleMenu
    case media
    case scratchpad
    case dropShelf
    case prayer
    case vpn
    case remote
    case notifications
    case plugin
}

public struct NotificationHistoryItem: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let appName: String
    public let title: String
    public let body: String
    public let timestamp: Date
    public var isRead: Bool

    public init(
        id: UUID = UUID(),
        appName: String,
        title: String,
        body: String = "",
        timestamp: Date = Date(),
        isRead: Bool = false
    ) {
        self.id = id
        self.appName = appName
        self.title = title
        self.body = body
        self.timestamp = timestamp
        self.isRead = isRead
    }

    public var dedupKey: String {
        "\(appName)|\(title)|\(body)"
    }
}

public enum NotificationHistoryHelper {
    public static func append(
        _ item: NotificationHistoryItem,
        to list: [NotificationHistoryItem],
        maxCount: Int = 50,
        dedupWindow: TimeInterval = 60
    ) -> [NotificationHistoryItem] {
        let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = item.body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty || !body.isEmpty else { return list }

        let key = item.dedupKey
        if list.contains(where: { $0.dedupKey == key && abs(item.timestamp.timeIntervalSince($0.timestamp)) < dedupWindow }) {
            return list
        }
        return Array(([item] + list).prefix(max(1, maxCount)))
    }

    public static func relativeTime(from date: Date, now: Date = Date()) -> String {
        let secs = max(0, Int(now.timeIntervalSince(date)))
        if secs < 60 { return "Just now" }
        if secs < 3600 { return "\(secs / 60)m ago" }
        if secs < 86400 { return "\(secs / 3600)h ago" }
        return "\(secs / 86400)d ago"
    }
}

public enum ShelfTransferMode: String, Equatable, Sendable {
    case copy
    case cut

    public var label: String {
        switch self {
        case .copy: return "Copy"
        case .cut: return "Cut"
        }
    }
}

public struct ShelfItem: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let filePath: String?
    public let text: String?
    public var transferMode: ShelfTransferMode

    public init(id: UUID = UUID(), title: String, filePath: String? = nil, text: String? = nil, transferMode: ShelfTransferMode = .copy) {
        self.id = id
        self.title = title
        self.filePath = filePath
        self.text = text
        self.transferMode = transferMode
    }
}

public enum SpeedFormatter {
    public static func format(bytesPerSecond: Double) -> String {
        let clamped = max(0, bytesPerSecond)
        if clamped < 1024 {
            return "\(Int(clamped)) B/s"
        } else if clamped < 1024 * 1024 {
            return String(format: "%.0f KB/s", clamped / 1024)
        } else {
            return String(format: "%.1f MB/s", clamped / (1024 * 1024))
        }
    }
}

public struct ArrowChordDetector: Sendable {
    public static let leftArrowKeyCode: UInt16 = 123
    public static let rightArrowKeyCode: UInt16 = 124

    private var leftDown = false
    private var rightDown = false
    private var fired = false

    public init() {}

    /// Returns true exactly once when both Left and Right Arrow keys are held down together.
    public mutating func handle(keyCode: UInt16, isDown: Bool) -> Bool {
        if keyCode == Self.leftArrowKeyCode {
            leftDown = isDown
        } else if keyCode == Self.rightArrowKeyCode {
            rightDown = isDown
        } else {
            return false
        }

        if leftDown && rightDown {
            if !fired {
                fired = true
                return true
            }
            return false
        } else {
            fired = false
            return false
        }
    }
}

public enum ActivePopover: String, Equatable, Sendable {
    case clock
    case spaces
    case launcher
    case metrics
    case trayApps
    case quickSettings
    case windowPreview
    case calculator
    case plugin
}

public struct LaunchableApp: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let bundlePath: String

    public init(name: String, bundlePath: String) {
        self.id = bundlePath
        self.name = name
        self.bundlePath = bundlePath
    }
}

public struct MediaInfo: Equatable, Sendable {
    public var title: String
    public var artist: String
    public var source: String
    public var isPlaying: Bool

    public init(title: String = "Nothing Playing", artist: String = "Music / Spotify", source: String = "", isPlaying: Bool = false) {
        self.title = title
        self.artist = artist
        self.source = source
        self.isPlaying = isPlaying
    }

    public var hasTrack: Bool {
        !source.isEmpty && title != "Nothing Playing"
    }
}

public struct BluetoothDeviceInfo: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let isConnected: Bool
    public let isPaired: Bool

    public init(id: String, name: String, isConnected: Bool, isPaired: Bool = true) {
        self.id = id
        self.name = name
        self.isConnected = isConnected
        self.isPaired = isPaired
    }
}

public struct WiFiNetworkInfo: Identifiable, Equatable, Sendable {
    public let id: String
    public let ssid: String
    public let rssi: Int
    public let isConnected: Bool
    public let isKnown: Bool
    public let isSecured: Bool

    public init(ssid: String, rssi: Int = -60, isConnected: Bool = false, isKnown: Bool = true, isSecured: Bool = true) {
        self.id = ssid
        self.ssid = ssid
        self.rssi = rssi
        self.isConnected = isConnected
        self.isKnown = isKnown
        self.isSecured = isSecured
    }
}

public enum WiFiParser {
    /// Parses `networksetup -listpreferredwirelessnetworks <dev>` output into WiFiNetworkInfo items.
    public static func parsePreferredNetworks(_ output: String, activeSSID: String) -> [WiFiNetworkInfo] {
        var result: [WiFiNetworkInfo] = []
        var seen = Set<String>()
        for (idx, rawLine) in output.split(whereSeparator: \.isNewline).enumerated() {
            // Skip header line ("Preferred networks on en0:")
            if idx == 0 && rawLine.lowercased().contains("preferred networks") { continue }
            let ssid = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !ssid.isEmpty, seen.insert(ssid).inserted else { continue }
            result.append(WiFiNetworkInfo(
                ssid: ssid,
                rssi: -55,
                isConnected: !activeSSID.isEmpty && ssid == activeSSID,
                isKnown: true
            ))
        }
        return result
    }

    private static func parseRSSI(from signalNoise: String?, fallback: Int = -70) -> Int {
        guard let str = signalNoise else { return fallback }
        let token = str.split(separator: " ").first.map(String.init) ?? ""
        return Int(token) ?? fallback
    }

    private static func isSecuredMode(_ mode: String?) -> Bool {
        guard let mode = mode?.lowercased(), !mode.isEmpty else { return false }
        return !mode.contains("none") && !mode.contains("open")
    }

    /// Parses `system_profiler SPAirPortDataType -json` into live nearby Wi-Fi networks only.
    public static func parseAirPortJSON(
        _ data: Data,
        interfaceName: String = "en0",
        knownSSIDs: Set<String> = []
    ) -> (powered: Bool, activeSSID: String, networks: [WiFiNetworkInfo]) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = root["SPAirPortDataType"] as? [[String: Any]] else {
            return (false, "", [])
        }
        let interfaces = items.compactMap { $0["spairport_airport_interfaces"] as? [[String: Any]] }.flatMap { $0 }
        guard let iface = interfaces.first(where: { ($0["_name"] as? String) == interfaceName })
            ?? interfaces.first(where: { $0["spairport_airport_other_local_wireless_networks"] != nil || $0["spairport_current_network_information"] != nil }) else {
            return (false, "", [])
        }

        let status = (iface["spairport_status_information"] as? String)?.lowercased() ?? ""
        let powered = !status.contains("_off")

        var activeSSID = ""
        var bySSID: [String: WiFiNetworkInfo] = [:]

        if let current = iface["spairport_current_network_information"] as? [String: Any],
           let ssid = (current["_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !ssid.isEmpty {
            activeSSID = ssid
            let rssi = parseRSSI(from: current["spairport_signal_noise"] as? String, fallback: -50)
            let secured = isSecuredMode(current["spairport_security_mode"] as? String)
            bySSID[ssid] = WiFiNetworkInfo(ssid: ssid, rssi: rssi, isConnected: true, isKnown: true, isSecured: secured)
        }

        if let nearby = iface["spairport_airport_other_local_wireless_networks"] as? [[String: Any]] {
            for entry in nearby {
                guard let ssid = (entry["_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !ssid.isEmpty else { continue }
                let rssi = parseRSSI(from: entry["spairport_signal_noise"] as? String, fallback: -70)
                let secured = isSecuredMode(entry["spairport_security_mode"] as? String)
                let connected = !activeSSID.isEmpty && ssid == activeSSID
                let known = connected || knownSSIDs.contains(ssid)
                if let existing = bySSID[ssid] {
                    bySSID[ssid] = WiFiNetworkInfo(
                        ssid: ssid,
                        rssi: max(existing.rssi, rssi),
                        isConnected: existing.isConnected || connected,
                        isKnown: existing.isKnown || known,
                        isSecured: existing.isSecured || secured
                    )
                } else {
                    bySSID[ssid] = WiFiNetworkInfo(
                        ssid: ssid,
                        rssi: rssi,
                        isConnected: connected,
                        isKnown: known,
                        isSecured: secured
                    )
                }
            }
        }

        let sorted = bySSID.values.sorted { lhs, rhs in
            if lhs.isConnected != rhs.isConnected { return lhs.isConnected }
            if lhs.rssi != rhs.rssi { return lhs.rssi > rhs.rssi }
            return lhs.ssid.localizedCaseInsensitiveCompare(rhs.ssid) == .orderedAscending
        }
        return (powered, activeSSID, sorted)
    }
}

public struct SystemMetrics: Equatable, Sendable {
    public var cpuPercent: Double
    public var memoryPercent: Double
    public var cpuTempCelsius: Double?
    public var gpuTempCelsius: Double?
    public var batteryPercent: Int
    public var isCharging: Bool
    public var wifiConnected: Bool
    public var wifiSSID: String
    public var bluetoothOn: Bool
    public var bluetoothDevices: [BluetoothDeviceInfo]
    public var volumePercent: Int
    public var isMuted: Bool

    public init(
        cpuPercent: Double = 0,
        memoryPercent: Double = 0,
        cpuTempCelsius: Double? = nil,
        gpuTempCelsius: Double? = nil,
        batteryPercent: Int = 100,
        isCharging: Bool = false,
        wifiConnected: Bool = true,
        wifiSSID: String = "Wi-Fi",
        bluetoothOn: Bool = false,
        bluetoothDevices: [BluetoothDeviceInfo] = [],
        volumePercent: Int = 50,
        isMuted: Bool = false
    ) {
        self.cpuPercent = cpuPercent
        self.memoryPercent = memoryPercent
        self.cpuTempCelsius = cpuTempCelsius
        self.gpuTempCelsius = gpuTempCelsius
        self.batteryPercent = batteryPercent
        self.isCharging = isCharging
        self.wifiConnected = wifiConnected
        self.wifiSSID = wifiSSID
        self.bluetoothOn = bluetoothOn
        self.bluetoothDevices = bluetoothDevices
        self.volumePercent = volumePercent
        self.isMuted = isMuted
    }

    public var connectedBluetoothDevices: [BluetoothDeviceInfo] {
        bluetoothDevices.filter(\.isConnected)
    }

    public var bluetoothSummary: String {
        guard bluetoothOn else { return "Off" }
        let connected = connectedBluetoothDevices
        if connected.isEmpty { return "On · No device" }
        if connected.count == 1 { return connected[0].name }
        return "\(connected[0].name) +\(connected.count - 1)"
    }
}

public enum AppFilter {
    public static func search(_ apps: [LaunchableApp], query: String, limit: Int = 12) -> [LaunchableApp] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else {
            return Array(apps.prefix(limit))
        }
        let prefixMatches = apps.filter { $0.name.lowercased().hasPrefix(trimmed) }
        let containsMatches = apps.filter {
            let lower = $0.name.lowercased()
            return !lower.hasPrefix(trimmed) && lower.contains(trimmed)
        }
        return Array((prefixMatches + containsMatches).prefix(limit))
    }
}

public enum TimeFormatter {
    public static func countdown(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%02d:%02d", mins, secs)
    }
}

public enum TrayAppFilter {
    private static let ignoredBundleIDs: Set<String> = [
        "com.apple.controlcenter",
        "com.apple.systemuiserver",
        "com.apple.Spotlight",
        "com.apple.TextInputMenuAgent",
        "com.apple.WindowManager",
        "com.apple.notificationcenterui",
        "com.smoothmac.dock",
        "com.bettermac.dock"
    ]

    public static func shouldInclude(bundleIdentifier: String?) -> Bool {
        guard let bid = bundleIdentifier, !bid.isEmpty else { return true }
        return !ignoredBundleIDs.contains(bid)
    }
}

public struct CalendarDayCell: Identifiable, Equatable, Sendable {
    public let id: String
    public let day: Int?
    public let isToday: Bool

    public init(id: String, day: Int?, isToday: Bool = false) {
        self.id = id
        self.day = day
        self.isToday = isToday
    }
}

public enum MiniCalendarHelper {
    public static let weekdaySymbols = ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]

    public static func monthTitle(for date: Date, calendar: Calendar = .current) -> String {
        let df = DateFormatter()
        df.calendar = calendar
        df.dateFormat = "MMMM yyyy"
        return df.string(from: date)
    }

    public static func daysGrid(for monthDate: Date, today: Date = Date(), calendar: Calendar = .current) -> [CalendarDayCell] {
        guard let startOfMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: monthDate)),
              let range = calendar.range(of: .day, in: .month, for: startOfMonth) else {
            return []
        }

        // Convert Sunday=1..Saturday=7 into Monday=0..Sunday=6
        let weekday = calendar.component(.weekday, from: startOfMonth)
        let leadingBlanks = (weekday + 5) % 7

        let todayComponents = calendar.dateComponents([.year, .month, .day], from: today)
        let monthComponents = calendar.dateComponents([.year, .month], from: startOfMonth)
        let isSameMonthAsToday = (todayComponents.year == monthComponents.year && todayComponents.month == monthComponents.month)

        var cells: [CalendarDayCell] = []
        for idx in 0..<leadingBlanks {
            cells.append(CalendarDayCell(id: "blank-\(idx)", day: nil))
        }
        for day in range {
            let isToday = isSameMonthAsToday && todayComponents.day == day
            cells.append(CalendarDayCell(id: "day-\(day)", day: day, isToday: isToday))
        }
        return cells
    }
}

public enum MenuSplitHelper {
    /// Splits menu items symmetrically around the center camera notch.
    public static func splitAroundNotch<T>(_ items: [T]) -> (left: [T], right: [T]) {
        guard !items.isEmpty else { return ([], []) }
        let mid = (items.count + 1) / 2
        return (Array(items[..<mid]), Array(items[mid...]))
    }
}

public struct PrayerTimeEntry: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let time: String
    public let minutesFromMidnight: Int

    public init(id: String, name: String, time: String, minutesFromMidnight: Int) {
        self.id = id
        self.name = name
        self.time = time
        self.minutesFromMidnight = minutesFromMidnight
    }
}

public struct PrayerSchedule: Equatable, Sendable {
    public let city: String
    public let hijriDate: String
    public let entries: [PrayerTimeEntry]

    public init(city: String, hijriDate: String, entries: [PrayerTimeEntry]) {
        self.city = city
        self.hijriDate = hijriDate
        self.entries = entries
    }
}

public enum PrayerHelper {
    public static func parseMinutes(_ raw: String) -> Int? {
        // Strip timezone suffix like "04:14 (WIB)"
        let clean = raw.split(separator: " ").first.map(String.init) ?? raw
        let parts = clean.split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]),
              (0...23).contains(h), (0...59).contains(m) else {
            return nil
        }
        return h * 60 + m
    }

    public static func nextPrayer(in entries: [PrayerTimeEntry], nowMinutes: Int) -> (entry: PrayerTimeEntry, remainingMinutes: Int)? {
        guard !entries.isEmpty else { return nil }
        if let upcoming = entries.first(where: { $0.minutesFromMidnight > nowMinutes }) {
            return (upcoming, upcoming.minutesFromMidnight - nowMinutes)
        }
        // Past Isya: wrap around to Subuh tomorrow
        let first = entries[0]
        let remaining = (24 * 60 - nowMinutes) + first.minutesFromMidnight
        return (first, remaining)
    }

    public static func formatRemaining(_ minutes: Int) -> String {
        let clamped = max(0, minutes)
        let h = clamped / 60
        let m = clamped % 60
        if h > 0 {
            return "\(h)h \(m)m"
        }
        return "\(m)m"
    }
}

public struct DesktopSpace: Identifiable, Equatable, Sendable {
    public let id: Int
    public let index: Int
    public let isCurrent: Bool

    public init(id: Int, index: Int, isCurrent: Bool) {
        self.id = id
        self.index = index
        self.isCurrent = isCurrent
    }

    public var label: String { "Desktop \(index)" }
}

public enum SpacesParser {
    /// Parses `defaults export com.apple.spaces -` plist data into user Desktops (`type == 0`) on Main display.
    public static func parse(plistData: Data) -> [DesktopSpace] {
        guard let root = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let cfg = root["SpacesDisplayConfiguration"] as? [String: Any],
              let mgmt = cfg["Management Data"] as? [String: Any],
              let monitors = mgmt["Monitors"] as? [[String: Any]] else {
            return [DesktopSpace(id: 1, index: 1, isCurrent: true)]
        }
        return parse(monitors: monitors)
    }

    /// Parses live monitor space dictionaries (from `CGSCopyManagedDisplaySpaces` or plist).
    public static func parse(monitors: [[String: Any]]) -> [DesktopSpace] {
        let mainMonitor = monitors.first(where: { ($0["Display Identifier"] as? String) == "Main" })
            ?? monitors.first(where: { !(($0["Spaces"] as? [[String: Any]]) ?? []).isEmpty })

        guard let monitor = mainMonitor,
              let rawSpaces = monitor["Spaces"] as? [[String: Any]] else {
            return [DesktopSpace(id: 1, index: 1, isCurrent: true)]
        }

        let currentID = (monitor["Current Space"] as? [String: Any])?["ManagedSpaceID"] as? Int
        var desktops: [DesktopSpace] = []
        var counter = 0
        for sp in rawSpaces {
            let type = (sp["type"] as? Int) ?? 0
            // type 0 = regular Desktop; type 4 = fullscreen app space
            guard type == 0, let sid = sp["ManagedSpaceID"] as? Int else { continue }
            counter += 1
            desktops.append(DesktopSpace(id: sid, index: counter, isCurrent: sid == currentID))
        }

        if desktops.isEmpty {
            return [DesktopSpace(id: 1, index: 1, isCurrent: true)]
        }
        if !desktops.contains(where: \.isCurrent) {
            desktops[0] = DesktopSpace(id: desktops[0].id, index: 1, isCurrent: true)
        }
        return desktops
    }
}

public enum CalculatorOp: String, Equatable, Sendable {
    case add = "+"
    case subtract = "−"
    case multiply = "×"
    case divide = "÷"
}

public struct CalculatorEngine: Equatable, Sendable {
    public private(set) var display: String = "0"
    public private(set) var expression: String = ""
    public private(set) var pendingOp: CalculatorOp? = nil

    private var accumulator: Double? = nil
    private var shouldResetDisplay: Bool = false

    public init() {}

    public var isAllClear: Bool {
        display == "0" && accumulator == nil && pendingOp == nil
    }

    public mutating func inputDigit(_ digit: String) {
        if display == "Error" { clearAll() }
        if shouldResetDisplay {
            display = digit
            shouldResetDisplay = false
        } else if display == "0" {
            display = digit
        } else if display.count < 14 {
            display += digit
        }
    }

    public mutating func inputDecimal() {
        if display == "Error" { clearAll() }
        if shouldResetDisplay {
            display = "0."
            shouldResetDisplay = false
        } else if !display.contains(".") {
            display += "."
        }
    }

    public mutating func backspace() {
        if display == "Error" || shouldResetDisplay {
            display = "0"
            shouldResetDisplay = false
            return
        }
        if display.count <= 1 || (display.count == 2 && display.hasPrefix("-")) {
            display = "0"
        } else {
            display.removeLast()
        }
    }

    public mutating func toggleSign() {
        guard display != "Error", let val = Double(display), val != 0 else { return }
        display = Self.format(-val)
    }

    public mutating func percent() {
        guard display != "Error", let val = Double(display) else { return }
        display = Self.format(val / 100.0)
        shouldResetDisplay = true
    }

    public mutating func selectOperator(_ op: CalculatorOp) {
        guard display != "Error" else { return }
        let current = Double(display) ?? 0
        if let prevOp = pendingOp, let acc = accumulator, !shouldResetDisplay {
            if let result = Self.apply(prevOp, acc, current) {
                accumulator = result
                display = Self.format(result)
            } else {
                setError()
                return
            }
        } else {
            accumulator = current
        }
        pendingOp = op
        expression = "\(Self.format(accumulator ?? current)) \(op.rawValue)"
        shouldResetDisplay = true
    }

    public mutating func evaluate() {
        guard display != "Error", let op = pendingOp, let acc = accumulator else { return }
        let rhs = Double(display) ?? 0
        expression = "\(Self.format(acc)) \(op.rawValue) \(Self.format(rhs)) ="
        if let result = Self.apply(op, acc, rhs) {
            display = Self.format(result)
            accumulator = nil
            pendingOp = nil
            shouldResetDisplay = true
        } else {
            setError()
        }
    }

    public mutating func clear() {
        if display != "0" && !shouldResetDisplay {
            display = "0"
        } else {
            clearAll()
        }
    }

    public mutating func clearAll() {
        display = "0"
        expression = ""
        accumulator = nil
        pendingOp = nil
        shouldResetDisplay = false
    }

    /// Handles a keyboard character or control key. Returns true if consumed.
    @discardableResult
    public mutating func handleKey(_ key: String) -> Bool {
        switch key {
        case "0", "1", "2", "3", "4", "5", "6", "7", "8", "9":
            inputDigit(key)
            return true
        case ".", ",":
            inputDecimal()
            return true
        case "+":
            selectOperator(.add)
            return true
        case "-":
            selectOperator(.subtract)
            return true
        case "*", "x", "X":
            selectOperator(.multiply)
            return true
        case "/":
            selectOperator(.divide)
            return true
        case "%":
            percent()
            return true
        case "=", "\r", "\n":
            evaluate()
            return true
        case "\u{7f}", "\u{08}":
            backspace()
            return true
        case "c", "C":
            clear()
            return true
        default:
            return false
        }
    }

    private mutating func setError() {
        display = "Error"
        expression = ""
        accumulator = nil
        pendingOp = nil
        shouldResetDisplay = true
    }

    private static func apply(_ op: CalculatorOp, _ lhs: Double, _ rhs: Double) -> Double? {
        let res: Double
        switch op {
        case .add: res = lhs + rhs
        case .subtract: res = lhs - rhs
        case .multiply: res = lhs * rhs
        case .divide:
            guard rhs != 0 else { return nil }
            res = lhs / rhs
        }
        return res.isFinite ? res : nil
    }

    public static func format(_ value: Double) -> String {
        if !value.isFinite { return "Error" }
        let normalized = abs(value) < 1e-12 ? 0.0 : value
        if normalized == floor(normalized) && abs(normalized) < 1e12 {
            return String(format: "%.0f", normalized)
        }
        let formatted = String(format: "%.10g", normalized)
        return formatted
    }
}

public struct AppUpdateInfo: Equatable, Sendable {
    public let version: String
    public let downloadURL: String
    public let releaseURL: String
    public let notes: String

    public init(version: String, downloadURL: String, releaseURL: String, notes: String = "") {
        self.version = version
        self.downloadURL = downloadURL
        self.releaseURL = releaseURL
        self.notes = notes
    }
}

public enum AppUpdateHelper {
    public static var preferredAssetArch: String {
        #if arch(x86_64)
        return "x86_64"
        #else
        return "arm64"
        #endif
    }

    public static func normalizeVersion(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "^[vV]", with: "", options: .regularExpression)
    }

    /// Returns true if `candidate` is strictly newer than `current` using numeric semver comparison.
    public static func isNewerVersion(_ candidate: String, than current: String) -> Bool {
        let lhs = normalizeVersion(candidate).split(separator: ".").map { Int($0) ?? 0 }
        let rhs = normalizeVersion(current).split(separator: ".").map { Int($0) ?? 0 }
        let count = max(lhs.count, rhs.count)
        guard count > 0 else { return false }
        for i in 0..<count {
            let a = i < lhs.count ? lhs[i] : 0
            let b = i < rhs.count ? rhs[i] : 0
            if a != b { return a > b }
        }
        return false
    }

    /// Parses GitHub `/releases/latest` JSON and returns an update if newer and a matching DMG asset exists.
    public static func parseLatestReleaseJSON(
        _ data: Data,
        currentVersion: String,
        arch: String = preferredAssetArch
    ) -> AppUpdateInfo? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = root["tag_name"] as? String else {
            return nil
        }
        let cleanVersion = normalizeVersion(tag)
        guard isNewerVersion(cleanVersion, than: currentVersion) else { return nil }

        let assets = (root["assets"] as? [[String: Any]]) ?? []
        let dmgAssets: [(name: String, url: String)] = assets.compactMap { asset in
            guard let name = asset["name"] as? String,
                  let url = asset["browser_download_url"] as? String,
                  name.lowercased().hasSuffix(".dmg") else { return nil }
            return (name, url)
        }

        let matched = dmgAssets.first(where: { $0.name.lowercased().contains(arch.lowercased()) })
            ?? dmgAssets.first(where: { $0.name.lowercased().contains("universal") })
            ?? (arch == "arm64" ? dmgAssets.first : nil)

        guard let asset = matched else { return nil }
        let releaseURL = (root["html_url"] as? String) ?? "https://github.com/gibsmon/bettermac/releases"
        let notes = ((root["body"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return AppUpdateInfo(version: cleanVersion, downloadURL: asset.url, releaseURL: releaseURL, notes: notes)
    }
}
