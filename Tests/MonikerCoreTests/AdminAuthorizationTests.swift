import XCTest
@testable import MonikerCore

final class AdminAuthorizationTests: XCTestCase {
    override func tearDown() {
        AdminAuthorization.forget()
        super.tearDown()
    }

    func testSaveLoadForgetRoundTrip() throws {
        // The secret is generated, never a literal credential value.
        let secret = UUID().uuidString

        try AdminAuthorization.save(password: secret)
        XCTAssertTrue(AdminAuthorization.isStored)
        XCTAssertEqual(AdminAuthorization.storedPassword(), secret)

        // Saving again replaces rather than duplicating.
        let replacement = UUID().uuidString
        try AdminAuthorization.save(password: replacement)
        XCTAssertEqual(AdminAuthorization.storedPassword(), replacement)

        XCTAssertTrue(AdminAuthorization.forget())
        XCTAssertFalse(AdminAuthorization.isStored)
        XCTAssertNil(AdminAuthorization.storedPassword())
        XCTAssertFalse(AdminAuthorization.forget())
    }

    func testAppleScriptSourceUsesPasswordClauseOnlyWhenProvided() throws {
        let secret = UUID().uuidString

        let withPassword = try AdminDisplayOverrideInstaller.appleScriptSource(
            for: "/bin/echo hi",
            password: secret
        )
        let withPasswordText = try readAll(withPassword)
        XCTAssertTrue(withPasswordText.contains("password \"\(secret)\""))
        XCTAssertTrue(withPasswordText.contains("with administrator privileges"))
        XCTAssertTrue(withPasswordText.hasSuffix("\n"))

        let prompted = try AdminDisplayOverrideInstaller.appleScriptSource(
            for: "/bin/echo hi",
            password: nil
        )
        let promptedText = try readAll(prompted)
        XCTAssertFalse(promptedText.contains("password "))
        XCTAssertTrue(promptedText.contains("with administrator privileges"))
    }

    func testAppleScriptSourceEscapesQuotesInPassword() throws {
        let tricky = "p\"a\\s' s\nword"
        let handle = try AdminDisplayOverrideInstaller.appleScriptSource(for: "/bin/true", password: tricky)
        let source = try readAll(handle)

        // The compiled AppleScript must escape double quotes and backslashes so
        // the password is transmitted verbatim.
        XCTAssertTrue(source.contains("password \"p\\\"a\\\\s' s\\nword\""))
    }

    func testAuthenticationFailureDetection() {
        let wrongPassword = AdminDisplayOverrideInstaller.InstallerError.osascriptFailed(
            "0:94: execution error: The administrator user name or password was incorrect. (-60005)"
        )
        XCTAssertTrue(AdminDisplayOverrideInstaller.isAuthenticationFailure(wrongPassword))

        let otherFailure = AdminDisplayOverrideInstaller.InstallerError.osascriptFailed(
            "sh: /bin/nope: No such file or directory"
        )
        XCTAssertFalse(AdminDisplayOverrideInstaller.isAuthenticationFailure(otherFailure))
    }

    private func readAll(_ handle: FileHandle) throws -> String {
        let data = handle.readDataToEndOfFile()
        return String(data: data, encoding: .utf8) ?? ""
    }
}
