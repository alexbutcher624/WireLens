import Foundation
import Network
import NetworkExtension
import os.log

/// WireLens NEPacketTunnelProvider
/// Configures a local loopback virtual interface with HTTP/HTTPS NEProxySettings
/// routing device-wide traffic to WireLens's on-device HTTP/HTTPS proxy server
/// running on the host app or within the extension's loopback listener.
final class PacketTunnelProvider: NEPacketTunnelProvider {
    private let logger = Logger(subsystem: "io.wirelens.app.tunnel", category: "PacketTunnel")
    private var proxyPort: Int = 9090
    private var proxyHost: String = "127.0.0.1"
    private var isTunnelRunning = false

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        if let port = (protocolConfiguration as? NETunnelProviderProtocol)?
            .providerConfiguration?["proxyPort"] as? Int, (1...65535).contains(port) {
            proxyPort = port
        }
        if let host = (protocolConfiguration as? NETunnelProviderProtocol)?
            .providerConfiguration?["proxyHost"] as? String, !host.isEmpty {
            proxyHost = host
        }

        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "127.0.0.1")
        settings.mtu = 1500

        let ipv4 = NEIPv4Settings(addresses: ["198.18.0.1"], subnetMasks: ["255.255.255.0"])
        ipv4.excludedRoutes = [
            NEIPv4Route(destinationAddress: "127.0.0.0", subnetMask: "255.0.0.0"),
            NEIPv4Route(destinationAddress: "10.0.0.0", subnetMask: "255.0.0.0"),
            NEIPv4Route(destinationAddress: "172.16.0.0", subnetMask: "255.240.0.0"),
            NEIPv4Route(destinationAddress: "192.168.0.0", subnetMask: "255.255.0.0")
        ]
        settings.ipv4Settings = ipv4

        let proxy = NEProxySettings()
        proxy.httpEnabled = true
        proxy.httpServer = NEProxyServer(address: proxyHost, port: proxyPort)
        proxy.httpsEnabled = true
        proxy.httpsServer = NEProxyServer(address: proxyHost, port: proxyPort)
        proxy.excludeSimpleHostnames = true
        proxy.exceptionList = [
            "*.local",
            "127.0.0.1",
            "localhost",
            "captive.apple.com",
            "*.icloud.com",
            "*.push.apple.com"
        ]
        settings.proxySettings = proxy

        let dns = NEDNSSettings(servers: ["1.1.1.1", "8.8.8.8"])
        dns.matchDomains = []
        settings.dnsSettings = dns

        setTunnelNetworkSettings(settings) { [weak self] error in
            if let error = error {
                self?.logger.error("Failed to configure tunnel settings: \(error.localizedDescription)")
                completionHandler(error)
                return
            }
            self?.isTunnelRunning = true
            self?.logger.info("WireLens tunnel active -> \(self?.proxyHost ?? "127.0.0.1"):\(self?.proxyPort ?? 9090)")
            completionHandler(nil)
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        isTunnelRunning = false
        logger.info("WireLens tunnel stopped with reason: \(reason.rawValue)")
        completionHandler()
    }

    override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)?) {
        guard let json = try? JSONSerialization.jsonObject(with: messageData) as? [String: Any],
              let command = json["command"] as? String else {
            completionHandler?(nil)
            return
        }

        switch command {
        case "status":
            let reply: [String: Any] = [
                "running": isTunnelRunning,
                "proxyHost": proxyHost,
                "proxyPort": proxyPort
            ]
            completionHandler?(try? JSONSerialization.data(withJSONObject: reply))
        case "updatePort":
            if let newPort = json["port"] as? Int, (1...65535).contains(newPort) {
                proxyPort = newPort
                let reply: [String: Any] = ["ok": true, "proxyPort": proxyPort]
                completionHandler?(try? JSONSerialization.data(withJSONObject: reply))
            } else {
                completionHandler?(nil)
            }
        default:
            completionHandler?(nil)
        }
    }

    override func sleep(completionHandler: @escaping () -> Void) {
        completionHandler()
    }

    override func wake() {
        logger.info("WireLens tunnel woke up")
    }
}
