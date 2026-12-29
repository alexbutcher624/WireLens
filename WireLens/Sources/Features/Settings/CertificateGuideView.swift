import SwiftUI

struct CertificateGuideView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var ca: CertificateAuthority
    @EnvironmentObject var proxyEngine: ProxyEngine

    @State private var shareURL: URL?
    @State private var showShare = false
    @State private var showRegenerateAlert = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                WLCard {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            ZStack {
                                Circle()
                                    .fill((ca.isTrustedBySystem ? WLTheme.emerald : WLTheme.amber).opacity(0.16))
                                    .frame(width: 44, height: 44)
                                Image(systemName: ca.isTrustedBySystem ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                                    .font(.title3)
                                    .foregroundColor(ca.isTrustedBySystem ? WLTheme.emerald : WLTheme.amber)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ca.commonName)
                                    .font(.headline.weight(.bold))
                                Text(ca.isTrustedBySystem ? "Trusted by iOS System" : "Not Yet Trusted — Follow Steps Below")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(ca.isTrustedBySystem ? WLTheme.emerald : WLTheme.amber)
                            }
                            Spacer()
                        }

                        Divider()

                        VStack(alignment: .leading, spacing: 4) {
                            Text("SHA-256 FINGERPRINT")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(WLTheme.textTertiary)
                            Text(ca.fingerprintSHA256)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(WLTheme.textSecondary)
                                .textSelection(.enabled)
                        }

                        HStack(spacing: 10) {
                            Button {
                                exportMobileConfig()
                            } label: {
                                Label("Install Profile", systemImage: "arrow.down.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(WLTheme.brandGradient, in: RoundedRectangle(cornerRadius: 10))
                            }

                            Button {
                                exportPEM()
                            } label: {
                                Label("Export PEM", systemImage: "square.and.arrow.up")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(WLTheme.accent)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 11)
                                    .background(WLTheme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                            }
                        }

                        Button("Re-check Trust Status") {
                            ca.refreshSystemTrustStatus()
                            appState.showToast(ca.isTrustedBySystem ? "Root CA is trusted!" : "Enable full trust in iOS Settings")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundColor(WLTheme.textSecondary)
                        .frame(maxWidth: .infinity)
                    }
                }

                WLCard {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("STEP-BY-STEP SETUP")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(WLTheme.textTertiary)

                        stepRow(1, "Configure Wi-Fi Proxy (Manual Mode)",
                                "Settings → Wi-Fi → (i) → Configure Proxy → Manual. Enter Server: \(proxyEngine.localIPAddress) and Port: \(appState.settings.proxyPort).")

                        stepRow(2, "Download Configuration Profile",
                                "Tap 'Install Profile' above or open http://wirelens.local/ssl in Safari while capture is active.")

                        stepRow(3, "Install Downloaded Profile",
                                "Open Settings → General → VPN & Device Management → WireLens Root CA → Install.")

                        stepRow(4, "Enable Full Certificate Trust",
                                "Open Settings → General → About → Certificate Trust Settings → toggle ON 'WireLens Root CA'.")
                    }
                }

                WLCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("CERTIFICATE MANAGEMENT")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(WLTheme.textTertiary)
                        Text("WireLens generates a unique ECDSA P-256 Root CA strictly on your device inside the iOS Keychain. Regenerating invalidates previously trusted profiles.")
                            .font(.caption)
                            .foregroundColor(WLTheme.textSecondary)
                        Button(role: .destructive) {
                            showRegenerateAlert = true
                        } label: {
                            Label("Regenerate Root CA", systemImage: "arrow.triangle.2.circlepath")
                                .font(.subheadline.weight(.semibold))
                        }
                        .padding(.top, 4)
                    }
                }
            }
            .padding()
        }
        .background(WLTheme.canvas)
        .navigationTitle("Root CA Setup")
        .sheet(isPresented: $showShare) {
            if let url = shareURL {
                ActivityViewController(activityItems: [url])
            }
        }
        .alert("Regenerate Root CA?", isPresented: $showRegenerateAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Regenerate", role: .destructive) {
                ca.regenerateRootCA()
                appState.showToast("Generated new Root CA")
            }
        } message: {
            Text("You will need to reinstall and trust the new Root CA profile in iOS Settings.")
        }
    }

    private func stepRow(_ num: Int, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(num)")
                .font(.caption.weight(.bold))
                .foregroundColor(.white)
                .frame(width: 24, height: 24)
                .background(WLTheme.brandGradient, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(WLTheme.textPrimary)
                Text(detail)
                    .font(.caption)
                    .foregroundColor(WLTheme.textSecondary)
            }
        }
    }

    private func exportMobileConfig() {
        guard let data = ca.mobileConfigData else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("WireLensRootCA.mobileconfig")
        try? data.write(to: url)
        shareURL = url
        showShare = true
    }

    private func exportPEM() {
        guard let pem = ca.rootCertPEM else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("WireLensRootCA.pem")
        try? Data(pem.utf8).write(to: url)
        shareURL = url
        showShare = true
    }
}
