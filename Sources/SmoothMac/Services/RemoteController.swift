import AppKit
import os
import SmoothMacCore

@MainActor
final class RemoteController: ObservableObject {
    @Published var profiles: [RemoteProfile] = []
    @Published var editingProfile: RemoteProfile?
    @Published var editorError: String = ""
    @Published var statusMessage: String = ""

    // Active SFTP/FTP browser state
    @Published var browsingProfile: RemoteProfile?
    @Published var currentRemotePath: String = "/"
    @Published var remoteEntries: [RemoteFileEntry] = []
    @Published var isLoadingRemote: Bool = false

    private static let profilesKey = "SmoothMac.remote.profiles"
    private let defaults = UserDefaults.standard
    private let ioQueue = DispatchQueue(label: "com.smoothmac.remote", qos: .userInitiated)

    init() {
        loadProfiles()
    }

    // MARK: - Profile CRUD

    func startAddProfile(proto: RemoteProtocol) {
        editorError = ""
        editingProfile = RemoteProfile(proto: proto)
    }

    func startEditProfile(_ profile: RemoteProfile) {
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
        draft.group = draft.group.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.host = draft.host.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.port = draft.port.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.username = draft.username.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.keyPath = draft.keyPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if draft.remotePath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            draft.remotePath = "/"
        }

