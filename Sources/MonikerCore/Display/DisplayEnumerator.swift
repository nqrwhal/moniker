import AppKit
import CoreGraphics
import Foundation
import IOKit

public enum DisplayEnumerator {
    public static func enumerate() throws -> [DisplayInfo] {
        let displayIDs = onlineDisplayIDs() ?? activeDisplayIDs()
        if !displayIDs.isEmpty {
            let screenNames = localizedScreenNames()
            let edidByDisplay = edidByDisplayIdentity()

            return displayIDs.map { displayID in
                makeDisplayInfo(
                    for: displayID,
                    screenName: screenNames[displayID],
                    edidRecord: edidRecord(for: displayID, in: edidByDisplay)
                )
            }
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

    /// Maps CGDirectDisplayID to the name macOS itself displays for the screen.
    /// `NSScreen.localizedName` reflects installed display overrides, which makes
    /// it the authoritative "current name" for the rename flow.
    private static func localizedScreenNames() -> [CGDirectDisplayID: String] {
        var names: [CGDirectDisplayID: String] = [:]
        for screen in NSScreen.screens {
            guard
                let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? Int,
                !screen.localizedName.isEmpty
            else { continue }
            names[CGDirectDisplayID(number)] = screen.localizedName
        }
        return names
    }

    /// Reads raw EDID from IOKit for displays that publish it (external panels on
    /// both Intel and Apple Silicon). The built-in panel on Apple Silicon does not
    /// expose an IODisplayConnect service, so EDID stays nil there.
    private static func edidByDisplayIdentity() -> [String: (edid: Data, productName: String?)] {
        var records: [String: (edid: Data, productName: String?)] = [:]
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IODisplayConnect"), &iterator) == kIOReturnSuccess else {
            return records
        }
        defer {
            while IOIteratorNext(iterator) != 0 {}
            IOObjectRelease(iterator)
        }

        var service: io_object_t
        repeat {
            service = IOIteratorNext(iterator)
            guard service != 0 else { continue }

            var properties: Unmanaged<CFMutableDictionary>?
            guard
                IORegistryEntryCreateCFProperties(
                    service,
                    &properties,
                    kCFAllocatorDefault,
                    IOOptionBits(kIORegistryIterateParents)
                ) == kIOReturnSuccess,
                let dict = properties?.takeRetainedValue() as? [String: Any]
            else {
                IOObjectRelease(service)
                continue
            }
            IOObjectRelease(service)

            guard
                let edidData = dict["IODisplayEDID"] as? Data,
                let vendorID = dict["DisplayVendorID"] as? UInt32,
                let productID = dict["DisplayProductID"] as? UInt32
            else { continue }

            let serial = (dict["DisplaySerialNumber"] as? UInt32) ?? 0
            let productName = (try? EDIDParser.parse(edidData))?.productName
            let record = (edidData, productName)

            // Many panels report serial 0, so records are indexed under both the
            // exact-serial key and the vendor/product-only key; exact serial wins
            // on lookup because it is stored last.
            records[identityKey(vendorID: vendorID, productID: productID, serial: 0)] = record
            if serial != 0 {
                records[identityKey(vendorID: vendorID, productID: productID, serial: serial)] = record
            }
        } while service != 0

        return records
    }

    private static func edidRecord(
        for displayID: CGDirectDisplayID,
        in records: [String: (edid: Data, productName: String?)]
    ) -> (edid: Data, productName: String?)? {
        let vendorID = CGDisplayVendorNumber(displayID)
        let productID = CGDisplayModelNumber(displayID)
        let serial = CGDisplaySerialNumber(displayID)
        if serial != 0, let exact = records[identityKey(vendorID: vendorID, productID: productID, serial: serial)] {
            return exact
        }
        return records[identityKey(vendorID: vendorID, productID: productID, serial: 0)]
    }

    private static func identityKey(vendorID: UInt32, productID: UInt32, serial: UInt32) -> String {
        "\(vendorID)-\(productID)-\(serial)"
    }

    static func makeDisplayInfo(
        for displayID: CGDirectDisplayID,
        screenName: String?,
        edidRecord: (edid: Data, productName: String?)?
    ) -> DisplayInfo {
        let vendorID = CGDisplayVendorNumber(displayID)
        let productID = CGDisplayModelNumber(displayID)
        let serial = CGDisplaySerialNumber(displayID)
        let width = CGDisplayPixelsWide(displayID)
        let height = CGDisplayPixelsHigh(displayID)
        let mode = CGDisplayCopyDisplayMode(displayID)
        let isBuiltIn = CGDisplayIsBuiltin(displayID) != 0

        let installedOverrideName = DisplayOverride.installedProductName(vendorID: vendorID, productID: productID)
        let vendorName = DisplayInfo.normalizedComponent(vendorCode(from: vendorID))
        let edidData = edidRecord?.edid
        let edidProductName = edidRecord?.productName
        let modelName = installedOverrideName
            ?? screenName
            ?? edidProductName
            ?? modelName(from: productID)

        let currentName = installedOverrideName
            ?? screenName
            ?? DisplayInfo.stableDisplayLabel(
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
            connectionType: connectionType(for: displayID, isBuiltIn: isBuiltIn),
            edid: edidData
        )
    }

    static func vendorCode(from vendorID: UInt32) -> String? {
        guard vendorID != 0, vendorID != 0xFFFFFFFF else { return nil }

        // CGDisplayVendorNumber returns the EDID IEEE vendor ID: three 5-bit
        // letters offset by 'A'-1, packed high to low.
        guard
            let c1 = UnicodeScalar(((vendorID >> 10) & 0x1F) + 64),
            let c2 = UnicodeScalar(((vendorID >> 5) & 0x1F) + 64),
            let c3 = UnicodeScalar((vendorID & 0x1F) + 64)
        else { return nil }

        let code = String([Character(c1), Character(c2), Character(c3)])
        return code
    }

    static func modelName(from productID: UInt32) -> String? {
        guard productID != 0 else { return nil }
        return "Model \(productID)"
    }

    static func connectionType(for displayID: CGDirectDisplayID, isBuiltIn: Bool) -> String? {
        isBuiltIn ? "Built-In" : "External"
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
