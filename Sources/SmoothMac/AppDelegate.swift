import AppKit
import SwiftUI

final class FloatingDockPanel: NSPanel {
    var allowKeyFocus: Bool = false
    override var canBecomeKey: Bool { allowKeyFocus }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var dockPanel: FloatingDockPanel?
    private var popoverPanel: FloatingDockPanel?
    private var notchPanel: FloatingDockPanel?
    private var permissionsPanel: FloatingDockPanel?
    private var settingsPanel: FloatingDockPanel?
    private var updatePanel: FloatingDockPanel?
    private var mouseMoveMonitor: Any?
    private let store = SmoothStore()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Keep app out of native macOS Dock (accessory mode)
        NSApp.setActivationPolicy(.accessory)
        installEditMenu()
        updateNotchMetrics()
        createDockPanel()
        createPopoverPanel()
        createNotchPanel()

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updateNotchMetrics()
                self?.positionDockPanel()
                self?.positionPopoverPanel()
                self?.positionNotchPanel()
            }
        }

        // Close popover (and auto-hide dock if in Auto-Hide mode) when clicking outside
        NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.store.handleOutsideClick()
            }
        }

        store.onDockVisibilityChanged = { [weak self] visible in
            self?.dockPanel?.ignoresMouseEvents = !visible
            if visible {
                self?.dockPanel?.orderFrontRegardless()
            } else {
                self?.popoverPanel?.orderOut(nil)
            }
            self?.syncMouseMoveMonitor()
        }
        store.onDockPopoverChanged = { [weak self] isOpen in
            guard let self, let pop = self.popoverPanel else { return }
            if isOpen {
                self.positionPopoverPanel()
                pop.orderFrontRegardless()
            } else {
                pop.orderOut(nil)
            }
        }
        store.onNotchMenuChanged = { [weak self] _ in
            self?.positionNotchPanel()
        }
        store.onNotchStyleChanged = { [weak self] style in
            guard let notch = self?.notchPanel else { return }
            if style == .off {
                notch.orderOut(nil)
            } else {
                self?.positionNotchPanel()
                notch.orderFrontRegardless()
            }
        }
        store.onNotchKeyboardFocusChanged = { [weak self] needsKeyboard in
            guard let notch = self?.notchPanel else { return }
            notch.allowKeyFocus = needsKeyboard
            if needsKeyboard {
                notch.makeKeyAndOrderFront(nil)
            } else {
                notch.resignKey()
            }
        }
        store.onLauncherFocusChanged = { [weak self] needsKeyboard in
            guard let pop = self?.popoverPanel else { return }
            pop.allowKeyFocus = needsKeyboard
            if needsKeyboard {
                pop.makeKeyAndOrderFront(nil)
            } else {
                pop.resignKey()
            }
        }
        store.onOpenPermissionsWindow = { [weak self] in
            self?.showPermissionsWindow()
        }
        store.onOpenSettingsWindow = { [weak self] in
            self?.showSettingsWindow()
        }
        store.onUpdateAvailable = { [weak self] _ in
            self?.showUpdateWindow()
        }
        dockPanel?.ignoresMouseEvents = !store.isDockVisible
        syncMouseMoveMonitor()

        if !store.suppressPermissionsPrompt && store.hasMissingPermissions {
            showPermissionsWindow()
        }
    }

    private func showPermissionsWindow() {
        showCenteredPanel(&permissionsPanel, size: NSSize(width: 464, height: 390)) {
            PermissionsPromptView(store: store) { [weak self] in
                self?.permissionsPanel?.orderOut(nil)
                self?.permissionsPanel = nil
            }
        }
    }

    private func showSettingsWindow() {
        showCenteredPanel(&settingsPanel, size: NSSize(width: 580, height: 460)) {
            SettingsWindowView(store: store) { [weak self] in
                self?.settingsPanel?.orderOut(nil)
                self?.settingsPanel = nil
            }
        }
    }

    private func showUpdateWindow() {
        showCenteredPanel(&updatePanel, size: NSSize(width: 464, height: 420)) {
            UpdateAvailableView(store: store) { [weak self] in
                self?.updatePanel?.orderOut(nil)
                self?.updatePanel = nil
            }
        }
    }

    private func showCenteredPanel<Content: View>(
        _ slot: inout FloatingDockPanel?,
        size: NSSize,
        @ViewBuilder content: () -> Content
    ) {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let rect = NSRect(
            x: frame.midX - size.width / 2,
            y: frame.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
        if let existing = slot {
            existing.setFrame(rect, display: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }
        let panel = makePanel(frame: rect, level: .floating)
        panel.allowKeyFocus = true
        panel.isMovableByWindowBackground = true
        let hosting = NSHostingView(rootView: content())
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hosting
        panel.makeKeyAndOrderFront(nil)
        slot = panel
    }

    private func syncMouseMoveMonitor() {
        let shouldMonitor = store.dockMode == .autoHide && !store.isDockVisible
        if shouldMonitor && mouseMoveMonitor == nil {
            mouseMoveMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
                let loc = NSEvent.mouseLocation
                guard let frame = (NSScreen.main ?? NSScreen.screens.first)?.frame,
                      loc.x >= frame.minX && loc.x <= frame.maxX && loc.y <= frame.minY + 6 else { return }
                Task { @MainActor [weak self] in
                    guard let self, self.store.dockMode == .autoHide, !self.store.isDockVisible else { return }
                    self.store.setDockVisible(true)
                }
            }
        } else if !shouldMonitor, let monitor = mouseMoveMonitor {
            NSEvent.removeMonitor(monitor)
            mouseMoveMonitor = nil
        }
    }

    // Accessory apps have no menu bar, but Cmd+C/V/A in text fields still needs these items.
    private func installEditMenu() {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let item = NSMenuItem()
        item.submenu = edit
        let main = NSMenu()
        main.addItem(item)
        NSApp.mainMenu = main
    }

    private func updateNotchMetrics() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            let gap = right.minX - left.maxX
            store.notchWidth = max(160, gap)
            store.notchHeight = max(32, left.height)
        } else {
            store.notchWidth = 180
            store.notchHeight = 34
        }
    }

    // MARK: - Dock Bar Panel (fixed height 72pt — never resizes or jumps)

    private func createDockPanel() {
        let panel = makePanel(frame: targetDockFrame(), level: .floating)
        let hostingView = NSHostingView(rootView: SmoothDockBarView(store: store))
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hostingView
        panel.orderFrontRegardless()
        self.dockPanel = panel
    }

    private func positionDockPanel() {
        dockPanel?.setFrame(targetDockFrame(), display: true)
    }

    private func targetDockFrame() -> NSRect {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return NSRect(x: frame.minX, y: frame.minY, width: frame.width, height: 72)
    }

    // MARK: - Popover Overlay Panel (shown only when a dock popover is open)

    private func createPopoverPanel() {
        let panel = makePanel(frame: targetPopoverFrame(), level: .floating)
        let hostingView = NSHostingView(rootView: SmoothPopoverOverlayView(store: store))
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hostingView
        // Hidden initially so it never intercepts clicks
        panel.orderOut(nil)
        self.popoverPanel = panel
    }

    private func positionPopoverPanel() {
        popoverPanel?.setFrame(targetPopoverFrame(), display: true)
    }

    private func targetPopoverFrame() -> NSRect {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let width: CGFloat = {
            if store.activePopover == .windowPreview {
                let count = max(1, min(store.hoveredWindows.count, 4))
                return min(frame.width - 24, CGFloat(count) * 196 + 56)
            }
            return 420
        }()
        let rawHeight: CGFloat = (store.activePopover == .windowPreview) ? 210 : 520
        let height = min(rawHeight, max(200, frame.height - 96))
        let desiredCenterX = (store.popoverAnchorX != nil) ? (frame.minX + store.popoverAnchorX!) : frame.midX
        let rawOriginX = desiredCenterX - (width / 2)
        let clampedX = min(max(frame.minX + 12, rawOriginX), frame.maxX - width - 12)
        return NSRect(x: clampedX, y: frame.minY + 64, width: width, height: height)
    }

    // MARK: - Top Notch Menu Panel

    private func createNotchPanel() {
        let level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        let panel = makePanel(frame: targetNotchFrame(), level: level)
        let hostingView = NSHostingView(rootView: NotchMenuView(store: store))
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hostingView
        if store.topBarStyle == .off {
            panel.orderOut(nil)
        } else {
            panel.orderFrontRegardless()
        }
        self.notchPanel = panel
    }

    private func positionNotchPanel() {
        notchPanel?.setFrame(targetNotchFrame(), display: true)
    }

    private func targetNotchFrame() -> NSRect {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let isOpen = (store.activeNotchMenuID != nil || store.activeNotchUtility != nil)
        let hasTooltip = (store.topBarTooltip != nil)
        let height: CGFloat = isOpen ? 480 : (hasTooltip ? store.notchHeight + 34 : store.notchHeight)
        return NSRect(x: frame.minX, y: frame.maxY - height, width: frame.width, height: height)
    }

    private func makePanel(frame: NSRect, level: NSWindow.Level) -> FloatingDockPanel {
        let panel = FloatingDockPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = level
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        return panel
    }
}
