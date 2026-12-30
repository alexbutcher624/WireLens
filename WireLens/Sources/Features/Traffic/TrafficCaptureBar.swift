import SwiftUI

struct TrafficCaptureBar: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var proxyEngine: ProxyEngine
    @EnvironmentObject var ca: CertificateAuthority
    @State private var showCertSheet = false

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                // Status beacon
                ZStack {
                    if appState.isCapturing {
                        Circle()
                            .fill(WLTheme.emerald.opacity(0.24))
                            .frame(width: 30, height: 30)
                    }
                    Circle()
                        .fill(appState.isCapturing ? WLTheme.emerald : WLTheme.textTertiary)
                        .frame(width: 11, height: 11)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(appState.isCapturing ? "LIVE CAPTURE" : "PROXY STANDBY")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(appState.isCapturing ? WLTheme.emerald : WLTheme.textSecondary)
                        Text(appState.settings.captureMode == .packetTunnel ? "VPN" : "PROXY")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundColor(WLTheme.accent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(WLTheme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 4))
                    }

                    Text("\(proxyEngine.localIPAddress):\(appState.settings.proxyPort)")
                        .font(.system(.caption, design: .monospaced).weight(.semibold))
                        .foregroundColor(WLTheme.textPrimary)
                        .onTapGesture {
                            UIPasteboard.general.string = "\(proxyEngine.localIPAddress):\(appState.settings.proxyPort)"
                            appState.showToast("Copied proxy address")
                        }
                }

                Spacer()

                Button {
                    showCertSheet = true
                } label: {
                    Image(systemName: ca.isTrustedBySystem ? "lock.shield.fill" : "exclamationmark.shield.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(ca.isTrustedBySystem ? WLTheme.emerald : WLTheme.amber)
                        .padding(8)
                        .background((ca.isTrustedBySystem ? WLTheme.emerald : WLTheme.amber).opacity(0.14), in: Circle())
                }
                .buttonStyle(.plain)

                Button {
                    appState.toggleCapture()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: appState.isCapturing ? "stop.fill" : "play.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text(appState.isCapturing ? "Stop" : "Start")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(
                        appState.isCapturing ? AnyShapeStyle(WLTheme.rose) : AnyShapeStyle(WLTheme.brandGradient),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
            }

            // Live mini telemetry strip
            HStack(spacing: 0) {
                statPill("REQS", "\(appState.flows.count)", WLTheme.accent)
                dividerDot
                statPill("ERR", "\(appState.errorCount)", appState.errorCount > 0 ? WLTheme.rose : WLTheme.textTertiary)
                dividerDot
                statPill("DATA", ByteFormat.human(appState.totalBytes), WLTheme.emerald)
                dividerDot
                statPill("AVG", String(format: "%.0fms", appState.avgLatencyMs), WLTheme.amber)
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(WLTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(WLTheme.border, lineWidth: 1))
        .sheet(isPresented: $showCertSheet) {
            NavigationStack {
                CertificateGuideView()
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Done") { showCertSheet = false }
                        }
                    }
            }
        }
    }

    private var dividerDot: some View {
        Rectangle()
            .fill(WLTheme.border)
            .frame(width: 1, height: 18)
    }

    private func statPill(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(spacing: 1) {
            Text(value)
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundColor(color)
            Text(label)
                .font(.system(size: 8, weight: .bold))
                .foregroundColor(WLTheme.textTertiary)
        }
        .frame(maxWidth: .infinity)
    }
}
