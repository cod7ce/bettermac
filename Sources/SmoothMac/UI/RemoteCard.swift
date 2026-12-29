import SmoothMacCore
import SwiftUI

struct RemoteCard: View {
    @ObservedObject var remote: RemoteController
    let theme: GlassTheme
    let close: () -> Void

    @State private var searchQuery: String = ""
    @State private var expandedGroups: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(remote.editingProfile == nil ? "SSH & SFTP / FTP" : "Server Profile", systemImage: "terminal")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                if remote.editingProfile == nil && remote.browsingProfile == nil {
                    Button {
                        remote.startAddProfile(proto: .ssh)
                    } label: {
                        Label("Add", systemImage: "plus")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(theme.chipBackground, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 22, height: 22)
                        .background(theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
            }

            if remote.editingProfile != nil {
                editorForm
            } else if let activeBrowser = remote.browsingProfile {
                fileBrowserView(for: activeBrowser)
            } else {
                groupedListView
            }

            if !remote.statusMessage.isEmpty && remote.editingProfile == nil {
                Text(remote.statusMessage)
                    .font(.system(size: 10.5))
                    .foregroundStyle(theme.secondaryText)
                    .lineLimit(2)
            }
        }
        .font(.system(size: 12))
    }

    // MARK: - Unified Collapsible Grouped List (WindTerm style)

