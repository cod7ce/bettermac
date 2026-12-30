import Foundation
import Testing
@testable import SmoothMacCore

@Suite("SmoothMacCore Tests")
struct SmoothMacCoreTests {
    @Test("AppFilter prioritizes prefix matches over substring matches")
    func appFilterOrdering() {
        let apps = [
            LaunchableApp(name: "Visual Studio Code", bundlePath: "/Applications/Visual Studio Code.app"),
            LaunchableApp(name: "Safari", bundlePath: "/System/Applications/Safari.app"),
            LaunchableApp(name: "System Settings", bundlePath: "/System/Applications/System Settings.app"),
            LaunchableApp(name: "Photos", bundlePath: "/System/Applications/Photos.app")
        ]
        let results = AppFilter.search(apps, query: "sa")
        #expect(results.first?.name == "Safari")
        #expect(results.count == 1)

        let sResults = AppFilter.search(apps, query: "s")
        #expect(sResults.prefix(2).map(\.name) == ["Safari", "System Settings"])
    }

    @Test("AppFilter respects limit on empty query")
    func appFilterEmptyQueryLimit() {
        let apps = (1...20).map { LaunchableApp(name: "App \($0)", bundlePath: "/Applications/App\($0).app") }
        let results = AppFilter.search(apps, query: "   ", limit: 8)
        #expect(results.count == 8)
    }

    @Test("TimeFormatter formats countdown safely")
    func countdownFormatting() {
        #expect(TimeFormatter.countdown(1500) == "25:00")
        #expect(TimeFormatter.countdown(65) == "01:05")
        #expect(TimeFormatter.countdown(0) == "00:00")
        #expect(TimeFormatter.countdown(-10) == "00:00")
    }

    @Test("MediaInfo detects active track")
    func mediaTrackDetection() {
        let empty = MediaInfo()
        #expect(!empty.hasTrack)

        let playing = MediaInfo(title: "Midnight City", artist: "M83", source: "Spotify", isPlaying: true)
        #expect(playing.hasTrack)
    }

    @Test("SystemMetrics formats Bluetooth connected device summary")
    func bluetoothSummaryFormatting() {
        let off = SystemMetrics(bluetoothOn: false, bluetoothDevices: [])
        #expect(off.bluetoothSummary == "Off")

        let none = SystemMetrics(bluetoothOn: true, bluetoothDevices: [
            BluetoothDeviceInfo(id: "aa", name: "AirPods Pro", isConnected: false)
        ])
        #expect(none.bluetoothSummary == "On · No device")

        let one = SystemMetrics(bluetoothOn: true, bluetoothDevices: [
            BluetoothDeviceInfo(id: "aa", name: "AirPods Pro", isConnected: true)
        ])
        #expect(one.bluetoothSummary == "AirPods Pro")

        let two = SystemMetrics(bluetoothOn: true, bluetoothDevices: [
            BluetoothDeviceInfo(id: "aa", name: "AirPods Pro", isConnected: true),
            BluetoothDeviceInfo(id: "bb", name: "MX Master 3S", isConnected: true)
        ])
        #expect(two.bluetoothSummary == "AirPods Pro +1")
    }

    @Test("TrayAppFilter excludes Apple system status daemons and SmoothMac itself")
    func trayAppFiltering() {
        #expect(!TrayAppFilter.shouldInclude(bundleIdentifier: "com.apple.controlcenter"))
        #expect(!TrayAppFilter.shouldInclude(bundleIdentifier: "com.apple.systemuiserver"))
        #expect(!TrayAppFilter.shouldInclude(bundleIdentifier: "com.smoothmac.dock"))
        #expect(TrayAppFilter.shouldInclude(bundleIdentifier: "com.knollsoft.Rectangle"))
        #expect(TrayAppFilter.shouldInclude(bundleIdentifier: "me.damir.dropover-mac"))
    }

    @Test("MiniCalendarHelper builds accurate days grid and marks today")
    func miniCalendarGrid() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let date = cal.date(from: DateComponents(year: 2026, month: 12, day: 28))!
        let cells = MiniCalendarHelper.daysGrid(for: date, today: date, calendar: cal)

        let realDays = cells.compactMap(\.day)
        #expect(realDays.count == 31)
        #expect(realDays.first == 1)
        #expect(realDays.last == 31)

        // Dec 1, 2026 is a Tuesday -> 1 leading blank (Monday)
        let leadingBlanks = cells.prefix(while: { $0.day == nil }).count
        #expect(leadingBlanks == 1)

