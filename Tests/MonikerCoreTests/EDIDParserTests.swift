import Foundation
import XCTest
@testable import MonikerCore

final class EDIDParserTests: XCTestCase {
    func testParserReadsOriginalProductName() throws {
        let edid = try loadFixture()
        let parsed = try EDIDParser.parse(edid)

        XCTAssertEqual(parsed.productName, "Sample Panel")
        XCTAssertEqual(parsed.vendorName, "ACM")
        XCTAssertEqual(parsed.productCode, 0x1234)
        XCTAssertEqual(parsed.serialNumber, 0x01020304)
    }

    private func loadFixture(file: StaticString = #filePath) throws -> Data {
        let url = URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/sample-display.edid")
        return try Data(contentsOf: url)
    }
}
