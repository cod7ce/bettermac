import AppKit
import ApplicationServices
import CoreWLAN
import Darwin
import Foundation
import IOBluetooth
import IOKit.ps
@preconcurrency import ScreenCaptureKit
import ServiceManagement
import SmoothMacCore

@_silgen_name("CGSMainConnectionID")
private func CGSMainConnectionID() -> Int32

@_silgen_name("CGSCopyManagedDisplaySpaces")
private func CGSCopyManagedDisplaySpaces(_ conn: Int32) -> CFArray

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

// MARK: - Background System Probes (non-blocking)

enum SystemProbes {
    static func runProcess(_ path: String, _ args: [String]) -> String {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: path)
        task.arguments = args
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        } catch {
            return ""
        }
    }

    static func batteryInfo() -> (percent: Int, charging: Bool) {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else {
            return (100, false)
        }
        for source in sources {
            guard let desc = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any] else {
                continue
            }
            if let cap = desc[kIOPSCurrentCapacityKey as String] as? Int,
               let maxCap = desc[kIOPSMaxCapacityKey as String] as? Int,
               maxCap > 0 {
                let pct = Int(round(Double(cap) / Double(maxCap) * 100.0))
                let isCharging = (desc[kIOPSIsChargingKey as String] as? Bool) ?? false
                let state = desc[kIOPSPowerSourceStateKey as String] as? String
                return (min(max(pct, 0), 100), isCharging || state == kIOPSACPowerValue)
            }
        }
        return (100, false)
    }

    static func wifiInfo() -> (connected: Bool, ssid: String) {
        guard let iface = CWWiFiClient.shared().interface() else {
            return (false, "Off")
        }
        let powered = iface.powerOn()
        if !powered {
            return (false, "Off")
        }
        if let ssid = iface.ssid(), !ssid.isEmpty {
            return (true, ssid)
        }
        // macOS 15 hides SSID without Location permission; rssiValue != 0 still confirms connection
        let connected = iface.rssiValue() != 0
        return (connected, connected ? "Connected" : "Disconnected")
    }

    static func bluetoothInfo() -> (on: Bool, devices: [BluetoothDeviceInfo]) {
        let powered = IOBluetoothHostController.default()?.powerState == kBluetoothHCIPowerStateON
        guard powered else { return (false, []) }
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        let devices: [BluetoothDeviceInfo] = paired.compactMap { dev in
            let addr = dev.addressString ?? ""
            let name = dev.name ?? dev.nameOrAddress ?? addr
            guard !addr.isEmpty, !name.isEmpty else { return nil }
            return BluetoothDeviceInfo(id: addr, name: name, isConnected: dev.isConnected())
        }
        .sorted { lhs, rhs in
            if lhs.isConnected != rhs.isConnected { return lhs.isConnected }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        return (true, devices)
    }

    static func toggleBluetoothDevice(address: String) {
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        guard let dev = paired.first(where: { $0.addressString == address }) else { return }
        if dev.isConnected() {
            dev.closeConnection()
        } else {
            dev.openConnection()
        }
    }

    static func memoryPercent() -> Double {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        let pageSize = UInt64(max(sysconf(_SC_PAGESIZE), 4096))
        let usedPages = UInt64(stats.active_count) + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
        let usedBytes = Double(usedPages * pageSize)
        let totalBytes = Double(ProcessInfo.processInfo.physicalMemory)
        guard totalBytes > 0 else { return 0 }
        return min(max((usedBytes / totalBytes) * 100.0, 0), 100)
    }

    static func volumeInfo() -> (percent: Int, muted: Bool) {
        let out = runProcess("/usr/bin/osascript", [
            "-e", "set v to get volume settings",
            "-e", "return (output volume of v as string) & \"|\" & (output muted of v as string)"
        ])
        let parts = out.split(separator: "|")
        if parts.count == 2, let vol = Int(parts[0]) {
            return (vol, parts[1] == "true")
        }
        return (50, false)
    }

    static func setVolume(_ percent: Int) {
        let clamped = min(max(percent, 0), 100)
        _ = runProcess("/usr/bin/osascript", ["-e", "set volume output volume \(clamped)"])
    }

    static func setMuted(_ muted: Bool) {
        _ = runProcess("/usr/bin/osascript", ["-e", "set volume output muted \(muted ? "true" : "false")"])
    }

    static func queryMedia(runningBundleIDs: Set<String>) -> MediaInfo {
        if runningBundleIDs.contains("com.spotify.client") {
            let out = runProcess("/usr/bin/osascript", [
                "-e", "tell application \"Spotify\"",
                "-e", "set st to (player state as string)",
                "-e", "if st is \"playing\" or st is \"paused\" then",
                "-e", "return st & \"|\" & (name of current track) & \"|\" & (artist of current track)",
                "-e", "end if",
                "-e", "end tell"
            ])
            let parts = out.split(separator: "|", maxSplits: 2).map(String.init)
            if parts.count == 3 {
                return MediaInfo(title: parts[1], artist: parts[2], source: "Spotify", isPlaying: parts[0] == "playing")
            }
        }
        if runningBundleIDs.contains("com.apple.Music") {
            let out = runProcess("/usr/bin/osascript", [
                "-e", "tell application \"Music\"",
                "-e", "set st to (player state as string)",
                "-e", "if st is \"playing\" or st is \"paused\" then",
                "-e", "return st & \"|\" & (name of current track) & \"|\" & (artist of current track)",
                "-e", "end if",
                "-e", "end tell"
            ])
            let parts = out.split(separator: "|", maxSplits: 2).map(String.init)
            if parts.count == 3 {
                return MediaInfo(title: parts[1], artist: parts[2], source: "Music", isPlaying: parts[0] == "playing")
            }
        }
        return MediaInfo()
    }

    static func controlMedia(source: String, command: String) {
        guard source == "Spotify" || source == "Music" else { return }
        _ = runProcess("/usr/bin/osascript", ["-e", "tell application \"\(source)\" to \(command)"])
    }

    static func scanInstalledApps() -> [LaunchableApp] {
        let fm = FileManager.default
        let dirs = [
            "/Applications",
            "/System/Applications",
            "/System/Applications/Utilities",
            NSHomeDirectory() + "/Applications"
        ]
        var seen = Set<String>()
        var result: [LaunchableApp] = []
        for dir in dirs {
            guard let items = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for item in items where item.hasSuffix(".app") {
                let fullPath = (dir as NSString).appendingPathComponent(item)
                let name = (item as NSString).deletingPathExtension
                if seen.insert(name.lowercased()).inserted {
                    result.append(LaunchableApp(name: name, bundlePath: fullPath))
                }
            }
        }
        return result.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

final class CPUMonitor: @unchecked Sendable {
    private var prevUser: UInt64 = 0
    private var prevSystem: UInt64 = 0
    private var prevIdle: UInt64 = 0
    private var prevNice: UInt64 = 0

    func samplePercent() -> Double {
        var cpuLoad = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let res = withUnsafeMutablePointer(to: &cpuLoad) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard res == KERN_SUCCESS else { return 0 }
        let user = UInt64(cpuLoad.cpu_ticks.0)
        let system = UInt64(cpuLoad.cpu_ticks.1)
        let idle = UInt64(cpuLoad.cpu_ticks.2)
        let nice = UInt64(cpuLoad.cpu_ticks.3)

        let dUser = user &- prevUser
        let dSystem = system &- prevSystem
        let dIdle = idle &- prevIdle
        let dNice = nice &- prevNice

        prevUser = user
        prevSystem = system
        prevIdle = idle
        prevNice = nice

        let total = dUser + dSystem + dIdle + dNice
        guard total > 0 else { return 0 }
        return min(max(Double(dUser + dSystem + dNice) / Double(total) * 100.0, 0), 100)
    }
}

final class NetworkSpeedMonitor: @unchecked Sendable {
    private var prevIn: UInt64 = 0
    private var prevOut: UInt64 = 0
    private var prevTime: TimeInterval = 0

    func sample() -> (down: Double, up: Double) {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return (0, 0) }
        defer { freeifaddrs(ifaddr) }

        var totalIn: UInt64 = 0
        var totalOut: UInt64 = 0
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let current = cursor {
            let flags = Int32(current.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0
            if isUp && !isLoopback,
               let addr = current.pointee.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_LINK),
               let dataPtr = current.pointee.ifa_data {
                let data = dataPtr.assumingMemoryBound(to: if_data.self).pointee
                totalIn &+= UInt64(data.ifi_ibytes)
                totalOut &+= UInt64(data.ifi_obytes)
            }
            cursor = current.pointee.ifa_next
        }

        let now = Date().timeIntervalSinceReferenceDate
        defer {
            prevIn = totalIn
            prevOut = totalOut
            prevTime = now
        }
        guard prevTime > 0 else { return (0, 0) }
        let dt = now - prevTime
        guard dt > 0.2 else { return (0, 0) }

        let dIn = totalIn >= prevIn ? Double(totalIn - prevIn) : 0
        let dOut = totalOut >= prevOut ? Double(totalOut - prevOut) : 0
        return (dIn / dt, dOut / dt)
    }
}

final class TopEdgeGuard: @unchecked Sendable {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private(set) var isActive: Bool = false

    /// Intercepts mouse movement at HID level before WindowServer sees y=0, preventing Menu Bar hover drop.
    func start() -> Bool {
        guard !isActive else { return true }
        let trusted = AXIsProcessTrusted()
        guard trusted else {
            let opts = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(opts)
            return false
        }

        let mask = CGEventMask(
            (1 << CGEventType.mouseMoved.rawValue) |
            (1 << CGEventType.leftMouseDragged.rawValue) |
            (1 << CGEventType.rightMouseDragged.rawValue)
        )

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let userInfo {
                    let guardObj = Unmanaged<TopEdgeGuard>.fromOpaque(userInfo).takeUnretainedValue()
                    if let tap = guardObj.eventTap {
                        CGEvent.tapEnable(tap: tap, enable: true)
                    }
                }
                return Unmanaged.passUnretained(event)
            }

            let margin: CGFloat = 6.0
            let loc = event.location
            let deltaY = event.getDoubleValueField(.mouseEventDeltaY)
            let predictedY = loc.y + CGFloat(deltaY)

            if loc.y < margin || predictedY < margin {
                let clamped = CGPoint(x: loc.x, y: margin)
                event.location = clamped
                event.setDoubleValueField(.mouseEventDeltaY, value: 0)
                CGWarpMouseCursorPosition(clamped)
                return Unmanaged.passUnretained(event)
            }
            return Unmanaged.passUnretained(event)
        }

        let tap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: refcon
        ) ?? CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: refcon
        )

        guard let tap else { return false }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.eventTap = tap
        self.runLoopSource = source
        self.isActive = true
        return true
    }

    func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        isActive = false
    }
}

