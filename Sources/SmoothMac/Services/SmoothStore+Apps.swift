import AppKit
import ApplicationServices
@preconcurrency import ScreenCaptureKit
import SmoothMacCore

extension SmoothStore {
    // MARK: - Apps

    func setupWorkspaceObservers() {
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

    func loadInstalledApps() {
        probeQueue.async { [weak self] in
            let apps = SystemProbes.scanInstalledApps()
            Task { @MainActor [weak self] in
                self?.installedApps = apps
            }
        }
    }

    /// Reads visible macOS Notification Center banners via Accessibility and stores them in notificationHistory.
    func captureMacOSNotificationBanners() {
        guard AXIsProcessTrusted(),
              let ncApp = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first else {
            return
        }
        let axApp = AXUIElementCreateApplication(ncApp.processIdentifier)
        var windowsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &windowsRef) == .success,
              let windows = windowsRef as? [AXUIElement] else {
            return
        }

        for win in windows {
            var texts: [String] = []
            Self.collectStaticTexts(in: win, depth: 0, into: &texts)
            let cleaned = texts
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            guard !cleaned.isEmpty else { continue }
            let appName: String
            let title: String
            let body: String
            if cleaned.count >= 3 {
                appName = cleaned[0]
                title = cleaned[1]
                body = cleaned.dropFirst(2).joined(separator: " — ")
            } else if cleaned.count == 2 {
                appName = "macOS"
                title = cleaned[0]
                body = cleaned[1]
            } else {
                appName = "macOS"
                title = cleaned[0]
                body = ""
            }
            recordNotification(appName: appName, title: title, body: body)
        }
    }

    private static func collectStaticTexts(in element: AXUIElement, depth: Int, into out: inout [String]) {
        guard depth < 7, out.count < 6 else { return }
        var roleRef: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleRef)
        if (roleRef as? String) == "AXStaticText" {
            var valRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &valRef) == .success,
               let text = valRef as? String, !text.isEmpty {
                out.append(text)
            }
            return
        }
        var childrenRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenRef) == .success,
              let children = childrenRef as? [AXUIElement] else { return }
        for child in children {
            collectStaticTexts(in: child, depth: depth + 1, into: &out)
        }
    }

}