        let todayCells = cells.filter(\.isToday)
        #expect(todayCells.count == 1)
        #expect(todayCells.first?.day == 28)
    }

    @Test("ArrowChordDetector triggers once only when Left and Right arrows are pressed together")
    func arrowChordDetection() {
        var detector = ArrowChordDetector()
        func send(_ code: UInt16, _ down: Bool) -> Bool {
            detector.handle(keyCode: code, isDown: down)
        }

        // Single arrow press should not trigger
        #expect(!send(ArrowChordDetector.leftArrowKeyCode, true))
        #expect(!send(ArrowChordDetector.leftArrowKeyCode, false))
        #expect(!send(ArrowChordDetector.rightArrowKeyCode, true))
        #expect(!send(ArrowChordDetector.rightArrowKeyCode, false))

        // Simultaneous press triggers exactly once
        #expect(!send(ArrowChordDetector.leftArrowKeyCode, true))
        #expect(send(ArrowChordDetector.rightArrowKeyCode, true))
        // Key repeat while held does not double-trigger
        #expect(!send(ArrowChordDetector.rightArrowKeyCode, true))

        // Release resets so next simultaneous press triggers again
        #expect(!send(ArrowChordDetector.leftArrowKeyCode, false))
        #expect(send(ArrowChordDetector.leftArrowKeyCode, true))
    }

    @Test("MenuSplitHelper splits app menu items symmetrically around the camera notch")
    func menuSplitAroundNotch() {
        let menus = ["Finder", "File", "Edit", "View", "Go", "Window", "Help"]
        let split = MenuSplitHelper.splitAroundNotch(menus)
        #expect(split.left == ["Finder", "File", "Edit", "View"])
        #expect(split.right == ["Go", "Window", "Help"])

        let emptySplit = MenuSplitHelper.splitAroundNotch([String]())
        #expect(emptySplit.left.isEmpty && emptySplit.right.isEmpty)
    }

    @Test("SpeedFormatter formats B/s, KB/s, and MB/s cleanly")
    func networkSpeedFormatting() {
        #expect(SpeedFormatter.format(bytesPerSecond: -50) == "0 B/s")
        #expect(SpeedFormatter.format(bytesPerSecond: 512) == "512 B/s")
        #expect(SpeedFormatter.format(bytesPerSecond: 2048) == "2 KB/s")
        #expect(SpeedFormatter.format(bytesPerSecond: 1_572_864) == "1.5 MB/s")
    }

    @Test("PrayerHelper parses times and picks next prayer including wrap-around")
    func prayerScheduleLogic() {
        #expect(PrayerHelper.parseMinutes("04:14") == 254)
        #expect(PrayerHelper.parseMinutes("18:09 (WIB)") == 1089)
        #expect(PrayerHelper.parseMinutes("invalid") == nil)

        let entries = [
            PrayerTimeEntry(id: "Fajr", name: "Subuh", time: "04:14", minutesFromMidnight: 254),
            PrayerTimeEntry(id: "Maghrib", name: "Maghrib", time: "18:09", minutesFromMidnight: 1089),
            PrayerTimeEntry(id: "Isha", name: "Isya", time: "19:25", minutesFromMidnight: 1165)
        ]

        let beforeMaghrib = PrayerHelper.nextPrayer(in: entries, nowMinutes: 17 * 60 + 14)
        #expect(beforeMaghrib?.entry.name == "Maghrib")
        #expect(beforeMaghrib?.remainingMinutes == 55)
        #expect(PrayerHelper.formatRemaining(55) == "55m")
        #expect(PrayerHelper.formatRemaining(75) == "1h 15m")

        // Past Isya wraps to Subuh next day
        let lateNight = PrayerHelper.nextPrayer(in: entries, nowMinutes: 23 * 60)
        #expect(lateNight?.entry.name == "Subuh")
        #expect(lateNight?.remainingMinutes == 60 + 254)
    }

    @Test("SpacesParser extracts regular desktops and marks active space")
    func spacesParsing() throws {
        let sample: [String: Any] = [
            "SpacesDisplayConfiguration": [
                "Management Data": [
                    "Monitors": [
                        [
                            "Display Identifier": "Main",
                            "Current Space": ["ManagedSpaceID": 41],
                            "Spaces": [
                                ["ManagedSpaceID": 1, "type": 0],
                                ["ManagedSpaceID": 41, "type": 0],
                                ["ManagedSpaceID": 99, "type": 4]
                            ]
                        ]
                    ]
                ]
            ]
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: sample, format: .xml, options: 0)
        let spaces = SpacesParser.parse(plistData: data)
        #expect(spaces.count == 2)
        #expect(spaces[0].label == "Desktop 1" && !spaces[0].isCurrent)
        #expect(spaces[1].label == "Desktop 2" && spaces[1].isCurrent)
    }

    @Test("WiFiParser parses preferred networks output and marks active SSID")
    func wifiPreferredParsing() {
        let out = """
        Preferred networks on en0:
        \tMeeting Room
        \tOffice_5G
        \tMeeting Room
        """
        let nets = WiFiParser.parsePreferredNetworks(out, activeSSID: "Office_5G")
        #expect(nets.count == 2)
        #expect(nets[0].ssid == "Meeting Room" && !nets[0].isConnected)
        #expect(nets[1].ssid == "Office_5G" && nets[1].isConnected)
    }

    @Test("WiFiParser parses SPAirPortDataType JSON for nearby networks only")
    func wifiAirPortJSONParsing() throws {
        let json = """
        {
          "SPAirPortDataType": [
            {
              "spairport_airport_interfaces": [
                {
                  "_name": "en0",
                  "spairport_status_information": "spairport_status_connected",
                  "spairport_current_network_information": {
                    "_name": "Meeting Room",
                    "spairport_signal_noise": "-55 dBm / -96 dBm",
                    "spairport_security_mode": "spairport_security_mode_wpa2_personal"
                  },
                  "spairport_airport_other_local_wireless_networks": [
                    {
                      "_name": "Meeting Room",
                      "spairport_signal_noise": "-51 dBm / -96 dBm",
                      "spairport_security_mode": "spairport_security_mode_wpa2_personal"
                    },
                    {
                      "_name": "Cafe Free",
                      "spairport_signal_noise": "-62 dBm / -95 dBm",
                      "spairport_security_mode": "spairport_security_mode_none"
                    },
                    {
                      "_name": "Neighbor 5G",
                      "spairport_signal_noise": "-78 dBm / -95 dBm",
                      "spairport_security_mode": "spairport_security_mode_wpa2_personal"
                    }
                  ]
                }
              ]
            }
          ]
        }
        """
        let res = WiFiParser.parseAirPortJSON(Data(json.utf8), interfaceName: "en0", knownSSIDs: ["Meeting Room", "Old Home WiFi"])
        #expect(res.powered)
        #expect(res.activeSSID == "Meeting Room")
        // Offline history "Old Home WiFi" must NOT be included
        #expect(res.networks.map(\.ssid) == ["Meeting Room", "Cafe Free", "Neighbor 5G"])
        #expect(res.networks[0].isConnected && res.networks[0].rssi == -51)
        #expect(!res.networks[1].isSecured && !res.networks[1].isKnown)
        #expect(res.networks[2].isSecured && !res.networks[2].isKnown)
    }

    @Test("CalculatorEngine performs arithmetic, chaining, percent, and divide-by-zero safely")
    func calculatorEngineOperations() {
        var calc = CalculatorEngine()
        calc.inputDigit("1")
        calc.inputDigit("2")
        calc.selectOperator(.multiply)
        calc.inputDigit("4")
        calc.evaluate()
        #expect(calc.display == "48")

        calc.selectOperator(.divide)
        calc.inputDigit("0")
        calc.evaluate()
        #expect(calc.display == "Error")

        calc.inputDigit("5")
        calc.inputDigit("0")
        calc.percent()
        #expect(calc.display == "0.5")

        calc.clearAll()
        calc.inputDigit("9")
        calc.toggleSign()
        calc.selectOperator(.add)
        calc.inputDigit("1")
        calc.inputDigit("4")
        calc.evaluate()
        #expect(calc.display == "5")

        // Keyboard input handling
        calc.clearAll()
        for ch in ["2", "5", "*", "4", "\r"] {
            let handled = calc.handleKey(ch)
            #expect(handled)
        }
        #expect(calc.display == "100")
        let bs = calc.handleKey("\u{7f}")
        #expect(bs)
        #expect(calc.display == "0")
    }

    @Test("AppUpdateHelper compares semver and selects matching arch DMG asset")
    func appUpdateHelperParsing() {
        #expect(AppUpdateHelper.isNewerVersion("v0.0.4", than: "0.0.3"))
        #expect(AppUpdateHelper.isNewerVersion("0.1.0", than: "0.0.9"))
        #expect(!AppUpdateHelper.isNewerVersion("v0.0.3", than: "0.0.3"))
        #expect(!AppUpdateHelper.isNewerVersion("0.0.2", than: "0.0.3"))

        let json = """
        {
          "tag_name": "v0.0.4",
          "html_url": "https://github.com/gibsmon/bettermac/releases/tag/v0.0.4",
          "body": "Auto-update & keyboard calculator",
          "assets": [
            { "name": "BetterMac-0.0.4-arm64.dmg", "browser_download_url": "https://example.com/arm64.dmg" },
            { "name": "BetterMac-0.0.4-x86_64.dmg", "browser_download_url": "https://example.com/x86_64.dmg" }
          ]
        }
        """
        let armUpdate = AppUpdateHelper.parseLatestReleaseJSON(Data(json.utf8), currentVersion: "0.0.3", arch: "arm64")
        #expect(armUpdate?.version == "0.0.4")
        #expect(armUpdate?.downloadURL == "https://example.com/arm64.dmg")

        let intelUpdate = AppUpdateHelper.parseLatestReleaseJSON(Data(json.utf8), currentVersion: "0.0.3", arch: "x86_64")
        #expect(intelUpdate?.downloadURL == "https://example.com/x86_64.dmg")

        let sameVersion = AppUpdateHelper.parseLatestReleaseJSON(Data(json.utf8), currentVersion: "0.0.4", arch: "arm64")
        #expect(sameVersion == nil)
    }

    @Test("NotificationHistoryHelper deduplicates recent banners, caps size, and formats relative time")
    func notificationHistoryHelper() {
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        var list: [NotificationHistoryItem] = []
        let first = NotificationHistoryItem(appName: "Mail", title: "Invoice", body: "Ready", timestamp: t0)
        list = NotificationHistoryHelper.append(first, to: list, maxCount: 2)
        #expect(list.count == 1)

        // Duplicate within 60s is ignored
        let dup = NotificationHistoryItem(appName: "Mail", title: "Invoice", body: "Ready", timestamp: t0.addingTimeInterval(20))
        list = NotificationHistoryHelper.append(dup, to: list, maxCount: 2)
        #expect(list.count == 1)

        // Distinct items prepend and respect maxCount
        let second = NotificationHistoryItem(appName: "Slack", title: "Deploy", timestamp: t0.addingTimeInterval(30))
        let third = NotificationHistoryItem(appName: "BetterMac", title: "Timer Done", timestamp: t0.addingTimeInterval(40))
        list = NotificationHistoryHelper.append(second, to: list, maxCount: 2)
        list = NotificationHistoryHelper.append(third, to: list, maxCount: 2)
        #expect(list.map(\.title) == ["Timer Done", "Deploy"])

        #expect(NotificationHistoryHelper.relativeTime(from: t0, now: t0.addingTimeInterval(15)) == "Just now")
        #expect(NotificationHistoryHelper.relativeTime(from: t0, now: t0.addingTimeInterval(180)) == "3m ago")
        #expect(NotificationHistoryHelper.relativeTime(from: t0, now: t0.addingTimeInterval(7200)) == "2h ago")
    }
}

