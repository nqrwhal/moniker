import Foundation

public enum EDIDNamePatcher {
    public enum PatchError: Error {
        case invalidLength
        case missingProductNameDescriptor
    }

    public static func patch(_ data: Data, displayName: String) throws -> Data {
        guard data.count >= 128 else { throw PatchError.invalidLength }

        var bytes = Array(data.prefix(128))
        var patched = false
        let nameBytes = Array(displayName.utf8.prefix(13))
        let field = nameBytes + Array(repeating: 0x20, count: 13 - nameBytes.count)

        for offset in stride(from: 54, to: 126, by: 18) {
            guard bytes[offset] == 0x00, bytes[offset + 1] == 0x00, bytes[offset + 3] == 0xFC else { continue }
            bytes.replaceSubrange((offset + 5)..<(offset + 18), with: field)
            bytes[offset + 17] = 0x0A
            patched = true
            break
        }

        guard patched else { throw PatchError.missingProductNameDescriptor }
        bytes[127] = Self.checksum(for: bytes)
        return Data(bytes)
    }

    static func checksum(for bytes: [UInt8]) -> UInt8 {
        let sum = bytes.dropLast().reduce(0, { $0 + Int($1) })
        return UInt8((256 - (sum % 256)) % 256)
    }
}
