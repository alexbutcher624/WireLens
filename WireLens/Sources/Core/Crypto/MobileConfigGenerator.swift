import Foundation

/// Generates an Apple .mobileconfig configuration profile wrapping the WireLens Root CA
/// so users can install the certificate in one tap via Safari or Files.
enum MobileConfigGenerator {
    static func generate(displayName: String, certificateDER: Data) -> Data? {
        let profile: [String: Any] = [
            "PayloadContent": [
                [
                    "PayloadCertificateFileName": "WireLensRootCA.cer",
                    "PayloadContent": certificateDER,
                    "PayloadDescription": "Adds the WireLens Root CA certificate for local HTTPS traffic inspection.",
                    "PayloadDisplayName": displayName,
                    "PayloadIdentifier": "io.wirelens.ca.root",
                    "PayloadType": "com.apple.security.root",
                    "PayloadUUID": UUID().uuidString,
                    "PayloadVersion": 1
                ]
            ],
            "PayloadDescription": "Installs the local WireLens Root Certificate Authority. After installing, enable full trust in Settings → General → About → Certificate Trust Settings.",
            "PayloadDisplayName": displayName,
            "PayloadIdentifier": "io.wirelens.profile.ca",
            "PayloadOrganization": "WireLens Local Proxy",
            "PayloadRemovalDisallowed": false,
            "PayloadType": "Configuration",
            "PayloadUUID": UUID().uuidString,
            "PayloadVersion": 1
        ]
        return try? PropertyListSerialization.data(fromPropertyList: profile, format: .xml, options: 0)
    }
}
