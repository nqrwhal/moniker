import XCTest
@testable import MonikerCore

final class AVDeviceTests: XCTestCase {
    func testAggregateUIDIsDeterministicAndPrefixed() {
        let uid = AVDeviceRenaming.aggregateUID(
            forDeviceUID: "AppleUSBAudioEngine:Apple Inc.:Studio Display:00008030-001E411E3C3A802E:8,9"
        )

        XCTAssertTrue(uid.hasPrefix(AVDeviceRenaming.aggregateUIDPrefix))
        XCTAssertEqual(
            uid,
            "com.moniker.aggregate.AppleUSBAudioEngine-Apple Inc.-Studio Display-00008030-001E411E3C3A802E-8,9"
        )
        XCTAssertEqual(uid, AVDeviceRenaming.aggregateUID(forDeviceUID: "AppleUSBAudioEngine:Apple Inc.:Studio Display:00008030-001E411E3C3A802E:8,9"))
    }

    func testOwningDisplayLabelParsesDisplayProductFromAudioUID() {
        XCTAssertEqual(
            AVDeviceEnumerator.owningDisplayLabel(
                forAudioUID: "AppleUSBAudioEngine:Apple Inc.:Studio Display:00008030-001E411E3C3A802E:8,9"
            ),
            "Studio Display"
        )
        XCTAssertNil(AVDeviceEnumerator.owningDisplayLabel(forAudioUID: "BuiltInMicrophoneDevice"))
        XCTAssertNil(
            AVDeviceEnumerator.owningDisplayLabel(forAudioUID: "AppleUSBAudioEngine:Apple Inc.:")
        )
    }

    func testEnumerateListsMicrophonesOnly() throws {
        // On the test host there is at least one input device (the built-in mic).
        // Cameras are deliberately not enumerated.
        let devices = try AVDeviceEnumerator.enumerate()

        XCTAssertTrue(devices.contains { $0.kind == .microphone && $0.isRenamable })
        for device in devices {
            XCTAssertEqual(device.kind, .microphone)
            XCTAssertFalse(device.id.isEmpty)
            XCTAssertFalse(device.name.isEmpty)
        }
    }

    func testRenameRejectsUnknownDevice() {
        XCTAssertThrowsError(try AVDeviceRenamer.rename(deviceID: "no-such-device", to: "Test")) { error in
            guard case AVDeviceRenamer.RenameError.deviceNotFound = error else {
                return XCTFail("expected deviceNotFound, got \(error)")
            }
        }
    }

    func testRenameRejectsBlankName() {
        XCTAssertThrowsError(try AVDeviceRenamer.rename(deviceID: "anything", to: "   "))
    }

    func testRestoreOfUnknownDeviceReportsNothingActive() throws {
        let result = try AVDeviceRenamer.restoreOriginalName(deviceID: "no-such-device")
        XCTAssertTrue(result.message.contains("No Moniker rename"))
    }
}