@Suite("VPN")
struct VPNTests {
    @Test("config holds credentials and rejects injected lines")
    func config() {
        var p = VPNProfile(host: "vpn.example.com", username: "u", password: "p#1", otp: "123456")
        #expect(p.validationError == nil)
        #expect(p.configFile.contains("password = p#1\notp = 123456\n"))
        p.password = "x\npppd-plugin = /tmp/evil"
        #expect(p.validationError != nil)
        p.password = "x"; p.host = "https://vpn.example.com"
        #expect(p.validationError != nil)
        p.host = "vpn.example.com"; p.useSSO = true
        #expect(p.configFile.contains("saml-login = 8020"))
        #expect(!p.configFile.contains("password"))
    }

    @Test("log parsing follows one run")
    func log() {
        let up = "RUN a\nINFO:   Tunnel is up and running.\n"
        #expect(VPNLogStatus(log: up, runID: "a").connected)
        #expect(!VPNLogStatus(log: up, runID: "b").connected)
        let hash = String(repeating: "ab", count: 32)
        let bad = VPNLogStatus(log: "RUN a\nERROR:  Gateway certificate validation failed\nERROR:      --trusted-cert \(hash)\nERROR:  Could not log out.\nSMOOTHMAC_EXIT\n", runID: "a")
        #expect(bad.exited && !bad.connected)
        #expect(bad.untrustedCert == hash)
        #expect(bad.error == "Gateway certificate validation failed")

        let otpPrompt = "RUN a\nTwo-factor authentication token: "
        let waiting = VPNLogStatus(log: otpPrompt, runID: "a")
        #expect(waiting.awaitingOTP && !waiting.connected && !waiting.exited)
    }

