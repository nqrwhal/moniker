import Foundation
import XCTest
@testable import MonikerCore

final class EDIDNamePatcherTests: XCTestCase {
    func testPatchReplacesProductNameDescriptor() throws {
        let edid = try loadFixture()
        let patched = try EDIDNamePatcher.patch(edid, displayName: "Moniker Studio")
        let parsed = try EDIDParser.parse(patched)

        XCTAssertEqual(parsed.productName, "Moniker Stud")
        XCTAssertTrue(EDIDValidator.validate(patched))
        XCTAssertEqual(patched.count, 128)
    }

    private func loadFixture(file: StaticString = #filePath) throws -> Data {
        let url = URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/sample-display.edid")
        return try Data(contentsOf: url)
    }
}
