import XCTest
@testable import MonikerCore

final class HelperClientTests: XCTestCase {
    func testDisplayOverrideBuildsBetterDisplayCompatiblePlist() throws {
        let override = try DisplayOverride(
            vendorID: 1552,
            productID: 44614,
            productName: "Main Studio Display"
        )

        XCTAssertEqual(override.vendorDirectoryName, "DisplayVendorID-610")
        XCTAssertEqual(override.productFileName, "DisplayProductID-ae46")

        let plist = try override.propertyListData()
        let decoded = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any]
        )

        XCTAssertEqual(decoded["DisplayVendorID"] as? Int, 1552)
        XCTAssertEqual(decoded["DisplayProductID"] as? Int, 44614)
        XCTAssertEqual(decoded["DisplayProductName"] as? String, "Main Studio Display")
    }

    func testDisplayOverrideReadsInstalledProductName() throws {
        let temporaryRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: temporaryRoot) }

        let override = try DisplayOverride(
            vendorID: 1552,
            productID: 44614,
            productName: "Main Studio Display"
        )
        let directory = temporaryRoot.appendingPathComponent(override.vendorDirectoryName, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try override.propertyListData().write(
            to: directory.appendingPathComponent(override.productFileName, isDirectory: false)
        )

        XCTAssertEqual(
            DisplayOverride.installedProductName(vendorID: 1552, productID: 44614, root: temporaryRoot),
            "Main Studio Display"
        )
    }

    func testAdminOverrideInstallScriptWritesBetterDisplayCompatibleOverride() throws {
        let displayOverride = try DisplayOverride(
            vendorID: 1552,
            productID: 44614,
            productName: "Main Studio Display"
        )
        let script = AdminDisplayOverrideInstaller.installScript(
            sourcePath: "/tmp/Moniker's override.plist",
            displayOverride: displayOverride,
            backupPath: "/Users/example/Library/Application Support/Moniker/Backups/backup.plist"
        )

        XCTAssertTrue(script.contains("/usr/bin/install -d -m 0755 '/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-610'"))
        XCTAssertTrue(script.contains("/bin/cp '/tmp/Moniker'\\''s override.plist' '/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-610/DisplayProductID-ae46'"))
        XCTAssertTrue(script.contains("/bin/chmod 0644 '/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-610/DisplayProductID-ae46'"))
        XCTAssertTrue(script.contains("/usr/sbin/chown root:wheel '/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-610/DisplayProductID-ae46'"))
    }

    func testDisplayOverrideRejectsBlankName() {
        XCTAssertThrowsError(
            try DisplayOverride(vendorID: 1552, productID: 44614, productName: "   ")
        )
    }

    func testDuplicateOverrideRiskDetectsMatchingVendorAndProductIDs() {
        let displays = [
            DisplayInfo(
                id: "left",
                currentName: "Studio Display",
                targetName: "Left",
                vendorID: 1552,
                productID: 44614
            ),
            DisplayInfo(
                id: "right",
                currentName: "Studio Display",
                targetName: "Right",
                vendorID: 1552,
                productID: 44614
            ),
            DisplayInfo(
                id: "portrait",
                currentName: "Studio Display",
                targetName: "Portrait",
                vendorID: 1552,
                productID: 44602
            ),
        ]

        XCTAssertEqual(DisplayOverride.affectedDisplayIDs(for: displays[0], in: displays), ["left", "right"])
        XCTAssertEqual(DisplayOverride.affectedDisplayIDs(for: displays[2], in: displays), ["portrait"])
    }

    func testInstallRequestSerializesDisplayOverride() throws {
        let displayOverride = try DisplayOverride(
            vendorID: 1552,
            productID: 44614,
            productName: "Main Studio Display"
        )
        let request = HelperRequest.installOverride(
            displayID: "1234",
            displayOverride: displayOverride,
            backupPath: "/tmp/Moniker/DisplayProductID-ae46"
        )

        let helperData = try HelperClient.requestData(for: request)
        let decoded = try JSONDecoder().decode(HelperRequest.self, from: helperData)

        XCTAssertEqual(decoded, request)
        XCTAssertEqual(decoded.displayOverride, displayOverride)
    }

    func testDisplayReconnectorParsesDisplayIDsForRefresh() {
        let displays = [
            DisplayInfo(id: "120", currentName: "Studio Display", targetName: "Main Studio Display"),
            DisplayInfo(id: "not-a-number", currentName: "Other", targetName: "Other"),
            DisplayInfo(id: "121", currentName: "Studio Display", targetName: "Secondary Studio Display"),
        ]

        XCTAssertEqual(DisplayReconnector.displayIDs(for: displays), [120, 121])
    }

    func testInstallRequestSerializesDisplayPatch() throws {
        let request = HelperRequest.install(
            displayID: "1234",
            patchedEDID: Data([0x01, 0x02]),
            backupPath: "/tmp/Moniker/backup.edid"
        )

        let helperData = try HelperClient.requestData(for: request)
        let decoded = try JSONDecoder().decode(HelperRequest.self, from: helperData)

        XCTAssertEqual(decoded, request)
    }

    func testRestoreRequestCarriesBackupPathOnly() {
        let request = HelperRequest.restore(displayID: "abcd", backupPath: "/tmp/backup.edid")

        XCTAssertEqual(request.action, .restore)
        XCTAssertNil(request.patchedEDID)
        XCTAssertEqual(request.backupPath, "/tmp/backup.edid")
    }
}
