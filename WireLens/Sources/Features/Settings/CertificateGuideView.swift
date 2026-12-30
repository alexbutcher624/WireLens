import SwiftUI
import UIKit

/// Redesigned 1-Tap Root CA Installation Wizard.
/// Uses the always-on LocalCertServer (127.0.0.1:9099) so tapping "1-Tap Install Profile"
/// opens Safari directly and triggers iOS's native Configuration Profile prompt instantly.
struct CertificateGuideView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var ca: CertificateAuthority
    @EnvironmentObject var proxyEngine: ProxyEngine

    @State private var shareURL: URL?
    @State private var showShare = false
    @State private var showRegenerateAlert = false
    @State private var selfTestMessage: String?
    @State private var selfTestOK = false

    private var certServer: LocalCertServer { LocalCertServer.shared }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Hero Status Banner
                WLCard(padding: 20) {
                    VStack(spacing: 16) {
                        ZStack {
                            Circle()
                                .fill((ca.isTrustedBySystem ? WLTheme.emerald : WLTheme.amber).opacity(0.16))
                                .frame(width: 72, height: 72)
                            Image(systemName: ca.isTrustedBySystem ? "checkmark.shield.fill" : "shield.lefthalf.filled")
                                .font(.system(size: 34, weight: .semibold))
                                .foregroundColor(ca.isTrustedBySystem ? WLTheme.emerald : WLTheme.amber)
                        }

                        VStack(spacing: 4) {
                            Text(ca.isTrustedBySystem ? "HTTPS Decryption Ready" : "Install WireLens Root CA")
                                .font(.title3.weight(.bold))
                                .foregroundColor(WLTheme.textPrimary)
                            Text(ca.isTrustedBySystem
                                 ? "Your device trusts the local WireLens Root CA."
                                 : "One tap installs the profile via Safari — no file juggling needed.")
                                .font(.caption)
                                .foregroundColor(WLTheme.textSecondary)
                                .multilineTextAlignment(.center)
                        }

                        // Giant 1-Tap Install Button
                        Button {
                            certServer.startIfNeeded(preferredPort: appState.settings.certServerPort, proxyPort: appState.settings.proxyPort)
                            UIApplication.shared.open(certServer.installURL)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "arrow.down.app.fill")
                                    .font(.headline)
                                Text("1-Tap Install Profile in Safari")
                                    .font(.subheadline.weight(.bold))
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(WLTheme.brandGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }

                        HStack(spacing: 8) {
                            Button {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    UIApplication.shared.open(url)
                                }
                            } label: {
                                Label("Open Settings", systemImage: "gear")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(WLTheme.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 10))
                            }

                            Button {
                                ca.refreshSystemTrustStatus()
                                let res = ca.runSelfTest()
                                selfTestOK = res.ok
                                selfTestMessage = res.detail
                                appState.showToast(ca.isTrustedBySystem ? "Root CA is trusted!" : "Check Certificate Trust Settings")
                            } label: {
                                Label("Verify Trust", systemImage: "checkmark.seal")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(WLTheme.accent)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(WLTheme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                            }
                        }

                        if let msg = selfTestMessage {
                            HStack(spacing: 6) {
                                Image(systemName: selfTestOK ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                    .foregroundColor(selfTestOK ? WLTheme.emerald : WLTheme.rose)
                                Text(msg)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(WLTheme.textSecondary)
                                Spacer()
                            }
                            .padding(10)
                            .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }

                // Exact 3-Step Visual Card
                WLCard {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("EASY 3-STEP TRUST")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(WLTheme.textTertiary)

                        step(1, "Tap '1-Tap Install Profile in Safari'",
                             "Tap Allow when iOS asks to download the configuration profile.")
                        step(2, "Install the Profile",
                             "Open Settings → General → VPN & Device Management → WireLens Root CA → Install.")
                        step(3, "Enable Full Trust",
                             "Open Settings → General → About → Certificate Trust Settings → toggle ON 'WireLens Root CA'.")
                    }
                }

                // Copyable Endpoints Card
                WLCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("PROXY & CERT ENDPOINTS")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(WLTheme.textTertiary)
                        copyRow("Local Cert URL", certServer.installURL.absoluteString)
                        copyRow("LAN Cert URL", certServer.lanInstallURL)
                        copyRow("Manual Proxy IP", proxyEngine.localIPAddress)
                        copyRow("Manual Proxy Port", "\(appState.settings.proxyPort)")
                        copyRow("PAC Auto-Config", "http://\(proxyEngine.localIPAddress):\(certServer.port)/pac")
                    }
                }

                // Export / Advanced Card
                WLCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("EXPORT & MANAGEMENT")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(WLTheme.textTertiary)
                        HStack(spacing: 8) {
                            exportChip(".mobileconfig") { exportProfile() }
                            exportChip(".pem") { exportPEM() }
                            exportChip(".der") { exportDER() }
                        }

                        Divider().padding(.vertical, 2)

                        Text("SHA-256: \(ca.fingerprintSHA256)")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(WLTheme.textTertiary)
                            .textSelection(.enabled)

                        Button(role: .destructive) {
                            showRegenerateAlert = true
                        } label: {
                            Label("Regenerate Root CA", systemImage: "arrow.triangle.2.circlepath")
                                .font(.caption.weight(.semibold))
                        }
                    }
                }
            }
            .padding()
        }
        .background(WLTheme.canvas)
        .navigationTitle("Root CA Setup")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            certServer.startIfNeeded(preferredPort: appState.settings.certServerPort, proxyPort: appState.settings.proxyPort)
            ca.refreshSystemTrustStatus()
        }
        .sheet(isPresented: $showShare) {
            if let url = shareURL {
                ActivityViewController(activityItems: [url])
            }
        }
        .alert("Regenerate Root CA?", isPresented: $showRegenerateAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Regenerate", role: .destructive) {
                ca.regenerateRootCA()
                selfTestMessage = nil
                appState.showToast("Generated fresh Root CA")
            }
        } message: {
            Text("You will need to reinstall and trust the new profile in iOS Settings.")
        }
    }

    private func step(_ n: Int, _ title: String, _ desc: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)")
                .font(.caption.weight(.bold))
                .foregroundColor(.white)
                .frame(width: 24, height: 24)
                .background(WLTheme.brandGradient, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundColor(WLTheme.textPrimary)
                Text(desc).font(.caption).foregroundColor(WLTheme.textSecondary)
            }
        }
    }

    private func copyRow(_ label: String, _ value: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(.caption2).foregroundColor(WLTheme.textTertiary)
                Text(value).font(.system(.caption, design: .monospaced).weight(.medium)).foregroundColor(WLTheme.textPrimary)
            }
            Spacer()
            Button("Copy") {
                UIPasteboard.general.string = value
                appState.showToast("Copied \(label)")
            }
            .font(.caption.weight(.semibold))
            .foregroundColor(WLTheme.accent)
        }
    }

    private func exportChip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(.caption, design: .monospaced).weight(.semibold))
                .foregroundColor(WLTheme.accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(WLTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    private func exportProfile() {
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

    private func exportDER() {
        guard let der = ca.rootCertDER else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("WireLensRootCA.cer")
        try? der.write(to: url)
        shareURL = url
        showShare = true
    }
}