    @Test("VPNProfile encodes metadata safely without leaking password or OTP")
    func profileCodableSafety() throws {
        let p = VPNProfile(name: "Kantor", host: "vpn.kantor.com", port: "443", username: "andi", password: "super-secret-password", otp: "999888", trustedCert: "abc", useSSO: false)
        #expect(p.displayName == "Kantor")
        #expect(VPNProfile(host: "vpn.staging.id").displayName == "vpn.staging.id")

        let data = try JSONEncoder().encode(p)
        let jsonStr = String(decoding: data, as: UTF8.self)
        #expect(!jsonStr.contains("super-secret-password"))
        #expect(!jsonStr.contains("999888"))

        let decoded = try JSONDecoder().decode(VPNProfile.self, from: data)
        #expect(decoded.id == p.id)
        #expect(decoded.name == "Kantor")
        #expect(decoded.host == "vpn.kantor.com")
        #expect(decoded.password.isEmpty)
        #expect(decoded.otp.isEmpty)
    }

    @Test("VPNProfileVault encrypts VPN profiles with AES-256-GCM and omits ephemeral OTP")
    func vpnVaultRoundTrip() throws {
        let profiles = [
            VPNProfile(name: "Office VPN", host: "vpn.office.id", port: "443", username: "gibs", password: "vpn-secret-password", otp: "123456", trustedCert: "deadbeef", useSSO: false)
        ]
        let encrypted = try VPNProfileVault.encrypt(profiles: profiles, machineSeed: "MAC-UUID-9999")
        let rawText = String(decoding: encrypted, as: UTF8.self)
        #expect(rawText.contains("AES-256-GCM"))
        #expect(!rawText.contains("vpn-secret-password"))
        #expect(!rawText.contains("vpn.office.id"))
        #expect(!rawText.contains("123456"))

        let decrypted = try VPNProfileVault.decrypt(data: encrypted, machineSeed: "MAC-UUID-9999")
        #expect(decrypted.count == 1)
        #expect(decrypted[0].name == "Office VPN")
        #expect(decrypted[0].password == "vpn-secret-password")
        #expect(decrypted[0].trustedCert == "deadbeef")
        #expect(decrypted[0].otp.isEmpty)

        #expect(throws: Error.self) {
            _ = try VPNProfileVault.decrypt(data: encrypted, machineSeed: "WRONG-SEED")
        }
    }
}

