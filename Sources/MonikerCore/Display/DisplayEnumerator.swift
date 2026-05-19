import CoreGraphics
import Foundation
import IOKit

public enum DisplayEnumerator {
    public static func enumerate() throws -> [DisplayInfo] {
        let displayIDs = onlineDisplayIDs() ?? activeDisplayIDs()
        if !displayIDs.isEmpty {
            return displayIDs.map { makeDisplayInfo(for: $0) }
        }
        return try systemProfilerDisplayInfos()
    }

    private static func onlineDisplayIDs() -> [CGDirectDisplayID]? {
        var displayIDs = Array(repeating: CGDirectDisplayID(0), count: 32)
        var count: UInt32 = UInt32(displayIDs.count)
        let error = displayIDs.withUnsafeMutableBufferPointer { buffer -> CGError in
            CGGetOnlineDisplayList(count, buffer.baseAddress, &count)
        }

        guard error == .success, count > 0 else {
            return nil
        }

        return Array(displayIDs.prefix(Int(count)))
    }

    private static func activeDisplayIDs() -> [CGDirectDisplayID] {
        var displayIDs = Array(repeating: CGDirectDisplayID(0), count: 32)
        var count: UInt32 = UInt32(displayIDs.count)
        let error = displayIDs.withUnsafeMutableBufferPointer { buffer -> CGError in
            CGGetActiveDisplayList(count, buffer.baseAddress, &count)
        }

        guard error == .success, count > 0 else {
            return []
        }

        return Array(displayIDs.prefix(Int(count)))
    }

    static func makeDisplayInfo(for displayID: CGDirectDisplayID) -> DisplayInfo {
        let vendorID = CGDisplayVendorNumber(displayID)
        let productID = CGDisplayModelNumber(displayID)
        let serial = CGDisplaySerialNumber(displayID)
        let width = CGDisplayPixelsWide(displayID)
        let height = CGDisplayPixelsHigh(displayID)
        let mode = CGDisplayCopyDisplayMode(displayID)

        let installedOverrideName = DisplayOverride.installedProductName(vendorID: vendorID, productID: productID)
        let vendorName = installedOverrideName == nil ? vendorName(from: vendorID) : nil
        let modelName = installedOverrideName ?? modelName(from: productID)
        
        let currentName = installedOverrideName ?? DisplayInfo.stableDisplayLabel(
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
            vendorID: vendorID,
            productID: productID,
            serialNumber: serial == 0 ? nil : String(serial),
            resolution: "\(width) x \(height)",
            refreshRateHz: mode.map { Double($0.refreshRate) },
            connectionType: connectionType(for: displayID),
            edid: nil
        )
    }

    static func vendorName(from vendorID: UInt32) -> String? {
        guard vendorID != 0, vendorID != 0xFFFFFFFF else { return nil }
        
        // Try to decode PNP ID (3 characters)
        // vendorID for Apple is 1552 which is 0x610
        // 0x610: 0000 0110 0001 0000
        // EDID PNP ID is 3 chars, 5 bits each.
        // Bit 15 is 0. Bits 14-10, 9-5, 4-0.
        // For 0x610:
        // 14-10: 00001 (1) -> 'A' (1 + 64 = 65)
        // 9-5:   10000 (16) -> 'P' (16 + 64 = 80)
        // 4-0:   10000 (16) -> 'P' (16 + 64 = 80)
        // Result: "APP"
        
        // Wait, let's just use the bits directly as they come from CGDisplayVendorNumber
        let v = vendorID
        let c1 = UnicodeScalar(((v >> 10) & 0x1F) + 64)
        let c2 = UnicodeScalar(((v >> 5) & 0x1F) + 64)
        let c3 = UnicodeScalar((v & 0x1F) + 64)
        
        if let c1 = c1, let c2 = c2, let c3 = c3 {
            let code = String([Character(c1), Character(c2), Character(c3)])
            return code
        }
        
        return "Vendor \(vendorID)"
    }

    static func modelName(from productID: UInt32) -> String? {
        guard productID != 0 else { return nil }
        return "Model \(productID)"
    }

    static func connectionType(for displayID: CGDirectDisplayID) -> String? {
        CGDisplayIsBuiltin(displayID) != 0 ? "Built-In" : "External"
    }

    private static func systemProfilerDisplayInfos() throws -> [DisplayInfo] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPDisplaysDataType", "-json"]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            return []
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let displays = json["SPDisplaysDataType"] as? [[String: Any]]
        else {
            return []
        }

        return displays.enumerated().map { index, display in
            let name = (display["_name"] as? String) ?? "Display \(index + 1)"
            let vendor = display["spdisplays_vendor"] as? String
            let model = display["spdisplays_model"] as? String
            let resolution = display["spdisplays_resolution"] as? String
            let connection = display["spdisplays_connection"] as? String

            return DisplayInfo(
                id: String(index + 1),
                currentName: name,
                targetName: name,
                vendorName: vendor,
                modelName: model,
                vendorID: nil,
                productID: nil,
                serialNumber: display["spdisplays_serial_number"] as? String,
                resolution: resolution,
                refreshRateHz: nil,
                connectionType: connection,
                edid: nil
            )
        }
    }
}
