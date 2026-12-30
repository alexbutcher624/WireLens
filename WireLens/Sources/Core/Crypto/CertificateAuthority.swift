import CryptoKit
import Foundation
import Security

/// Generates and manages WireLens's local self-signed ECDSA P-256 Root CA
/// and dynamically signs per-host TLS leaf certificates for HTTPS inspection.
final class CertificateAuthority: ObservableObject {
    static let shared = CertificateAuthority()

    @Published private(set) var commonName: String = "WireLens Root CA"
    @Published private(set) var fingerprintSHA256: String = ""
    @Published private(set) var serialHex: String = ""
    @Published private(set) var validFrom: Date = Date()
    @Published private(set) var validUntil: Date = Date()
    @Published private(set) var isReady: Bool = false
    @Published private(set) var isTrustedBySystem: Bool = false

    private var rootPrivateKey: P256.Signing.PrivateKey?
    private var rootCertificateDER: Data?
    private var rootKeyID: Data = Data()
    private var identityCache: [String: SecIdentity] = [:]
    private let lock = NSLock()

    private let rootKeyKeychainAccount = "io.wirelens.rootca.p256.key"
    private let rootCertKeychainAccount = "io.wirelens.rootca.der"
    private let keychainService = "io.wirelens.ca"

    init() {
        loadOrCreateRootCA()
        refreshSystemTrustStatus()
    }

    // MARK: - Public API

    var rootCertDER: Data? { rootCertificateDER }

    var rootCertPEM: String? {
        guard let der = rootCertificateDER else { return nil }
        return pemEncode(der: der, label: "CERTIFICATE")
    }

    var mobileConfigData: Data? {
        guard let der = rootCertificateDER else { return nil }
        return MobileConfigGenerator.generate(
            displayName: commonName,
            certificateDER: der
        )
    }

    func regenerateRootCA() {
        lock.lock()
        identityCache.removeAll()
        deleteKeychainItem(account: rootKeyKeychainAccount)
        deleteKeychainItem(account: rootCertKeychainAccount)
        lock.unlock()
        loadOrCreateRootCA()
        refreshSystemTrustStatus()
    }

    func runSelfTest() -> (ok: Bool, detail: String) {
        guard rootCertificateDER != nil, rootPrivateKey != nil else {
            return (false, "Root CA has not been generated.")
        }
        guard let id = identity(forHost: "wirelens.test") else {
            return (false, "Keychain failed to pair leaf certificate + P-256 private key into SecIdentity.")
        }
        var certRef: SecCertificate?
        let status = SecIdentityCopyCertificate(id, &certRef)
        guard status == errSecSuccess, let cert = certRef else {
            return (false, "SecIdentityCopyCertificate failed (OSStatus \(status)).")
        }
        let summary = (SecCertificateCopySubjectSummary(cert) as String?) ?? "wirelens.test"
        return (true, "OK — Leaf SecIdentity generated & paired for \(summary)")
    }

    func refreshSystemTrustStatus() {
        guard let der = rootCertificateDER,
              let cert = SecCertificateCreateWithData(nil, der as CFData) else {
            DispatchQueue.main.async { self.isTrustedBySystem = false }
            return
        }
        var trust: SecTrust?
        let policy = SecPolicyCreateSSL(true, "wirelens.test" as CFString)
        let status = SecTrustCreateWithCertificates(cert, policy, &trust)
        guard status == errSecSuccess, let trust = trust else {
            DispatchQueue.main.async { self.isTrustedBySystem = false }
            return
        }
        // Check against system roots ONLY (no custom anchors) to detect real iOS Certificate Trust Settings status
        var error: CFError?
        let trusted = SecTrustEvaluateWithError(trust, &error)
        if !trusted {
            // Also evaluate basic X.509 policy
            var basicTrust: SecTrust?
            if SecTrustCreateWithCertificates(cert, SecPolicyCreateBasicX509(), &basicTrust) == errSecSuccess,
               let bt = basicTrust {
                var e2: CFError?
                let basicOK = SecTrustEvaluateWithError(bt, &e2)
                DispatchQueue.main.async {
                    self.isTrustedBySystem = basicOK
                }
                return
            }
        }
        DispatchQueue.main.async {
            self.isTrustedBySystem = trusted
        }
    }

    /// Returns (or mints and caches) a Keychain-backed SecIdentity for a given hostname.
    func identity(forHost host: String) -> SecIdentity? {
        let normalized = host.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return nil }