@Suite("RemoteClient")
struct RemoteClientTests {
    @Test("WindTerm and ssh config importers parse SSH sessions accurately")
    func importers() throws {
        let windJSON = """
        [
          {"session.protocol":"SSH","session.label":"Prod API","session.group":"Work","session.target":"deploy@10.0.0.5","session.port":2222},
          {"session.protocol":"LocalShell","session.label":"zsh","session.target":""}
        ]
        """
        let windProfiles = RemoteImporters.parseWindTermSessions(data: Data(windJSON.utf8))
        #expect(windProfiles.count == 1)
        #expect(windProfiles[0].name == "Prod API")
        #expect(windProfiles[0].group == "Work")
        #expect(windProfiles[0].username == "deploy")
        #expect(windProfiles[0].host == "10.0.0.5")
        #expect(windProfiles[0].port == "2222")
        #expect(windProfiles[0].sshCommandLine == "ssh -o StrictHostKeyChecking=accept-new -p '2222' 'deploy@10.0.0.5'")

        let sshCfg = """
        Host *
          ServerAliveInterval 60

        Host staging
          HostName 192.168.1.50
          User ubuntu
          Port 2200
          IdentityFile ~/.ssh/id_ed25519
        """
        let cfgProfiles = RemoteImporters.parseSSHConfig(sshCfg)
        #expect(cfgProfiles.count == 1)
        #expect(cfgProfiles[0].name == "staging")
        #expect(cfgProfiles[0].host == "192.168.1.50")
        #expect(cfgProfiles[0].username == "ubuntu")
        #expect(cfgProfiles[0].port == "2200")
    }

