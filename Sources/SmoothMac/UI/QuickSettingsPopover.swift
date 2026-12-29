import SmoothMacCore
import SwiftUI

extension SmoothPopoverOverlayView {
    var quickSettingsPopover: some View {
        Group {
            switch quickSettingsPage {
            case .main:
                quickSettingsMainView
            case .wifi:
                quickSettingsWiFiView
            case .bluetooth:
                quickSettingsBluetoothView
            }
        }
    }

    private var quickSettingsMainView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Quick Settings")
                .font(.system(size: 15, weight: .semibold))

            HStack(spacing: 10) {
                Button {
                    store.toggleMute()
                } label: {
                    Image(systemName: volumeSymbol)
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)

                Slider(
                    value: Binding(
                        get: { Double(store.metrics.volumePercent) },
                        set: { store.setVolume(Int($0)) }
                    ),
                    in: 0...100
                )

                Text("\(store.metrics.volumePercent)%")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .frame(width: 34, alignment: .trailing)
            }

            HStack(spacing: 8) {
                Button {
                    store.scanWiFiNetworks()
                    quickSettingsPage = .wifi
                } label: {
                    statusTile(
                        icon: store.metrics.wifiConnected ? "wifi" : "wifi.slash",
                        title: "Wi-Fi",
                        subtitle: store.metrics.wifiSSID,
                        active: store.metrics.wifiConnected,
                        showChevron: true
                    )
                }
                .buttonStyle(.plain)

                Button {
                    store.scanBluetoothDevices()
                    quickSettingsPage = .bluetooth
                } label: {
                    statusTile(
                        icon: "wave.3.right",
                        title: "Bluetooth",
                        subtitle: store.metrics.bluetoothSummary,
                        active: !store.metrics.connectedBluetoothDevices.isEmpty,
                        showChevron: true
                    )
                }
                .buttonStyle(.plain)
            }

            statusTile(
                icon: batterySymbol,
                title: "Battery",
                subtitle: store.metrics.isCharging ? "\(store.metrics.batteryPercent)% · Charging" : "\(store.metrics.batteryPercent)%",
                active: store.metrics.isCharging
            )

