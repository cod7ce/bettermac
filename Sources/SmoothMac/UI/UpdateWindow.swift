import AppKit
import SmoothMacCore
import SwiftUI

struct UpdateAvailableView: View {
    @ObservedObject var store: SmoothStore
    let close: () -> Void

    var body: some View {
        let update = store.availableUpdate
        let version = update?.version ?? ""
        let notes = (update?.notes ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text("BetterMac v\(version) Available")
                        .font(.system(size: 15, weight: .bold))
                    Text("Installed: v\(store.currentAppVersion)  →  New: v\(version)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(store.theme.secondaryText)
                }
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 24, height: 24)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(store.isInstallingUpdate)
                .accessibilityLabel("Close")
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Release Notes")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(store.theme.secondaryText)
                    Spacer()
                    if let releaseURL = update.flatMap({ URL(string: $0.releaseURL) }) {
                        Button("View on GitHub") {
                            NSWorkspace.shared.open(releaseURL)
                        }
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .buttonStyle(.plain)
                    }
                }

                ScrollView {
                    Text(notes.isEmpty ? "Bug fixes and improvements." : LocalizedStringKey(notes))
                        .font(.system(size: 12))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(height: 170)
                .padding(10)
                .background(store.theme.chipBackground.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if store.isInstallingUpdate || !store.updateStatus.isEmpty {
                HStack(spacing: 8) {
                    if store.isInstallingUpdate {
                        ProgressView().controlSize(.small)
                    }
                    Text(store.updateStatus)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(store.theme.secondaryText)
                        .lineLimit(2)
                }
            }

            HStack(spacing: 8) {
                Button("Skip v\(version)") {
                    if !version.isEmpty {
                        store.skipUpdateVersion(version)
                    }
                    close()
                }
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(store.theme.secondaryText)
                .buttonStyle(.plain)
                .disabled(store.isInstallingUpdate)

                Spacer()

                Button("Later", action: close)
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(store.theme.chipBackground, in: Capsule())
                    .buttonStyle(.plain)
                    .disabled(store.isInstallingUpdate)

                Button {
                    store.installAvailableUpdate()
                } label: {
                    Text(store.isInstallingUpdate ? "Updating..." : "Update & Relaunch")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Color.green.opacity(0.85), in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(store.isInstallingUpdate || update == nil)
            }
        }
        .padding(18)
        .frame(width: 440)
        .foregroundStyle(store.theme.primaryText)
        .preferredColorScheme(store.theme == .dark ? .dark : .light)
        .liquidGlass(theme: store.theme, cornerRadius: 22, emphasized: true)
        .padding(12)
        .environment(\.glassTintRGB, store.glassColor.resolvedRGB)
    }
}
