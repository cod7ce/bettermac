import AppKit
import Darwin
import IOKit
import Security
import SmoothMacCore

struct VPNSession: Equatable {
    enum State: Equatable { case disconnected, connecting, awaitingOTP, connected, disconnecting }

    var state: State = .disconnected
    var message: String = ""
    var untrustedCert: String? = nil
    var otpInput: String = ""
}

@MainActor
final class VPNController: ObservableObject {
    @Published var profiles: [VPNProfile] = []
    @Published var sessions: [UUID: VPNSession] = [:]
    @Published var editingProfile: VPNProfile?
    @Published var editorError: String = ""

    private static let profilesKey = "SmoothMac.vpn.profiles"
    private static let binary = ["/opt/homebrew/bin/openfortivpn", "/usr/local/bin/openfortivpn"]
        .first { FileManager.default.isExecutableFile(atPath: $0) }
    private let baseDir = FileManager.default.temporaryDirectory.appendingPathComponent("SmoothMacVPN")
    private let defaults = UserDefaults.standard

    // Runs as root. Each VPN profile gets its own log file ($5) and session directory ($2)
    // so multiple openfortivpn tunnels can run concurrently without interfering.
    private static let supervisor = """
    L="$5"; rm -f "$L"; echo "RUN $4" > "$L"; chmod 644 "$L"
    exec 3<>"$2/otp.fifo"
    "$1" -c "$2/config" <&3 >>"$L" 2>&1 &
    p=$!
    while kill -0 $p 2>/dev/null && [ ! -e "$2/stop" ] && kill -0 "$3" 2>/dev/null; do sleep 1; done
    kill -TERM $p 2>/dev/null; wait $p
    exec 3>&-
    echo SMOOTHMAC_EXIT >> "$L"
    """

    private static let appleScript = """
    on run a
    do shell script "/bin/sh -c " & quoted form of item 1 of a & " sh " & quoted form of item 2 of a & " " & quoted form of item 3 of a & " " & quoted form of item 4 of a & " " & quoted form of item 5 of a & " " & quoted form of item 6 of a & " >/dev/null 2>&1 &" with administrator privileges
    end run
    """

    var connectedCount: Int {
        sessions.values.filter { $0.state == .connected }.count
    }

    var anyAwaitingOTP: Bool {
        sessions.values.contains { $0.state == .awaitingOTP }
    }

    func session(for id: UUID) -> VPNSession {
        sessions[id] ?? VPNSession()
    }

    init() {
        // Clean stale temp configs from a previous crash.
        try? FileManager.default.removeItem(at: baseDir)
        loadProfiles()
    }

    // MARK: - Profile Management (Save / Edit / Delete)

    func startAddProfile() {
        editorError = ""
        editingProfile = VPNProfile()
    }

    func startEditProfile(_ profile: VPNProfile) {
        guard session(for: profile.id).state == .disconnected else { return }
        editorError = ""
        editingProfile = profile
    }

    func cancelEdit() {
        editingProfile = nil
        editorError = ""
    }

    func saveEditingProfile() {
        guard var draft = editingProfile else { return }
        draft.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.host = draft.host.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.port = draft.port.trimmingCharacters(in: .whitespacesAndNewlines)
        if let err = draft.validationError {
            editorError = err
            return
        }
        if let idx = profiles.firstIndex(where: { $0.id == draft.id }) {
            profiles[idx] = draft
        } else {
            profiles.append(draft)
        }
        Self.savePassword(draft.password, for: draft.id)
        persistProfiles()
        editingProfile = nil
        editorError = ""
    }

    func deleteProfile(_ id: UUID) {
        guard session(for: id).state == .disconnected else { return }
        profiles.removeAll { $0.id == id }
        sessions.removeValue(forKey: id)
        Self.deletePassword(for: id)
        persistProfiles()
    }

    // MARK: - Per-Profile Connect / Disconnect / Email OTP

    private func sessionDir(for id: UUID) -> URL {
        baseDir.appendingPathComponent(id.uuidString)
    }

    private func logPath(for id: UUID) -> String {
        "/var/run/smoothmac-vpn-\(id.uuidString).log"
    }

    func setOTPInput(_ value: String, for id: UUID) {
        var s = session(for: id)
        s.otpInput = value
        sessions[id] = s
    }

