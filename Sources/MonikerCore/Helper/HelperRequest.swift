import Foundation

public struct HelperRequest: Codable, Equatable, Sendable {
    public enum Action: String, Codable, Equatable, Sendable {
        case install
        case remove
        case restore
    }

    public struct Payload: Codable, Equatable, Sendable {
        public var patchedEDID: Data?
        public var displayOverride: DisplayOverride?
        public var backupPath: String?

        public init(
            patchedEDID: Data? = nil,
            displayOverride: DisplayOverride? = nil,
            backupPath: String? = nil
        ) {
            self.patchedEDID = patchedEDID
            self.displayOverride = displayOverride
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

    public static func installOverride(
        displayID: String,
        displayOverride: DisplayOverride,
        backupPath: String
    ) -> HelperRequest {
        HelperRequest(
            action: .install,
            displayID: displayID,
            payload: Payload(displayOverride: displayOverride, backupPath: backupPath)
        )
    }

    public static func remove(displayID: String) -> HelperRequest {
        HelperRequest(action: .remove, displayID: displayID)
    }

    public static func removeOverride(displayID: String, displayOverride: DisplayOverride) -> HelperRequest {
        HelperRequest(
            action: .remove,
            displayID: displayID,
            payload: Payload(displayOverride: displayOverride)
        )
    }

    public static func restore(displayID: String, backupPath: String) -> HelperRequest {
        HelperRequest(
            action: .restore,
            displayID: displayID,
            payload: Payload(backupPath: backupPath)
        )
    }

    public static func restoreOverride(
        displayID: String,
        displayOverride: DisplayOverride,
        backupPath: String
    ) -> HelperRequest {
        HelperRequest(
            action: .restore,
            displayID: displayID,
            payload: Payload(displayOverride: displayOverride, backupPath: backupPath)
        )
    }

    public var patchedEDID: Data? { payload.patchedEDID }
    public var displayOverride: DisplayOverride? { payload.displayOverride }
    public var backupPath: String? { payload.backupPath }
}

public struct DisplayOverride: Codable, Equatable, Sendable {
    public enum OverrideError: Error, Equatable, Sendable {
        case blankProductName
        case missingDisplayIdentity
    }

    public let vendorID: UInt32
    public let productID: UInt32
    public let productName: String

    public init(vendorID: UInt32, productID: UInt32, productName: String) throws {
        let trimmedName = productName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { throw OverrideError.blankProductName }

        self.vendorID = vendorID
        self.productID = productID
        self.productName = trimmedName
    }

    public init(display: DisplayInfo, productName: String) throws {
        guard let vendorID = display.vendorID, let productID = display.productID else {
            throw OverrideError.missingDisplayIdentity
        }
        try self.init(vendorID: vendorID, productID: productID, productName: productName)
    }

    public var vendorDirectoryName: String {
        "DisplayVendorID-\(String(vendorID, radix: 16))"
    }

    public var productFileName: String {
        "DisplayProductID-\(String(productID, radix: 16))"
    }

    public var defaultBackupFileName: String {
        "\(vendorDirectoryName)-\(productFileName).plist"
    }

    public func propertyListData() throws -> Data {
        let payload: [String: Any] = [
            "DisplayVendorID": Int(vendorID),
            "DisplayProductID": Int(productID),
            "DisplayProductName": productName,
        ]

        return try PropertyListSerialization.data(
            fromPropertyList: payload,
            format: .xml,
            options: 0
        )
    }

    public static func installedProductName(
        vendorID: UInt32,
        productID: UInt32,
        root: URL = URL(fileURLWithPath: "/Library/Displays/Contents/Resources/Overrides")
    ) -> String? {
        let override = try? DisplayOverride(
            vendorID: vendorID,
            productID: productID,
            productName: "placeholder"
        )
        guard let override else { return nil }

        let url = root
            .appendingPathComponent(override.vendorDirectoryName, isDirectory: true)
            .appendingPathComponent(override.productFileName, isDirectory: false)
        guard
            let data = try? Data(contentsOf: url),
            let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
            let productName = plist["DisplayProductName"] as? String
        else {
            return nil
        }

        return DisplayInfo.normalizedComponent(productName)
    }

    public static func affectedDisplayIDs(for display: DisplayInfo, in displays: [DisplayInfo]) -> [String] {
        guard let vendorID = display.vendorID, let productID = display.productID else {
            return [display.id]
        }

        return displays
            .filter { $0.vendorID == vendorID && $0.productID == productID }
            .map(\.id)
    }
}
