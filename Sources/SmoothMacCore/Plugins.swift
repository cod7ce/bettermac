import Foundation

public enum PluginPlacement: String, Codable, CaseIterable, Equatable, Sendable {
    case dock
    case topbar

    public var label: String {
        switch self {
        case .dock: return "Dock"
        case .topbar: return "Top Bar"
        }
    }
}

public struct PluginManifest: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let placement: PluginPlacement
    public let icon: String
    public let command: String?
    public let interval: Int
    public let onClick: String?
    public let popover: String?
    public let popoverWidth: Int?
    public let popoverHeight: Int?
    public let enabled: Bool

    enum CodingKeys: String, CodingKey {
        case id, name, placement, icon, command, interval, onClick, popover, popoverWidth, popoverHeight, enabled
    }

    public init(
        id: String,
        name: String,
        placement: PluginPlacement = .dock,
        icon: String = "puzzlepiece.extension.fill",
        command: String? = nil,
        interval: Int = 30,
        onClick: String? = nil,
        popover: String? = nil,
        popoverWidth: Int? = nil,
        popoverHeight: Int? = nil,
        enabled: Bool = false
    ) {
        self.id = id
        self.name = name
        self.placement = placement
        self.icon = icon.isEmpty ? "puzzlepiece.extension.fill" : icon
        self.command = command
        self.interval = min(max(interval, 5), 3600)
        self.onClick = onClick
        self.popover = popover
        self.popoverWidth = popoverWidth
        self.popoverHeight = popoverHeight
        self.enabled = enabled
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id).trimmingCharacters(in: .whitespacesAndNewlines)
        name = try c.decode(String.self, forKey: .name).trimmingCharacters(in: .whitespacesAndNewlines)
        placement = try c.decodeIfPresent(PluginPlacement.self, forKey: .placement) ?? .dock
        let rawIcon = try c.decodeIfPresent(String.self, forKey: .icon)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        icon = rawIcon.isEmpty ? "puzzlepiece.extension.fill" : rawIcon
        command = try c.decodeIfPresent(String.self, forKey: .command)
        let rawInterval = try c.decodeIfPresent(Int.self, forKey: .interval) ?? 30
        interval = min(max(rawInterval, 5), 3600)
        onClick = try c.decodeIfPresent(String.self, forKey: .onClick)
        popover = try c.decodeIfPresent(String.self, forKey: .popover)?.trimmingCharacters(in: .whitespacesAndNewlines)
        popoverWidth = try c.decodeIfPresent(Int.self, forKey: .popoverWidth)
        popoverHeight = try c.decodeIfPresent(Int.self, forKey: .popoverHeight)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
    }

    public var validationError: String? {
        guard !id.isEmpty, id.range(of: "^[a-zA-Z0-9._-]+$", options: .regularExpression) != nil else {
            return "Plugin id must only contain letters, numbers, '.', '_', or '-'."
        }
        guard !name.isEmpty else {
            return "Plugin name cannot be empty."
        }
        if let pop = popover, !pop.isEmpty {
            if pop.hasPrefix("/") || pop.contains("..") || pop.contains("\\") {
                return "Popover file must be a relative path inside the plugin folder."
            }
        }
        return nil
    }

    public static func parse(data: Data) throws -> PluginManifest {
        let manifest = try JSONDecoder().decode(PluginManifest.self, from: data)
        if let err = manifest.validationError {
            throw NSError(domain: "BetterMacPlugin", code: 1, userInfo: [NSLocalizedDescriptionKey: err])
        }
        return manifest
    }
}