    func connect(_ id: UUID) {
        var s = session(for: id)
        guard s.state == .disconnected else { return }
        guard let binary = Self.binary else {
            s.message = "openfortivpn is not installed (brew install openfortivpn)."
            sessions[id] = s
            return
        }
        guard let target = profiles.first(where: { $0.id == id }) else { return }
        if let error = target.validationError {
            s.message = error
            sessions[id] = s
            return
        }

        let runID = UUID().uuidString
        let fm = FileManager.default
        let dir = sessionDir(for: id)
        let fifoPath = dir.appendingPathComponent("otp.fifo").path
        do {
            try? fm.removeItem(at: dir)
            try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            guard fm.createFile(atPath: dir.appendingPathComponent("config").path,
                                contents: Data(target.configFile.utf8),
                                attributes: [.posixPermissions: 0o600]) else { throw CocoaError(.fileWriteUnknown) }
            guard mkfifo(fifoPath, 0o600) == 0 else {
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
            }
        } catch {
            s.message = "Failed to write config: \(error.localizedDescription)"
            sessions[id] = s
            return
        }

        s.otpInput = ""
        s.untrustedCert = nil
        s.state = .connecting
        s.message = "Waiting for Mac admin password..."
        sessions[id] = s

        let logFile = logPath(for: id)
        Task { await run(binary: binary, profile: target, dir: dir, logFile: logFile, runID: runID) }
    }

    func disconnect(_ id: UUID) {
        var s = session(for: id)
        guard s.state != .disconnected else { return }
        let stopURL = sessionDir(for: id).appendingPathComponent("stop")
        FileManager.default.createFile(atPath: stopURL.path, contents: nil)
        s.state = .disconnecting
        s.message = "Disconnecting..."
        sessions[id] = s
    }

    func submitOTP(for id: UUID) {
        var s = session(for: id)
        guard s.state == .awaitingOTP else { return }
        let code = s.otpInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else {
            s.message = "Enter the OTP code from your email first."
            sessions[id] = s
            return
        }
        guard !code.contains(where: \.isNewline) else {
            s.message = "OTP cannot contain newlines."
            sessions[id] = s
            return
        }

        let fifoURL = sessionDir(for: id).appendingPathComponent("otp.fifo")
        guard let handle = try? FileHandle(forWritingTo: fifoURL) else {
            s.message = "Failed to send OTP to VPN process."
            sessions[id] = s
            return
        }
        try? handle.write(contentsOf: Data((code + "\n").utf8))
        try? handle.close()

        s.otpInput = ""
        s.state = .connecting
        s.message = "Verifying OTP..."
        sessions[id] = s
    }

    func trustCertificate(for id: UUID) {
        var s = session(for: id)
        guard let cert = s.untrustedCert,
              let idx = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles[idx].trustedCert = cert
        s.untrustedCert = nil
        s.message = "Certificate saved. Click Connect again."
        sessions[id] = s
        persistProfiles()
    }

    private func run(binary: String, profile: VPNProfile, dir: URL, logFile: String, runID: String) async {
        let id = profile.id
        let config = dir.appendingPathComponent("config")
        defer { try? FileManager.default.removeItem(at: config) }

        let osa = Process()
        osa.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        osa.arguments = ["-e", Self.appleScript, Self.supervisor, binary, dir.path,
                         String(ProcessInfo.processInfo.processIdentifier), runID, logFile]
        let status: Int32 = await withCheckedContinuation { done in
            osa.terminationHandler = { done.resume(returning: $0.terminationStatus) }
            do { try osa.run() } catch { done.resume(returning: -1) }
        }
        guard status == 0 else {
            var s = session(for: id)
            s.state = .disconnected
            s.message = "Cancelled — admin password was not provided."
            sessions[id] = s
            return
        }

        if session(for: id).state == .connecting {
            var s = session(for: id)
            s.message = "Connecting..."
            sessions[id] = s
        }

        var openedSSO = false
        var promptedOTP = false
        let started = Date()
        while true {
            try? await Task.sleep(for: .seconds(1))
            let log = (try? String(contentsOfFile: logFile, encoding: .utf8)) ?? ""
            let parsed = VPNLogStatus(log: log, runID: runID)
            var s = session(for: id)

            if parsed.awaitingSSO && !openedSSO {
                openedSSO = true
                s.message = "Complete login in your browser..."
                sessions[id] = s
                if let url = URL(string: "https://\(profile.host):\(profile.port)/remote/saml/start?redirect=1") {
                    NSWorkspace.shared.open(url)
                }
            }
            if parsed.awaitingOTP && !promptedOTP && s.state == .connecting {
                promptedOTP = true
                s.state = .awaitingOTP
                s.message = "OTP sent to email. Enter the code and click Send."
                sessions[id] = s
            }
            if parsed.connected && (s.state == .connecting || s.state == .awaitingOTP) {
                s.state = .connected
                s.message = "Connected"
                sessions[id] = s
                try? FileManager.default.removeItem(at: config)
            }
            if parsed.exited {
                s.untrustedCert = parsed.untrustedCert
                s.message = s.state == .disconnecting ? "Disconnected" : (parsed.error ?? "Connection ended.")
                s.state = .disconnected
                sessions[id] = s
                return
            }
            if log.isEmpty && Date().timeIntervalSince(started) > 10 {
                s.state = .disconnected
                s.message = "VPN process failed to start."
                sessions[id] = s
                return
            }
        }
    }