final class GlobalArrowChordMonitor: @unchecked Sendable {
    private var timer: Timer?
    private var wasBothDown = false
    private let onTrigger: @MainActor () -> Void

    init(onTrigger: @escaping @MainActor () -> Void) {
        self.onTrigger = onTrigger
    }

    @MainActor
    func start() {
        guard timer == nil else { return }
        // Poll hardware keyState at 25Hz: works globally across all apps without CGEventTap/Input Monitoring fragility.
        timer = Timer.scheduledTimer(withTimeInterval: 0.04, repeats: true) { [weak self] _ in
            let leftDown = CGEventSource.keyState(.combinedSessionState, key: ArrowChordDetector.leftArrowKeyCode)
            let rightDown = CGEventSource.keyState(.combinedSessionState, key: ArrowChordDetector.rightArrowKeyCode)
            let bothDown = leftDown && rightDown
            Task { @MainActor [weak self] in
                guard let self else { return }
                if bothDown && !self.wasBothDown {
                    self.wasBothDown = true
                    self.onTrigger()
                } else if !bothDown {
                    self.wasBothDown = false
                }
            }
        }
    }

    @MainActor
    func stop() {
        timer?.invalidate()
        timer = nil
        wasBothDown = false
    }
}

// MARK: - Nearby Bluetooth Scanner

@MainActor
final class BluetoothScanner: NSObject, IOBluetoothDeviceInquiryDelegate {
    private var inquiry: IOBluetoothDeviceInquiry?
    private var discoveredByAddress: [String: BluetoothDeviceInfo] = [:]
    private var isScanning: Bool = false
    var onUpdate: (([BluetoothDeviceInfo], Bool) -> Void)?

    func startScan() {
        stopScan()
        discoveredByAddress = [:]
        guard IOBluetoothHostController.default()?.powerState == kBluetoothHCIPowerStateON else {
            onUpdate?([], false)
            return
        }
        isScanning = true
        emitCurrent()
        let inq = IOBluetoothDeviceInquiry(delegate: self)
        inq?.inquiryLength = 8
        inq?.updateNewDeviceNames = true
        self.inquiry = inq
        let status = inq?.start() ?? kIOReturnError
        if status != kIOReturnSuccess {
            isScanning = false
            emitCurrent()
        }
    }

    func stopScan() {
        inquiry?.stop()
        inquiry = nil
        isScanning = false
    }

    func refreshConnected() {
        emitCurrent()
    }

    private func emitCurrent() {
        var merged = discoveredByAddress
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        for dev in paired where dev.isConnected() {
            let addr = dev.addressString ?? ""
            let name = dev.name ?? dev.nameOrAddress ?? addr
            guard !addr.isEmpty, !name.isEmpty else { continue }
            merged[addr] = BluetoothDeviceInfo(id: addr, name: name, isConnected: true, isPaired: true)
        }
        let sorted = merged.values.sorted { lhs, rhs in
            if lhs.isConnected != rhs.isConnected { return lhs.isConnected }
            if lhs.isPaired != rhs.isPaired { return lhs.isPaired }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        onUpdate?(sorted, isScanning)
    }

    private func record(_ info: BluetoothDeviceInfo) {
        discoveredByAddress[info.id] = info
        emitCurrent()
    }

    private nonisolated static func makeInfo(from device: IOBluetoothDevice?) -> BluetoothDeviceInfo? {
        guard let device,
              let addr = device.addressString, !addr.isEmpty else { return nil }
        let rawName = (device.name ?? device.nameOrAddress ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let displayName = rawName.isEmpty ? addr : rawName
        return BluetoothDeviceInfo(
            id: addr,
            name: displayName,
            isConnected: device.isConnected(),
            isPaired: device.isPaired()
        )
    }

    nonisolated func deviceInquiryDeviceFound(_ sender: IOBluetoothDeviceInquiry!, device: IOBluetoothDevice!) {
        guard let info = Self.makeInfo(from: device) else { return }
        Task { @MainActor [weak self] in
            self?.record(info)
        }
    }

    nonisolated func deviceInquiryDeviceNameUpdated(_ sender: IOBluetoothDeviceInquiry!, device: IOBluetoothDevice!, devicesRemaining: UInt32) {
        guard let info = Self.makeInfo(from: device) else { return }
        Task { @MainActor [weak self] in
            self?.record(info)
        }
    }

    nonisolated func deviceInquiryComplete(_ sender: IOBluetoothDeviceInquiry!, error: IOReturn, aborted: Bool) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isScanning = false
            self.inquiry = nil
            self.emitCurrent()
        }
    }
}

// MARK: - Main App Store

@MainActor
final class SmoothStore: ObservableObject {
    @Published var theme: GlassTheme = .dark
    @Published var dockMode: DockMode = .pinned
    @Published var topBarStyle: TopBarStyle = .smartNotch
    @Published var isDockVisible: Bool = true
    @Published var activePopover: ActivePopover? = nil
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
    @Published var prayerCity: String = "Jakarta"
    @Published var prayerSchedule: PrayerSchedule? = nil
    @Published var prayerLoading: Bool = false
    @Published var nowMinutes: Int = 0
    @Published var installedApps: [LaunchableApp] = []
    @Published var media = MediaInfo()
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
    @Published var screenshotTarget: ScreenshotTarget = .desktop
    @Published var isAccessibilityGranted: Bool = false
    @Published var accessibilityHint: String? = nil
    @Published var currentAppVersion: String = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.0.3"
    @Published var availableUpdate: AppUpdateInfo? = nil
    @Published var updateStatus: String = ""
    @Published var isCheckingUpdate: Bool = false
    @Published var isInstallingUpdate: Bool = false

    // Quick countdown timer (Dynamic Island style)
    @Published var timerRemaining: Int = 0
    @Published var timerRunning: Bool = false

    private let pinnedKey = "SmoothMac.pinnedBundleIDs"
    private let themeKey = "SmoothMac.theme"
    private let dockModeKey = "SmoothMac.dockMode"
    private let topBarStyleKey = "SmoothMac.topBarStyle"
    private let scratchpadKey = "SmoothMac.scratchpad"
    private let prayerCityKey = "SmoothMac.prayerCity"
    private let showPrayerKey = "BetterMac.showPrayerTimes"
    private let screenshotTargetKey = "BetterMac.screenshotTarget"
    private let desktopNamesKey = "SmoothMac.desktopNames"
    private let launchAtLoginInitKey = "SmoothMac.launchAtLoginInitialized"
    private var pinnedBundleIDs: [String] = []
    private let cpuMonitor = CPUMonitor()
    private let netMonitor = NetworkSpeedMonitor()
    private let topEdgeGuard = TopEdgeGuard()
    private let bluetoothScanner = BluetoothScanner()
    private var chordDetector = ArrowChordDetector()
    private var globalChordMonitor: GlobalArrowChordMonitor?
    private var hoverOpenTask: Task<Void, Never>?
    private var hoverCloseTask: Task<Void, Never>?
    private var isPointerInPreviewCard: Bool = false
    private var isPointerOnDockIcon: Bool = false
    var onDockVisibilityChanged: ((Bool) -> Void)?
    var onDockPopoverChanged: ((Bool) -> Void)?
    var onNotchMenuChanged: ((Bool) -> Void)?
    var onNotchStyleChanged: ((TopBarStyle) -> Void)?
    let vpn = VPNController()
    let remote = RemoteController()
    var onNotchKeyboardFocusChanged: ((Bool) -> Void)?
    var onLauncherFocusChanged: ((Bool) -> Void)?
    private var pollTimer: Timer?
    private var clockTimer: Timer?
    private var updateTimer: Timer?
    private let probeQueue = DispatchQueue(label: "com.smoothmac.probes", qos: .utility)