    private var groupedListView: some View {
        let sections = RemoteGroupBuilder.group(filteredProfiles)
        let isSearching = !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                glassField {
                    HStack(spacing: 5) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 10.5))
                            .foregroundStyle(theme.secondaryText)
                        TextField("Search server or group...", text: $searchQuery)
                    }
                }
                Button {
                    remote.importWindTermAndSSHConfig()
                } label: {
                    Text("Import")
                        .font(.system(size: 10.5, weight: .semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(theme.chipBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("Import servers & groups from WindTerm & ~/.ssh/config")
            }

            if sections.isEmpty {
                Text("No saved servers yet. Click Import (WindTerm / ~/.ssh/config) or Add.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            } else {
                ScrollView {
                    VStack(spacing: 7) {
                        ForEach(sections) { section in
                            let isExpanded = isSearching || expandedGroups.contains(section.name)
                            VStack(alignment: .leading, spacing: 5) {
                                // Collapsible Group Header (collapsed by default)
                                Button {
                                    if expandedGroups.contains(section.name) {
                                        expandedGroups.remove(section.name)
                                    } else {
                                        expandedGroups.insert(section.name)
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                            .font(.system(size: 9.5, weight: .bold))
                                            .foregroundStyle(theme.secondaryText)
                                            .frame(width: 12)
                                        Image(systemName: "folder.fill")
                                            .font(.system(size: 11))
                                            .foregroundStyle(Color(red: 0.45, green: 0.78, blue: 1.0))
                                        Text(section.name)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .lineLimit(1)
                                        Spacer()
                                        Text("\(section.profiles.count)")
                                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                                            .foregroundStyle(theme.secondaryText)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1)
                                            .background(theme.chipBackground, in: Capsule())
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(theme.chipBackground.opacity(0.65), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                }
                                .buttonStyle(.plain)

                                if isExpanded {
                                    VStack(spacing: 4) {
                                        ForEach(section.profiles) { profile in
                                            profileRow(profile)
                                        }
                                    }
                                    .padding(.leading, 8)
                                }
                            }
                        }
                    }
                }
                .frame(maxHeight: 260)
            }
        }
    }

    private var filteredProfiles: [RemoteProfile] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return remote.profiles }
        return remote.profiles.filter {
            $0.displayName.lowercased().contains(q)
                || $0.host.lowercased().contains(q)
                || $0.group.lowercased().contains(q)
                || $0.username.lowercased().contains(q)
        }
    }

    private func profileRow(_ profile: RemoteProfile) -> some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                Text(profile.displayName)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Text(profile.username.isEmpty ? "\(profile.host):\(profile.port)" : "\(profile.username)@\(profile.host):\(profile.port)")
                    .font(.system(size: 10))
                    .foregroundStyle(theme.secondaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Button {
                remote.startEditProfile(profile)
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(theme.secondaryText)
                    .frame(width: 20, height: 20)
                    .background(theme.chipBackground, in: Circle())
            }
            .buttonStyle(.plain)
            .help("Edit")

            Button {
                remote.deleteProfile(profile.id)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.red.opacity(0.85))
                    .frame(width: 20, height: 20)
                    .background(Color.red.opacity(0.14), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Delete")

            if profile.proto.supportsSSH {
                Button {
                    remote.openSSHInTerminal(profile)
                    close()
                } label: {
                    Text("SSH")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Color.accentColor, in: Capsule())
                }
                .buttonStyle(.plain)
                .help("Open SSH in Terminal")
            }

            Button {
                remote.openBrowser(for: profile)
            } label: {
                Text(profile.proto == .ftp ? "FTP" : "SFTP")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Color.orange, in: Capsule())
            }
            .buttonStyle(.plain)
            .help(profile.proto == .ftp ? "Browse FTP" : "Browse SFTP with the same config")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(theme.chipBackground.opacity(0.45), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    // MARK: - SFTP / FTP Mini File Browser

    private func fileBrowserView(for profile: RemoteProfile) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Button {
                    remote.closeBrowser()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 22, height: 22)
                        .background(theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
                .help("Back to server list")

                Text("\(profile.displayName): \(remote.currentRemotePath)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.head)

                Spacer()

                Button {
                    remote.navigateUp()
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 10.5, weight: .bold))
                        .frame(width: 22, height: 22)
                        .background(theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(remote.currentRemotePath == "/")
                .help("Parent folder")

                Button {
                    remote.pickAndUploadFile()
                } label: {
                    Image(systemName: "arrow.up.doc")
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 22, height: 22)
                        .background(Color.accentColor.opacity(0.28), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Upload file to this folder")

                Button {
                    remote.refreshCurrentDirectory()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 22, height: 22)
                        .background(theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
            }

            if remote.isLoadingRemote {
                HStack {
                    Spacer()
                    ProgressView().controlSize(.small)
                    Spacer()
                }
                .padding(.vertical, 24)
            } else if remote.remoteEntries.isEmpty {
                Text("Folder is empty or could not be read.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.secondaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(remote.remoteEntries) { entry in
                            Button {
                                if entry.isDirectory {
                                    remote.navigateInto(entry)
                                } else {
                                    remote.downloadFile(entry)
                                }
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: entry.isDirectory ? "folder.fill" : "doc.fill")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(entry.isDirectory ? Color(red: 0.45, green: 0.78, blue: 1.0) : theme.secondaryText)
                                    Text(entry.name)
                                        .font(.system(size: 11.5, weight: entry.isDirectory ? .semibold : .regular))
                                        .lineLimit(1)
                                    Spacer()
                                    if !entry.isDirectory {
                                        Image(systemName: "arrow.down.circle")
                                            .font(.system(size: 11))
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(theme.chipBackground.opacity(0.45), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .help(entry.isDirectory ? "Open folder" : "Click to choose download location")
                        }
                    }
                }
                .frame(maxHeight: 220)
            }
        }
    }

    // MARK: - Add / Edit Profile Form (Unified SSH/SFTP & FTP + Group)

    private var editorForm: some View {
        let draftBinding = Binding<RemoteProfile>(
            get: { remote.editingProfile ?? RemoteProfile() },
            set: { remote.editingProfile = $0 }
        )
        let isFTP = draftBinding.wrappedValue.proto == .ftp

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                ForEach([RemoteProtocol.ssh, RemoteProtocol.ftp], id: \.self) { proto in
                    let selected = (proto == .ftp) ? isFTP : !isFTP
                    Button(proto.label) {
                        var updated = draftBinding.wrappedValue
                        if updated.port == updated.proto.defaultPort {
                            updated.port = proto.defaultPort
                        }
                        updated.proto = proto
                        draftBinding.wrappedValue = updated
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .background(
                        selected ? Color.accentColor.opacity(0.38) : theme.chipBackground,
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 6) {
                glassField {
                    TextField("Server Name (e.g. Prod Web)", text: draftBinding.name)
                }
                glassField {
                    TextField("Group (e.g. Work)", text: draftBinding.group)
                }
                .frame(width: 118)
            }
            HStack(spacing: 6) {
                glassField {
                    TextField("Host / IP", text: draftBinding.host)
                }
                glassField {
                    TextField("Port", text: draftBinding.port)
                }
                .frame(width: 64)
            }
            glassField {
                TextField("Username", text: draftBinding.username)
            }
            if !isFTP {
                glassField {
                    TextField("SSH Key Path (optional, e.g. ~/.ssh/id_ed25519)", text: draftBinding.keyPath)
                }
            }
            glassField {
                SecureField("Password (auto-login SSH & SFTP/FTP, in Keychain)", text: draftBinding.password)
            }
            glassField {
                TextField("Initial SFTP/FTP folder (e.g. /)", text: draftBinding.remotePath)
            }

            if !remote.editorError.isEmpty {
                Text(remote.editorError)
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .lineLimit(2)
            }

            HStack {
                Button("Cancel") { remote.cancelEdit() }
                    .buttonStyle(.bordered)
                Spacer()
                Button("Save") { remote.saveEditingProfile() }
                    .buttonStyle(.borderedProminent)
            }
            .padding(.top, 2)
        }
    }

    private func glassField<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .textFieldStyle(.plain)
            .foregroundStyle(theme.primaryText)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                theme == .dark ? Color.black.opacity(0.32) : Color.white.opacity(0.75),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        theme == .dark ? Color.white.opacity(0.20) : Color.black.opacity(0.14),
                        lineWidth: 1
                    )
            }
    }
}
