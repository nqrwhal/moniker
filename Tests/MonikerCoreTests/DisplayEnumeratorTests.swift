import XCTest
@testable import MonikerCore

final class DisplayEnumeratorTests: XCTestCase {
    func testMetadataNormalizationProducesStableFields() {
        let info = DisplayInfo(
            id: "1234",
            currentName: "  Studio   Display  ",
            targetName: "  Studio   Display  ",
            vendorName: " Vendor ",
            modelName: " Model  ",
            serialNumber: " ABC123 ",
            resolution: " 2560   x 1440 ",
            refreshRateHz: 60,
            connectionType: " USB-C ",
            edid: nil
        )

        XCTAssertEqual(info.displayLabel, "Vendor Model")
        XCTAssertEqual(info.currentName, "  Studio   Display  ")
        XCTAssertEqual(info.vendorName, " Vendor ")
        XCTAssertEqual(info.modelName, " Model  ")
        XCTAssertEqual(info.serialNumber, " ABC123 ")
        XCTAssertEqual(info.resolution, " 2560   x 1440 ")
        XCTAssertEqual(info.connectionType, " USB-C ")
    }

    func testDisplayInfoFallsBackToCurrentNameWhenNoVendorOrModel() {
        let info = DisplayInfo(id: "1", currentName: "Studio Display", targetName: "Studio Display")
        XCTAssertEqual(info.displayLabel, "Studio Display")
    }

    func testDisplayInfoDetectsPendingRenameAfterTrimmingWhitespace() {
        var info = DisplayInfo(id: "1", currentName: "Main Studio Display", targetName: " Main Studio Display ")
        XCTAssertFalse(info.hasPendingRename)

        info.targetName = "Production Display"
        XCTAssertTrue(info.hasPendingRename)
    }

    func testDescriptorAdapterUsesSharedModel() {
        let info = DisplayInfo(
            id: "1234-5678-9012",
            currentName: "Display",
            targetName: "Display",
            vendorName: "Vendor",
            modelName: "Model",
            serialNumber: "ABC123",
            resolution: "1920 x 1080",
            refreshRateHz: 60,
            connectionType: "HDMI",
            edid: nil
        )

        let descriptor = DisplayDescriptor(info: info)
        XCTAssertEqual(descriptor.label, "Vendor Model")
        XCTAssertEqual(descriptor.currentName, "Display")
        XCTAssertEqual(descriptor.serialNumber, "ABC123")
    }

    func testDisplaySummaryFormatsConsistentDetails() {
        let info = DisplayInfo(
            id: "42",
            currentName: "Studio Display",
            targetName: "My Studio",
            vendorName: "Apple",
            modelName: "Studio Display",
            serialNumber: "XYZ",
            resolution: "5120 x 2880",
            refreshRateHz: 60,
            connectionType: "Thunderbolt",
            edid: nil
        )

        let summary = DisplaySummary(info: info)

        // The screen name already equals the model name, so the label must not
        // compose a redundant "Apple Studio Display" on top of it.
        XCTAssertEqual(summary.headline, "Studio Display")
        XCTAssertTrue(summary.detailText.contains("ID: 42"))
        XCTAssertTrue(summary.detailText.contains("Target: My Studio"))
        XCTAssertTrue(summary.detailText.contains("Connection: Thunderbolt"))
    }
}
