import AppKit
import CoreWLAN
import Foundation
import IOBluetooth
import SmoothMacCore

extension SmoothStore {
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

}
