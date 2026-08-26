import Foundation

public struct AVDeviceInfo: Identifiable, Equatable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case microphone
    }

    /// Stable device identifier: the Core Audio DeviceUID.
    public let id: String
    public let kind: Kind
    /// The name macOS currently reports for the device.
    public let name: String
    /// The custom name Moniker manages for this device, when one is active.
    public let customName: String?
    /// The display this device belongs to, when it can be determined (e.g. the
    /// Studio Display's built-in mic and camera).
    public let owningDisplayLabel: String?
    /// Whether Moniker can rename this device on this version of macOS.
    public let isRenamable: Bool
    /// True for aggregate wrappers Moniker created that no longer wrap a live
    /// device (their target was unplugged).
    public let isOrphanedWrapper: Bool

    public init(
        id: String,
        kind: Kind,
        name: String,
        customName: String? = nil,
        owningDisplayLabel: String? = nil,
        isRenamable: Bool,
        isOrphanedWrapper: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.customName = customName
        self.owningDisplayLabel = owningDisplayLabel
        self.isRenamable = isRenamable
        self.isOrphanedWrapper = isOrphanedWrapper
    }
}

/// Namespace for the shared constants of the aggregate-wrapper rename strategy.
public enum AVDeviceRenaming {
    /// Public aggregate devices created by Moniker use this UID prefix so they
    /// can be found again across launches.
    public static let aggregateUIDPrefix = "com.moniker.aggregate."

    /// Deterministic aggregate UID for a target device, so renaming twice
    /// updates the same aggregate instead of creating duplicates.
    public static func aggregateUID(forDeviceUID deviceUID: String) -> String {
        aggregateUIDPrefix + deviceUID
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "/", with: "-")
    }
}