    init() {
        Self.migrateLegacyDefaultsIfNeeded()
        if let savedTheme = UserDefaults.standard.string(forKey: themeKey),
           let parsed = GlassTheme(rawValue: savedTheme) {
            self.theme = parsed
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
        if let savedCity = UserDefaults.standard.string(forKey: prayerCityKey), !savedCity.isEmpty {
            self.prayerCity = savedCity
        }
        if UserDefaults.standard.object(forKey: showPrayerKey) != nil {
            self.showPrayerTimes = UserDefaults.standard.bool(forKey: showPrayerKey)
        }
        if let savedTarget = UserDefaults.standard.string(forKey: screenshotTargetKey),
           let parsedTarget = ScreenshotTarget(rawValue: savedTarget) {
            self.screenshotTarget = parsedTarget
        }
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

    func toggleShowPrayerTimes() {
        showPrayerTimes.toggle()
        UserDefaults.standard.set(showPrayerTimes, forKey: showPrayerKey)
        if !showPrayerTimes && activeNotchUtility == .prayer {
            closeNotchMenu()
        } else if showPrayerTimes && prayerSchedule == nil {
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

    // MARK: - Desktop / Spaces Control

    var currentDesktopIndex: Int {
        desktopSpaces.first(where: \.isCurrent)?.index ?? 1
    }

    var currentDesktopName: String? {
        guard let current = desktopSpaces.first(where: \.isCurrent) else { return nil }
        let custom = desktopCustomNames[String(current.id)]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return custom.isEmpty ? nil : custom
    }

    func desktopName(for space: DesktopSpace) -> String {
        let custom = desktopCustomNames[String(space.id)]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return custom.isEmpty ? space.label : custom
    }

    func setDesktopName(_ name: String, for spaceID: Int) {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty {
            desktopCustomNames.removeValue(forKey: String(spaceID))
        } else {
            desktopCustomNames[String(spaceID)] = cleaned
        }
        UserDefaults.standard.set(desktopCustomNames, forKey: desktopNamesKey)
    }

    func setPopoverKeyboardFocus(_ needsKeyboard: Bool) {
        onLauncherFocusChanged?(needsKeyboard)
    }

    func refreshDesktopSpaces() {
        // Read live in-memory Spaces directly from WindowServer (instant, no stale plist lag)
        let monitors = (CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]]) ?? []
        self.desktopSpaces = SpacesParser.parse(monitors: monitors)
    }

    func switchDesktopPrevious() {
        sendControlKey(keyCode: 123) // Ctrl + Left
        scheduleSpacesRefresh()
    }

    func switchDesktopNext() {
        sendControlKey(keyCode: 124) // Ctrl + Right
        scheduleSpacesRefresh()
    }

    func switchToDesktop(index targetIndex: Int) {
        let current = currentDesktopIndex
        guard targetIndex != current else { return }
        let steps = abs(targetIndex - current)
        let keyCode: CGKeyCode = targetIndex > current ? 124 : 123
        closePopover()
        Task { @MainActor [weak self] in
            for i in 0..<steps {
                if i > 0 { try? await Task.sleep(nanoseconds: 220_000_000) }
                self?.sendControlKey(keyCode: keyCode)
            }
            try? await Task.sleep(nanoseconds: 350_000_000)
            self?.refreshDesktopSpaces()
        }
    }

    func openMissionControl() {
        closePopover()
        let url = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    func addDesktopSpace() {
        closePopover()
        let url = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())

        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 650_000_000)
            guard let self else { return }
            if let dockApp = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first {
                let axDock = AXUIElementCreateApplication(dockApp.processIdentifier)
                if let addBtn = Self.findAddDesktopButton(in: axDock, depth: 0) {
                    _ = AXUIElementPerformAction(addBtn, kAXPressAction as CFString)
                    try? await Task.sleep(nanoseconds: 350_000_000)
                    self.sendPlainKey(keyCode: 53) // Escape to close Mission Control
                }
            }
            try? await Task.sleep(nanoseconds: 450_000_000)
            self.refreshDesktopSpaces()
        }
    }

