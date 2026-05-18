import Foundation

public struct DisplayInfo: Identifiable, Equatable, Codable {
    public let id: String
    public var currentName: String
    public var targetName: String
    public var vendorName: String?
    public var modelName: String?
    public var serialNumber: String?
    public var resolution: String?
    public var refreshRateHz: Double?
    public var connectionType: String?
    public var edid: Data?

    public init(
        id: String,
        currentName: String,
        targetName: String,
        vendorName: String? = nil,
        modelName: String? = nil,
        serialNumber: String? = nil,
        resolution: String? = nil,
        refreshRateHz: Double? = nil,
        connectionType: String? = nil,
        edid: Data? = nil
    ) {
        self.id = id
        self.currentName = currentName
        self.targetName = targetName
        self.vendorName = vendorName
        self.modelName = modelName
        self.serialNumber = serialNumber
        self.resolution = resolution
        self.refreshRateHz = refreshRateHz
        self.connectionType = connectionType
        self.edid = edid
    }

    public var displayLabel: String {
        [vendorName, modelName].compactMap { $0 }.joined(separator: " ")
    }
}
