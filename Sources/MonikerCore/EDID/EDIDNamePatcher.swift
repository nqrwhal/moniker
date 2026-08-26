import Foundation

public enum EDIDNamePatcher {
    public enum PatchError: Error {
        case invalidLength
        case missingProductNameDescriptor
        case nameTooLong(maxBytes: Int)
    }

    public static let maxNameBytes = 13

    public static func patch(_ data: Data, displayName: String) throws -> Data {
        guard data.count >= 128 else { throw PatchError.invalidLength }

        let nameBytes = Array(displayName.utf8)
        guard nameBytes.count <= maxNameBytes else {
            throw PatchError.nameTooLong(maxBytes: maxNameBytes)
        }

        var bytes = Array(data.prefix(128))
        var patched = false

        // EDID 1.x monitor-name descriptor (tag 0xFC): bytes 5..17 hold the name,
        // terminated by 0x0A when shorter than the full 13 bytes.
        var field = nameBytes
        if field.count < maxNameBytes { field.append(0x0A) }
        field += Array(repeating: 0x20, count: maxNameBytes - field.count)

        for offset in stride(from: 54, to: 126, by: 18) {
            guard bytes[offset] == 0x00, bytes[offset + 1] == 0x00, bytes[offset + 3] == 0xFC else { continue }
            bytes.replaceSubrange((offset + 5)..<(offset + 18), with: field)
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
