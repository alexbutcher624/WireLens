import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var tunnelController: TunnelController
    @EnvironmentObject var ca: CertificateAuthority
    @EnvironmentObject var biometricAuth: BiometricAuth

    var body: some View {
        NavigationStack {
            Form {
                Section("Capture Mode") {
                    Picker("Mode", selection: $appState.settings.captureMode) {
                        ForEach(CaptureMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .onChange(of: appState.settings.captureMode) { _ in appState.persistSettings() }

                    HStack {
                        Text("Tunnel Status")
                        Spacer()
                        Text(tunnelController.tunnelStatus)
                            .font(.caption)
                            .foregroundColor(tunnelController.isTunnelConnected ? WLTheme.emerald : WLTheme.textSecondary)
                            .multilineTextAlignment(.trailing)
                    }

                    Stepper("Proxy Port: \(appState.settings.proxyPort)", value: $appState.settings.proxyPort, in: 1024...65535)
                        .onChange(of: appState.settings.proxyPort) { _ in appState.persistSettings() }

                    Toggle("Allow LAN Connections", isOn: $appState.settings.allowLANConnections)
                        .onChange(of: appState.settings.allowLANConnections) { _ in appState.persistSettings() }
                }
                .listRowBackground(WLTheme.surface)

                Section("HTTPS & Multi-Device") {
                    NavigationLink(destination: CertificateGuideView()) {
                        HStack {
                            Label("Root CA Certificate", systemImage: "lock.shield.fill")
                            Spacer()
                            Text(ca.isTrustedBySystem ? "Trusted" : "Setup Needed")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(ca.isTrustedBySystem ? WLTheme.emerald : WLTheme.amber)
                        }
                    }

                    NavigationLink(destination: QRConnectView()) {
                        Label("Connect Device via QR", systemImage: "qrcode")
                    }

                    NavigationLink(destination: ProxyLogView()) {
                        Label("Connection Log", systemImage: "terminal")
                    }
                }
                .listRowBackground(WLTheme.surface)

                Section("External Upstream Proxy") {
                    Toggle("Forward to Upstream Proxy", isOn: $appState.settings.externalProxyEnabled)
                        .onChange(of: appState.settings.externalProxyEnabled) { _ in appState.persistSettings() }
                    if appState.settings.externalProxyEnabled {
                        TextField("Host (e.g. 192.168.1.10)", text: $appState.settings.externalProxyHost)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("Port", value: $appState.settings.externalProxyPort, format: .number)
                            .keyboardType(.numberPad)
                    }
                }
                .listRowBackground(WLTheme.surface)

                Section("Appearance & Security") {
                    Picker("Theme", selection: $appState.settings.appearance) {
                        ForEach(AppAppearance.allCases) { a in
                            Text(a.rawValue).tag(a)
                        }
                    }
                    .onChange(of: appState.settings.appearance) { _ in appState.persistSettings() }

                    Toggle("Lock with \(biometricAuth.biometryName)", isOn: $appState.settings.biometricLockEnabled)
                        .onChange(of: appState.settings.biometricLockEnabled) { _ in appState.persistSettings() }
                }
                .listRowBackground(WLTheme.surface)

                Section("Local SQLite Storage") {
                    HStack {
                        Text("Stored Requests")
                        Spacer()
                        Text("\(appState.flows.count)")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(WLTheme.textSecondary)
                    }
                    HStack {
                        Text("Database Size")
                        Spacer()
                        Text(ByteFormat.human(Int(appState.store.databaseSizeBytes)))
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(WLTheme.textSecondary)
                    }
                    Button(role: .destructive) {
                        appState.clearFlows(keepPinned: false)
                    } label: {
                        Text("Clear All Stored Traffic")
                    }
                }
                .listRowBackground(WLTheme.surface)

                Section("About WireLens") {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text("2.0.0 (\(buildFlavor))")
                            .font(.caption)
                            .foregroundColor(WLTheme.textSecondary)
                    }
                    HStack {
                        Text("Data Privacy")
                        Spacer()
                        Text("100% Local • Zero Telemetry")
                            .font(.caption)
                            .foregroundColor(WLTheme.emerald)
                    }
                }
                .listRowBackground(WLTheme.surface)
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(WLTheme.canvas)
            .navigationTitle("Settings")
        }
    }

    private var buildFlavor: String {
        #if SIDELOAD_BUILD
        return "Sideload"
        #else
        return "Full"
        #endif
    }
}
