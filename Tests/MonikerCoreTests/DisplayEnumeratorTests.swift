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
}
