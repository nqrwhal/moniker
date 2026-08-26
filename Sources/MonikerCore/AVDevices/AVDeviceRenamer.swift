import CoreAudio
import Foundation

/// Renames microphones via the only mechanism macOS supports: a persistent,
/// publicly visible Core Audio aggregate device that wraps the single physical
/// input device under a custom name. The aggregate shows up in every app's
/// microphone picker; the original device remains listed too. (Hardware names
/// are read-only at the Core Audio level — renaming the physical device itself
/// is rejected by the HAL.)
public enum AVDeviceRenamer {
    public enum RenameError: Error, LocalizedError {
        case deviceNotFound(String)
        case notRenamable(String, reason: String)
        case aggregateCreationFailed(OSStatus)
        case aggregateRenameFailed(OSStatus)
        case aggregateDeletionFailed(OSStatus)

        public var errorDescription: String? {
            switch self {
            case let .deviceNotFound(deviceID):
                return "no microphone or camera found with ID \(deviceID) — run `moniker devices` to list IDs"
            case let .notRenamable(deviceID, reason):
                return "device \(deviceID) cannot be renamed: \(reason)"
            case let .aggregateCreationFailed(status):
                return "Core Audio refused to create the rename aggregate (OSStatus \(status))."
            case let .aggregateRenameFailed(status):
                return "Core Audio refused to rename the aggregate (OSStatus \(status))."
            case let .aggregateDeletionFailed(status):
                return "Core Audio refused to remove the aggregate (OSStatus \(status))."
            }
        }
    }

    public struct RenameResult: Equatable, Sendable {
        public let message: String
        public init(message: String) {
            self.message = message
        }
    }

    /// Renames `deviceID` (a Core Audio DeviceUID) to `name`. Creates the
    /// Moniker aggregate on first use and renames it afterwards.
    public static func rename(deviceID: String, to name: String) throws -> RenameResult {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw RenameError.notRenamable(deviceID, reason: "the new name is empty")
        }

        let devices = (try? AVDeviceEnumerator.enumerate()) ?? []
        guard let device = devices.first(where: { $0.id == deviceID }) else {
            throw RenameError.deviceNotFound(deviceID)
        }
        guard device.isRenamable else {
            throw RenameError.notRenamable(deviceID, reason: "this entry is a leftover rename wrapper whose device is unplugged; restore it instead")
        }

        let aggregateUID = AVDeviceRenaming.aggregateUID(forDeviceUID: deviceID)
        if let aggregateID = existingAggregateID(uid: aggregateUID) {
            try setName(trimmed, on: aggregateID)
            return RenameResult(message: "Renamed the aggregate \"\(device.customName ?? device.name)\" to \"\(trimmed)\". Apps pick up the new name immediately.")
        }

        var newDeviceID = AudioObjectID(0)
        let status = createAggregate(
            name: trimmed,
            uid: aggregateUID,
            subDeviceUID: deviceID,
            newDeviceID: &newDeviceID
        )
        guard status == noErr else {
            throw RenameError.aggregateCreationFailed(status)
        }

        return RenameResult(
            message: """
            Created "\(trimmed)" — a system-wide microphone named by Moniker that carries \
            the audio of "\(device.name)". Pick "\(trimmed)" in your apps' microphone \
            picker. macOS still lists the original "\(device.name)" entry; that cannot be \
            removed, but you can hide the whole thing with `moniker restore-device \(deviceID)`.
            """
        )
    }

    /// Removes the Moniker aggregate for `deviceID`, returning the device to its
    /// factory presentation.
    public static func restoreOriginalName(deviceID: String) throws -> RenameResult {
        let aggregateUID = AVDeviceRenaming.aggregateUID(forDeviceUID: deviceID)
        guard let aggregateID = existingAggregateID(uid: aggregateUID) else {
            // Also accept being handed the aggregate's wrapped UID via devices().
            return RenameResult(message: "No Moniker rename is active for this device.")
        }

        let status = AudioHardwareDestroyAggregateDevice(aggregateID)
        guard status == noErr else {
            throw RenameError.aggregateDeletionFailed(status)
        }
        return RenameResult(message: "Removed the Moniker microphone rename. Apps see the factory device name again.")
    }

    // MARK: - Core Audio plumbing

    private static func existingAggregateID(uid: String) -> AudioObjectID? {
        AVDeviceEnumerator.audioDevices().first { $0.uid == uid }?.id
    }

    private static func createAggregate(
        name: String,
        uid: String,
        subDeviceUID: String,
        newDeviceID: inout AudioObjectID
    ) -> OSStatus {
        let description: [String: Any] = [
            kAudioAggregateDeviceNameKey: name,
            kAudioAggregateDeviceUIDKey: uid,
            kAudioAggregateDeviceSubDeviceListKey: [
                [kAudioSubDeviceUIDKey: subDeviceUID]
            ],
            // Public (not private) aggregates persist across reboots and are
            // visible to every application, which is the entire point.
            kAudioAggregateDeviceIsPrivateKey: false,
        ]

        return AudioHardwareCreateAggregateDevice(
            description as CFDictionary,
            &newDeviceID
        )
    }

    private static func setName(_ name: String, on deviceID: AudioObjectID) throws {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var value = name as CFString
        let status = withUnsafeMutablePointer(to: &value) { pointer in
            AudioObjectSetPropertyData(
                deviceID,
                &address,
                0,
                nil,
                UInt32(MemoryLayout<CFString>.size),
                pointer
            )
        }
        guard status == noErr else {
            throw RenameError.aggregateRenameFailed(status)
        }
    }
}