        lock.lock()
        if let cached = identityCache[normalized] {
            lock.unlock()
            return cached
        }
        guard let caKey = rootPrivateKey else {
            lock.unlock()
            return nil
        }
        let caKeyID = rootKeyID
        lock.unlock()

        let leafKey = P256.Signing.PrivateKey()
        guard let leafDER = try? buildLeafCertificateDER(
            host: normalized,
            leafPublicKey: leafKey.publicKey,
            caPrivateKey: caKey,
            caKeyID: caKeyID
        ) else {
            return nil
        }

        guard let secIdentity = storeAndFetchIdentity(
            host: normalized,
            certDER: leafDER,
            privateKey: leafKey
        ) else {
            return nil
        }

        lock.lock()
        if identityCache.count > 128 {
            identityCache.removeAll()
        }
        identityCache[normalized] = secIdentity
        lock.unlock()
        return secIdentity
    }

    // MARK: - Root CA Setup

    private func loadOrCreateRootCA() {
        if let keyData = readKeychainItem(account: rootKeyKeychainAccount),
           let certData = readKeychainItem(account: rootCertKeychainAccount),
           let privateKey = try? P256.Signing.PrivateKey(x963Representation: keyData) {
            self.rootPrivateKey = privateKey
            self.rootCertificateDER = certData
            self.rootKeyID = Data(Insecure.SHA1.hash(data: privateKey.publicKey.x963Representation))
            publishMetadata(certDER: certData, from: Date(), until: Calendar.current.date(byAdding: .year, value: 10, to: Date()) ?? Date())
            return
        }

        let privateKey = P256.Signing.PrivateKey()
        let notBefore = Date().addingTimeInterval(-3600)
        let notAfter = Calendar.current.date(byAdding: .year, value: 10, to: Date()) ?? Date().addingTimeInterval(315_360_000)

        guard let certDER = try? buildRootCertificateDER(
            privateKey: privateKey,
            commonName: commonName,
            notBefore: notBefore,
            notAfter: notAfter
        ) else {
            return
        }

        saveKeychainItem(privateKey.x963Representation, account: rootKeyKeychainAccount)
        saveKeychainItem(certDER, account: rootCertKeychainAccount)

        self.rootPrivateKey = privateKey
        self.rootCertificateDER = certDER
        self.rootKeyID = Data(Insecure.SHA1.hash(data: privateKey.publicKey.x963Representation))
        publishMetadata(certDER: certDER, from: notBefore, until: notAfter)
    }

    private func publishMetadata(certDER: Data, from: Date, until: Date) {
        let hash = SHA256.hash(data: certDER)
        let fp = hash.map { String(format: "%02X", $0) }.joined(separator: ":")
        let serial = hash.prefix(8).map { String(format: "%02X", $0) }.joined(separator: ":")
        DispatchQueue.main.async {
            self.fingerprintSHA256 = fp
            self.serialHex = serial
            self.validFrom = from
            self.validUntil = until
            self.isReady = true
        }
    }

    // MARK: - X.509 Builders

    private func buildRootCertificateDER(
        privateKey: P256.Signing.PrivateKey,
        commonName: String,
        notBefore: Date,
        notAfter: Date
    ) throws -> Data {
        let serial = randomSerial()
        let sigAlg = ASN1DER.sequence([ASN1DER.oidECDSAWithSHA256])
        let issuer = ASN1DER.name(commonName: commonName, organization: "WireLens Local Proxy", country: "US")
        let validity = ASN1DER.sequence([ASN1DER.time(notBefore), ASN1DER.time(notAfter)])
        let spki = subjectPublicKeyInfo(privateKey.publicKey)
        let ski = Data(Insecure.SHA1.hash(data: privateKey.publicKey.x963Representation))

        let basicConstraints = ASN1DER.sequence([ASN1DER.boolean(true)])
        let keyUsage = ASN1DER.bitString(Data([0b0000_0110]), unusedBits: 1) // keyCertSign + cRLSign

        let extensions = ASN1DER.explicit(index: 3, content: ASN1DER.sequence([
            ASN1DER.extensionEntry(oid: ASN1DER.oidBasicConstraints, critical: true, value: basicConstraints),
            ASN1DER.extensionEntry(oid: ASN1DER.oidKeyUsage, critical: true, value: keyUsage),
            ASN1DER.extensionEntry(oid: ASN1DER.oidSubjectKeyID, value: ASN1DER.octetString(ski))
        ]))

        let tbs = ASN1DER.sequence([
            ASN1DER.explicit(index: 0, content: ASN1DER.smallInt(2)), // v3
            ASN1DER.integer(serial),
            sigAlg,
            issuer,
            validity,
            issuer,
            spki,
            extensions
        ])

        let signature = try privateKey.signature(for: tbs).derRepresentation
        return ASN1DER.sequence([tbs, sigAlg, ASN1DER.bitString(signature)])
    }

    private func buildLeafCertificateDER(
        host: String,
        leafPublicKey: P256.Signing.PublicKey,
        caPrivateKey: P256.Signing.PrivateKey,
        caKeyID: Data
    ) throws -> Data {
        let serial = randomSerial()
        let sigAlg = ASN1DER.sequence([ASN1DER.oidECDSAWithSHA256])
        let issuer = ASN1DER.name(commonName: commonName, organization: "WireLens Local Proxy", country: "US")
        let subject = ASN1DER.name(commonName: host, organization: "WireLens Intercepted Host", country: "US")
        let notBefore = Date().addingTimeInterval(-3600)
        let notAfter = Calendar.current.date(byAdding: .day, value: 365, to: Date()) ?? Date().addingTimeInterval(31_536_000)
        let validity = ASN1DER.sequence([ASN1DER.time(notBefore), ASN1DER.time(notAfter)])
        let spki = subjectPublicKeyInfo(leafPublicKey)
        let leafSKI = Data(Insecure.SHA1.hash(data: leafPublicKey.x963Representation))

        // Subject Alternative Name (DNS or IP)
        let sanEntry: Data
        if let ipv4 = ipv4Bytes(host) {
            sanEntry = ASN1DER.implicit(index: 7, content: ipv4)
        } else {
            sanEntry = ASN1DER.implicit(index: 2, content: Data(host.utf8))
        }
        let sanSeq = ASN1DER.sequence([sanEntry])

        let basicConstraints = ASN1DER.sequence([ASN1DER.boolean(false)])
        let keyUsage = ASN1DER.bitString(Data([0b1010_0000]), unusedBits: 5) // digitalSignature + keyEncipherment
        let eku = ASN1DER.sequence([ASN1DER.oidServerAuth])
        let aki = ASN1DER.sequence([ASN1DER.implicit(index: 0, content: caKeyID)])

        let extensions = ASN1DER.explicit(index: 3, content: ASN1DER.sequence([
            ASN1DER.extensionEntry(oid: ASN1DER.oidBasicConstraints, critical: true, value: basicConstraints),
            ASN1DER.extensionEntry(oid: ASN1DER.oidKeyUsage, critical: true, value: keyUsage),
            ASN1DER.extensionEntry(oid: ASN1DER.oidExtKeyUsage, value: eku),
            ASN1DER.extensionEntry(oid: ASN1DER.oidSubjectAltName, value: sanSeq),
            ASN1DER.extensionEntry(oid: ASN1DER.oidSubjectKeyID, value: ASN1DER.octetString(leafSKI)),
            ASN1DER.extensionEntry(oid: ASN1DER.oidAuthorityKeyID, value: aki)
        ]))

        let tbs = ASN1DER.sequence([
            ASN1DER.explicit(index: 0, content: ASN1DER.smallInt(2)), // v3
            ASN1DER.integer(serial),
            sigAlg,
            issuer,
            validity,
            subject,
            spki,
            extensions
        ])

        let signature = try caPrivateKey.signature(for: tbs).derRepresentation
        return ASN1DER.sequence([tbs, sigAlg, ASN1DER.bitString(signature)])
    }

    private func subjectPublicKeyInfo(_ key: P256.Signing.PublicKey) -> Data {
        let algID = ASN1DER.sequence([ASN1DER.oidECPublicKey, ASN1DER.oidPrime256v1])
        return ASN1DER.sequence([algID, ASN1DER.bitString(key.x963Representation)])
    }

    private func randomSerial() -> Data {
        var bytes = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        bytes[0] &= 0x7F
        if bytes[0] == 0 { bytes[0] = 1 }
        return Data(bytes)
    }

    private func ipv4Bytes(_ host: String) -> Data? {
        let parts = host.split(separator: ".")
        guard parts.count == 4 else { return nil }
        var bytes: [UInt8] = []
        for p in parts {
            guard let v = UInt8(p) else { return nil }
            bytes.append(v)
        }
        return Data(bytes)
    }

    private func pemEncode(der: Data, label: String) -> String {
        let b64 = der.base64EncodedString(options: [.lineLength64Characters, .endLineWithLineFeed])
        return "-----BEGIN \(label)-----\n\(b64)\n-----END \(label)-----\n"
    }

    // MARK: - Keychain SecIdentity Formation

    private func storeAndFetchIdentity(
        host: String,
        certDER: Data,
        privateKey: P256.Signing.PrivateKey
    ) -> SecIdentity? {
        guard let cert = SecCertificateCreateWithData(nil, certDER as CFData) else {
            return nil
        }

        let keyAttrs: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
            kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
            kSecAttrKeySizeInBits as String: 256
        ]
        var keyError: Unmanaged<CFError>?
        guard let secKey = SecKeyCreateWithData(privateKey.x963Representation as CFData, keyAttrs as CFDictionary, &keyError) else {
            return nil
        }

        let label = "io.wirelens.leaf.\(host)"

        // Remove any stale cert/key for this host
        SecItemDelete([
            kSecClass as String: kSecClassCertificate,
            kSecAttrLabel as String: label
        ] as CFDictionary)
        SecItemDelete([
            kSecClass as String: kSecClassKey,
            kSecAttrApplicationTag as String: Data(label.utf8)
        ] as CFDictionary)

        // Add certificate & extract its public key hash for reliable identity pairing
        var certResult: CFTypeRef?
        let addCertQuery: [String: Any] = [
            kSecClass as String: kSecClassCertificate,
            kSecValueRef as String: cert,
            kSecAttrLabel as String: label,
            kSecReturnAttributes as String: true
        ]
        let certStatus = SecItemAdd(addCertQuery as CFDictionary, &certResult)
        guard certStatus == errSecSuccess || certStatus == errSecDuplicateItem else {
            return nil
        }

        var pkhh: Data?
        if let dict = certResult as? [String: Any], let hash = dict[kSecAttrPublicKeyHash as String] as? Data {
            pkhh = hash
        } else {
            var attrsRef: CFTypeRef?
            let q: [String: Any] = [
                kSecClass as String: kSecClassCertificate,
                kSecValueRef as String: cert,
                kSecReturnAttributes as String: true
            ]
            if SecItemCopyMatching(q as CFDictionary, &attrsRef) == errSecSuccess,
               let dict = attrsRef as? [String: Any] {
                pkhh = dict[kSecAttrPublicKeyHash as String] as? Data
            }
        }

        var addKeyQuery: [String: Any] = [
            kSecClass as String: kSecClassKey,
            kSecValueRef as String: secKey,
            kSecAttrLabel as String: label,
            kSecAttrApplicationTag as String: Data(label.utf8)
        ]
        if let pkhh = pkhh {
            addKeyQuery[kSecAttrApplicationLabel as String] = pkhh
        }
        let keyStatus = SecItemAdd(addKeyQuery as CFDictionary, nil)
        guard keyStatus == errSecSuccess || keyStatus == errSecDuplicateItem else {
            return nil
        }

        // Retrieve paired SecIdentity
        var identityRef: CFTypeRef?
        var idQuery: [String: Any] = [
            kSecClass as String: kSecClassIdentity,
            kSecAttrLabel as String: label,
            kSecReturnRef as String: true
        ]
        if SecItemCopyMatching(idQuery as CFDictionary, &identityRef) == errSecSuccess,
           let id = identityRef {
            return (id as! SecIdentity)
        }

        // Fallback lookup matching pkhh
        idQuery = [
            kSecClass as String: kSecClassIdentity,
            kSecMatchLimit as String: kSecMatchLimitAll,
            kSecReturnRef as String: true,
            kSecReturnAttributes as String: true
        ]
        if SecItemCopyMatching(idQuery as CFDictionary, &identityRef) == errSecSuccess,
           let items = identityRef as? [[String: Any]] {
            for item in items {
                if let itemLabel = item[kSecAttrLabel as String] as? String, itemLabel == label,
                   let ref = item[kSecValueRef as String] {
                    return (ref as! SecIdentity)
                }
            }
        }
        return nil
    }

    // MARK: - Generic Password Keychain Helpers

    private func saveKeychainItem(_ data: Data, account: String) {
        deleteKeychainItem(account: account)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    private func readKeychainItem(account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else {
            return nil
        }
        return result as? Data
    }

    private func deleteKeychainItem(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
