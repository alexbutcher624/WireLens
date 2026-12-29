import SwiftUI

struct LockScreenView: View {
    @EnvironmentObject var biometricAuth: BiometricAuth

    var body: some View {
        ZStack {
            WLTheme.canvas.ignoresSafeArea()
            VStack(spacing: 24) {
                ZStack {
                    Circle()
                        .fill(WLTheme.accent.opacity(0.14))
                        .frame(width: 96, height: 96)
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 42))
                        .foregroundStyle(WLTheme.brandGradient)
                }

                VStack(spacing: 6) {
                    Text("WireLens Locked")
                        .font(.title2.weight(.bold))
                        .foregroundColor(WLTheme.textPrimary)
                    Text("Authenticate with \(biometricAuth.biometryName) to view captured traffic and tokens.")
                        .font(.subheadline)
                        .foregroundColor(WLTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 280)
                }

                Button {
                    biometricAuth.unlock()
                } label: {
                    Label("Unlock with \(biometricAuth.biometryName)", systemImage: "faceid")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 14)
                        .background(WLTheme.brandGradient, in: Capsule())
                }

                if let err = biometricAuth.authError {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(WLTheme.rose)
                }
            }
            .padding()
        }
        .onAppear {
            biometricAuth.unlock()
        }
    }
}
