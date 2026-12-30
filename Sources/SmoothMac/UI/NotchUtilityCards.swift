import AppKit
import SmoothMacCore
import SwiftUI
import UniformTypeIdentifiers

extension NotchMenuView {
    func utilityDropdown(for utility: NotchUtilityPanel) -> some View {
        Group {
            switch utility {
            case .appleMenu:
                appleMenuCard
            case .media:
                notchMediaCard
            case .scratchpad:
                scratchpadCard
            case .dropShelf:
                dropShelfCard
            case .prayer:
                prayerCard
            case .vpn:
                VPNCard(vpn: store.vpn, theme: store.theme) { store.closeNotchMenu() }
            case .remote:
                RemoteCard(remote: store.remote, theme: store.theme) { store.closeNotchMenu() }
            case .notifications:
                notificationsCard
            case .plugin:
                if let id = store.activePluginID, let plugin = store.plugins.plugin(for: id) {
                    PluginPopoverView(plugin: plugin, store: store) { store.closeNotchMenu() }
                }
            }
        }
        .padding(14)
        .foregroundStyle(store.theme.primaryText)
        .preferredColorScheme(store.theme == .dark ? .dark : .light)
        .liquidGlass(theme: store.theme, cornerRadius: 20, emphasized: true)
    }

    private var notificationsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Notifications", systemImage: "bell.fill")
                    .font(.system(size: 13, weight: .semibold))
                if !store.notificationHistory.isEmpty {
                    Text("\(store.notificationHistory.count)")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(store.theme.secondaryText)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(store.theme.chipBackground, in: Capsule())
                }
                Spacer()
                if !store.notificationHistory.isEmpty {
                    Button("Clear") {
                        store.clearNotifications()
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.orange)
                    .buttonStyle(.plain)
                }
                Button {
                    store.closeNotchMenu()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 22, height: 22)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
            }

            if store.notificationHistory.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "bell.slash")
                        .font(.system(size: 20))
                        .foregroundStyle(store.theme.secondaryText.opacity(0.7))
                    Text("No notifications yet")
                        .font(.system(size: 12, weight: .semibold))
                    Text("macOS banners (with Accessibility) and BetterMac alerts will be saved here.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(store.theme.secondaryText)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(store.notificationHistory) { item in
                            HStack(alignment: .top, spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(item.appName)
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(Color.accentColor)
                                        Spacer()
                                        Text(NotificationHistoryHelper.relativeTime(from: item.timestamp))
                                            .font(.system(size: 9.5, weight: .medium))
                                            .foregroundStyle(store.theme.secondaryText)
                                    }
                                    if !item.title.isEmpty {
                                        Text(item.title)
                                            .font(.system(size: 12, weight: .semibold))
                                            .lineLimit(2)
                                    }
                                    if !item.body.isEmpty {
                                        Text(item.body)
                                            .font(.system(size: 11))
                                            .foregroundStyle(store.theme.secondaryText)
                                            .lineLimit(3)
                                    }
                                }
                                Button {
                                    store.removeNotification(item.id)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(store.theme.secondaryText)
                                        .frame(width: 18, height: 18)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(9)
                            .background(store.theme.chipBackground.opacity(0.65), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }
                    }
                }
                .frame(maxHeight: 280)
            }
        }
    }

    private var appleMenuCard: some View {
        VStack(alignment: .leading, spacing: 2) {
            appleMenuItem("About This Mac", icon: "info.circle") { store.openAboutThisMac() }
            appleMenuItem("System Settings...", icon: "gearshape") { store.openSystemSettings() }
            appleMenuItem("App Store...", icon: "bag") { store.openAppStore() }

            Divider().opacity(0.25).padding(.vertical, 4)

            appleMenuItem("Force Quit...", icon: "xmark.octagon", shortcut: "⌥⌘⎋") { store.openForceQuit() }

            Divider().opacity(0.25).padding(.vertical, 4)

            appleMenuItem("Sleep", icon: "moon") { store.sleepMac() }
            appleMenuItem("Restart...", icon: "arrow.counterclockwise") { store.restartMac() }
            appleMenuItem("Shut Down...", icon: "power") { store.shutDownMac() }

            Divider().opacity(0.25).padding(.vertical, 4)

            appleMenuItem("Lock Screen", icon: "lock", shortcut: "⌃⌘Q") { store.lockScreen() }
            appleMenuItem("Log Out...", icon: "rectangle.portrait.and.arrow.right") { store.logOutMac() }
        }
    }

    private func appleMenuItem(_ title: String, icon: String, shortcut: String = "", action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(store.theme.secondaryText)
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 12.5, weight: .regular))
                Spacer()
                if !shortcut.isEmpty {
                    Text(shortcut)
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(store.theme.secondaryText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var prayerCard: some View {
        let cities = ["Jakarta", "Bandung", "Surabaya", "Yogyakarta", "Semarang", "Medan", "Bekasi", "Tangerang"]
        let nextInfo = store.nextPrayerInfo

        return VStack(alignment: .leading, spacing: 11) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Prayer Times · \(store.prayerCity)", systemImage: "moon.haze.fill")
                        .font(.system(size: 13.5, weight: .semibold))
                    if let hijri = store.prayerSchedule?.hijriDate, !hijri.isEmpty {
                        Text(hijri)
                            .font(.system(size: 11))
                            .foregroundStyle(store.theme.secondaryText)
                    }
                }
                Spacer()
                Button {
                    store.fetchPrayerTimes()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 22, height: 22)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
                .help("Refresh")

                Button {
                    store.closeNotchMenu()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 22, height: 22)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
            }

            if let next = nextInfo {
                HStack {
                    Text("Next: \(next.entry.name)")
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Text("in \(PrayerHelper.formatRemaining(next.remainingMinutes))")
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(red: 0.42, green: 0.86, blue: 0.68))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color(red: 0.20, green: 0.65, blue: 0.48).opacity(0.22), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            }

            if let entries = store.prayerSchedule?.entries {
                VStack(spacing: 4) {
                    ForEach(entries) { entry in
                        let isNext = (nextInfo?.entry.id == entry.id)
                        HStack {
                            Circle()
                                .fill(isNext ? Color(red: 0.42, green: 0.86, blue: 0.68) : store.theme.secondaryText.opacity(0.3))
                                .frame(width: 6, height: 6)
                            Text(entry.name)
                                .font(.system(size: 12.5, weight: isNext ? .bold : .medium))
                            Spacer()
                            Text(entry.time)
                                .font(.system(size: 12.5, weight: isNext ? .bold : .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(isNext ? Color(red: 0.42, green: 0.86, blue: 0.68) : store.theme.primaryText)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            isNext ? store.theme.chipBackground : store.theme.chipBackground.opacity(0.45),
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                        )
                    }
                }
            } else if store.prayerLoading {
                HStack {
                    Spacer()
                    ProgressView().controlSize(.small)
                    Text("Loading schedule...")
                        .font(.system(size: 12))
                        .foregroundStyle(store.theme.secondaryText)
                    Spacer()
                }
                .padding(.vertical, 12)
            } else {
                Text("Failed to load schedule. Click refresh.")
                    .font(.system(size: 12))
                    .foregroundStyle(store.theme.secondaryText)
            }

            Divider().opacity(0.25)

            VStack(alignment: .leading, spacing: 5) {
                Text("Select City (Kemenag RI)")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(store.theme.secondaryText)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 4), spacing: 5) {
                    ForEach(cities, id: \.self) { city in
                        Button(city) {
                            store.setPrayerCity(city)
                        }
                        .font(.system(size: 10.5, weight: store.prayerCity == city ? .bold : .medium))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            store.prayerCity == city ? Color.accentColor.opacity(0.4) : store.theme.chipBackground,
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var notchMediaCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Focus Timer", systemImage: "timer")
                    .font(.system(size: 13.5, weight: .semibold))
                Spacer()
                Button {
                    store.closeNotchMenu()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 20, height: 20)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
            }

            HStack {
                Spacer()
                Text(TimeFormatter.countdown(store.timerRemaining))
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(store.timerRemaining > 0 ? .orange : store.theme.primaryText)
                Spacer()
            }
            .padding(.vertical, 4)

            HStack(spacing: 6) {
                ForEach([5, 15, 25, 45], id: \.self) { mins in
                    Button("\(mins)m") {
                        store.startCountdown(minutes: mins)
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(store.theme.chipBackground, in: Capsule())
                    .buttonStyle(.plain)
                }
            }

            if store.timerRemaining > 0 {
                HStack(spacing: 8) {
                    Button {
                        store.toggleCountdown()
                    } label: {
                        Label(store.timerRunning ? "Pause" : "Resume", systemImage: store.timerRunning ? "pause.fill" : "play.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(Color.orange.opacity(0.28), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        store.resetCountdown()
                    } label: {
                        Text("Reset")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var scratchpadCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Quick Scratchpad", systemImage: "note.text")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                if !store.scratchpadText.isEmpty {
                    Button("Clear") {
                        store.updateScratchpad("")
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.orange)
                    .buttonStyle(.plain)
                }
                Button {
                    store.closeNotchMenu()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 20, height: 20)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
            }

            TextEditor(
                text: Binding(
                    get: { store.scratchpadText },
                    set: { store.updateScratchpad($0) }
                )
            )
            .font(.system(size: 12.5))
            .scrollContentBackground(.hidden)
            .padding(8)
            .frame(height: 170)
            .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private var dropShelfCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Drop Shelf (\(store.shelfItems.count))", systemImage: "tray.and.arrow.down.fill")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                if !store.shelfItems.isEmpty {
                    Button("Clear") { store.clearShelf() }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.orange)
                        .buttonStyle(.plain)
                }
                Button {
                    store.closeNotchMenu()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 20, height: 20)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 6) {
                if store.shelfItems.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "arrow.down.doc")
                            .font(.system(size: 20))
                            .foregroundStyle(store.theme.secondaryText)
                        Text("Drag & drop files or text here")
                            .font(.system(size: 11.5))
                            .foregroundStyle(store.theme.secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 86)
                } else {
                    ScrollView {
                        VStack(spacing: 5) {
                            ForEach(store.shelfItems) { item in
                                HStack(spacing: 7) {
                                    // Native AppKit drag handle supporting real Finder Copy & Cut/Move
                                    NativeDragHandle(
                                        item: item,
                                        textColor: NSColor(store.theme.primaryText),
                                        onMovedOut: {
                                            store.removeShelfItem(item)
                                        },
                                        onClick: {
                                            store.openShelfItem(item)
                                        }
                                    )
                                    .frame(height: 24)
                                    .frame(maxWidth: .infinity)

                                    if item.filePath != nil {
                                        Button {
                                            store.toggleShelfItemMode(item)
                                        } label: {
                                            HStack(spacing: 1) {
                                                Text("Copy")
                                                    .font(.system(size: 9.5, weight: .bold))
                                                    .foregroundStyle(item.transferMode == .copy ? .white : store.theme.secondaryText.opacity(0.65))
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 3)
                                                    .background(
                                                        item.transferMode == .copy ? Color.accentColor : Color.clear,
                                                        in: Capsule()
                                                    )
                                                Text("Cut")
                                                    .font(.system(size: 9.5, weight: .bold))
                                                    .foregroundStyle(item.transferMode == .cut ? .white : store.theme.secondaryText.opacity(0.65))
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 3)
                                                    .background(
                                                        item.transferMode == .cut ? Color.orange : Color.clear,
                                                        in: Capsule()
                                                    )
                                            }
                                            .padding(2)
                                            .background(store.theme.chipBackground, in: Capsule())
                                            .animation(.easeInOut(duration: 0.16), value: item.transferMode)
                                        }
                                        .buttonStyle(.plain)
                                        .help("Toggle drag mode: Copy or Cut (Move)")
                                    }

                                    Button {
                                        store.removeShelfItem(item)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 9.5, weight: .bold))
                                            .foregroundStyle(store.theme.secondaryText)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .help("Drag file to Finder/Folder/App (\(item.transferMode.label) mode), or click to open")
                            }
                        }
                    }
                    .frame(maxHeight: 160)
                }
            }
            .padding(8)
            .background(
                isDropTargeted ? Color.accentColor.opacity(0.22) : store.theme.chipBackground.opacity(0.5),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        isDropTargeted ? Color.accentColor : Color.white.opacity(0.14),
                        style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                    )
            }
            .onDrop(of: [.fileURL, .plainText], isTargeted: $isDropTargeted) { providers in
                handleDrop(providers: providers)
            }
        }
    }

    func handleDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { data, _ in
                    if let urlData = data as? Data, let url = URL(dataRepresentation: urlData, relativeTo: nil) {
                        Task { @MainActor in
                            store.addShelfFile(url: url)
                            if store.activeNotchUtility != .dropShelf {
                                store.toggleNotchUtility(.dropShelf)
                            }
                        }
                    } else if let url = data as? URL {
                        Task { @MainActor in
                            store.addShelfFile(url: url)
                            if store.activeNotchUtility != .dropShelf {
                                store.toggleNotchUtility(.dropShelf)
                            }
                        }
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                accepted = true
                provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { data, _ in
                    if let str = data as? String {
                        Task { @MainActor in
                            store.addShelfText(str)
                        }
                    } else if let raw = data as? Data, let str = String(data: raw, encoding: .utf8) {
                        Task { @MainActor in
                            store.addShelfText(str)
                        }
                    }
                }
            }
        }
        return accepted
    }

}

