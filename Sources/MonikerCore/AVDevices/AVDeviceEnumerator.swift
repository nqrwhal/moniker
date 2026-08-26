import CoreAudio
import Foundation

/// Enumerates microphones via Core Audio, including the aggregate wrappers
/// Moniker creates for device renames. (Cameras are deliberately not listed:
/// macOS provides no way to rename them, so Moniker stays out of that business.)
public enum AVDeviceEnumerator {
    public static func enumerate() throws -> [AVDeviceInfo] {
        microphones()
    }

    // MARK: - Microphones (Core Audio)

    static func microphones() -> [AVDeviceInfo] {
        let records = audioDevices()
        var devices: [AVDeviceInfo] = []

        for device in records {
            guard device.inputChannels > 0, !device.isAggregate else { continue }

            devices.append(
                AVDeviceInfo(
                    id: device.uid,
                    kind: .microphone,
                    name: device.name,
                    customName: nil,
                    owningDisplayLabel: owningDisplayLabel(forAudioUID: device.uid),
                    isRenamable: true
                )
            )
        }

        // Attach custom names from Moniker-managed aggregate wrappers, and
        // surface aggregates whose target device is gone as orphaned entries.
        for aggregate in records
        where aggregate.isAggregate && aggregate.uid.hasPrefix(AVDeviceRenaming.aggregateUIDPrefix) {
            let wrappedUID = wrappedDeviceUID(forAggregateID: aggregate.id, aggregateUID: aggregate.uid)
            if let index = devices.firstIndex(where: { $0.id == wrappedUID && $0.kind == .microphone }) {
                devices[index] = AVDeviceInfo(
                    id: devices[index].id,
                    kind: .microphone,
                    name: devices[index].name,
                    customName: aggregate.name,
                    owningDisplayLabel: devices[index].owningDisplayLabel,
                    isRenamable: true
                )
            } else {
                devices.append(
                    AVDeviceInfo(
                        id: wrappedUID,
                        kind: .microphone,
                        name: aggregate.name,
                        customName: aggregate.name,
                        owningDisplayLabel: nil,
                        isRenamable: false,
                        isOrphanedWrapper: true
                    )
                )
            }
        }

        return devices.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    struct AudioDeviceRecord {
        var id: AudioDeviceID
        var uid: String
        var name: String
        var inputChannels: Int
        var isAggregate: Bool
    }

    static func audioDevices() -> [AudioDeviceRecord] {
        let ids = systemObjectDeviceIDs() ?? []

        return ids.compactMap { id in
            guard
                let name = stringValue(device: id, selector: kAudioObjectPropertyName),
                let uid = stringValue(device: id, selector: kAudioDevicePropertyDeviceUID)
            else { return nil }

            return AudioDeviceRecord(
                id: id,
                uid: uid,
                name: name,
                inputChannels: streamChannels(device: id, scope: kAudioObjectPropertyScopeInput),
                isAggregate: uint32Value(device: id, selector: kAudioDevicePropertyTransportType) == kAudioDeviceTransportTypeAggregate
            )
        }
    }

    /// The device an existing Moniker aggregate wraps, via its live sub-device
    /// list. The UID-encoded fallback only fires for unplugged devices, where it
    /// is used to report the wrapper as orphaned.
    static func wrappedDeviceUID(forAggregateID aggregateID: AudioDeviceID, aggregateUID: String) -> String {
        if let sub = subDeviceUIDs(ofAggregate: aggregateID).first {
            return sub
        }
        return String(aggregateUID.dropFirst(AVDeviceRenaming.aggregateUIDPrefix.count))
    }

    static func subDeviceUIDs(ofAggregate deviceID: AudioDeviceID) -> [String] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioAggregateDevicePropertyActiveSubDeviceList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size) == noErr, size > 0 else {
            return []
        }

        let count = Int(size) / MemoryLayout<AudioObjectID>.size
        guard count > 0 else { return [] }
        var subIDs = [AudioObjectID](repeating: AudioObjectID(0), count: count)
        var mutableSize = size
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &mutableSize, &subIDs) == noErr else {
            return []
        }

        return subIDs.compactMap { stringValue(device: $0, selector: kAudioDevicePropertyDeviceUID) }
    }

    // MARK: - Ownership heuristics

    /// USB audio devices inside displays publish UIDs like
    /// "AppleUSBAudioEngine:Apple Inc.:Studio Display:<serial>:8,9" where the
    /// third component is the display's USB product string.
    static func owningDisplayLabel(forAudioUID uid: String) -> String? {
        guard uid.hasPrefix("AppleUSBAudioEngine") else { return nil }
        let components = uid.components(separatedBy: ":")
        guard components.count >= 3 else { return nil }
        let product = components[2].trimmingCharacters(in: .whitespaces)
        return product.isEmpty ? nil : product
    }

    // MARK: - Core Audio property helpers

    private static func systemObjectDeviceIDs() -> [AudioObjectID]? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr else {
            return nil
        }
        let count = Int(size) / MemoryLayout<AudioObjectID>.size
        guard count > 0 else { return [] }

        var ids = [AudioObjectID](repeating: AudioObjectID(0), count: count)
        var mutableSize = size
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &mutableSize, &ids) == noErr else {
            return nil
        }
        return Array(ids.prefix(count))
    }

    private static func stringValue(
        device: AudioObjectID,
        selector: AudioObjectPropertySelector
    ) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var value = "" as CFString
        var size = UInt32(MemoryLayout<CFString>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr else {
            return nil
        }
        return value as String
    }

    private static func uint32Value(
        device: AudioObjectID,
        selector: AudioObjectPropertySelector
    ) -> UInt32? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr else {
            return nil
        }
        return value
    }

    private static func streamChannels(device: AudioObjectID, scope: AudioObjectPropertyScope) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        var size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr, size > 0 else {
            return 0
        }

        let buffer = malloc(Int(size))
        defer { free(buffer) }
        guard let buffer else { return 0 }
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, buffer) == noErr else {
            return 0
        }

        let list = buffer.assumingMemoryBound(to: AudioBufferList.self)
        // mBuffers is a single AudioBuffer header; additional buffers follow it
        // inline in the variable-length allocation.
        return Int(list.pointee.mBuffers.mNumberChannels)
    }
}
