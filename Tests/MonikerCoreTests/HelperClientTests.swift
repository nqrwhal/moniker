import XCTest
@testable import MonikerCore

final class HelperClientTests: XCTestCase {
    func testInstallRequestSerializesDisplayPatch() throws {
        let request = HelperRequest.install(
            displayID: "1234",
            patchedEDID: Data([0x01, 0x02]),
            backupPath: "/tmp/Moniker/backup.edid"
        )

        let data = try JSONEncoder().encode(request)
        let decoded = try JSONDecoder().decode(HelperRequest.self, from: data)

        XCTAssertEqual(decoded, request)
        XCTAssertEqual(try HelperClient.requestData(for: request), data)
    }

    func testRestoreRequestCarriesBackupPathOnly() {
        let request = HelperRequest.restore(displayID: "abcd", backupPath: "/tmp/backup.edid")

        XCTAssertEqual(request.action, .restore)
        XCTAssertNil(request.patchedEDID)
        XCTAssertEqual(request.backupPath, "/tmp/backup.edid")
    }
}
