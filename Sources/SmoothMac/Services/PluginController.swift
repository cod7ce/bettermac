import AppKit
import Darwin
import Foundation
import SmoothMacCore

struct LoadedPlugin: Identifiable, Equatable {
    let manifest: PluginManifest
    let directoryURL: URL
    let popoverURL: URL?

    var id: String { manifest.id }
    var isEnabled: Bool { manifest.enabled }
}

@MainActor
final class PluginController: ObservableObject {
    @Published var plugins: [LoadedPlugin] = []
    @Published var outputs: [String: String] = [:]

    static var pluginsDirectoryURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Documents/BetterMac/plugins", isDirectory: true)
    }

    private var lastRunAt: [String: Date] = [:]
    private var refreshTimer: Timer?
    nonisolated(unsafe) private var dirWatcher: DispatchSourceFileSystemObject?
    private let execQueue = DispatchQueue(label: "com.bettermac.plugins", qos: .utility, attributes: .concurrent)

    var dockPlugins: [LoadedPlugin] {
        plugins.filter { $0.isEnabled && $0.manifest.placement == .dock }
    }

    var topBarPlugins: [LoadedPlugin] {
        plugins.filter { $0.isEnabled && $0.manifest.placement == .topbar }
    }

    func plugin(for id: String) -> LoadedPlugin? {
        plugins.first { $0.id == id }
    }

    func summaryText(for id: String) -> String? {
        guard let raw = outputs[id] else { return nil }
        let firstLine = raw.split(whereSeparator: \.isNewline).first.map(String.init)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return firstLine.isEmpty ? nil : String(firstLine.prefix(28))
    }

    init() {
        ensureDirectoryExists()
        reload()
        startWatcher()
        startTimer()
    }

    deinit {
        dirWatcher?.cancel()
    }

    private func ensureDirectoryExists() {
        try? FileManager.default.createDirectory(at: Self.pluginsDirectoryURL, withIntermediateDirectories: true)
    }

    func reload() {
        ensureDirectoryExists()
        let fm = FileManager.default
        let root = Self.pluginsDirectoryURL
        guard let subdirs = try? fm.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            plugins = []
            return
        }

        var loaded: [LoadedPlugin] = []
        for dir in subdirs.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let manifestURL = dir.appendingPathComponent("plugin.json")
            guard fm.fileExists(atPath: manifestURL.path),
                  let data = try? Data(contentsOf: manifestURL),
                  let manifest = try? PluginManifest.parse(data: data) else {
                continue
            }
            var popURL: URL? = nil
            if let pop = manifest.popover, !pop.isEmpty {
                let candidate = dir.appendingPathComponent(pop).standardizedFileURL
                if candidate.path.hasPrefix(dir.standardizedFileURL.path + "/"),
                   fm.fileExists(atPath: candidate.path) {
                    popURL = candidate
                }
            }
            loaded.append(LoadedPlugin(manifest: manifest, directoryURL: dir, popoverURL: popURL))
        }

        plugins = loaded
        let validIDs = Set(loaded.map(\.id))
        outputs = outputs.filter { validIDs.contains($0.key) }
        lastRunAt = lastRunAt.filter { validIDs.contains($0.key) }
        runDueCommands(force: true)
    }

    func setEnabled(_ enabled: Bool, for id: String) {
        guard let plugin = plugin(for: id) else { return }
        let manifestURL = plugin.directoryURL.appendingPathComponent("plugin.json")
        guard let data = try? Data(contentsOf: manifestURL),
              var json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return
        }
        json["enabled"] = enabled
        if let encoded = try? JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys]) {
            try? encoded.write(to: manifestURL, options: [.atomic])
            reload()
        }
    }

    func deletePlugin(_ id: String) {
        guard let plugin = plugin(for: id) else { return }
        try? FileManager.default.removeItem(at: plugin.directoryURL)
        reload()
    }

    func runAction(for plugin: LoadedPlugin) {
        guard let cmd = plugin.manifest.onClick?.trimmingCharacters(in: .whitespacesAndNewlines),
              !cmd.isEmpty else { return }
        let cwd = plugin.directoryURL
        execQueue.async {
            _ = Self.runShell(command: cmd, cwd: cwd, timeout: 10)
        }
    }

    func refreshPlugin(_ id: String) {
        guard let plugin = plugin(for: id),
              let cmd = plugin.manifest.command?.trimmingCharacters(in: .whitespacesAndNewlines),
              !cmd.isEmpty else { return }
        lastRunAt[id] = Date()
        let cwd = plugin.directoryURL
        execQueue.async { [weak self] in
            let out = Self.runShell(command: cmd, cwd: cwd, timeout: 5)
            Task { @MainActor [weak self] in
                self?.outputs[id] = out
            }
        }
    }

    func openPluginsFolder() {
        ensureDirectoryExists()
        NSWorkspace.shared.open(Self.pluginsDirectoryURL)
    }

    func createSamplePlugin() {
        ensureDirectoryExists()
        let dir = Self.pluginsDirectoryURL.appendingPathComponent("hello-widget", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let manifest = """
        {
          "id": "hello-widget",
          "name": "Hello",
          "placement": "dock",
          "icon": "sparkles",
          "command": "date '+%H:%M'",
          "interval": 30,
          "popover": "index.html",
          "popoverWidth": 300,
          "popoverHeight": 210,
          "enabled": true
        }
        """
        let html = """
        <!doctype html>
        <html>
        <head>
        <meta charset="utf-8" />
        <style>
          * { box-sizing: border-box; font-family: -apple-system, BlinkMacSystemFont, sans-serif; }
          html, body { margin: 0; padding: 0; background: transparent; color: #f5f7ff; }
          .card { padding: 14px; display: flex; flex-direction: column; gap: 10px; }
          h3 { margin: 0; font-size: 14px; }
          p { margin: 0; font-size: 12px; opacity: 0.8; line-height: 1.4; }
          button {
            border: 0; border-radius: 10px; padding: 8px 12px; cursor: pointer;
            background: rgba(90, 165, 255, 0.35); color: #fff; font-weight: 600; font-size: 12px;
          }
          button:hover { background: rgba(90, 165, 255, 0.55); }
        </style>
        </head>
        <body>
          <div class="card">
            <h3>Hello BetterMac Plugin</h3>
            <p>Edit <code>~/Documents/BetterMac/plugins/hello-widget/</code> or create plugins via BetterMac MCP.</p>
            <button onclick="window.bettermac.notify('Hello Plugin', 'Custom HTML plugin works!')">
              Send Test Notification
            </button>
          </div>
        </body>
        </html>
        """
        try? manifest.write(to: dir.appendingPathComponent("plugin.json"), atomically: true, encoding: .utf8)
        try? html.write(to: dir.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)
        reload()
    }

    // MARK: - Watcher & Timer

    private func startWatcher() {
        let fd = open(Self.pluginsDirectoryURL.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let src = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete, .attrib],
            queue: .main
        )
        src.setEventHandler { [weak self] in
            Task { @MainActor [weak self] in
                self?.reload()
            }
        }
        src.setCancelHandler {
            close(fd)
        }
        src.resume()
        dirWatcher = src
    }

    private func startTimer() {
        let t = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.runDueCommands(force: false)
            }
        }
        t.tolerance = 1.0
        refreshTimer = t
    }

    private func runDueCommands(force: Bool) {
        let now = Date()
        for plugin in plugins where plugin.isEnabled {
            guard let cmd = plugin.manifest.command?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !cmd.isEmpty else { continue }
            let last = lastRunAt[plugin.id] ?? .distantPast
            if force || now.timeIntervalSince(last) >= Double(plugin.manifest.interval) {
                refreshPlugin(plugin.id)
            }
        }
    }

    private nonisolated static func runShell(command: String, cwd: URL, timeout: TimeInterval) -> String {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", command]
        task.currentDirectoryURL = cwd
        let outPipe = Pipe()
        task.standardOutput = outPipe
        task.standardError = FileHandle.nullDevice

        do {
            try task.run()
            let killer = DispatchWorkItem {
                if task.isRunning { task.terminate() }
            }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: killer)
            let data = outPipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            killer.cancel()
            return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            return ""
        }
    }
}
