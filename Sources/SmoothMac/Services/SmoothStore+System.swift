import AppKit
import ApplicationServices
import Foundation
import ServiceManagement
import SmoothMacCore

@_silgen_name("CGSMainConnectionID")
private func CGSMainConnectionID() -> Int32

@_silgen_name("CGSCopyManagedDisplaySpaces")
private func CGSCopyManagedDisplaySpaces(_ conn: Int32) -> CFArray

extension SmoothStore {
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

    static func migrateLegacyDefaultsIfNeeded() {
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

    func setupLaunchAtLogin() {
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


    // MARK: - In-App Auto-Update (GitHub Releases)

    func scheduleAutoUpdateChecks() {
        guard ForkConfig.autoCheckUpdatesOnLaunch else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
            self?.checkForUpdates(manual: false)
        }
        updateTimer?.invalidate()
        let timer = Timer.scheduledTimer(withTimeInterval: 24 * 3600, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkForUpdates(manual: false)
            }
        }
        timer.tolerance = 300
        updateTimer = timer
    }

    func skipUpdateVersion(_ version: String) {
        UserDefaults.standard.set(version, forKey: skippedUpdateKey)
    }

    func checkForUpdates(manual: Bool = true) {
        guard !isCheckingUpdate, !isInstallingUpdate else { return }
        isCheckingUpdate = true
        if manual {
            updateStatus = "Checking for updates..."
        }
        let current = currentAppVersion
        let arch = AppUpdateHelper.preferredAssetArch
        guard let url = URL(string: ForkConfig.latestReleaseAPIURL) else {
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
                    if manual {
                        self.updateStatus = statusCode == 404
                            ? "No fork releases published yet (v\(current))."
                            : "Update check failed (HTTP \(statusCode))."
                    }
                    return
                }
                let parsed = AppUpdateHelper.parseLatestReleaseJSON(data, currentVersion: current, arch: arch)
                self.availableUpdate = parsed
                if let update = parsed {
                    self.updateStatus = "v\(update.version) available"
                    self.recordNotification(appName: "BetterMac", title: "Update v\(update.version) Available", body: "Open Settings to update.")
                    let skipped = UserDefaults.standard.string(forKey: self.skippedUpdateKey)
                    let shouldPopup = manual || (skipped != update.version && self.promptedUpdateVersion != update.version)
                    if shouldPopup {
                        self.promptedUpdateVersion = update.version
                        self.onUpdateAvailable?(update)
                    }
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
                        /usr/bin/osascript - "$SRC" "$TARGET" <<'APPLESCRIPT'
                    on run argv
                        set srcPath to quoted form of item 1 of argv
                        set dstPath to quoted form of item 2 of argv
                        do shell script "rm -rf " & dstPath & " && /usr/bin/ditto " & srcPath & " " & dstPath with administrator privileges
                    end run
                    APPLESCRIPT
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

}
