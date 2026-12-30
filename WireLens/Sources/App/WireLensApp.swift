import SwiftUI

@main
struct WireLensApp: App {
    @StateObject private var appState = AppState()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .environmentObject(appState.proxyEngine)
                .environmentObject(appState.tunnelController)
                .environmentObject(appState.ca)
                .environmentObject(appState.certServer)
                .environmentObject(appState.breakpointCoordinator)
                .environmentObject(appState.biometricAuth)
                .preferredColorScheme(preferredScheme)
                .onChange(of: scenePhase) { phase in
                    if phase == .background && appState.settings.biometricLockEnabled {
                        appState.biometricAuth.lockIfEnabled(true)
                    } else if phase == .active {
                        appState.ca.refreshSystemTrustStatus()
                        appState.certServer.startIfNeeded(
                            preferredPort: appState.settings.certServerPort,
                            proxyPort: appState.settings.proxyPort
                        )
                    }
                }
                .onOpenURL { url in
                    handleDeepLink(url)
                }
        }
    }

    private var preferredScheme: ColorScheme? {
        switch appState.settings.appearance {
        case .system: return nil
        case .dark, .amoled: return .dark
        case .light: return .light
        }
    }

    private func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "wirelens" else { return }
        switch url.host?.lowercased() {
        case "capture":
            appState.selectedTab = .traffic
            if !appState.isCapturing { appState.startCapture() }
        case "stop":
            appState.stopCapture()
        case "browser":
            appState.selectedTab = .browser
        case "client":
            appState.selectedTab = .client
        case "rules":
            appState.selectedTab = .rules
        case "tools":
            appState.selectedTab = .tools
        case "cert":
            appState.openTool(.certGuide)
        default:
            break
        }
    }
}
