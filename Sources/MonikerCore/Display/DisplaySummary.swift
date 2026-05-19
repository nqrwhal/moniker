import Foundation

public struct DisplaySummary: Equatable, Codable {
    public let headline: String
    public let details: [String]

    public init(info: DisplayInfo) {
        self.headline = info.displayLabel

        var details: [String] = []
        details.append("ID: \(info.id)")

        if let currentName = DisplayInfo.normalizedComponent(info.currentName) {
            details.append("Current: \(currentName)")
        }
        if let targetName = DisplayInfo.normalizedComponent(info.targetName) {
            details.append("Target: \(targetName)")
        }
        if let vendorName = DisplayInfo.normalizedComponent(info.vendorName) {
            details.append("Vendor: \(vendorName)")
        }
        if let modelName = DisplayInfo.normalizedComponent(info.modelName) {
            details.append("Model: \(modelName)")
        }
        if let serialNumber = DisplayInfo.normalizedComponent(info.serialNumber) {
            details.append("Serial: \(serialNumber)")
        }
        if let resolution = DisplayInfo.normalizedComponent(info.resolution) {
            details.append("Resolution: \(resolution)")
        }
        if let refreshRateHz = info.refreshRateHz {
            details.append(String(format: "Refresh: %.0f Hz", refreshRateHz))
        }
        if let connectionType = DisplayInfo.normalizedComponent(info.connectionType) {
            details.append("Connection: \(connectionType)")
        }

        self.details = details
    }

    public var detailText: String {
        details.joined(separator: " | ")
    }
}
