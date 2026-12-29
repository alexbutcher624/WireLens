import Foundation
import LocalAuthentication

/// Handles Face ID / Touch ID / device passcode protection for sensitive captured traffic.
final class BiometricAuth: ObservableObject {
    @Published var isLocked: Bool = false
    @Published var authError: String?

    var biometryName: String {
        let ctx = LAContext()
        var error: NSError?
        _ = ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        switch ctx.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        default: return "Passcode"
        }
    }

    func lockIfEnabled(_ enabled: Bool) {
        if enabled {
            isLocked = true
        }
    }

    func unlock() {
        let ctx = LAContext()
        ctx.localizedCancelTitle = "Cancel"
        var error: NSError?
        let policy: LAPolicy = ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
            ? .deviceOwnerAuthentication
            : .deviceOwnerAuthentication

        ctx.evaluatePolicy(policy, localizedReason: "Unlock WireLens to access captured network traffic and tokens.") { success, evalError in
            DispatchQueue.main.async {
                if success {
                    self.isLocked = false
                    self.authError = nil
                } else {
                    self.authError = evalError?.localizedDescription ?? "Authentication failed"
                }
            }
        }
    }
}
