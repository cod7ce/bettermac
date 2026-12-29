import CryptoKit
import Foundation

public struct VPNProfile: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name, host, port, username, password, otp, trustedCert: String
    public var useSSO: Bool

    enum CodingKeys: String, CodingKey {
        case id, name, host, port, username, trustedCert, useSSO
    }

    public init(id: UUID = UUID(), name: String = "", host: String = "", port: String = "443",
                username: String = "", password: String = "", otp: String = "",
                trustedCert: String = "", useSSO: Bool = false) {
        self.id = id; self.name = name; self.host = host; self.port = port
        self.username = username; self.password = password; self.otp = otp
        self.trustedCert = trustedCert; self.useSSO = useSSO
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        host = try c.decodeIfPresent(String.self, forKey: .host) ?? ""
        port = try c.decodeIfPresent(String.self, forKey: .port) ?? "443"
        username = try c.decodeIfPresent(String.self, forKey: .username) ?? ""
        trustedCert = try c.decodeIfPresent(String.self, forKey: .trustedCert) ?? ""
        useSSO = try c.decodeIfPresent(Bool.self, forKey: .useSSO) ?? false
        password = ""
        otp = ""
    }

    public var displayName: String {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !n.isEmpty { return n }
        let h = host.trimmingCharacters(in: .whitespacesAndNewlines)
        return h.isEmpty ? "VPN" : h
    }

    public var validationError: String? {
        let h = host.trimmingCharacters(in: .whitespaces)
        if h.isEmpty || h.contains(where: { $0.isWhitespace || "/?#@:".contains($0) }) {
            return "Enter server host without https:// or port."
        }
        guard let p = Int(port), (1...65535).contains(p) else { return "Port must be 1-65535." }
        if !useSSO && (username.isEmpty || password.isEmpty) { return "Enter username and password." }
        // A newline would let a value add its own config line.
        if [username, password, otp, trustedCert].contains(where: { $0.contains(where: \.isNewline) }) {
            return "Fields cannot contain newlines."
        }
        return nil
    }

    /// openfortivpn config file contents. Call only when `validationError` is nil.
    public var configFile: String {
        var lines = ["host = \(host.trimmingCharacters(in: .whitespaces))", "port = \(port)",
                     // macOS takes VPN DNS from pppd, not from /etc/resolv.conf.
                     "set-dns = 0", "pppd-use-peerdns = 1"]
        if useSSO {
            lines.append("saml-login = 8020")
        } else {
            lines += ["username = \(username)", "password = \(password)"]
            if !otp.isEmpty { lines.append("otp = \(otp)") }
        }
        if !trustedCert.isEmpty { lines.append("trusted-cert = \(trustedCert)") }
        return lines.joined(separator: "\n") + "\n"
    }
}

public struct VPNLogStatus: Equatable, Sendable {
    public var connected = false
    public var exited = false
    public var awaitingSSO = false
    public var awaitingOTP = false
    public var error: String?
    public var untrustedCert: String?

    /// Ignores logs left over from an earlier run.
    public init(log: String, runID: String) {
        let lines = log.split(whereSeparator: \.isNewline).map(String.init)
        guard lines.first == "RUN \(runID)" else { return }
        for line in lines {
            if line.contains("Tunnel is up and running") { connected = true }
            if line.contains("Listening for SAML login") { awaitingSSO = true }
            if line.localizedCaseInsensitiveContains("Two-factor authentication token") { awaitingOTP = true }
            if line == "SMOOTHMAC_EXIT" { exited = true }
            if error == nil, let r = line.range(of: "ERROR:") { error = String(line[r.upperBound...]).trimmingCharacters(in: .whitespaces) }
            if let r = line.range(of: "trusted-cert[ =]+[0-9a-f]{64}", options: .regularExpression) {
                untrustedCert = String(line[r].suffix(64))
            }
        }
        if connected || exited {
            awaitingSSO = false
            awaitingOTP = false
        }
        if exited { connected = false }
    }
}

public enum EncryptedVault {
    private struct Envelope: Codable {
        let version: Int
        let cipher: String
        let payload: String
    }

    private static func deriveKey(seed: String, salt: String, info: String) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: Data(seed.utf8)),
            salt: Data(salt.utf8),
            info: Data(info.utf8),
            outputByteCount: 32
        )
    }

    public static func encrypt<T: Encodable>(_ value: T, machineSeed: String, salt: String, info: String) throws -> Data {
        let plaintext = try JSONEncoder().encode(value)
        let sealed = try AES.GCM.seal(plaintext, using: deriveKey(seed: machineSeed, salt: salt, info: info))
        guard let combined = sealed.combined else {
            throw NSError(domain: "BetterMacVault", code: 1, userInfo: [NSLocalizedDescriptionKey: "Encryption failed."])
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(Envelope(version: 1, cipher: "AES-256-GCM", payload: combined.base64EncodedString()))
    }

    public static func decrypt<T: Decodable>(_ type: T.Type, data: Data, machineSeed: String, salt: String, info: String) throws -> T {
        let envelope = try JSONDecoder().decode(Envelope.self, from: data)
        guard let combined = Data(base64Encoded: envelope.payload) else {
            throw NSError(domain: "BetterMacVault", code: 2, userInfo: [NSLocalizedDescriptionKey: "Invalid vault payload."])
        }
        let box = try AES.GCM.SealedBox(combined: combined)
        let plaintext = try AES.GCM.open(box, using: deriveKey(seed: machineSeed, salt: salt, info: info))
        return try JSONDecoder().decode(type, from: plaintext)
    }
}

public enum VPNProfileVault {
    private static let salt = "com.bettermac.vpn.vault.v1"
    private static let info = "vpn_profiles"

    private struct VaultRecord: Codable {
        let id: UUID
        let name, host, port, username, password, trustedCert: String
        let useSSO: Bool

        init(from p: VPNProfile) {
            id = p.id; name = p.name; host = p.host; port = p.port
            username = p.username; password = p.password
            trustedCert = p.trustedCert; useSSO = p.useSSO
        }

        func toProfile() -> VPNProfile {
            VPNProfile(id: id, name: name, host: host, port: port,
                       username: username, password: password, otp: "",
                       trustedCert: trustedCert, useSSO: useSSO)
        }
    }

    /// Encrypts VPN profiles (including passwords & trustedCert, excluding ephemeral OTP) with AES-256-GCM.
    public static func encrypt(profiles: [VPNProfile], machineSeed: String) throws -> Data {
        try EncryptedVault.encrypt(profiles.map(VaultRecord.init(from:)), machineSeed: machineSeed, salt: salt, info: info)
    }

    /// Decrypts AES-256-GCM vault data back into full `VPNProfile` items.
    public static func decrypt(data: Data, machineSeed: String) throws -> [VPNProfile] {
        try EncryptedVault.decrypt([VaultRecord].self, data: data, machineSeed: machineSeed, salt: salt, info: info)
            .map { $0.toProfile() }
    }
}