        if let err = draft.validationError {
            editorError = err
            return
        }
        if let idx = profiles.firstIndex(where: { $0.id == draft.id }) {
            profiles[idx] = draft
        } else {
            profiles.append(draft)
        }
        persistProfiles()
        editingProfile = nil
        editorError = ""
        statusMessage = "\"\(draft.displayName)\" saved."
    }

    func deleteProfile(_ id: UUID) {
        if browsingProfile?.id == id {
            closeBrowser()
        }
        profiles.removeAll { $0.id == id }
        persistProfiles()
    }

    // MARK: - Import from WindTerm & ~/.ssh/config

    func importWindTermAndSSHConfig() {
        let home = NSHomeDirectory()
        var imported: [RemoteProfile] = []

        // Scan WindTerm profiles (e.g. ~/.wind/profiles/default.v10/terminal/user.sessions)
        let windProfilesDir = (home as NSString).appendingPathComponent(".wind/profiles")
        if let subdirs = try? FileManager.default.contentsOfDirectory(atPath: windProfilesDir) {
            for sub in subdirs {
                let sessionPath = "\(windProfilesDir)/\(sub)/terminal/user.sessions"
                if let data = try? Data(contentsOf: URL(fileURLWithPath: sessionPath)) {
                    imported += RemoteImporters.parseWindTermSessions(data: data)
                }
            }
        }

        // Scan ~/.ssh/config
        let sshConfigPath = (home as NSString).appendingPathComponent(".ssh/config")
        if let content = try? String(contentsOfFile: sshConfigPath, encoding: .utf8) {
            imported += RemoteImporters.parseSSHConfig(content)
        }

        var existingKeys = Set(profiles.map { "\($0.proto.rawValue)|\($0.host.lowercased())|\($0.port)|\($0.username.lowercased())" })
        var added = 0
        for item in imported {
            let key = "\(item.proto.rawValue)|\(item.host.lowercased())|\(item.port)|\(item.username.lowercased())"
            if existingKeys.insert(key).inserted {
                profiles.append(item)
                added += 1
            }
        }

        if added > 0 {
            persistProfiles()
            statusMessage = "Imported \(added) sessions from WindTerm / ssh config."
        } else if imported.isEmpty {
            statusMessage = "No sessions found in WindTerm / ~/.ssh/config."
        } else {
            statusMessage = "All \(imported.count) sessions are already imported."
        }
    }

    // MARK: - SSH Launch in Terminal.app (auto-login via SSH_ASKPASS_REQUIRE when Keychain password is set)

    func openSSHInTerminal(_ profile: RemoteProfile) {
        var cmd = profile.sshCommandLine
        var tempDirToClean: URL?

        if !profile.password.isEmpty {
            let dir = FileManager.default.temporaryDirectory
                .appendingPathComponent("SmoothMacSSH")
                .appendingPathComponent(UUID().uuidString)
            let passFile = dir.appendingPathComponent("secret")
            let askpassScript = dir.appendingPathComponent("askpass.sh")
            let fm = FileManager.default
            do {
                try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
                guard fm.createFile(atPath: passFile.path, contents: Data(profile.password.utf8), attributes: [.posixPermissions: 0o600]) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                let scriptBody = """
                #!/bin/sh
                cat \(RemoteProfile.shellQuote(passFile.path))
                printf '\\n'
                rm -rf \(RemoteProfile.shellQuote(dir.path))
                """
                guard fm.createFile(atPath: askpassScript.path, contents: Data(scriptBody.utf8), attributes: [.posixPermissions: 0o700]) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                cmd = "SSH_ASKPASS=\(RemoteProfile.shellQuote(askpassScript.path)) SSH_ASKPASS_REQUIRE=force \(cmd)"
                tempDirToClean = dir
            } catch {
                // Fall back to interactive SSH prompt if temp file creation fails
            }
        }

        let escaped = cmd
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        tell application "Terminal"
            do script "\(escaped)"
            activate
        end tell
        """
        ioQueue.async {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            task.arguments = ["-e", script]
            try? task.run()
        }
        // Fallback cleanup if SSH key succeeded without invoking askpass
        if let dir = tempDirToClean {
            ioQueue.asyncAfter(deadline: .now() + 25) {
                try? FileManager.default.removeItem(at: dir)
            }
        }
        statusMessage = "Opening \(profile.displayName) in Terminal..."
    }

    // MARK: - SFTP / FTP Mini File Browser (using macOS curl with stdin config for secret safety)

    func openBrowser(for profile: RemoteProfile) {
        browsingProfile = profile
        let startPath = normalizedDirPath(profile.remotePath)
        currentRemotePath = startPath
        remoteEntries = []
        fetchDirectory(profile: profile, path: startPath)
    }

    func closeBrowser() {
        browsingProfile = nil
        remoteEntries = []
        isLoadingRemote = false
    }

    func navigateInto(_ entry: RemoteFileEntry) {
        guard entry.isDirectory, let profile = browsingProfile else { return }
        let nextPath = normalizedDirPath(currentRemotePath + entry.name)
        currentRemotePath = nextPath
        fetchDirectory(profile: profile, path: nextPath)
    }

    func navigateUp() {
        guard let profile = browsingProfile, currentRemotePath != "/" else { return }
        let trimmed = currentRemotePath.hasSuffix("/") ? String(currentRemotePath.dropLast()) : currentRemotePath
        let parent = (trimmed as NSString).deletingLastPathComponent
        let nextPath = normalizedDirPath(parent)
        currentRemotePath = nextPath
        fetchDirectory(profile: profile, path: nextPath)
    }

    func refreshCurrentDirectory() {
        guard let profile = browsingProfile else { return }
        fetchDirectory(profile: profile, path: currentRemotePath)
    }

    func downloadFile(_ entry: RemoteFileEntry) {
        guard !entry.isDirectory, let profile = browsingProfile else { return }

        let savePanel = NSSavePanel()
        savePanel.nameFieldStringValue = entry.name
        savePanel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        savePanel.prompt = "Download"
        savePanel.canCreateDirectories = true
        guard savePanel.runModal() == .OK, let dest = savePanel.url else { return }

        let remoteFile = currentRemotePath + entry.name
        guard profile.proto == .ftp || (RemoteProfile.sftpQuote(remoteFile) != nil && RemoteProfile.sftpQuote(dest.path) != nil) else {
            statusMessage = "Path cannot contain newlines."
            return
        }
        isLoadingRemote = true
        statusMessage = "Downloading \(entry.name)..."
        ioQueue.async { [weak self] in
            let res: (code: Int32, stdout: String, stderr: String)
            if profile.proto == .ftp {
                let remoteURL = Self.buildCurlURL(profile: profile, path: remoteFile)
                let cfg = Self.curlStdinConfig(profile: profile)
                res = Self.runCurl(args: ["-sS", "-K", "-", "-o", dest.path, remoteURL], stdinConfig: cfg)
            } else if let qRemote = RemoteProfile.sftpQuote(remoteFile), let qDest = RemoteProfile.sftpQuote(dest.path) {
                res = Self.runSFTP(profile: profile, batchCommands: "get \(qRemote) \(qDest)\n")
            } else {
                res = (-1, "", "Path cannot contain newlines.")
            }
            Task { @MainActor [weak self] in
                self?.isLoadingRemote = false
                if res.code == 0 {
                    self?.statusMessage = "Saved: \(dest.path)"
                } else {
                    self?.statusMessage = "Download failed: \(res.stderr.isEmpty ? "exit \(res.code)" : res.stderr)"
                }
            }
        }
    }

    func pickAndUploadFile() {
        guard let profile = browsingProfile else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Upload"
        guard panel.runModal() == .OK, let fileURL = panel.url else { return }

        let fileName = fileURL.lastPathComponent
        let remoteFile = currentRemotePath + fileName
        let pathSnapshot = currentRemotePath
        guard profile.proto == .ftp || (RemoteProfile.sftpQuote(fileURL.path) != nil && RemoteProfile.sftpQuote(remoteFile) != nil) else {
            statusMessage = "Path cannot contain newlines."
            return
        }

        isLoadingRemote = true
        statusMessage = "Uploading \(fileName)..."
        ioQueue.async { [weak self] in
            let res: (code: Int32, stdout: String, stderr: String)
            if profile.proto == .ftp {
                let remoteURL = Self.buildCurlURL(profile: profile, path: remoteFile)
                let cfg = Self.curlStdinConfig(profile: profile)
                res = Self.runCurl(args: ["-sS", "-K", "-", "-T", fileURL.path, remoteURL], stdinConfig: cfg)
            } else if let qLocal = RemoteProfile.sftpQuote(fileURL.path), let qRemote = RemoteProfile.sftpQuote(remoteFile) {
                res = Self.runSFTP(profile: profile, batchCommands: "put \(qLocal) \(qRemote)\n")
            } else {
                res = (-1, "", "Path cannot contain newlines.")
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isLoadingRemote = false
                if res.code == 0 {
                    self.statusMessage = "Uploaded \(fileName)."
                    self.fetchDirectory(profile: profile, path: pathSnapshot)
                } else {
                    self.statusMessage = "Upload failed: \(res.stderr.isEmpty ? "exit \(res.code)" : res.stderr)"
                }
            }
        }
    }

    private func fetchDirectory(profile: RemoteProfile, path: String) {
        let dirPath = normalizedDirPath(path)
        guard profile.proto == .ftp || RemoteProfile.sftpQuote(dirPath) != nil else {
            statusMessage = "Path cannot contain newlines."
            return
        }

        isLoadingRemote = true
        statusMessage = "Loading \(dirPath)..."
        ioQueue.async { [weak self] in
            let res: (code: Int32, stdout: String, stderr: String)
            if profile.proto == .ftp {
                let remoteURL = Self.buildCurlURL(profile: profile, path: dirPath)
                let cfg = Self.curlStdinConfig(profile: profile)
                res = Self.runCurl(args: ["-sS", "-K", "-", remoteURL], stdinConfig: cfg)
            } else if let qDir = RemoteProfile.sftpQuote(dirPath) {
                res = Self.runSFTP(profile: profile, batchCommands: "ls -la \(qDir)\n")
            } else {
                res = (-1, "", "Path cannot contain newlines.")
            }
            let parsed = RemoteImporters.parseDirectoryListing(res.stdout)
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isLoadingRemote = false
                if res.code == 0 {
                    self.remoteEntries = parsed
                    self.statusMessage = "\(parsed.count) items in \(dirPath)"
                } else {
                    self.remoteEntries = []
                    self.statusMessage = res.stderr.isEmpty ? "Connection failed (exit \(res.code))." : res.stderr
                }
            }
        }
    }

    private func normalizedDirPath(_ path: String) -> String {
        var p = path.trimmingCharacters(in: .whitespacesAndNewlines)
        if !p.hasPrefix("/") { p = "/" + p }
        if !p.hasSuffix("/") { p += "/" }
        return p
    }

    private nonisolated static func runProcess(
        executable: String,
        args: [String],
        environment: [String: String]? = nil,
        stdin: String
    ) -> (code: Int32, stdout: String, stderr: String) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: executable)
        task.arguments = args
        if let environment { task.environment = environment }
        let inPipe = Pipe()
        let outPipe = Pipe()
        let errPipe = Pipe()
        task.standardInput = inPipe
        task.standardOutput = outPipe
        task.standardError = errPipe

        do {
            try task.run()
            inPipe.fileHandleForWriting.write(Data(stdin.utf8))
            try? inPipe.fileHandleForWriting.close()

            // Drain stdout & stderr concurrently before waitUntilExit to avoid 64KB pipe buffer deadlock.
            let errBox = OSAllocatedUnfairLock(initialState: Data())
            let group = DispatchGroup()
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                let data = errPipe.fileHandleForReading.readDataToEndOfFile()
                errBox.withLock { $0 = data }
                group.leave()
            }
            let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            group.wait()
            task.waitUntilExit()

            let out = String(decoding: outData, as: UTF8.self)
            let err = String(decoding: errBox.withLock { $0 }, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return (task.terminationStatus, out, err)
        } catch {
            return (-1, "", error.localizedDescription)
        }
    }

    private nonisolated static func runSFTP(profile: RemoteProfile, batchCommands: String) -> (code: Int32, stdout: String, stderr: String) {
        let fm = FileManager.default
        var tempDir: URL?
        var env = ProcessInfo.processInfo.environment

        if !profile.password.isEmpty {
            let dir = fm.temporaryDirectory
                .appendingPathComponent("SmoothMacSFTP")
                .appendingPathComponent(UUID().uuidString)
            let passFile = dir.appendingPathComponent("secret")
            let askpass = dir.appendingPathComponent("askpass.sh")
            if (try? fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])) != nil,
               fm.createFile(atPath: passFile.path, contents: Data(profile.password.utf8), attributes: [.posixPermissions: 0o600]) {
                let body = """
                #!/bin/sh
                cat \(RemoteProfile.shellQuote(passFile.path))
                printf '\\n'
                """
                if fm.createFile(atPath: askpass.path, contents: Data(body.utf8), attributes: [.posixPermissions: 0o700]) {
                    env["SSH_ASKPASS"] = askpass.path
                    env["SSH_ASKPASS_REQUIRE"] = "force"
                    tempDir = dir
                }
            }
        }
        defer {
            if let tempDir { try? fm.removeItem(at: tempDir) }
        }

        // Do NOT pass `-b -` because sftp batch mode forces BatchMode=yes and disables SSH_ASKPASS.
        // Piping commands + `quit` to stdin with BatchMode=no allows Keychain password auto-login.
        var args = ["-o", "BatchMode=no", "-o", "StrictHostKeyChecking=accept-new", "-o", "ConnectTimeout=12"]
        let p = profile.port.trimmingCharacters(in: .whitespacesAndNewlines)
        if !p.isEmpty && p != "22" {
            args += ["-P", p]
        }
        let key = profile.keyPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty {
            args += ["-i", (key as NSString).expandingTildeInPath]
        }
        let target = profile.username.isEmpty ? profile.host : "\(profile.username)@\(profile.host)"
        args.append(target)

        return runProcess(executable: "/usr/bin/sftp", args: args, environment: env, stdin: batchCommands + "quit\n")
    }

    private nonisolated static func buildCurlURL(profile: RemoteProfile, path: String) -> String {
        let encodedPath = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
        return "ftp://\(profile.host):\(profile.port)\(encodedPath)"
    }

    private nonisolated static func curlStdinConfig(profile: RemoteProfile) -> String {
        var lines: [String] = ["connect-timeout = 12"]
        if !profile.username.isEmpty {
            let escapedUser = "\(profile.username):\(profile.password)"
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
            lines.append("user = \"\(escapedUser)\"")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private nonisolated static func runCurl(args: [String], stdinConfig: String) -> (code: Int32, stdout: String, stderr: String) {
        runProcess(executable: "/usr/bin/curl", args: args, stdin: stdinConfig)
    }

    // MARK: - Encrypted Persistence (~/Documents/BetterMac/ssh_profiles.enc)

    private static let vaultFileName = "ssh_profiles.enc"
    private static let legacyKeychainService = "com.smoothmac.dock.remote"

    private func loadProfiles() {
        let seed = VaultStorage.machineSeed()
        if let encrypted = VaultStorage.read(fileName: Self.vaultFileName),
           let decrypted = try? RemoteProfileVault.decrypt(data: encrypted, machineSeed: seed) {
            profiles = decrypted
            return
        }

        // One-time migration from legacy UserDefaults + Keychain into encrypted ~/Documents/BetterMac/ssh_profiles.enc
        guard let data = defaults.data(forKey: Self.profilesKey),
              var decoded = try? JSONDecoder().decode([RemoteProfile].self, from: data) else {
            return
        }
        for idx in decoded.indices {
            decoded[idx].password = VaultStorage.loadLegacyKeychainPassword(
                service: Self.legacyKeychainService,
                account: "password.\(decoded[idx].id.uuidString)"
            )
        }
        profiles = decoded
        if !decoded.isEmpty {
            persistProfiles()
        }
    }

    private func persistProfiles() {
        do {
            let encrypted = try RemoteProfileVault.encrypt(profiles: profiles, machineSeed: VaultStorage.machineSeed())
            try VaultStorage.write(encrypted, fileName: Self.vaultFileName)
            defaults.removeObject(forKey: Self.profilesKey)
        } catch {
            // Fallback to UserDefaults if Documents folder access is denied
            if let data = try? JSONEncoder().encode(profiles) {
                defaults.set(data, forKey: Self.profilesKey)
            }
        }
    }
}
