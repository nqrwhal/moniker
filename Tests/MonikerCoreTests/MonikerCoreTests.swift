import XCTest
@testable import MonikerCore

final class MonikerCoreTests: XCTestCase {
    func testVersionConstantExists() {
        XCTAssertEqual(MonikerCore.version, "0.1.1")
    }
}
