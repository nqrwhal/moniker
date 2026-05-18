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
        let vendor = Self.normalizedComponent(vendorName)
        let model = Self.normalizedComponent(modelName)
        if let vendor, let model { return "\(vendor) \(model)" }
        if let vendor { return vendor }
        if let model { return model }
        return Self.normalizedComponent(currentName) ?? "Display"
    }

    public static func stableDisplayLabel(
        vendorName: String?,
        modelName: String?,
        currentName: String
    ) -> String {
        let vendor = normalizedComponent(vendorName)
        let model = normalizedComponent(modelName)
        if let vendor, let model { return "\(vendor) \(model)" }
        if let vendor { return vendor }
        if let model { return model }
        return normalizedComponent(currentName) ?? "Display"
    }

    static func normalizedComponent(_ value: String?) -> String? {
        guard let value else { return nil }
        let collapsed = value
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return collapsed.isEmpty ? nil : collapsed
    }
}
