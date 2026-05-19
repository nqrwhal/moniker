import Foundation

public struct DisplayDescriptor: Equatable, Codable {
    public let id: String
    public let label: String
    public let currentName: String
    public let vendorName: String?
    public let modelName: String?
    public let vendorID: UInt32?
    public let productID: UInt32?
    public let serialNumber: String?
    public let resolution: String?
    public let refreshRateHz: Double?
    public let connectionType: String?

    public init(info: DisplayInfo) {
        self.id = info.id
        self.label = info.displayLabel.isEmpty ? info.currentName : info.displayLabel
        self.currentName = info.currentName
        self.vendorName = info.vendorName
        self.modelName = info.modelName
        self.vendorID = info.vendorID
        self.productID = info.productID
        self.serialNumber = info.serialNumber
        self.resolution = info.resolution
        self.refreshRateHz = info.refreshRateHz
        self.connectionType = info.connectionType
    }
}
