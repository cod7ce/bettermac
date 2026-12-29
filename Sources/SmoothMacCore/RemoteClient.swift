import CryptoKit
import Foundation

public enum RemoteProtocol: String, CaseIterable, Codable, Equatable, Sendable {
    case ssh
    case sftp
    case ftp

    public var label: String {
        switch self {
        case .ssh, .sftp: return "SSH / SFTP"
        case .ftp: return "FTP"
        }
    }

    public var defaultPort: String {
        switch self {
        case .ssh, .sftp: return "22"
        case .ftp: return "21"
        }
    }

    public var supportsSSH: Bool {
        self == .ssh || self == .sftp
    }
}

public struct RemoteGroupSection: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let profiles: [RemoteProfile]

    public init(name: String, profiles: [RemoteProfile]) {
        self.id = name
        self.name = name
        self.profiles = profiles
    }
}

public enum RemoteGroupBuilder {
    public static func group(_ profiles: [RemoteProfile]) -> [RemoteGroupSection] {
        let grouped = Dictionary(grouping: profiles) { p -> String in
            let g = p.group.trimmingCharacters(in: .whitespacesAndNewlines)
            return g.isEmpty ? "General" : g
        }
        return grouped.keys.sorted { lhs, rhs in
            if lhs == "General" { return false }
            if rhs == "General" { return true }
            return lhs.localizedCaseInsensitiveCompare(rhs) == .orderedAscending
        }.map { key in
            let sorted = (grouped[key] ?? []).sorted {
                $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
            }
            return RemoteGroupSection(name: key, profiles: sorted)
        }
    }
}

public struct RemoteProfile: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var group: String
    public var proto: RemoteProtocol
    public var host: String
    public var port: String
    public var username: String
    public var keyPath: String
    public var remotePath: String
    public var password: String

    enum CodingKeys: String, CodingKey {
        case id, name, group, proto, host, port, username, keyPath, remotePath
    }

    public init(
        id: UUID = UUID(),
        name: String = "",
        group: String = "",
        proto: RemoteProtocol = .ssh,
        host: String = "",
        port: String = "",
        username: String = "",
        keyPath: String = "",
        remotePath: String = "/",
        password: String = ""
    ) {
        self.id = id
        self.name = name
        self.group = group
        self.proto = proto
        self.host = host
        self.port = port.isEmpty ? proto.defaultPort : port
        self.username = username
        self.keyPath = keyPath
        self.remotePath = remotePath.isEmpty ? "/" : remotePath
        self.password = password
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        group = try c.decodeIfPresent(String.self, forKey: .group) ?? ""
        proto = try c.decodeIfPresent(RemoteProtocol.self, forKey: .proto) ?? .ssh
        host = try c.decodeIfPresent(String.self, forKey: .host) ?? ""
        let rawPort = try c.decodeIfPresent(String.self, forKey: .port) ?? ""
        port = rawPort.isEmpty ? proto.defaultPort : rawPort
        username = try c.decodeIfPresent(String.self, forKey: .username) ?? ""
        keyPath = try c.decodeIfPresent(String.self, forKey: .keyPath) ?? ""
        let rawPath = try c.decodeIfPresent(String.self, forKey: .remotePath) ?? "/"
        remotePath = rawPath.isEmpty ? "/" : rawPath
        password = ""
    }

    public var displayName: String {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !n.isEmpty { return n }
        let h = host.trimmingCharacters(in: .whitespacesAndNewlines)
        return h.isEmpty ? proto.label : h
    }

    public var validationError: String? {
        let h = host.trimmingCharacters(in: .whitespacesAndNewlines)
        if h.isEmpty || h.contains(where: { $0.isWhitespace || "/?#@:".contains($0) }) {
            return "Enter a valid host/IP without spaces or protocol."
        }
        guard let p = Int(port), (1...65535).contains(p) else {
            return "Port must be 1-65535."
        }
        if [name, username, keyPath, remotePath, password].contains(where: { $0.contains(where: \.isNewline) }) {
            return "Fields cannot contain newlines."
        }
        return nil
    }

    /// Shell-safe `ssh` command line for Terminal.app.
    /// Uses `StrictHostKeyChecking=accept-new` so first-time logins auto-accept without prompt
    /// while still rejecting changed host keys (MITM protection).
    public var sshCommandLine: String {
        var parts = ["ssh", "-o", "StrictHostKeyChecking=accept-new"]
        let p = port.trimmingCharacters(in: .whitespacesAndNewlines)
        if !p.isEmpty && p != "22" {
            parts += ["-p", Self.shellQuote(p)]
        }
        let key = keyPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty {
            parts += ["-i", Self.shellQuote(key)]
        }
        let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let h = host.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = user.isEmpty ? h : "\(user)@\(h)"
        parts.append(Self.shellQuote(target))
        return parts.joined(separator: " ")
    }

    public static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// Quotes a path for sftp stdin commands; returns nil if the path contains newlines.
    public static func sftpQuote(_ value: String) -> String? {
        guard !value.contains(where: \.isNewline) else { return nil }
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }
}

public struct RemoteFileEntry: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let isDirectory: Bool
    public let size: String

    public init(name: String, isDirectory: Bool, size: String = "") {
        self.id = "\(isDirectory ? "d" : "f"):\(name)"
        self.name = name
        self.isDirectory = isDirectory
        self.size = size
    }
}

