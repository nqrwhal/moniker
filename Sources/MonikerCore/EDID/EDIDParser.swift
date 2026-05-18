import Foundation

public struct ParsedEDID: Equatable {
    public let rawData: Data
    public let productName: String
    public let vendorName: String?
    public let productCode: UInt16?
    public let serialNumber: UInt32?
}

public enum EDIDParser {
    public enum ParseError: Error {
        case invalidLength
        case invalidHeader
        case missingProductName
    }

    public static func parse(_ data: Data) throws -> ParsedEDID {
        guard data.count >= 128 else { throw ParseError.invalidLength }
        let base = data.prefix(128)
        guard Self.hasValidHeader(base) else { throw ParseError.invalidHeader }

        let vendorName = Self.vendorName(from: base)
        let productCode = Self.u16(base, 10)
        let serial = Self.u32(base, 12)
        let productName = try Self.productName(from: base)

        return ParsedEDID(
            rawData: Data(base),
            productName: productName,
            vendorName: vendorName,
            productCode: productCode,
            serialNumber: serial
        )
    }

    static func productName(from data: Data) throws -> String {
        for offset in stride(from: 54, to: 126, by: 18) {
            guard data.count >= offset + 18 else { continue }
            let tag = data[offset]
            let byte2 = data[offset + 1]
            if tag == 0x00, byte2 == 0x00, data[offset + 3] == 0xFC {
                let descriptor = data[(offset + 5)..<(offset + 18)]
                let trimmed = descriptor.prefix { $0 != 0x0A && $0 != 0x00 }
                if let name = String(data: trimmed, encoding: .ascii)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !name.isEmpty {
                    return name
                }
            }
        }
        throw ParseError.missingProductName
    }

    static func hasValidHeader(_ data: Data) -> Bool {
        Array(data.prefix(8)) == [0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00]
    }

    static func vendorName(from data: Data) -> String? {
        guard data.count >= 10 else { return nil }
        let word = UInt16(data[8]) << 8 | UInt16(data[9])
        let c1 = Character(UnicodeScalar(((word >> 10) & 0x1F) + 64)!)
        let c2 = Character(UnicodeScalar(((word >> 5) & 0x1F) + 64)!)
        let c3 = Character(UnicodeScalar((word & 0x1F) + 64)!)
        return String([c1, c2, c3])
    }

    static func u16(_ data: Data, _ offset: Int) -> UInt16? {
        guard data.count >= offset + 2 else { return nil }
        return UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    static func u32(_ data: Data, _ offset: Int) -> UInt32? {
        guard data.count >= offset + 4 else { return nil }
        return UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }
}
