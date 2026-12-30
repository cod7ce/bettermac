import Combine
import SmoothMacCore
import SwiftUI

struct PermissionsPromptView: View {
    @ObservedObject var store: SmoothStore
    let close: () -> Void

    private let refreshTimer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: store.hasMissingPermissions ? "hand.raised.shield.fill" : "checkmark.shield.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(store.hasMissingPermissions ? Color.orange : Color.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.hasMissingPermissions ? "Permissions Needed" : "All Permissions Ready")
                        .font(.system(size: 15, weight: .bold))
                    Text("Allow macOS permissions below so BetterMac features work properly.")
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
                .accessibilityLabel("Close")
            }

            VStack(spacing: 8) {
                permissionRow(
                    icon: "accessibility",
                    title: "Accessibility",
                    badge: "Required",
                    detail: "Active app menus in Notch, Lock Top Bar, Spaces add/delete, and unminimizing windows.",
                    granted: store.isAccessibilityGranted,
                    actionLabel: "Allow"
                ) {
                    store.requestAccessibilityPermission()
                }

                permissionRow(
                    icon: "rectangle.dashed.badge.record",
                    title: "Screen Recording",
                    badge: "Optional",
                    detail: "Live window thumbnails when hovering over running Dock app icons.",
                    granted: store.hasScreenCapturePermission,
                    actionLabel: "Allow"
                ) {
                    store.openScreenCaptureSettings()
                }

                permissionRow(
                    icon: "gearshape.arrow.triangle.2.circlepath",
                    title: "Automation",
                    badge: "Optional",
                    detail: "Opening SSH in Terminal.app and Apple Menu sleep/restart/shutdown actions.",
                    granted: nil,
                    actionLabel: "Settings"
                ) {
                    store.openAutomationSettings()
                }
            }

            HStack {
                Toggle(isOn: Binding(
                    get: { store.suppressPermissionsPrompt },
                    set: { store.setSuppressPermissionsPrompt($0) }
                )) {
                    Text("Don't show on launch")
                        .font(.system(size: 11.5))
                        .foregroundStyle(store.theme.secondaryText)
                }
                .toggleStyle(.checkbox)

                Spacer()

                Button("Done", action: close)
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Color.accentColor.opacity(0.32), in: Capsule())
                    .buttonStyle(.plain)
            }
        }
        .padding(18)
        .frame(width: 440)
        .foregroundStyle(store.theme.primaryText)
        .preferredColorScheme(store.theme == .dark ? .dark : .light)
        .liquidGlass(theme: store.theme, cornerRadius: 22, emphasized: true)
        .padding(12)
        .environment(\.glassTintRGB, store.glassColor.resolvedRGB)
        .onAppear { store.refreshPermissions() }
        .onReceive(refreshTimer) { _ in store.refreshPermissions() }
    }

    private func permissionRow(
        icon: String,
        title: String,
        badge: String,
        detail: String,
        granted: Bool?,
        actionLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(granted == true ? .green : (granted == false ? .orange : .accentColor))
                .frame(width: 30, height: 30)
                .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: 12.5, weight: .semibold))
                    Text(badge)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(badge == "Required" ? .orange : store.theme.secondaryText)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(
                            (badge == "Required" ? Color.orange.opacity(0.18) : store.theme.chipBackground),
                            in: Capsule()
                        )
                }
                Text(detail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(store.theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 6)

            if granted == true {
                Label("Allowed", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.green)
            } else {
                Button(action: action) {
                    Text(actionLabel)
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            (granted == false ? Color.orange.opacity(0.26) : store.theme.chipBackground),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(store.theme.chipBackground.opacity(0.6), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}
