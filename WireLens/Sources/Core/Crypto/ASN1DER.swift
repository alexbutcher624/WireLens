import Foundation

/// Minimal pure-Swift ASN.1 DER encoder for RFC 5280 X.509 v3 certificates.
enum ASN1DER {
    static func length(_ count: Int) -> Data {
        if count < 0x80 {
            return Data([UInt8(count)])
        }
        var value = count
        var bytes: [UInt8] = []
        while value > 0 {
            bytes.insert(UInt8(value & 0xFF), at: 0)
            value >>= 8
        }
        var result = Data([0x80 | UInt8(bytes.count)])
        result.append(contentsOf: bytes)
        return result
    }

    static func tlv(tag: UInt8, content: Data) -> Data {
        var data = Data([tag])
        data.append(length(content.count))
        data.append(content)
        return data
    }

    static func sequence(_ items: [Data]) -> Data {
        var body = Data()
        for item in items { body.append(item) }
        return tlv(tag: 0x30, content: body)
    }

    static func set(_ items: [Data]) -> Data {
        var body = Data()
        for item in items { body.append(item) }
        return tlv(tag: 0x31, content: body)
    }

    static func explicit(index: UInt8, content: Data) -> Data {
        tlv(tag: 0xA0 | (index & 0x1F), content: content)
    }

    static func implicit(index: UInt8, content: Data) -> Data {
        tlv(tag: 0x80 | (index & 0x1F), content: content)
    }

    static func integer(_ raw: Data) -> Data {
        var bytes = raw.isEmpty ? Data([0x00]) : raw
        if let first = bytes.first, first & 0x80 != 0 {
            bytes.insert(0x00, at: 0)
        }
        return tlv(tag: 0x02, content: bytes)
    }

    static func smallInt(_ value: Int) -> Data {
        var v = value
        if v == 0 { return integer(Data([0])) }
        var bytes: [UInt8] = []
        while v > 0 {
            bytes.insert(UInt8(v & 0xFF), at: 0)
            v >>= 8
        }
        return integer(Data(bytes))
    }

    static func boolean(_ value: Bool) -> Data {
        tlv(tag: 0x01, content: Data([value ? 0xFF : 0x00]))
    }

    static func bitString(_ content: Data, unusedBits: UInt8 = 0) -> Data {
        var body = Data([unusedBits])
        body.append(content)
        return tlv(tag: 0x03, content: body)
    }

    static func octetString(_ content: Data) -> Data {
        tlv(tag: 0x04, content: content)
    }

    static func null() -> Data {
        Data([0x05, 0x00])
    }

    static func oid(_ components: [UInt64]) -> Data {
        guard components.count >= 2 else { return Data([0x06, 0x00]) }
        var bytes: [UInt8] = [UInt8(components[0] * 40 + components[1])]
        for component in components.dropFirst(2) {
            var stack: [UInt8] = [UInt8(component & 0x7F)]
            var v = component >> 7
            while v > 0 {
                stack.insert(UInt8((v & 0x7F) | 0x80), at: 0)
                v >>= 7
            }
            bytes.append(contentsOf: stack)
        }
        return tlv(tag: 0x06, content: Data(bytes))
    }

    static func utf8String(_ value: String) -> Data {
        tlv(tag: 0x0C, content: Data(value.utf8))
    }

    static func ia5String(_ value: String) -> Data {
        tlv(tag: 0x16, content: Data(value.utf8))
    }

    static func time(_ date: Date) -> Data {
        let cal = Calendar(identifier: .gregorian)
        let utc = TimeZone(secondsFromGMT: 0)!
        let year = cal.dateComponents(in: utc, from: date).year ?? 2026
        let fmt = DateFormatter()
        fmt.calendar = cal
        fmt.timeZone = utc
        fmt.locale = Locale(identifier: "en_US_POSIX")
        if year < 2050 {
            fmt.dateFormat = "yyMMddHHmmss'Z'"
            return tlv(tag: 0x17, content: Data(fmt.string(from: date).utf8))
        } else {
            fmt.dateFormat = "yyyyMMddHHmmss'Z'"
            return tlv(tag: 0x18, content: Data(fmt.string(from: date).utf8))
        }
    }

    // MARK: - X.509 Helpers

    static let oidECPublicKey = oid([1, 2, 840, 10045, 2, 1])
    static let oidPrime256v1 = oid([1, 2, 840, 10045, 3, 1, 7])
    static let oidECDSAWithSHA256 = oid([1, 2, 840, 10045, 4, 3, 2])
    static let oidCommonName = oid([2, 5, 4, 3])
    static let oidOrganization = oid([2, 5, 4, 10])
    static let oidCountry = oid([2, 5, 4, 6])
    static let oidBasicConstraints = oid([2, 5, 29, 19])
    static let oidKeyUsage = oid([2, 5, 29, 15])
    static let oidExtKeyUsage = oid([2, 5, 29, 37])
    static let oidSubjectAltName = oid([2, 5, 29, 17])
    static let oidSubjectKeyID = oid([2, 5, 29, 14])
    static let oidAuthorityKeyID = oid([2, 5, 29, 35])
    static let oidServerAuth = oid([1, 3, 6, 1, 5, 5, 7, 3, 1])

    static func name(commonName: String, organization: String? = nil, country: String? = nil) -> Data {
        var rdns: [Data] = []
        if let country = country {
            rdns.append(set([sequence([oidCountry, utf8String(country)])]))
        }
        if let org = organization {
            rdns.append(set([sequence([oidOrganization, utf8String(org)])]))
        }
        rdns.append(set([sequence([oidCommonName, utf8String(commonName)])]))
        return sequence(rdns)
    }

    static func extensionEntry(oid: Data, critical: Bool = false, value: Data) -> Data {
        var items: [Data] = [oid]
        if critical { items.append(boolean(true)) }
        items.append(octetString(value))
        return sequence(items)
    }
}
