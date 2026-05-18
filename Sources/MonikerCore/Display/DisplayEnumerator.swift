import CoreGraphics
import Foundation

public enum DisplayEnumerator {
    public static func enumerate() throws -> [DisplayInfo] {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success else {
            return []
        }

        var displayIDs = Array(repeating: CGDirectDisplayID(0), count: Int(count))
        let result = displayIDs.withUnsafeMutableBufferPointer { buffer -> CGError in
            CGGetOnlineDisplayList(count, buffer.baseAddress, &count)
        }
        guard result == .success else {
            return []
        }

        return displayIDs.prefix(Int(count)).map { displayID in
            Self.makeDisplayInfo(for: displayID)
        }
    }

    static func makeDisplayInfo(for displayID: CGDirectDisplayID) -> DisplayInfo {
        let vendorID = CGDisplayVendorNumber(displayID)
        let productID = CGDisplayModelNumber(displayID)
        let serial = CGDisplaySerialNumber(displayID)
        let width = CGDisplayPixelsWide(displayID)
        let height = CGDisplayPixelsHigh(displayID)
        let mode = CGDisplayCopyDisplayMode(displayID)

        let vendorName = vendorName(from: vendorID)
        let modelName = modelName(from: productID)
        let currentName = DisplayInfo.stableDisplayLabel(
            vendorName: vendorName,
            modelName: modelName,
            currentName: "Display \(displayID)"
        )

        return DisplayInfo(
            id: String(displayID),
            currentName: currentName,
            targetName: currentName,
            vendorName: vendorName,
            modelName: modelName,
            serialNumber: serial == 0 ? nil : String(serial),
            resolution: "\(width) x \(height)",
            refreshRateHz: mode.map { Double($0.refreshRate) },
            connectionType: connectionType(for: displayID),
            edid: nil
        )
    }

    static func vendorName(from vendorID: UInt32) -> String? {
        guard vendorID != 0, vendorID != 0xFFFFFFFF else { return nil }
        return "Vendor \(vendorID)"
    }

    static func modelName(from productID: UInt32) -> String? {
        guard productID != 0 else { return nil }
        return "Model \(productID)"
    }

    static func connectionType(for displayID: CGDirectDisplayID) -> String? {
        CGDisplayIsBuiltin(displayID) != 0 ? "Built-In" : "External"
    }
}
