import Foundation

#if canImport(NetworkExtension) && !SIDELOAD_BUILD
import NetworkExtension
#endif

/// Manages optional NEPacketTunnelProvider VPN capture mode.
/// Gracefully detects missing entitlements or sideloaded builds and falls back to Manual Proxy mode.
final class TunnelController: ObservableObject {
    @Published private(set) var isTunnelSupported: Bool = false
    @Published private(set) var isTunnelConnected: Bool = false
    @Published private(set) var tunnelStatus: String = "Manual Proxy Ready"
    @Published private(set) var lastError: String?

    #if canImport(NetworkExtension) && !SIDELOAD_BUILD
    private var manager: NETunnelProviderManager?
    #endif

    init() {
        checkSupport()
        #if canImport(NetworkExtension) && !SIDELOAD_BUILD
        NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let connection = notification.object as? NEVPNConnection else { return }
            self?.updateStatus(from: connection.status)
        }
        #endif
    }

    private func checkSupport() {
        #if SIDELOAD_BUILD
        isTunnelSupported = false
        tunnelStatus = "Sideload Build — Use Manual Proxy Mode"
        #elseif canImport(NetworkExtension)
        if let pluginsURL = Bundle.main.builtInPlugInsURL {
            let extURL = pluginsURL.appendingPathComponent("WireLensTunnel.appex")
            isTunnelSupported = FileManager.default.fileExists(atPath: extURL.path)
        } else {
            isTunnelSupported = false
        }
        tunnelStatus = isTunnelSupported ? "VPN Tunnel Available" : "Extension Missing — Manual Proxy Mode"
        #else
        isTunnelSupported = false
        tunnelStatus = "Manual Proxy Mode"
        #endif
    }

    func startTunnel(proxyPort: Int, completion: @escaping (Bool) -> Void) {
        #if canImport(NetworkExtension) && !SIDELOAD_BUILD
        guard isTunnelSupported else {
            lastError = "Network Extension is not embedded in this build. Use Manual Proxy Mode."
            tunnelStatus = "Fallback to Manual Proxy"
            completion(false)
            return
        }

        NETunnelProviderManager.loadAllFromPreferences { [weak self] managers, error in
            guard let self = self else { return }
            if let error = error {
                DispatchQueue.main.async {
                    self.lastError = "VPN entitlement unavailable (\(error.localizedDescription)). Falling back to Manual Proxy Mode."
                    self.tunnelStatus = "Fallback to Manual Proxy"
                    completion(false)
                }
                return
            }

            let target = managers?.first ?? NETunnelProviderManager()
            let proto = NETunnelProviderProtocol()
            proto.providerBundleIdentifier = "io.wirelens.app.tunnel"
            proto.serverAddress = "127.0.0.1"
            proto.providerConfiguration = [
                "proxyHost": "127.0.0.1",
                "proxyPort": proxyPort
            ]
            target.protocolConfiguration = proto
            target.localizedDescription = "WireLens Local Proxy"
            target.isEnabled = true

            target.saveToPreferences { saveError in
                if let saveError = saveError {
                    DispatchQueue.main.async {
                        self.lastError = "Could not install VPN profile: \(saveError.localizedDescription). Use Manual Proxy Mode instead."
                        self.tunnelStatus = "Entitlement Required"
                        completion(false)
                    }
                    return
                }
                target.loadFromPreferences { loadError in
                    if let loadError = loadError {
                        DispatchQueue.main.async {
                            self.lastError = loadError.localizedDescription
                            completion(false)
                        }
                        return
                    }
                    self.manager = target
                    do {
                        try target.connection.startVPNTunnel()
                        DispatchQueue.main.async {
                            self.lastError = nil
                            completion(true)
                        }
                    } catch {
                        DispatchQueue.main.async {
                            self.lastError = "Tunnel failed to start: \(error.localizedDescription)"
                            completion(false)
                        }
                    }
                }
            }
        }
        #else
        lastError = "This sideload build runs without Network Extension entitlements. Use Manual Proxy Mode."
        tunnelStatus = "Manual Proxy Mode Active"
        completion(false)
        #endif
    }

    func stopTunnel() {
        #if canImport(NetworkExtension) && !SIDELOAD_BUILD
        manager?.connection.stopVPNTunnel()
        #endif
        isTunnelConnected = false
        tunnelStatus = "Disconnected"
    }

    #if canImport(NetworkExtension) && !SIDELOAD_BUILD
    private func updateStatus(from status: NEVPNStatus) {
        switch status {
        case .connected:
            isTunnelConnected = true
            tunnelStatus = "VPN Tunnel Connected"
        case .connecting:
            tunnelStatus = "Connecting Tunnel…"
        case .disconnecting:
            tunnelStatus = "Disconnecting…"
        case .disconnected:
            isTunnelConnected = false
            tunnelStatus = "Disconnected"
        case .reasserting:
            tunnelStatus = "Reasserting…"
        default:
            isTunnelConnected = false
            tunnelStatus = "Idle"
        }
    }
    #endif
}