    @Test("RemoteProfile Codable omits password and directory parser sorts folders first")
    func codableAndDirectoryListing() throws {
        let p = RemoteProfile(name: "FTP Server", proto: .ftp, host: "ftp.example.com", username: "admin", password: "secret-ftp-password")
        let data = try JSONEncoder().encode(p)
        let str = String(decoding: data, as: UTF8.self)
        #expect(!str.contains("secret-ftp-password"))

        let ls = """
        total 12
        -rw-r--r-- 1 user group 1024 Dec 29 10:00 readme.txt
        drwxr-xr-x 2 user group 4096 Dec 29 10:00 backups
        """
        let entries = RemoteImporters.parseDirectoryListing(ls)
        #expect(entries.count == 2)
        #expect(entries[0].name == "backups" && entries[0].isDirectory)
        #expect(entries[1].name == "readme.txt" && !entries[1].isDirectory)

        let sections = RemoteGroupBuilder.group([
            RemoteProfile(name: "DB", group: "Prod", host: "10.0.0.2"),
            RemoteProfile(name: "App", group: "Prod", host: "10.0.0.1"),
            RemoteProfile(name: "Local", group: "", host: "127.0.0.1"),
            RemoteProfile(name: "Dev", group: "Dev", host: "10.0.1.1")
        ])
        #expect(sections.map(\.name) == ["Dev", "Prod", "General"])
        #expect(sections[1].profiles.map(\.name) == ["App", "DB"])
    }

    @Test("RemoteProfileVault encrypts SSH profiles with AES-256-GCM and rejects wrong key")
    func encryptedVaultRoundTrip() throws {
        let profiles = [
            RemoteProfile(name: "Prod DB", group: "Prod", proto: .ssh, host: "10.20.30.40", port: "2222", username: "root", keyPath: "~/.ssh/id_ed25519", remotePath: "/var/www", password: "ultra-secret-password")
        ]
        let encrypted = try RemoteProfileVault.encrypt(profiles: profiles, machineSeed: "MAC-UUID-1234")
        let rawText = String(decoding: encrypted, as: UTF8.self)
        #expect(rawText.contains("AES-256-GCM"))
        #expect(!rawText.contains("ultra-secret-password"))
        #expect(!rawText.contains("10.20.30.40"))
        #expect(!rawText.contains("Prod DB"))

        let decrypted = try RemoteProfileVault.decrypt(data: encrypted, machineSeed: "MAC-UUID-1234")
        #expect(decrypted.count == 1)
        #expect(decrypted[0].name == "Prod DB")
        #expect(decrypted[0].host == "10.20.30.40")
        #expect(decrypted[0].password == "ultra-secret-password")

        #expect(throws: Error.self) {
            _ = try RemoteProfileVault.decrypt(data: encrypted, machineSeed: "WRONG-UUID")
        }
    }

    @Test("sftpQuote escapes quotes/backslashes and rejects newlines")
    func sftpQuoteSafety() {
        #expect(RemoteProfile.sftpQuote("/var/www/my \"file\"\\a.txt") == "\"/var/www/my \\\"file\\\"\\\\a.txt\"")
        #expect(RemoteProfile.sftpQuote("/tmp/evil\nrm -rf /") == nil)
        #expect(RemoteProfile.sftpQuote("/tmp/evil\rget /etc/passwd") == nil)
    }
}

@Suite("Plugins")
struct PluginTests {
    @Test("PluginManifest parses JSON, clamps interval, and rejects path traversal")
    func pluginManifestValidation() throws {
        let validJSON = """
        {
          "id": "docker-status",
          "name": "Docker",
          "placement": "dock",
          "icon": "shippingbox.fill",
          "command": "docker ps -q | wc -l",
          "interval": 1,
          "popover": "index.html",
          "enabled": true
        }
        """
        let m = try PluginManifest.parse(data: Data(validJSON.utf8))
        #expect(m.id == "docker-status")
        #expect(m.placement == .dock)
        #expect(m.interval == 5) // clamped to minimum 5s
        #expect(m.popover == "index.html")
        #expect(m.enabled)

        let traversalJSON = """
        {"id":"bad","name":"Bad","popover":"../../etc/passwd"}
        """
        #expect(throws: Error.self) {
            _ = try PluginManifest.parse(data: Data(traversalJSON.utf8))
        }
    }
}
