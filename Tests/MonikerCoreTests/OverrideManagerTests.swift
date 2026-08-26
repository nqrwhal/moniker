import XCTest
@testable import MonikerCore

final class OverrideManagerTests: XCTestCase {
    func testApplyRenameRejectsDisplayWithoutVendorIdentity() {
        let display = DisplayInfo(id: "1", currentName: "Fallback Display", targetName: "Fallback Display")

        XCTAssertThrowsError(
            try OverrideManager.applyRename(display: display, displays: [display], targetName: "New Name")
        ) { error in
            guard case OverrideManager.ManagerError.missingDisplayIdentity = error else {
                return XCTFail("expected missingDisplayIdentity, got \(error)")
            }
        }
    }

    func testApplyRenameRejectsDuplicatePanelIdentities() {
        let displayA = DisplayInfo(
            id: "1",
            currentName: "Panel",
            targetName: "Panel",
            vendorID: 0x610,
            productID: 0xA123
        )
        let displayB = DisplayInfo(
            id: "2",
            currentName: "Panel",
            targetName: "Panel",
            vendorID: 0x610,
            productID: 0xA123
        )

        XCTAssertThrowsError(
            try OverrideManager.applyRename(display: displayA, displays: [displayA, displayB], targetName: "New Name")
        ) { error in
            guard case let OverrideManager.ManagerError.duplicateDisplayIdentity(ids) = error else {
                return XCTFail("expected duplicateDisplayIdentity, got \(error)")
            }
            XCTAssertEqual(Set(ids), Set(["1", "2"]))
        }
    }

    func testRestoreRejectsDuplicatePanelIdentities() {
        let displayA = DisplayInfo(
            id: "1",
            currentName: "Panel",
            targetName: "Panel",
            vendorID: 0x610,
            productID: 0xA123
        )
        let displayB = DisplayInfo(
            id: "2",
            currentName: "Panel",
            targetName: "Panel",
            vendorID: 0x610,
            productID: 0xA123
        )

        XCTAssertThrowsError(
            try OverrideManager.restoreOriginalName(display: displayA, displays: [displayA, displayB])
        ) { error in
            guard case OverrideManager.ManagerError.duplicateDisplayIdentity = error else {
                return XCTFail("expected duplicateDisplayIdentity, got \(error)")
            }
        }
    }

    func testBackupPathLivesUnderMonikerApplicationSupport() throws {
        let displayOverride = try DisplayOverride(vendorID: 0x610, productID: 0x9F22, productName: "Studio")
        let path = OverrideManager.backupPath(for: displayOverride)

        XCTAssertEqual(
            path,
            OverrideManager.backupRoot
                .appendingPathComponent("DisplayVendorID-610-DisplayProductID-9f22.plist")
                .path
        )
    }

    func testHasInstalledOverrideRequiresVendorIdentity() {
        let display = DisplayInfo(id: "1", currentName: "Fallback", targetName: "Fallback")
        XCTAssertFalse(OverrideManager.hasInstalledOverride(for: display))
    }
}
