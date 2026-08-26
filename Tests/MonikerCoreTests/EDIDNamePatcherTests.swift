import Foundation
import XCTest
@testable import MonikerCore

final class EDIDNamePatcherTests: XCTestCase {
    func testPatchReplacesProductNameDescriptor() throws {
        let edid = try loadFixture()
        let patched = try EDIDNamePatcher.patch(edid, displayName: "Moniker Audio")
        let parsed = try EDIDParser.parse(patched)

        XCTAssertEqual(parsed.productName, "Moniker Audio")
        XCTAssertTrue(EDIDValidator.validate(patched))
        XCTAssertEqual(patched.count, 128)
    }

    func testPatchUsesFullThirteenByteNameFieldWithoutTerminator() throws {
        let edid = try loadFixture()
        let name = String(repeating: "A", count: EDIDNamePatcher.maxNameBytes)
        let patched = try EDIDNamePatcher.patch(edid, displayName: name)

        XCTAssertEqual(try EDIDParser.parse(patched).productName, name)
        XCTAssertTrue(EDIDValidator.validate(patched))
    }

    func testPatchRejectsNamesLongerThanThirteenBytes() throws {
        let edid = try loadFixture()
        XCTAssertThrowsError(try EDIDNamePatcher.patch(edid, displayName: "This Name Is Way Too Long"))
    }

    private func loadFixture(file: StaticString = #filePath) throws -> Data {
        let url = URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/sample-display.edid")
        return try Data(contentsOf: url)
    }
}