    func deleteDesktopSpace(atIndex index: Int) {
        guard desktopSpaces.count > 1, index >= 1 else { return }
        closePopover()
        let url = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())

        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 650_000_000)
            guard let self else { return }
            if let dockApp = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first {
                let axDock = AXUIElementCreateApplication(dockApp.processIdentifier)
                let desktopButtons = Self.findDesktopButtons(in: axDock, depth: 0)
                if index - 1 < desktopButtons.count {
                    let target = desktopButtons[index - 1]
                    _ = AXUIElementPerformAction(target, "AXRemoveDesktop" as CFString)
                    try? await Task.sleep(nanoseconds: 350_000_000)
                    self.sendPlainKey(keyCode: 53) // Escape to close Mission Control
                }
            }
            try? await Task.sleep(nanoseconds: 500_000_000)
            self.refreshDesktopSpaces()
        }
    }

    private static func axString(_ el: AXUIElement, _ attr: String) -> String {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &ref) == .success,
              let str = ref as? String else { return "" }
        return str
    }

    private static func axChildren(_ el: AXUIElement) -> [AXUIElement] {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXChildrenAttribute as CFString, &ref) == .success,
              let list = ref as? [AXUIElement] else { return [] }
        return list
    }

    private static func findAddDesktopButton(in element: AXUIElement, depth: Int) -> AXUIElement? {
        guard depth < 8 else { return nil }
        let role = axString(element, kAXRoleAttribute)
        if role == "AXButton" {
            let desc = axString(element, kAXDescriptionAttribute).lowercased()
            let id = axString(element, "AXIdentifier").lowercased()
            if desc.contains("add desktop") || desc.contains("tambah desktop") || id.contains("add") {
                return element
            }
        }
        for child in axChildren(element) {
            if let found = findAddDesktopButton(in: child, depth: depth + 1) {
                return found
            }
        }
        return nil
    }

    private static func findDesktopButtons(in element: AXUIElement, depth: Int) -> [AXUIElement] {
        guard depth < 8 else { return [] }
        let role = axString(element, kAXRoleAttribute)
        if role == "AXList" {
            let children = axChildren(element)
            let buttons = children.filter { child in
                var actionsRef: CFArray?
                guard AXUIElementCopyActionNames(child, &actionsRef) == .success,
                      let actions = actionsRef as? [String] else { return false }
                return actions.contains("AXRemoveDesktop")
            }
            if !buttons.isEmpty { return buttons }
        }
        for child in axChildren(element) {
            let found = findDesktopButtons(in: child, depth: depth + 1)
            if !found.isEmpty { return found }
        }
        return []
    }

    private func sendControlKey(keyCode: CGKeyCode) {
        guard let src = CGEventSource(stateID: .hidSystemState) else { return }
        // MacBook arrow keys require Control + SecondaryFn + NumericPad flags for SymbolicHotKeys (79/81)
        let arrowFlags: CGEventFlags = [.maskControl, .maskSecondaryFn, .maskNumericPad]
        let ctrlDown = CGEvent(keyboardEventSource: src, virtualKey: 59, keyDown: true)
        let keyDown = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: true)
        let keyUp = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false)
        let ctrlUp = CGEvent(keyboardEventSource: src, virtualKey: 59, keyDown: false)

        ctrlDown?.flags = .maskControl
        keyDown?.flags = arrowFlags
        keyUp?.flags = arrowFlags
        ctrlUp?.flags = []

        ctrlDown?.post(tap: .cgSessionEventTap)
        keyDown?.post(tap: .cgSessionEventTap)
        keyUp?.post(tap: .cgSessionEventTap)
        ctrlUp?.post(tap: .cgSessionEventTap)
    }

    private func sendPlainKey(keyCode: CGKeyCode) {
        guard let src = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false) else {
            return
        }
        down.post(tap: .cgSessionEventTap)
        up.post(tap: .cgSessionEventTap)
    }

    private func scheduleSpacesRefresh() {
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 450_000_000)
            self?.refreshDesktopSpaces()
        }
    }

    private static func migrateLegacyDefaultsIfNeeded() {
        let migratedKey = "BetterMac.migratedFromSmoothMac"
        guard !UserDefaults.standard.bool(forKey: migratedKey),
              let legacy = UserDefaults(suiteName: "com.smoothmac.dock") else {
            return
        }
        for (key, value) in legacy.dictionaryRepresentation() where key.hasPrefix("SmoothMac.") {
            if UserDefaults.standard.object(forKey: key) == nil {
                UserDefaults.standard.set(value, forKey: key)
            }
        }
        UserDefaults.standard.set(true, forKey: migratedKey)
    }

    private func setupLaunchAtLogin() {
        let service = SMAppService.mainApp
        if !UserDefaults.standard.bool(forKey: launchAtLoginInitKey) {
            UserDefaults.standard.set(true, forKey: launchAtLoginInitKey)
            try? service.register()
        }
        launchAtLogin = (service.status == .enabled)
    }

    func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        if service.status == .enabled {
            try? service.unregister()
        } else {
            try? service.register()
        }
        launchAtLogin = (service.status == .enabled)
    }

    // MARK: - Jadwal Sholat (Aladhan Public API - Kemenag RI method=20)

    var nextPrayerInfo: (entry: PrayerTimeEntry, remainingMinutes: Int)? {
        guard let entries = prayerSchedule?.entries else { return nil }
        return PrayerHelper.nextPrayer(in: entries, nowMinutes: nowMinutes)
    }

    func setPrayerCity(_ city: String) {
        let cleaned = city.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        prayerCity = cleaned
        UserDefaults.standard.set(cleaned, forKey: prayerCityKey)
        fetchPrayerTimes()
    }

    func fetchPrayerTimes() {
        let city = prayerCity
        prayerLoading = true
        Task { [weak self] in
            let encoded = city.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "Jakarta"
            guard let url = URL(string: "https://api.aladhan.com/v1/timingsByCity?city=\(encoded)&country=Indonesia&method=20") else {
                await MainActor.run { self?.prayerLoading = false }
                return
            }
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                let schedule = Self.parseAladhanResponse(data: data, city: city)
                await MainActor.run {
                    if let schedule {
                        self?.prayerSchedule = schedule
                    }
                    self?.prayerLoading = false
                }
            } catch {
                await MainActor.run {
                    self?.prayerLoading = false
                }
            }
        }
    }

    private static nonisolated func parseAladhanResponse(data: Data, city: String) -> PrayerSchedule? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataObj = json["data"] as? [String: Any],
              let timings = dataObj["timings"] as? [String: String] else {
            return nil
        }

        let orderedKeys: [(key: String, label: String)] = [
            ("Fajr", "Fajr"),
            ("Dhuhr", "Dhuhr"),
            ("Asr", "Asr"),
            ("Maghrib", "Maghrib"),
            ("Isha", "Isha")
        ]

        var entries: [PrayerTimeEntry] = []
        for item in orderedKeys {
            guard let raw = timings[item.key],
                  let mins = PrayerHelper.parseMinutes(raw) else { continue }
            let cleanTime = raw.split(separator: " ").first.map(String.init) ?? raw
            entries.append(PrayerTimeEntry(id: item.key, name: item.label, time: cleanTime, minutesFromMidnight: mins))
        }
        guard !entries.isEmpty else { return nil }

        var hijriStr = ""
        if let dateObj = dataObj["date"] as? [String: Any],
           let hijri = dateObj["hijri"] as? [String: Any],
           let day = hijri["day"] as? String,
           let monthObj = hijri["month"] as? [String: Any],
           let monthEn = monthObj["en"] as? String,
           let year = hijri["year"] as? String {
            hijriStr = "\(day) \(monthEn) \(year) H"
        }

        return PrayerSchedule(city: city, hijriDate: hijriStr, entries: entries)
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
        if activeNotchUtility == utility {
            closeNotchMenu()
        } else {
            activeNotchMenuID = nil
            activeNotchMenuTitle = ""
            activeSubMenuItems = []
            activeNotchUtility = utility
            onNotchMenuChanged?(true)
            onNotchKeyboardFocusChanged?(utility == .scratchpad || utility == .vpn || utility == .remote)
        }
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

    private func processArrowKey(code: UInt16, isDown: Bool) {
        if chordDetector.handle(keyCode: code, isDown: isDown) {
            toggleDockVisibility()
        }
    }

    func toggleTheme() {
        theme = (theme == .dark) ? .light : .dark
        UserDefaults.standard.set(theme.rawValue, forKey: themeKey)
    }

    func togglePopover(_ target: ActivePopover, anchorX: CGFloat? = nil) {
        if activePopover == target {
            activePopover = nil
        } else {
            popoverAnchorX = anchorX
            activePopover = target
        }
        onDockPopoverChanged?(activePopover != nil)
        onLauncherFocusChanged?(activePopover == .launcher || activePopover == .calculator)
    }

    func closePopover() {
        activePopover = nil
        onDockPopoverChanged?(false)
        onLauncherFocusChanged?(false)
    }

    // MARK: - Apps

    private func setupWorkspaceObservers() {
        let nc = NSWorkspace.shared.notificationCenter
        let names: [NSNotification.Name] = [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification
        ]
        for name in names {
            nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.refreshApps()
                }
            }
        }
        nc.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.refreshDesktopSpaces()
            }
        }
    }

    func refreshApps() {
        let workspace = NSWorkspace.shared
        let running = workspace.runningApplications.filter {
            $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier
        }
        let runningByID = Dictionary(uniqueKeysWithValues: running.compactMap { app -> (String, NSRunningApplication)? in
            guard let bid = app.bundleIdentifier else { return nil }
            return (bid, app)
        })

        var items: [DockAppItem] = []
        var included = Set<String>()

        for bid in pinnedBundleIDs {
            if let runningApp = runningByID[bid] {
                let icon = runningApp.icon ?? NSImage(named: NSImage.applicationIconName) ?? NSImage()
                items.append(DockAppItem(
                    id: bid,
                    bundleIdentifier: bid,
                    name: runningApp.localizedName ?? bid,
                    bundleURL: runningApp.bundleURL,
                    icon: icon,
                    isRunning: true,
                    isActive: runningApp.isActive,
                    isPinned: true
                ))
                included.insert(bid)
            } else if let url = workspace.urlForApplication(withBundleIdentifier: bid) {
                let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
                let icon = workspace.icon(forFile: url.path)
                items.append(DockAppItem(
                    id: bid,
                    bundleIdentifier: bid,
                    name: name,
                    bundleURL: url,
                    icon: icon,
                    isRunning: false,
                    isActive: false,
                    isPinned: true
                ))
                included.insert(bid)
            }
        }

        for app in running {
            guard let bid = app.bundleIdentifier, !included.contains(bid) else { continue }
            let icon = app.icon ?? NSImage(named: NSImage.applicationIconName) ?? NSImage()
            items.append(DockAppItem(
                id: bid,
                bundleIdentifier: bid,
                name: app.localizedName ?? bid,
                bundleURL: app.bundleURL,
                icon: icon,
                isRunning: true,
                isActive: app.isActive,
                isPinned: false
            ))
            included.insert(bid)
        }

        self.dockApps = items
        refreshTrayApps()
        refreshActiveAppMenus()
    }

    func refreshActiveAppMenus() {
        guard let frontApp = NSWorkspace.shared.frontmostApplication,
              frontApp.bundleIdentifier != Bundle.main.bundleIdentifier else {
            return
        }
        let appName = frontApp.localizedName ?? "Finder"
        self.activeAppName = appName
        self.activeAppIcon = frontApp.icon

        if AXIsProcessTrusted() {
            let axApp = AXUIElementCreateApplication(frontApp.processIdentifier)
            var menuBarRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(axApp, kAXMenuBarAttribute as CFString, &menuBarRef) == .success,
               let menuBar = menuBarRef {
                var childrenRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(menuBar as! AXUIElement, kAXChildrenAttribute as CFString, &childrenRef) == .success,
                   let children = childrenRef as? [AXUIElement] {
                    var parsed: [AppMenuItem] = []
                    for (idx, child) in children.enumerated() {
                        var titleRef: CFTypeRef?
                        AXUIElementCopyAttributeValue(child, kAXTitleAttribute as CFString, &titleRef)
                        let rawTitle = (titleRef as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                        // Skip the Apple icon menu (index 0) and empty separators
                        if idx == 0 || rawTitle.isEmpty || rawTitle == "Apple" { continue }
                        parsed.append(AppMenuItem(
                            id: idx,
                            title: rawTitle,
                            isAppName: parsed.isEmpty,
                            axElement: child
                        ))
                    }
                    if !parsed.isEmpty {
                        let split = MenuSplitHelper.splitAroundNotch(parsed)
                        self.leftMenuItems = split.left
                        self.rightMenuItems = split.right
                        return
                    }
                }
            }
        }

        // Fallback when Accessibility permission is not yet active
        self.leftMenuItems = [AppMenuItem(id: 0, title: appName, isAppName: true, axElement: nil)]
        self.rightMenuItems = [AppMenuItem(id: 1, title: "Enable Accessibility", isAppName: false, axElement: nil)]
    }

    func triggerMenuItem(_ item: AppMenuItem) {
        if activeNotchMenuID == item.id {
            closeNotchMenu()
            return
        }
        guard let el = item.axElement else {
            if item.title == "Enable Accessibility" {
                let opts = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
                _ = AXIsProcessTrustedWithOptions(opts)
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                    NSWorkspace.shared.open(url)
                }
            }
            return
        }

        // Read submenu items directly via AX without triggering macOS native top bar
        var childrenRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXChildrenAttribute as CFString, &childrenRef) == .success,
              let children = childrenRef as? [AXUIElement],
              let axMenu = children.first else {
            return
        }

        var itemsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axMenu, kAXChildrenAttribute as CFString, &itemsRef) == .success,
              let axItems = itemsRef as? [AXUIElement] else {
            return
        }

        var parsed: [AppSubMenuItem] = []
        for (idx, subEl) in axItems.enumerated() {
            var titleRef: CFTypeRef?
            AXUIElementCopyAttributeValue(subEl, kAXTitleAttribute as CFString, &titleRef)
            let title = (titleRef as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            if title.isEmpty {
                if parsed.last?.isSeparator == false {
                    parsed.append(AppSubMenuItem(id: idx, title: "", shortcut: "", isSeparator: true, isEnabled: false, axElement: nil))
                }
                continue
            }

            var enabledRef: CFTypeRef?
            AXUIElementCopyAttributeValue(subEl, kAXEnabledAttribute as CFString, &enabledRef)
            let enabled = (enabledRef as? Bool) ?? true

            var cmdCharRef: CFTypeRef?
            AXUIElementCopyAttributeValue(subEl, "AXMenuItemCmdChar" as CFString, &cmdCharRef)
            let cmdChar = (cmdCharRef as? String) ?? ""

            var modRef: CFTypeRef?
            AXUIElementCopyAttributeValue(subEl, "AXMenuItemCmdModifiers" as CFString, &modRef)
            let modBits = (modRef as? Int) ?? 0
            let shortcut = Self.formatShortcut(char: cmdChar, modifiers: modBits)

            parsed.append(AppSubMenuItem(
                id: idx,
                title: title,
                shortcut: shortcut,
                isSeparator: false,
                isEnabled: enabled,
                axElement: subEl
            ))
        }

        if parsed.last?.isSeparator == true {
            parsed.removeLast()
        }

        activeNotchUtility = nil
        onNotchKeyboardFocusChanged?(false)
        activeNotchMenuID = item.id
        activeNotchMenuTitle = item.title
        activeSubMenuItems = parsed
        onNotchMenuChanged?(true)
    }

    func executeSubMenuItem(_ sub: AppSubMenuItem) {
        guard sub.isEnabled, let el = sub.axElement else { return }
        closeNotchMenu()
        _ = AXUIElementPerformAction(el, kAXPressAction as CFString)
    }

    private static func formatShortcut(char: String, modifiers: Int) -> String {
        guard !char.isEmpty else { return "" }
        // AXMenuItemCmdModifiers: bit0=Shift(1), bit1=Option(2), bit2=Control(4), bit3=NoCmd(8)
        var prefix = ""
        if (modifiers & 4) != 0 { prefix += "⌃" }
        if (modifiers & 2) != 0 { prefix += "⌥" }
        if (modifiers & 1) != 0 { prefix += "⇧" }
        if (modifiers & 8) == 0 { prefix += "⌘" }
        return prefix + char.uppercased()
    }

    func refreshTrayApps() {
        let statusLayer = Int(CGWindowLevelForKey(.statusWindow))
        let windowList = (CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]]) ?? []
        var pids = Set<pid_t>()
        for info in windowList {
            if let layer = info[kCGWindowLayer as String] as? Int,
               layer == statusLayer,
               let pid = info[kCGWindowOwnerPID as String] as? pid_t {
                pids.insert(pid)
            }
        }

        let workspace = NSWorkspace.shared
        var result: [TrayAppItem] = []
        for pid in pids {
            guard let app = NSRunningApplication(processIdentifier: pid) else { continue }
            guard TrayAppFilter.shouldInclude(bundleIdentifier: app.bundleIdentifier) else { continue }
            let name = app.localizedName ?? app.bundleIdentifier ?? "App (\(pid))"
            let icon: NSImage = {
                if let img = app.icon { return img }
                if let path = app.bundleURL?.path { return workspace.icon(forFile: path) }
                return NSImage(named: NSImage.applicationIconName) ?? NSImage()
            }()
            result.append(TrayAppItem(
                id: pid,
                pid: pid,
                bundleIdentifier: app.bundleIdentifier ?? "\(pid)",
                name: name,
                icon: icon
            ))
        }
        self.trayApps = result.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func openTrayApp(_ item: TrayAppItem) {
        // Try triggering its menu bar status item via Accessibility first
        if AXIsProcessTrusted() {
            let axApp = AXUIElementCreateApplication(item.pid)
            var extrasBarRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(axApp, "AXExtrasMenuBar" as CFString, &extrasBarRef) == .success,
               let extrasBar = extrasBarRef {
                var childrenRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(extrasBar as! AXUIElement, kAXChildrenAttribute as CFString, &childrenRef) == .success,
                   let children = childrenRef as? [AXUIElement],
                   let firstItem = children.first {
                    if AXUIElementPerformAction(firstItem, kAXPressAction as CFString) == .success {
                        closePopover()
                        return
                    }
                }
            }
        }
        // Fallback: activate the app or open its bundle
        if let app = NSRunningApplication(processIdentifier: item.pid) {
            app.unhide()
            if !app.activate(options: [.activateAllWindows]), let url = app.bundleURL {
                NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            }
        }
        closePopover()
    }

    func quitTrayApp(_ item: TrayAppItem) {
        if let app = NSRunningApplication(processIdentifier: item.pid) {
            app.terminate()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.refreshTrayApps()
        }
    }

    func activateOrLaunch(_ item: DockAppItem) {
        if let running = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == item.bundleIdentifier }) {
            let unminimized = unminimizeWindowsIfNeeded(pid: running.processIdentifier)
            if unminimized {
                running.unhide()
                running.activate(options: [.activateAllWindows])
                return
            }
            if running.isActive {
                running.hide()
                return
            }
            running.unhide()
            running.activate(options: [.activateAllWindows])
            // Trigger native reopen event (restores minimized windows even if AX is unavailable)
            if let url = running.bundleURL ?? item.bundleURL {
                let config = NSWorkspace.OpenConfiguration()
                config.activates = true
                NSWorkspace.shared.openApplication(at: url, configuration: config)
            }
            return
        }
        if let url = item.bundleURL {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    /// Unminimizes windows if all/any standard windows of `pid` are minimized in the Dock.
    /// Returns true if at least one minimized window was restored.
    private func unminimizeWindowsIfNeeded(pid: pid_t) -> Bool {
        guard AXIsProcessTrusted() else { return false }
        let axApp = AXUIElementCreateApplication(pid)
        var windowsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &windowsRef) == .success,
              let windows = windowsRef as? [AXUIElement], !windows.isEmpty else {
            return false
        }

        var visibleCount = 0
        var minimizedWindows: [AXUIElement] = []
        for win in windows {
            var minRef: CFTypeRef?
            let isMin = (AXUIElementCopyAttributeValue(win, kAXMinimizedAttribute as CFString, &minRef) == .success)
                && ((minRef as? Bool) == true)
            if isMin {
                minimizedWindows.append(win)
            } else {
                visibleCount += 1
            }
        }

        guard visibleCount == 0, !minimizedWindows.isEmpty else { return false }
        for win in minimizedWindows {
            AXUIElementSetAttributeValue(win, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            _ = AXUIElementPerformAction(win, kAXRaiseAction as CFString)
        }
        return true
    }

    func launchApp(atPath path: String) {
        let url = URL(fileURLWithPath: path)
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        closePopover()
    }

    func quitApp(_ item: DockAppItem) {
        if let running = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == item.bundleIdentifier }) {
            running.terminate()
        }
    }

    // MARK: - Hover Mini Window Preview

    func dockIconHoverEntered(app: DockAppItem, anchorX: CGFloat?) {
        hoverCloseTask?.cancel()
        hoverOpenTask?.cancel()
        isPointerOnDockIcon = true

        guard app.isRunning else {
            if activePopover == .windowPreview {
                closePopover()
            }
            return
        }

        // Do not interrupt an explicitly clicked popover (calendar, launcher, settings, etc.)
        if let current = activePopover, current != .windowPreview {
            return
        }

        let targetApp = app
        hoverOpenTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 170_000_000)
            guard !Task.isCancelled, let self else { return }
            self.showWindowPreviews(for: targetApp, anchorX: anchorX)
        }
    }

    func dockIconHoverExited() {
        isPointerOnDockIcon = false
        hoverOpenTask?.cancel()
        schedulePreviewCloseIfNeeded()
    }

    func previewCardHoverChanged(_ hovering: Bool) {
        isPointerInPreviewCard = hovering
        if hovering {
            hoverCloseTask?.cancel()
        } else {
            schedulePreviewCloseIfNeeded()
        }
    }

    private func schedulePreviewCloseIfNeeded() {
        hoverCloseTask?.cancel()
        hoverCloseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 260_000_000)
            guard !Task.isCancelled, let self else { return }
            if !self.isPointerOnDockIcon && !self.isPointerInPreviewCard && self.activePopover == .windowPreview {
                self.closePopover()
            }
        }
    }

    func requestScreenCapturePermission() {
        _ = CGRequestScreenCaptureAccess()
        hasScreenCapturePermission = CGPreflightScreenCaptureAccess()
    }

    private func showWindowPreviews(for app: DockAppItem, anchorX: CGFloat?) {
        guard let running = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == app.bundleIdentifier }) else {
            return
        }
        let pid = running.processIdentifier
        hasScreenCapturePermission = CGPreflightScreenCaptureAccess()

        var previews: [AppWindowPreview] = []

        // Read live AX windows for exact titles + raising/closing specific windows
        if AXIsProcessTrusted() {
            let axApp = AXUIElementCreateApplication(pid)
            var windowsRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &windowsRef) == .success,
               let axWindows = windowsRef as? [AXUIElement] {
                for (idx, axWin) in axWindows.enumerated() {
                    var sizeRef: CFTypeRef?
                    var size = CGSize.zero
                    if AXUIElementCopyAttributeValue(axWin, kAXSizeAttribute as CFString, &sizeRef) == .success,
                       let val = sizeRef {
                        AXValueGetValue(val as! AXValue, .cgSize, &size)
                    }
                    if size.width < 100 || size.height < 60 { continue }

                    var titleRef: CFTypeRef?
                    AXUIElementCopyAttributeValue(axWin, kAXTitleAttribute as CFString, &titleRef)
                    let rawTitle = (titleRef as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    let title = rawTitle.isEmpty ? "\(app.name) Window \(idx + 1)" : rawTitle

                    previews.append(AppWindowPreview(
                        id: "\(pid)-\(idx)",
                        windowID: nil,
                        pid: pid,
                        title: title,
                        appIcon: app.icon,
                        thumbnail: nil,
                        axWindow: axWin
                    ))
                }
            }
        }

        // Fallback if AX isn't granted or app exposes no AX windows: use CGWindowList
        if previews.isEmpty {
            let list = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
            for (idx, info) in list.enumerated() {
                guard let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t, ownerPID == pid,
                      let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                      let wid = info[kCGWindowNumber as String] as? CGWindowID else { continue }
                let rawTitle = (info[kCGWindowName as String] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let title = rawTitle.isEmpty ? app.name : rawTitle
                previews.append(AppWindowPreview(
                    id: "\(pid)-cg-\(idx)",
                    windowID: wid,
                    pid: pid,
                    title: title,
                    appIcon: app.icon,
                    thumbnail: nil,
                    axWindow: nil
                ))
            }
        }

        guard !previews.isEmpty else { return }

        hoveredAppName = app.name
        hoveredAppBundleID = app.bundleIdentifier
        hoveredWindows = Array(previews.prefix(5))
        popoverAnchorX = anchorX
        activePopover = .windowPreview
        onDockPopoverChanged?(true)

        // Capture live thumbnails asynchronously via ScreenCaptureKit if Screen Recording is allowed
        if hasScreenCapturePermission {
            let targetPID = pid
            let targetBundleID = app.bundleIdentifier
            Task { [weak self] in
                await self?.populateThumbnails(forPID: targetPID, bundleID: targetBundleID)
            }
        }
    }

    private static nonisolated func captureWindowImages(forPID pid: pid_t) async -> (byTitle: [String: CGImage], ordered: [CGImage]) {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false) else {
            return ([:], [])
        }
        let matching = content.windows.filter {
            $0.owningApplication?.processID == pid && $0.windowLayer == 0 && $0.frame.width >= 100 && $0.frame.height >= 60
        }
        guard !matching.isEmpty else { return ([:], []) }

        var byTitle: [String: CGImage] = [:]
        var ordered: [CGImage] = []

        for scWin in matching.prefix(5) {
            let filter = SCContentFilter(desktopIndependentWindow: scWin)
            let config = SCStreamConfiguration()
            config.width = 360
            config.height = 220
            config.showsCursor = false
            if let cgImg = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) {
                ordered.append(cgImg)
                if let t = scWin.title?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
                    byTitle[t] = cgImg
                }
            }
        }
        return (byTitle, ordered)
    }

    private func populateThumbnails(forPID pid: pid_t, bundleID: String) async {
        let result = await Self.captureWindowImages(forPID: pid)
        guard self.hoveredAppBundleID == bundleID, self.activePopover == .windowPreview else { return }
        for idx in self.hoveredWindows.indices {
            let title = self.hoveredWindows[idx].title
            if let exact = result.byTitle[title] {
                self.hoveredWindows[idx].thumbnail = NSImage(cgImage: exact, size: NSSize(width: 180, height: 110))
            } else if idx < result.ordered.count {
                self.hoveredWindows[idx].thumbnail = NSImage(cgImage: result.ordered[idx], size: NSSize(width: 180, height: 110))
            }
        }
    }

    func focusWindow(_ preview: AppWindowPreview) {
        if let axWin = preview.axWindow {
            AXUIElementSetAttributeValue(axWin, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            _ = AXUIElementPerformAction(axWin, kAXRaiseAction as CFString)
        }
        if let app = NSRunningApplication(processIdentifier: preview.pid) {
            app.unhide()
            app.activate(options: [.activateAllWindows])
        }
        closePopover()
    }

    func closeWindow(_ preview: AppWindowPreview) {
        if let axWin = preview.axWindow {
            var closeRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(axWin, kAXCloseButtonAttribute as CFString, &closeRef) == .success,
               let closeBtn = closeRef {
                _ = AXUIElementPerformAction(closeBtn as! AXUIElement, kAXPressAction as CFString)
            }
        }
        hoveredWindows.removeAll { $0.id == preview.id }
        if hoveredWindows.isEmpty {
            closePopover()
        }
    }

    func togglePin(_ item: DockAppItem) {
        if let idx = pinnedBundleIDs.firstIndex(of: item.bundleIdentifier) {
            pinnedBundleIDs.remove(at: idx)
        } else {
            pinnedBundleIDs.append(item.bundleIdentifier)
        }
        UserDefaults.standard.set(pinnedBundleIDs, forKey: pinnedKey)
        refreshApps()
    }

    private func loadInstalledApps() {
        probeQueue.async { [weak self] in
            let apps = SystemProbes.scanInstalledApps()
            Task { @MainActor [weak self] in
                self?.installedApps = apps
            }
        }
    }

    // MARK: - Media & Timer

    func mediaPlayPause() {
        let src = media.source.isEmpty ? "Music" : media.source
        probeQueue.async {
            SystemProbes.controlMedia(source: src, command: "playpause")
            Task { @MainActor [weak self] in
                self?.pollSystemState()
            }
        }
    }

    func mediaNext() {
        let src = media.source.isEmpty ? "Music" : media.source
        probeQueue.async {
            SystemProbes.controlMedia(source: src, command: "next track")
            Task { @MainActor [weak self] in
                self?.pollSystemState()
            }
        }
    }

    func mediaPrevious() {
        let src = media.source.isEmpty ? "Music" : media.source
        probeQueue.async {
            SystemProbes.controlMedia(source: src, command: "previous track")
            Task { @MainActor [weak self] in
                self?.pollSystemState()
            }
        }
    }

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

    // MARK: - Audio

    func setVolume(_ value: Int) {
        metrics.volumePercent = value
        if value > 0 && metrics.isMuted {
            metrics.isMuted = false
        }
        probeQueue.async {
            SystemProbes.setVolume(value)
        }
    }

    func toggleMute() {
        let nextMuted = !metrics.isMuted
        metrics.isMuted = nextMuted
        probeQueue.async {
            SystemProbes.setMuted(nextMuted)
        }
    }

    func toggleBluetoothDevice(_ device: BluetoothDeviceInfo) {
        let addr = device.id
        bluetoothStatusMessage = device.isConnected
            ? "Disconnecting \(device.name)..."
            : (device.isPaired ? "Connecting to \(device.name)..." : "Pairing with \(device.name)...")
        probeQueue.async { [weak self] in
            guard let dev = IOBluetoothDevice(addressString: addr) else {
                Task { @MainActor [weak self] in
                    self?.bluetoothStatusMessage = "Device not reachable."
                }
                return
            }
            if dev.isConnected() {
                dev.closeConnection()
            } else if dev.isPaired() {
                dev.openConnection()
            } else {
                if let pair = IOBluetoothDevicePair(device: dev) {
                    pair.start()
                } else {
                    dev.openConnection()
                }
            }
            Thread.sleep(forTimeInterval: 0.9)
            Task { @MainActor [weak self] in
                self?.bluetoothStatusMessage = ""
                self?.pollSystemState()
                self?.bluetoothScanner.refreshConnected()
            }
        }
    }

    func scanBluetoothDevices() {
        bluetoothStatusMessage = ""
        bluetoothScanning = true
        bluetoothScanner.onUpdate = { [weak self] devices, scanning in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.nearbyBluetoothDevices = devices
                self.bluetoothScanning = scanning
            }
        }
        bluetoothScanner.startScan()
    }

    func stopBluetoothScan() {
        bluetoothScanner.stopScan()
        bluetoothScanning = false
    }

    func openBluetoothSettings() {
        stopBluetoothScan()
        if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
            NSWorkspace.shared.open(url)
        }
        closePopover()
    }

    // MARK: - Wi-Fi Networks List & Connect

    private nonisolated static func wifiDeviceName() -> String {
        if let name = CWWiFiClient.shared().interface()?.interfaceName, !name.isEmpty {
            return name
        }
        return "en0"
    }

    func scanWiFiNetworks() {
        wifiScanning = true
        wifiStatusMessage = ""
        probeQueue.async { [weak self] in
            let iface = CWWiFiClient.shared().interface()
            let dev = Self.wifiDeviceName()

            // Known SSIDs are only used to know whether a nearby network can connect without asking for password.
            let prefOut = SystemProbes.runProcess("/usr/sbin/networksetup", ["-listpreferredwirelessnetworks", dev])
            let knownSSIDs = Set(WiFiParser.parsePreferredNetworks(prefOut, activeSSID: "").map(\.ssid))

            // Live nearby scan via system_profiler SPAirPortDataType (returns real nearby SSIDs on macOS 15).
            let jsonStr = SystemProbes.runProcess("/usr/sbin/system_profiler", ["SPAirPortDataType", "-json"])
            var parsed = WiFiParser.parseAirPortJSON(Data(jsonStr.utf8), interfaceName: dev, knownSSIDs: knownSSIDs)

            // Fallback to CoreWLAN live scan if system_profiler returned empty while Wi-Fi is on.
            let powered = iface?.powerOn() ?? parsed.powered
            if parsed.networks.isEmpty, powered, let scanned = try? iface?.scanForNetworks(withName: nil) {
                let activeSSID = iface?.ssid() ?? parsed.activeSSID
                var bySSID: [String: WiFiNetworkInfo] = [:]
                for cwNet in scanned {
                    guard let ssid = cwNet.ssid, !ssid.isEmpty else { continue }
                    let connected = !activeSSID.isEmpty && ssid == activeSSID
                    bySSID[ssid] = WiFiNetworkInfo(
                        ssid: ssid,
                        rssi: cwNet.rssiValue,
                        isConnected: connected,
                        isKnown: connected || knownSSIDs.contains(ssid),
                        isSecured: true
                    )
                }
                parsed = (powered, activeSSID, bySSID.values.sorted { lhs, rhs in
                    if lhs.isConnected != rhs.isConnected { return lhs.isConnected }
                    if lhs.rssi != rhs.rssi { return lhs.rssi > rhs.rssi }
                    return lhs.ssid.localizedCaseInsensitiveCompare(rhs.ssid) == .orderedAscending
                })
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.wifiPoweredOn = powered
                self.wifiNetworks = powered ? parsed.networks : []
                if !parsed.activeSSID.isEmpty {
                    self.metrics.wifiConnected = true
                    self.metrics.wifiSSID = parsed.activeSSID
                }
                self.wifiScanning = false
            }
        }
    }

    func toggleWiFiPower() {
        let nextPower = !wifiPoweredOn
        wifiPoweredOn = nextPower
        wifiStatusMessage = nextPower ? "Turning Wi-Fi on..." : "Turning Wi-Fi off..."
        probeQueue.async { [weak self] in
            let dev = Self.wifiDeviceName()
            _ = SystemProbes.runProcess("/usr/sbin/networksetup", ["-setairportpower", dev, nextPower ? "on" : "off"])
            Thread.sleep(forTimeInterval: 0.7)
            Task { @MainActor [weak self] in
                self?.wifiStatusMessage = ""
                self?.pollSystemState()
                self?.scanWiFiNetworks()
            }
        }
    }

    func connectWiFi(ssid: String, password: String? = nil) {
        wifiStatusMessage = "Connecting to \(ssid)..."
        probeQueue.async { [weak self] in
            let dev = Self.wifiDeviceName()
            var args = ["-setairportnetwork", dev, ssid]
            if let pwd = password, !pwd.isEmpty {
                args.append(pwd)
            }
            let out = SystemProbes.runProcess("/usr/sbin/networksetup", args)
            Thread.sleep(forTimeInterval: 0.8)
            Task { @MainActor [weak self] in
                guard let self else { return }
                if out.lowercased().contains("error") || out.lowercased().contains("failed") || out.lowercased().contains("could not") {
                    self.wifiStatusMessage = out
                } else {
                    self.wifiStatusMessage = "Connected to \(ssid)"
                }
                self.pollSystemState()
                self.scanWiFiNetworks()
            }
        }
    }

    func openWiFiSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.wifi-settings-extension") {
            NSWorkspace.shared.open(url)
        }
        closePopover()
    }

    // MARK: - In-App Auto-Update (GitHub Releases)

    private func scheduleAutoUpdateChecks() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
            self?.checkForUpdates(manual: false)
        }
        updateTimer?.invalidate()
        updateTimer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkForUpdates(manual: false)
            }
        }
    }

    func checkForUpdates(manual: Bool = true) {
        guard !isCheckingUpdate, !isInstallingUpdate else { return }
        isCheckingUpdate = true
        if manual {
            updateStatus = "Checking for updates..."
        }
        let current = currentAppVersion
        let arch = AppUpdateHelper.preferredAssetArch
        guard let url = URL(string: "https://api.github.com/repos/gibsmon/bettermac/releases/latest") else {
            isCheckingUpdate = false
            return
        }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("BetterMac/\(current)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 12

        Task { [weak self] in
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard let self else { return }
                self.isCheckingUpdate = false
                guard statusCode == 200 else {
                    if manual { self.updateStatus = "Update check failed (HTTP \(statusCode))." }
                    return
                }
                let parsed = AppUpdateHelper.parseLatestReleaseJSON(data, currentVersion: current, arch: arch)
                self.availableUpdate = parsed
                if let update = parsed {
                    self.updateStatus = "v\(update.version) available"
                } else if manual {
                    self.updateStatus = "You're up to date (v\(current))"
                } else {
                    self.updateStatus = ""
                }
            } catch {
                guard let self else { return }
                self.isCheckingUpdate = false
                if manual { self.updateStatus = "Could not reach GitHub." }
            }
        }
    }

    func installAvailableUpdate() {
        guard let update = availableUpdate, !isInstallingUpdate,
              let downloadURL = URL(string: update.downloadURL) else { return }
        isInstallingUpdate = true
        updateStatus = "Downloading v\(update.version)..."

        let currentPID = ProcessInfo.processInfo.processIdentifier
        let bundlePath = Bundle.main.bundlePath
        let targetAppPath = bundlePath.hasSuffix(".app") ? bundlePath : "/Applications/BetterMac.app"

        Task { [weak self] in
            let workDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
                .appendingPathComponent("BetterMacUpdate-\(UUID().uuidString)", isDirectory: true)
            let dmgURL = workDir.appendingPathComponent("update.dmg")
            let mountDir = workDir.appendingPathComponent("mnt", isDirectory: true)
            let scriptURL = workDir.appendingPathComponent("apply_update.sh")

            do {
                try FileManager.default.createDirectory(at: mountDir, withIntermediateDirectories: true)
                let (tempFile, response) = try await URLSession.shared.download(from: downloadURL)
                let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard statusCode == 200 else {
                    throw NSError(domain: "BetterMacUpdate", code: statusCode, userInfo: [NSLocalizedDescriptionKey: "Download failed (HTTP \(statusCode))."])
                }
                if FileManager.default.fileExists(atPath: dmgURL.path) {
                    try FileManager.default.removeItem(at: dmgURL)
                }
                try FileManager.default.moveItem(at: tempFile, to: dmgURL)

                self?.updateStatus = "Installing v\(update.version)..."

                try await Task.detached(priority: .userInitiated) {
                    let fm = FileManager.default
                    let attachOut = SystemProbes.runProcess("/usr/bin/hdiutil", [
                        "attach", dmgURL.path, "-nobrowse", "-quiet", "-mountpoint", mountDir.path
                    ])
                    let newAppPath = mountDir.appendingPathComponent("BetterMac.app").path
                    guard fm.fileExists(atPath: newAppPath) else {
                        _ = SystemProbes.runProcess("/usr/bin/hdiutil", ["detach", mountDir.path, "-quiet"])
                        throw NSError(domain: "BetterMacUpdate", code: 2, userInfo: [NSLocalizedDescriptionKey: "BetterMac.app not found in DMG. \(attachOut)"])
                    }

                    func shQuote(_ s: String) -> String {
                        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
                    }

                    let script = """
                    #!/bin/sh
                    PID=\(currentPID)
                    SRC=\(shQuote(newAppPath))
                    TARGET=\(shQuote(targetAppPath))
                    MNT=\(shQuote(mountDir.path))
                    WORK=\(shQuote(workDir.path))

                    i=0
                    while kill -0 "$PID" 2>/dev/null && [ $i -lt 50 ]; do
                        sleep 0.2
                        i=$((i + 1))
                    done

                    if rm -rf "$TARGET" 2>/dev/null && /usr/bin/ditto "$SRC" "$TARGET" 2>/dev/null; then
                        :
                    else
                        /usr/bin/osascript -e "do shell script \\"rm -rf '$TARGET' && /usr/bin/ditto '$SRC' '$TARGET'\\" with administrator privileges"
                    fi

                    /usr/bin/hdiutil detach "$MNT" -quiet >/dev/null 2>&1 || true
                    rm -rf "$WORK" >/dev/null 2>&1 || true
                    /usr/bin/open "$TARGET"
                    """
                    try script.write(to: scriptURL, atomically: true, encoding: .utf8)
                    try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

                    let launcher = Process()
                    launcher.executableURL = URL(fileURLWithPath: "/bin/sh")
                    launcher.arguments = [scriptURL.path]
                    launcher.standardOutput = FileHandle.nullDevice
                    launcher.standardError = FileHandle.nullDevice
                    try launcher.run()
                }.value

                NSApp.terminate(nil)
            } catch {
                try? FileManager.default.removeItem(at: workDir)
                guard let self else { return }
                self.isInstallingUpdate = false
                self.updateStatus = "Update failed: \(error.localizedDescription)"
            }
        }
    }

    // MARK: - macOS Apple Menu Actions (About, Settings, Sleep, Restart, Shut Down, Lock, Log Out)

    func openAboutThisMac() {
        closeNotchMenu()
        if let url = URL(string: "x-apple.systempreferences:com.apple.SystemProfiler.AboutExtension") {
            NSWorkspace.shared.open(url)
        }
    }

    func openSystemSettings() {
        closeNotchMenu()
        if let url = URL(string: "x-apple.systempreferences:") {
            NSWorkspace.shared.open(url)
        }
    }

    func openAppStore() {
        closeNotchMenu()
        let url = URL(fileURLWithPath: "/System/Applications/App Store.app")
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    func openForceQuit() {
        closeNotchMenu()
        guard let src = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: src, virtualKey: 53, keyDown: true),
              let up = CGEvent(keyboardEventSource: src, virtualKey: 53, keyDown: false) else {
            return
        }
        let flags: CGEventFlags = [.maskCommand, .maskAlternate]
        down.flags = flags
        up.flags = flags
        down.post(tap: .cgSessionEventTap)
        up.post(tap: .cgSessionEventTap)
    }

    func sleepMac() {
        closeNotchMenu()
        probeQueue.async {
            _ = SystemProbes.runProcess("/usr/bin/pmset", ["sleepnow"])
        }
    }

    func restartMac() {
        closeNotchMenu()
        probeQueue.async {
            _ = SystemProbes.runProcess("/usr/bin/osascript", ["-e", "tell application \"loginwindow\" to «event aevtrrst»"])
        }
    }

    func shutDownMac() {
        closeNotchMenu()
        probeQueue.async {
            _ = SystemProbes.runProcess("/usr/bin/osascript", ["-e", "tell application \"loginwindow\" to «event aevtrsdn»"])
        }
    }

    func lockScreen() {
        closeNotchMenu()
        guard let src = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: src, virtualKey: 12, keyDown: true),
              let up = CGEvent(keyboardEventSource: src, virtualKey: 12, keyDown: false) else {
            return
        }
        let flags: CGEventFlags = [.maskControl, .maskCommand]
        down.flags = flags
        up.flags = flags
        down.post(tap: .cgSessionEventTap)
        up.post(tap: .cgSessionEventTap)
    }

    func logOutMac() {
        closeNotchMenu()
        probeQueue.async {
            _ = SystemProbes.runProcess("/usr/bin/osascript", ["-e", "tell application \"loginwindow\" to «event aevtrlgo»"])
        }
    }

    // MARK: - Native macOS Dock & Menu Bar Hide / Restore

    func setNativeBarsHidden(_ hide: Bool) {
        nativeBarsHidden = hide
        probeQueue.async {
            if hide {
                _ = SystemProbes.runProcess("/usr/bin/defaults", ["write", "com.apple.dock", "autohide", "-bool", "true"])
                _ = SystemProbes.runProcess("/usr/bin/defaults", ["write", "com.apple.dock", "autohide-delay", "-float", "1000"])
                _ = SystemProbes.runProcess("/usr/bin/defaults", ["write", "NSGlobalDomain", "_HIHideMenuBar", "-bool", "true"])
                _ = SystemProbes.runProcess("/usr/bin/osascript", [
                    "-e", "tell application \"System Events\" to set autohide menu bar of dock preferences to true"
                ])
                _ = SystemProbes.runProcess("/usr/bin/killall", ["Dock"])
            } else {
                _ = SystemProbes.runProcess("/usr/bin/defaults", ["delete", "com.apple.dock", "autohide-delay"])
                _ = SystemProbes.runProcess("/usr/bin/defaults", ["write", "com.apple.dock", "autohide", "-bool", "false"])
                _ = SystemProbes.runProcess("/usr/bin/defaults", ["write", "NSGlobalDomain", "_HIHideMenuBar", "-bool", "false"])
                _ = SystemProbes.runProcess("/usr/bin/osascript", [
                    "-e", "tell application \"System Events\" to set autohide menu bar of dock preferences to false"
                ])
                _ = SystemProbes.runProcess("/usr/bin/killall", ["Dock"])
            }
        }
    }

    func toggleTopBarLock() {
        if topBarLocked {
            topEdgeGuard.stop()
            topBarLocked = false
            accessibilityHint = nil
        } else {
            if topEdgeGuard.start() {
                topBarLocked = true
                accessibilityHint = nil
            } else {
                topBarLocked = false
                accessibilityHint = "Enable Accessibility for BetterMac in System Settings, then click again."
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
    }

    func restoreAndQuit() {
        topEdgeGuard.stop()
        topBarLocked = false
        if nativeBarsHidden {
            setNativeBarsHidden(false)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                NSApplication.shared.terminate(nil)
            }
        } else {
            NSApplication.shared.terminate(nil)
        }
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

    private func updateClock() {
        let now = Date()
        let tf = DateFormatter()
        tf.dateFormat = "HH:mm"
        timeString = tf.string(from: now)

        let df = DateFormatter()
        df.dateFormat = "EEE, d MMM"
        dateString = df.string(from: now)

        let comps = Calendar.current.dateComponents([.hour, .minute], from: now)
        nowMinutes = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
    }

    private func pollSystemState() {
        let monitor = cpuMonitor
        let net = netMonitor
        probeQueue.async { [weak self] in
            let cpu = monitor.samplePercent()
            let mem = SystemProbes.memoryPercent()
            let bat = SystemProbes.batteryInfo()
            let wifi = SystemProbes.wifiInfo()
            let bt = SystemProbes.bluetoothInfo()
            let vol = SystemProbes.volumeInfo()
            let speed = net.sample()

            let updated = SystemMetrics(
                cpuPercent: cpu,
                memoryPercent: mem,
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
                // Retry starting global chord tap in case Accessibility was just granted
                self?.isAccessibilityGranted = AXIsProcessTrusted()
                self?.globalChordMonitor?.start()
            }
        }
    }
}
