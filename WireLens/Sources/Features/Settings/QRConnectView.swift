import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

struct QRConnectView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var proxyEngine: ProxyEngine

    private var certURL: String {
        "http://\(proxyEngine.localIPAddress):\(appState.settings.proxyPort)/ssl"
    }

    private var pacURL: String {
        "http://\(proxyEngine.localIPAddress):\(appState.settings.proxyPort)/pac"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                WLCard(padding: 20) {
                    VStack(spacing: 14) {
                        Text("Scan to Install Root CA & Pair")
                            .font(.headline.weight(.bold))

                        if let image = generateQR(from: certURL) {
                            Image(uiImage: image)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 220, height: 220)
                                .padding(12)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                        }

                        Text("Scan from another iPhone, iPad, or Android device on the same Wi-Fi network while WireLens capture is running.")
                            .font(.caption)
                            .foregroundColor(WLTheme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                }

                WLCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("MANUAL WI-FI PROXY DETAILS")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(WLTheme.textTertiary)
                        copyRow("Server IP", proxyEngine.localIPAddress)
                        copyRow("Port", "\(appState.settings.proxyPort)")
                        copyRow("Certificate URL", certURL)
                        copyRow("PAC Auto-Config", pacURL)
                    }
                }
            }
            .padding()
        }
        .background(WLTheme.canvas)
        .navigationTitle("QR Connect")
    }

    private func copyRow(_ label: String, _ value: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.caption2)
                    .foregroundColor(WLTheme.textSecondary)
                Text(value)
                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                    .foregroundColor(WLTheme.textPrimary)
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

    private func generateQR(from string: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let outputImage = filter.outputImage else { return nil }
        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
