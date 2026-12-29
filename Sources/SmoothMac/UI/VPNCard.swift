import SmoothMacCore
import SwiftUI

struct VPNCard: View {
    @ObservedObject var vpn: VPNController
    let theme: GlassTheme
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(vpn.editingProfile == nil ? "SSL VPN" : "VPN Profile", systemImage: "lock.shield")
                    .font(.system(size: 13, weight: .semibold))
                if vpn.editingProfile == nil && vpn.connectedCount > 0 {
                    Text("\(vpn.connectedCount) active")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.green.opacity(0.18), in: Capsule())
                }
                Spacer()
                if vpn.editingProfile == nil {
                    Button {
                        vpn.startAddProfile()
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
                .accessibilityLabel("Close")
            }

            if vpn.editingProfile != nil {
                editorForm
            } else {
                profileListSection
            }
        }
        .font(.system(size: 12))
    }

    // MARK: - Multi-VPN Profile List

    @ViewBuilder
    private var profileListSection: some View {
        if vpn.profiles.isEmpty {
            VStack(spacing: 8) {
                Text("No saved VPN profiles yet.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.secondaryText)
                Button {
                    vpn.startAddProfile()
                } label: {
                    Label("Add VPN Profile", systemImage: "plus.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.accentColor.opacity(0.28), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        } else {
            ScrollView {
                VStack(spacing: 7) {
                    ForEach(vpn.profiles) { profile in
                        profileRow(profile)
                    }
                }
            }
            .frame(maxHeight: 280)
        }
    }

    private func profileRow(_ profile: VPNProfile) -> some View {
        let s = vpn.session(for: profile.id)
        let dotColor: Color = {
            switch s.state {
            case .connected: return .green
            case .awaitingOTP: return .orange
            case .connecting, .disconnecting: return .accentColor
            case .disconnected: return theme.secondaryText.opacity(0.35)
            }
        }()

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 7, height: 7)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(profile.displayName)
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                        if profile.useSSO {
                            Text("SSO")
                                .font(.system(size: 9, weight: .bold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.accentColor.opacity(0.22), in: Capsule())
                        }
                    }
                    Text("\(profile.host):\(profile.port)")
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.secondaryText)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if s.state == .disconnected {
                    Button {
                        vpn.startEditProfile(profile)
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(theme.secondaryText)
                            .frame(width: 22, height: 22)
                            .background(theme.chipBackground, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Edit \(profile.displayName)")

                    Button {
                        vpn.deleteProfile(profile.id)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.red.opacity(0.85))
                            .frame(width: 22, height: 22)
                            .background(Color.red.opacity(0.14), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Delete \(profile.displayName)")
                }

                Button {
                    s.state == .disconnected ? vpn.connect(profile.id) : vpn.disconnect(profile.id)
                } label: {
                    Text(s.state == .disconnected ? "Connect" : "Stop")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            s.state == .disconnected ? Color.accentColor : Color.red.opacity(0.85),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .disabled(s.state == .disconnecting)
            }

            if s.state == .awaitingOTP {
                HStack(spacing: 6) {
                    glassField {
                        TextField("Email OTP code...", text: Binding(
                            get: { vpn.session(for: profile.id).otpInput },
                            set: { vpn.setOTPInput($0, for: profile.id) }
                        ))
                        .onSubmit { vpn.submitOTP(for: profile.id) }
                    }
                    Button("Send") {
                        vpn.submitOTP(for: profile.id)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .controlSize(.small)
                }
            }

            if !s.message.isEmpty {
                Text(s.message)
                    .font(.system(size: 10.5))
                    .foregroundStyle(s.state == .connected ? Color.green : (s.state == .awaitingOTP ? Color.orange : theme.secondaryText))
                    .lineLimit(2)
                    .textSelection(.enabled)
            }

            if let cert = s.untrustedCert {
                Text("Untrusted certificate:\n\(cert)")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.orange)
                    .textSelection(.enabled)
                Button("Trust this certificate") {
                    vpn.trustCertificate(for: profile.id)
                }
                .controlSize(.small)
            }
        }
        .padding(9)
        .background(
            s.state == .connected ? Color.green.opacity(0.12) : theme.chipBackground.opacity(0.55),
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(
                    s.state == .connected ? Color.green.opacity(0.45) :
                    s.state == .awaitingOTP ? Color.orange.opacity(0.55) :
                    Color.white.opacity(theme == .dark ? 0.10 : 0.18),
                    lineWidth: 1
                )
        }
    }

    // MARK: - Add / Edit Profile Form

    private var editorForm: some View {
        let draftBinding = Binding<VPNProfile>(
            get: { vpn.editingProfile ?? VPNProfile() },
            set: { vpn.editingProfile = $0 }
        )
        return VStack(alignment: .leading, spacing: 8) {
            glassField {
                TextField("Profile Name (e.g. Office, Staging)", text: draftBinding.name)
            }
            HStack(spacing: 6) {
                glassField {
                    TextField("Server (vpn.company.com)", text: draftBinding.host)
                }
                glassField {
                    TextField("Port", text: draftBinding.port)
                }
                .frame(width: 68)
            }
            Toggle("SSO / SAML Login (browser)", isOn: draftBinding.useSSO)
            if !draftBinding.wrappedValue.useSSO {
                glassField {
                    TextField("Username", text: draftBinding.username)
                }
                glassField {
                    SecureField("Password", text: draftBinding.password)
                }
            }

            if !vpn.editorError.isEmpty {
                Text(vpn.editorError)
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .lineLimit(2)
            }

            HStack {
                Button("Cancel") { vpn.cancelEdit() }
                    .buttonStyle(.bordered)
                Spacer()
                Button("Save") { vpn.saveEditingProfile() }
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

/// Top bar icon; turns green (with count if 2+) while tunnels are up, orange while awaiting OTP.
struct VPNButton: View {
    @ObservedObject var vpn: VPNController
    let selected: Bool
    let theme: GlassTheme
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 2) {
                Image(systemName: vpn.connectedCount > 0 ? "lock.shield.fill" : "lock.shield")
                    .font(.system(size: 11.5, weight: .semibold))
                if vpn.connectedCount > 1 {
                    Text("\(vpn.connectedCount)")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
            }
            .foregroundStyle(
                vpn.anyAwaitingOTP ? Color.orange :
                vpn.connectedCount > 0 ? Color.green :
                selected ? Color.accentColor : theme.primaryText
            )
            .padding(.horizontal, vpn.connectedCount > 1 ? 5 : 0)
            .frame(minWidth: 24, minHeight: 24)
            .background(selected ? theme.chipBackground : Color.clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(vpn.anyAwaitingOTP ? "SSL VPN (Awaiting Email OTP)" : (vpn.connectedCount > 0 ? "SSL VPN (\(vpn.connectedCount) active)" : "SSL VPN"))
        .accessibilityLabel(vpn.connectedCount > 0 ? "SSL VPN, \(vpn.connectedCount) connected" : "SSL VPN")
    }
}
