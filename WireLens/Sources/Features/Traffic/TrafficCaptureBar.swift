import SwiftUI

struct TrafficCaptureBar: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var proxyEngine: ProxyEngine
    @EnvironmentObject var ca: CertificateAuthority
    @State private var showCertSheet = false

    var body: some View {
        HStack(spacing: 12) {
            // Live indicator dot + status
            HStack(spacing: 10) {
                ZStack {
                    if appState.isCapturing {
                        Circle()
                            .fill(WLTheme.emerald.opacity(0.28))
                            .frame(width: 24, height: 24)
                    }
                    Circle()
                        .fill(appState.isCapturing ? WLTheme.emerald : WLTheme.textTertiary)
                        .frame(width: 10, height: 10)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(appState.isCapturing ? "Capturing Live" : "Proxy Idle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(WLTheme.textPrimary)

                    HStack(spacing: 6) {
                        Text("\(proxyEngine.localIPAddress):\(appState.settings.proxyPort)")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundColor(WLTheme.textSecondary)

                        if appState.isCapturing && proxyEngine.activeConnections > 0 {
                            Text("• \(proxyEngine.activeConnections) active")
                                .font(.caption2.weight(.medium))
                                .foregroundColor(WLTheme.accent)
                        }
                    }
                }
            }

            Spacer()

            // CA quick badge
            Button {
                showCertSheet = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: ca.isTrustedBySystem ? "lock.shield.fill" : "exclamationmark.shield.fill")
                        .font(.caption)
                    Text(ca.isTrustedBySystem ? "CA" : "Trust CA")
                        .font(.caption2.weight(.semibold))
                }
                .foregroundColor(ca.isTrustedBySystem ? WLTheme.emerald : WLTheme.amber)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background((ca.isTrustedBySystem ? WLTheme.emerald : WLTheme.amber).opacity(0.14), in: Capsule())
            }
            .buttonStyle(.plain)

            // Start / Stop button
            Button {
                appState.toggleCapture()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: appState.isCapturing ? "stop.fill" : "play.fill")
                        .font(.caption.weight(.bold))
                    Text(appState.isCapturing ? "Stop" : "Start")
                        .font(.caption.weight(.bold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    appState.isCapturing
                        ? AnyShapeStyle(WLTheme.rose)
                        : AnyShapeStyle(WLTheme.brandGradient),
                    in: Capsule()
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(WLTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(WLTheme.border, lineWidth: 1))
        .sheet(isPresented: $showCertSheet) {
            NavigationStack {
                CertificateGuideView()
            }
        }
    }
}
