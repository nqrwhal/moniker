import Foundation

public struct DisplayInfo: Identifiable, Equatable, Codable, Sendable {
    public let id: String
    public var currentName: String
    public var targetName: String
    public var vendorName: String?
    public var modelName: String?
    public var vendorID: UInt32?
    public var productID: UInt32?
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
        vendorID: UInt32? = nil,
        productID: UInt32? = nil,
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
        self.vendorID = vendorID
        self.productID = productID
        self.serialNumber = serialNumber
        self.resolution = resolution
        self.refreshRateHz = refreshRateHz
        self.connectionType = connectionType
        self.edid = edid
    }

    public static func stableDisplayLabel(
        vendorName: String?,
        modelName: String?,
        currentName: String
    ) -> String {
        let vendor = normalizedComponent(vendorName)
        let model = normalizedComponent(modelName)

        if let vendor, let model {
            return "\(vendor) \(model)"
        } else if let model {
            return model
        } else if let vendor {
            return "\(vendor) Display"
        } else {
            return normalizedComponent(currentName) ?? "Display"
        }
    }

    public var displayLabel: String {
        // When the model name is the same string as the current name (the common
        // case since both come from the system screen name), composing
        // "Vendor Model" would just duplicate it.
        if
            let current = Self.normalizedComponent(currentName),
            let model = Self.normalizedComponent(modelName),
            current == model {
            return current
        }
        return Self.stableDisplayLabel(
            vendorName: vendorName,
            modelName: modelName,
            currentName: currentName
        )
    }

    public var hasPendingRename: Bool {
        Self.normalizedComponent(currentName) != Self.normalizedComponent(targetName)
    }

    public static func normalizedComponent(_ value: String?) -> String? {
        guard let value else { return nil }
        
        // Resolve common vendor codes
        if value.count == 3, let resolved = vendorMap[value.uppercased()] {
            return resolved
        }

        let collapsed = value
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return collapsed.isEmpty ? nil : collapsed
    }

    private static let vendorMap: [String: String] = [
        "APP": "Apple",
        "SAM": "Samsung",
        "DEL": "Dell",
        "LGD": "LG Display",
        "GSM": "LG",
        "BNQ": "BenQ",
        "ACR": "Acer",
        "ASU": "ASUS",
        "HWP": "HP",
        "HPN": "HP",
        "LEN": "Lenovo",
        "MSI": "MSI",
        "NEC": "NEC",
        "PHL": "Philips",
        "SNY": "Sony",
        "VIE": "ViewSonic",
        "VSC": "ViewSonic",
    ]
}