public enum RemoteImporters {
    /// Parses WindTerm `user.sessions` JSON into SSH/SFTP/FTP profiles (metadata only; never touches encrypted secrets).
    public static func parseWindTermSessions(data: Data) -> [RemoteProfile] {
        guard let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        var results: [RemoteProfile] = []
        for item in arr {
            let protoStr = (item["session.protocol"] as? String)?.uppercased() ?? ""
            let proto: RemoteProtocol
            switch protoStr {
            case "SSH": proto = .ssh
            case "SFTP": proto = .sftp
            case "FTP": proto = .ftp
            default: continue
            }

            let rawTarget = (item["session.target"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !rawTarget.isEmpty else { continue }

            var username = ""
            var host = rawTarget
            if let at = rawTarget.firstIndex(of: "@") {
                username = String(rawTarget[..<at])
                host = String(rawTarget[rawTarget.index(after: at)...])
            }
            guard !host.isEmpty else { continue }

            let label = (item["session.label"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let group = (item["session.group"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let portVal: String = {
                if let pInt = item["session.port"] as? Int { return String(pInt) }
                if let pStr = item["session.port"] as? String, !pStr.isEmpty { return pStr }
                return proto.defaultPort
            }()

            results.append(RemoteProfile(
                name: label.isEmpty ? host : label,
                group: group,
                proto: proto,
                host: host,
                port: portVal,
                username: username
            ))
        }
        return results
    }

    /// Parses OpenSSH `~/.ssh/config` into SSH profiles, skipping wildcard `Host *` entries.
    public static func parseSSHConfig(_ content: String) -> [RemoteProfile] {
        var results: [RemoteProfile] = []
        var currentAlias: String?
        var hostName = ""
        var user = ""
        var port = "22"
        var keyPath = ""

        func flush() {
            guard let alias = currentAlias, !alias.isEmpty else { return }
            let resolvedHost = hostName.isEmpty ? alias : hostName
            results.append(RemoteProfile(
                name: alias,
                group: "ssh/config",
                proto: .ssh,
                host: resolvedHost,
                port: port,
                username: user,
                keyPath: keyPath
            ))
        }

        for rawLine in content.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let parts = line.split(maxSplits: 1, whereSeparator: { $0.isWhitespace || $0 == "=" }).map(String.init)
            guard parts.count == 2 else { continue }
            let key = parts[0].lowercased()
            let val = parts[1].trimmingCharacters(in: .whitespaces)

            switch key {
            case "host":
                flush()
                let firstHost = val.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
                if firstHost.contains("*") || firstHost.contains("?") || firstHost.isEmpty {
                    currentAlias = nil
                } else {
                    currentAlias = firstHost
                }
                hostName = ""; user = ""; port = "22"; keyPath = ""
            case "hostname":
                hostName = val
            case "user":
                user = val
            case "port":
                port = val
            case "identityfile":
                keyPath = val
            default:
                break
            }
        }
        flush()
        return results
    }

    /// Parses standard Unix `ls -l` / curl FTP/SFTP directory output into sorted `RemoteFileEntry` items.
    public static func parseDirectoryListing(_ output: String) -> [RemoteFileEntry] {
        var entries: [RemoteFileEntry] = []
        for rawLine in output.split(whereSeparator: \.isNewline) {
            let line = String(rawLine).trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("total ") { continue }
            let cols = line.split(maxSplits: 8, omittingEmptySubsequences: true, whereSeparator: \.isWhitespace).map(String.init)
            if cols.count >= 9, let firstChar = cols[0].first, "dl-".contains(firstChar) {
                let name = cols[8]
                if name == "." || name == ".." { continue }
                let isDir = (firstChar == "d")
                let size = isDir ? "" : cols[4]
                entries.append(RemoteFileEntry(name: name, isDirectory: isDir, size: size))
            }
        }
        return entries.sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory { return lhs.isDirectory }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }
}

public enum RemoteProfileVault {
    private static let salt = "com.bettermac.ssh.vault.v1"
    private static let info = "ssh_profiles"

    private struct VaultRecord: Codable {
        let id: UUID
        let name, group: String
        let proto: RemoteProtocol
        let host, port, username, password, keyPath, remotePath: String

        init(from p: RemoteProfile) {
            id = p.id; name = p.name; group = p.group; proto = p.proto
            host = p.host; port = p.port; username = p.username
            password = p.password; keyPath = p.keyPath; remotePath = p.remotePath
        }

        func toProfile() -> RemoteProfile {
            RemoteProfile(id: id, name: name, group: group, proto: proto,
                          host: host, port: port, username: username,
                          keyPath: keyPath, remotePath: remotePath, password: password)
        }
    }

    /// Encrypts SSH/SFTP/FTP profiles (including passwords) with AES-256-GCM.
    public static func encrypt(profiles: [RemoteProfile], machineSeed: String) throws -> Data {
        try EncryptedVault.encrypt(profiles.map(VaultRecord.init(from:)), machineSeed: machineSeed, salt: salt, info: info)
    }

    /// Decrypts AES-256-GCM vault data back into full `RemoteProfile` items.
    public static func decrypt(data: Data, machineSeed: String) throws -> [RemoteProfile] {
        try EncryptedVault.decrypt([VaultRecord].self, data: data, machineSeed: machineSeed, salt: salt, info: info)
            .map { $0.toProfile() }
    }
}
