import Foundation

public struct HelperRequest: Codable, Equatable {
    public enum Action: String, Codable, Equatable {
        case install
        case remove
        case restore
    }

    public struct Payload: Codable, Equatable {
        public var patchedEDID: Data?
        public var backupPath: String?

        public init(patchedEDID: Data? = nil, backupPath: String? = nil) {
            self.patchedEDID = patchedEDID
            self.backupPath = backupPath
        }
    }

    public let action: Action
    public let displayID: String
    public let payload: Payload

    public init(action: Action, displayID: String, payload: Payload = Payload()) {
        self.action = action
        self.displayID = displayID
        self.payload = payload
    }

    public static func install(displayID: String, patchedEDID: Data, backupPath: String) -> HelperRequest {
        HelperRequest(
            action: .install,
            displayID: displayID,
            payload: Payload(patchedEDID: patchedEDID, backupPath: backupPath)
        )
    }

    public static func remove(displayID: String) -> HelperRequest {
        HelperRequest(action: .remove, displayID: displayID)
    }

    public static func restore(displayID: String, backupPath: String) -> HelperRequest {
        HelperRequest(
            action: .restore,
            displayID: displayID,
            payload: Payload(backupPath: backupPath)
        )
    }

    public var patchedEDID: Data? { payload.patchedEDID }
    public var backupPath: String? { payload.backupPath }
}
