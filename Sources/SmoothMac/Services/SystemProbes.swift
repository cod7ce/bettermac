import AppKit
import ApplicationServices
import AudioToolbox
import CoreAudio
import CoreWLAN
import Darwin
import Foundation
import IOBluetooth
import IOKit.ps
import SmoothMacCore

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
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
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
        var deviceID = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &deviceID) == noErr,
              deviceID != kAudioObjectUnknown else {
            return (50, false)
        }

        var vol: Float32 = 0.5
        var volSize = UInt32(MemoryLayout<Float32>.size)
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        _ = AudioObjectGetPropertyData(deviceID, &volAddr, 0, nil, &volSize, &vol)

        var mute: UInt32 = 0
        var muteSize = UInt32(MemoryLayout<UInt32>.size)
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        let hasMute = AudioObjectGetPropertyData(deviceID, &muteAddr, 0, nil, &muteSize, &mute) == noErr
        let pct = min(max(Int(round(Double(vol) * 100.0)), 0), 100)
        return (pct, hasMute && mute != 0)
    }

    static func setVolume(_ percent: Int) {
        let clamped = min(max(percent, 0), 100)
        _ = runProcess("/usr/bin/osascript", ["-e", "set volume output volume \(clamped)"])
    }

    static func setMuted(_ muted: Bool) {
        _ = runProcess("/usr/bin/osascript", ["-e", "set volume output muted \(muted ? "true" : "false")"])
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

/// Reads Apple Silicon CPU & GPU die temperatures via IOKit HID thermal sensors (no sudo required).
final class ThermalMonitor: @unchecked Sendable {
    private typealias CreateFn = @convention(c) (CFAllocator?) -> Unmanaged<CFTypeRef>?
    private typealias SetMatchingFn = @convention(c) (CFTypeRef, CFDictionary) -> Void
    private typealias CopyServicesFn = @convention(c) (CFTypeRef) -> Unmanaged<CFArray>?
    private typealias CopyPropFn = @convention(c) (CFTypeRef, CFString) -> Unmanaged<CFTypeRef>?
    private typealias CopyEventFn = @convention(c) (CFTypeRef, Int64, Int32, Int64) -> Unmanaged<CFTypeRef>?
    private typealias GetFloatFn = @convention(c) (CFTypeRef, UInt32) -> Double

    private let client: CFTypeRef?
    private let copyServices: CopyServicesFn?
    private let copyProp: CopyPropFn?
    private let copyEvent: CopyEventFn?
    private let getFloat: GetFloatFn?

    init() {
        guard let h = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW),
              let sCreate = dlsym(h, "IOHIDEventSystemClientCreate"),
              let sMatch = dlsym(h, "IOHIDEventSystemClientSetMatching"),
              let sServices = dlsym(h, "IOHIDEventSystemClientCopyServices"),
              let sProp = dlsym(h, "IOHIDServiceClientCopyProperty"),
              let sEvent = dlsym(h, "IOHIDServiceClientCopyEvent"),
              let sFloat = dlsym(h, "IOHIDEventGetFloatValue") else {
            client = nil; copyServices = nil; copyProp = nil; copyEvent = nil; getFloat = nil
            return
        }
        let create = unsafeBitCast(sCreate, to: CreateFn.self)
        let setMatching = unsafeBitCast(sMatch, to: SetMatchingFn.self)
        copyServices = unsafeBitCast(sServices, to: CopyServicesFn.self)
        copyProp = unsafeBitCast(sProp, to: CopyPropFn.self)
        copyEvent = unsafeBitCast(sEvent, to: CopyEventFn.self)
        getFloat = unsafeBitCast(sFloat, to: GetFloatFn.self)

        if let c = create(kCFAllocatorDefault)?.takeRetainedValue() {
            setMatching(c, ["PrimaryUsagePage": 0xFF00, "PrimaryUsage": 5] as CFDictionary)
            client = c
        } else {
            client = nil
        }
    }

    func sample() -> (cpu: Double?, gpu: Double?) {
        guard let client, let copyServices, let copyProp, let copyEvent, let getFloat,
              let services = copyServices(client)?.takeRetainedValue() as? [CFTypeRef] else {
            return (nil, nil)
        }

        var cpuReadings: [Double] = []
        var gpuReadings: [Double] = []

        for service in services {
            guard let name = copyProp(service, "Product" as CFString)?.takeRetainedValue() as? String,
                  !name.contains("tcal"),
                  let ev = copyEvent(service, 15, 0, 0)?.takeRetainedValue() else { continue }
            let temp = getFloat(ev, 15 << 16)
            guard temp > 10 && temp < 120 else { continue }

            if name.hasPrefix("PMU tdie") || name.hasPrefix("pACC MTR Temp Sensor") || name.hasPrefix("eACC MTR Temp Sensor") || name.hasPrefix("SOC MTR Temp Sensor") {
                cpuReadings.append(temp)
            } else if name.hasPrefix("GPU MTR Temp Sensor") || name.hasPrefix("PMU2 tdie") {
                gpuReadings.append(temp)
            }
        }

        let cpuAvg = cpuReadings.isEmpty ? nil : cpuReadings.reduce(0, +) / Double(cpuReadings.count)
        let gpuAvg = gpuReadings.isEmpty ? nil : gpuReadings.reduce(0, +) / Double(gpuReadings.count)
        return (cpuAvg, gpuAvg)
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
        let t = Timer.scheduledTimer(withTimeInterval: 0.04, repeats: true) { [weak self] _ in
            let leftDown = CGEventSource.keyState(.combinedSessionState, key: ArrowChordDetector.leftArrowKeyCode)
            let rightDown = CGEventSource.keyState(.combinedSessionState, key: ArrowChordDetector.rightArrowKeyCode)
            let bothDown = leftDown && rightDown
            MainActor.assumeIsolated {
                guard let self else { return }
                if bothDown && !self.wasBothDown {
                    self.wasBothDown = true
                    self.onTrigger()
                } else if !bothDown {
                    self.wasBothDown = false
                }
            }
        }
        t.tolerance = 0.02
        timer = t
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