    // MARK: - Encrypted Persistence (~/Documents/BetterMac/vpn_profiles.enc)

    static var vaultDirectoryURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Documents/BetterMac", isDirectory: true)
    }

    static var vaultFileURL: URL {
        vaultDirectoryURL.appendingPathComponent("vpn_profiles.enc")
    }

    private static func machineSeed() -> String {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        if service != 0 {
            defer { IOObjectRelease(service) }
            if let uuid = IORegistryEntryCreateCFProperty(service, kIOPlatformUUIDKey as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String,
               !uuid.isEmpty {
                return uuid
            }
        }
        return "BetterMac-\(NSUserName())"
    }

    private func loadProfiles() {
        let seed = Self.machineSeed()
        if let encrypted = try? Data(contentsOf: Self.vaultFileURL),
           let decrypted = try? VPNProfileVault.decrypt(data: encrypted, machineSeed: seed) {
            profiles = decrypted
            return
        }

        // One-time migration from legacy UserDefaults + Keychain into encrypted ~/Documents/BetterMac/vpn_profiles.enc
        if let data = defaults.data(forKey: Self.profilesKey),
           var decoded = try? JSONDecoder().decode([VPNProfile].self, from: data) {
            for idx in decoded.indices {
                decoded[idx].password = Self.loadPassword(for: decoded[idx].id)
            }
            profiles = decoded
            if !decoded.isEmpty {
                persistProfiles()
            }
        } else if let legacyHost = defaults.string(forKey: "SmoothMac.vpn.host"), !legacyHost.isEmpty {
            let migrated = VPNProfile(
                name: legacyHost,
                host: legacyHost,
                port: defaults.string(forKey: "SmoothMac.vpn.port") ?? "443",
                username: defaults.string(forKey: "SmoothMac.vpn.user") ?? "",
                password: Self.loadLegacyPassword(),
                trustedCert: defaults.string(forKey: "SmoothMac.vpn.cert") ?? "",
                useSSO: defaults.bool(forKey: "SmoothMac.vpn.sso")
            )
            profiles = [migrated]
            Self.savePassword(migrated.password, for: migrated.id)
            persistProfiles()
        }
    }

    private func persistProfiles() {
        let fm = FileManager.default
        let dir = Self.vaultDirectoryURL
        let file = Self.vaultFileURL
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let encrypted = try VPNProfileVault.encrypt(profiles: profiles, machineSeed: Self.machineSeed())
            try encrypted.write(to: file, options: [.atomic])
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            defaults.removeObject(forKey: Self.profilesKey)
        } catch {
            if let data = try? JSONEncoder().encode(profiles) {
                defaults.set(data, forKey: Self.profilesKey)
            }
        }
    }

    private static func keychainQuery(account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.smoothmac.dock.vpn",
         kSecAttrAccount as String: account]
    }

    private static func savePassword(_ password: String, for id: UUID) {
        let query = keychainQuery(account: "password.\(id.uuidString)")
        SecItemDelete(query as CFDictionary)
        if !password.isEmpty {
            var item = query
            item[kSecValueData as String] = Data(password.utf8)
            SecItemAdd(item as CFDictionary, nil)
        }
    }

    private static func deletePassword(for id: UUID) {
        SecItemDelete(keychainQuery(account: "password.\(id.uuidString)") as CFDictionary)
    }

    private static func loadPassword(for id: UUID) -> String {
        var query = keychainQuery(account: "password.\(id.uuidString)")
        query[kSecReturnData as String] = true
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    private static func loadLegacyPassword() -> String {
        var query = keychainQuery(account: "password")
        query[kSecReturnData as String] = true
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }
}