            HStack(spacing: 8) {
                Button {
                    store.toggleTheme()
                } label: {
                    Label(store.theme.label, systemImage: store.theme == .dark ? "moon.fill" : "sun.max.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    store.setNativeBarsHidden(!store.nativeBarsHidden)
                } label: {
                    Label(store.nativeBarsHidden ? "Show macOS Bars" : "Hide macOS Bars", systemImage: store.nativeBarsHidden ? "eye" : "eye.slash")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            store.nativeBarsHidden ? Color.accentColor.opacity(0.35) : store.theme.chipBackground,
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var quickSettingsWiFiView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button {
                    wifiPasswordTarget = nil
                    wifiPasswordDraft = ""
                    store.setPopoverKeyboardFocus(false)
                    quickSettingsPage = .main
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 24, height: 24)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)

                Label("Wi-Fi", systemImage: store.wifiPoweredOn ? "wifi" : "wifi.slash")
                    .font(.system(size: 14, weight: .semibold))

                Spacer()

                Button {
                    store.scanWiFiNetworks()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 24, height: 24)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
                .help("Refresh Wi-Fi list")

                Button {
                    store.toggleWiFiPower()
                } label: {
                    Text(store.wifiPoweredOn ? "ON" : "OFF")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundStyle(store.wifiPoweredOn ? .white : store.theme.secondaryText)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(store.wifiPoweredOn ? Color.accentColor : store.theme.chipBackground, in: Capsule())
                }
                .buttonStyle(.plain)
            }

            if !store.wifiStatusMessage.isEmpty {
                Text(store.wifiStatusMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(store.theme.secondaryText)
                    .lineLimit(2)
            }

            if let pwdSSID = wifiPasswordTarget {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Password for \(pwdSSID)")
                        .font(.system(size: 11, weight: .semibold))
                    HStack(spacing: 6) {
                        SecureField("Wi-Fi password", text: $wifiPasswordDraft)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(
                                store.theme == .dark ? Color.black.opacity(0.32) : Color.white.opacity(0.75),
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )
                            .onSubmit {
                                store.connectWiFi(ssid: pwdSSID, password: wifiPasswordDraft)
                                wifiPasswordTarget = nil
                                wifiPasswordDraft = ""
                                store.setPopoverKeyboardFocus(false)
                            }
                        Button("Join") {
                            store.connectWiFi(ssid: pwdSSID, password: wifiPasswordDraft)
                            wifiPasswordTarget = nil
                            wifiPasswordDraft = ""
                            store.setPopoverKeyboardFocus(false)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
                .padding(8)
                .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if !store.wifiPoweredOn {
                Text("Wi-Fi is turned off.")
                    .font(.system(size: 12))
                    .foregroundStyle(store.theme.secondaryText)
                    .padding(.vertical, 10)
            } else if store.wifiScanning && store.wifiNetworks.isEmpty {
                HStack {
                    Spacer()
                    ProgressView().controlSize(.small)
                    Text("Scanning networks...")
                        .font(.system(size: 11.5))
                        .foregroundStyle(store.theme.secondaryText)
                    Spacer()
                }
                .padding(.vertical, 14)
            } else if store.wifiNetworks.isEmpty {
                Text("No Wi-Fi networks found.")
                    .font(.system(size: 12))
                    .foregroundStyle(store.theme.secondaryText)
                    .padding(.vertical, 10)
            } else {
                ScrollView {
                    VStack(spacing: 5) {
                        ForEach(store.wifiNetworks) { net in
                            HStack(spacing: 8) {
                                Button {
                                    if net.isKnown || !net.isSecured {
                                        store.connectWiFi(ssid: net.ssid)
                                    } else {
                                        wifiPasswordTarget = net.ssid
                                        wifiPasswordDraft = ""
                                        store.setPopoverKeyboardFocus(true)
                                    }
                                } label: {
                                    HStack(spacing: 7) {
                                        Image(systemName: "wifi")
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(net.isConnected ? Color.accentColor : store.theme.secondaryText)
                                        Text(net.ssid)
                                            .font(.system(size: 12, weight: net.isConnected ? .semibold : .regular))
                                            .lineLimit(1)
                                        if net.isSecured {
                                            Image(systemName: "lock.fill")
                                                .font(.system(size: 8.5))
                                                .foregroundStyle(store.theme.secondaryText.opacity(0.8))
                                        }
                                        Spacer()
                                        Text(net.isConnected ? "Connected" : (net.isKnown ? "Connect" : "Join"))
                                            .font(.system(size: 10.5, weight: .medium))
                                            .foregroundStyle(net.isConnected ? Color.accentColor : store.theme.secondaryText)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if !net.isConnected {
                                    Button {
                                        wifiPasswordTarget = net.ssid
                                        wifiPasswordDraft = ""
                                        store.setPopoverKeyboardFocus(true)
                                    } label: {
                                        Image(systemName: "key.fill")
                                            .font(.system(size: 9.5))
                                            .foregroundStyle(store.theme.secondaryText)
                                            .frame(width: 20, height: 20)
                                            .background(store.theme.chipBackground, in: Circle())
                                    }
                                    .buttonStyle(.plain)
                                    .help("Connect with password")
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                net.isConnected ? store.theme.chipBackground : store.theme.chipBackground.opacity(0.55),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                        }
                    }
                }
                .frame(maxHeight: 220)
            }

            Button {
                store.openWiFiSettings()
            } label: {
                Text("Wi-Fi Settings...")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(store.theme.chipBackground.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private var quickSettingsBluetoothView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button {
                    store.stopBluetoothScan()
                    quickSettingsPage = .main
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 24, height: 24)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)

                Label("Bluetooth", systemImage: "wave.3.right")
                    .font(.system(size: 14, weight: .semibold))

                Spacer()

                if store.bluetoothScanning {
                    ProgressView().controlSize(.small)
                }

                Button {
                    store.scanBluetoothDevices()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 24, height: 24)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
                .help("Scan nearby Bluetooth devices")
            }

            if !store.bluetoothStatusMessage.isEmpty {
                Text(store.bluetoothStatusMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(store.theme.secondaryText)
                    .lineLimit(2)
            }

            if !store.metrics.bluetoothOn {
                Text("Bluetooth is off.")
                    .font(.system(size: 12))
                    .foregroundStyle(store.theme.secondaryText)
                    .padding(.vertical, 12)
            } else if store.nearbyBluetoothDevices.isEmpty {
                HStack {
                    Spacer()
                    if store.bluetoothScanning {
                        Text("Scanning nearby devices...")
                            .font(.system(size: 11.5))
                            .foregroundStyle(store.theme.secondaryText)
                    } else {
                        Text("No nearby Bluetooth devices found.")
                            .font(.system(size: 12))
                            .foregroundStyle(store.theme.secondaryText)
                    }
                    Spacer()
                }
                .padding(.vertical, 14)
            } else {
                ScrollView {
                    VStack(spacing: 5) {
                        ForEach(store.nearbyBluetoothDevices) { dev in
                            Button {
                                store.toggleBluetoothDevice(dev)
                            } label: {
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(dev.isConnected ? Color(red: 0.35, green: 0.72, blue: 1.0) : store.theme.secondaryText.opacity(0.35))
                                        .frame(width: 7, height: 7)
                                    Text(dev.name)
                                        .font(.system(size: 12, weight: dev.isConnected ? .semibold : .regular))
                                        .lineLimit(1)
                                    Spacer()
                                    Text(dev.isConnected ? "Connected" : (dev.isPaired ? "Connect" : "Pair"))
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundStyle(dev.isConnected ? Color(red: 0.35, green: 0.72, blue: 1.0) : store.theme.secondaryText)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 220)
            }

            Button {
                store.openBluetoothSettings()
            } label: {
                Text("Bluetooth Settings...")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(store.theme.chipBackground.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private func statusTile(icon: String, title: String, subtitle: String, active: Bool, showChevron: Bool = false) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(active ? Color.accentColor : store.theme.primaryText)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 11.5, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(store.theme.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if showChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(store.theme.secondaryText)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .background(store.theme.chipBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

}