// MARK: - Native AppKit Drag Source for Real Finder Copy & Cut/Move

private struct NativeDragHandle: NSViewRepresentable {
    let item: ShelfItem
    let textColor: NSColor
    let onMovedOut: () -> Void
    let onClick: () -> Void

    func makeNSView(context: Context) -> DraggableShelfNSView {
        let view = DraggableShelfNSView()
        view.configure(item: item, textColor: textColor, onMovedOut: onMovedOut, onClick: onClick)
        return view
    }

    func updateNSView(_ nsView: DraggableShelfNSView, context: Context) {
        nsView.configure(item: item, textColor: textColor, onMovedOut: onMovedOut, onClick: onClick)
    }
}

private final class DraggableShelfNSView: NSView, NSDraggingSource {
    private var item: ShelfItem?
    private var onMovedOut: (() -> Void)?
    private var onClick: (() -> Void)?
    private var mouseDownPoint: NSPoint = .zero
    private var didStartDrag = false

    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        iconView.imageScaling = .scaleProportionallyDown
        iconView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        addSubview(iconView)
        addSubview(titleLabel)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 18),
            iconView.heightAnchor.constraint(equalToConstant: 18),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 7),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) { nil }

    func configure(item: ShelfItem, textColor: NSColor, onMovedOut: @escaping () -> Void, onClick: @escaping () -> Void) {
        self.item = item
        self.onMovedOut = onMovedOut
        self.onClick = onClick
        titleLabel.stringValue = item.title
        titleLabel.textColor = textColor
        if let path = item.filePath {
            iconView.image = NSWorkspace.shared.icon(forFile: path)
        } else {
            iconView.image = NSImage(systemSymbolName: "doc.text", accessibilityDescription: nil)
        }
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownPoint = convert(event.locationInWindow, from: nil)
        didStartDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard !didStartDrag, let item else { return }
        let current = convert(event.locationInWindow, from: nil)
        if hypot(current.x - mouseDownPoint.x, current.y - mouseDownPoint.y) < 3 { return }
        didStartDrag = true

        let writer: any NSPasteboardWriting
        let dragImage: NSImage
        if let path = item.filePath {
            let url = URL(fileURLWithPath: path)
            writer = url as NSURL
            dragImage = NSWorkspace.shared.icon(forFile: path)
            dragImage.size = NSSize(width: 36, height: 36)
        } else if let text = item.text {
            writer = text as NSString
            dragImage = NSImage(systemSymbolName: "doc.text", accessibilityDescription: nil) ?? NSImage()
            dragImage.size = NSSize(width: 28, height: 28)
        } else {
            return
        }

        let dragItem = NSDraggingItem(pasteboardWriter: writer)
        dragItem.setDraggingFrame(NSRect(x: current.x - 18, y: current.y - 18, width: 36, height: 36), contents: dragImage)
        beginDraggingSession(with: [dragItem], event: event, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        if !didStartDrag {
            onClick?()
        }
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        guard let item else { return .copy }
        if item.filePath != nil && item.transferMode == .cut {
            return .move
        }
        return [.copy, .generic]
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        if operation == .move, let path = item?.filePath, !FileManager.default.fileExists(atPath: path) {
            DispatchQueue.main.async { [weak self] in
                self?.onMovedOut?()
            }
        } else if operation == .move && item?.transferMode == .cut {
            DispatchQueue.main.async { [weak self] in
                self?.onMovedOut?()
            }
        }
    }
}
