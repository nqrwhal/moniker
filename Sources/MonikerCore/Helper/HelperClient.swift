import CoreGraphics
import Darwin
import Foundation

@_silgen_name("CGSConfigureDisplayEnabled")
private func CGSConfigureDisplayEnabled(
    _ config: CGDisplayConfigRef?,
    _ display: CGDirectDisplayID,
    _ enabled: boolean_t
) -> CGError

public enum HelperClient {
    public protocol Transport {
        func send(_ requestData: Data) throws -> Data
    }

    public enum HelperClientError: Error {
        case invalidResponse
    }

    public static func send(_ request: HelperRequest, transport: Transport = XPCTransport()) throws -> HelperResponse {
        let data = try requestData(for: request)
        let responseData = try transport.send(data)
        return try response(from: responseData)
    }

    public static func requestData(for request: HelperRequest) throws -> Data {
        try JSONEncoder.monikerHelper.encode(request)
    }

    public static func response(from data: Data) throws -> HelperResponse {
        try JSONDecoder.monikerHelper.decode(HelperResponse.self, from: data)
    }
}

public enum AdminDisplayOverrideInstaller {
    public enum InstallerError: Error, LocalizedError {
        case osascriptFailed(String)

        public var errorDescription: String? {
            switch self {
            case .osascriptFailed(let message):
                return message.isEmpty ? "Administrator override install failed." : message
            }
        }
    }

    public static func install(
        displayOverride: DisplayOverride,
        backupPath: String?
    ) throws -> HelperResponse {
        let temporaryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("moniker-\(UUID().uuidString).plist", isDirectory: false)
        defer { try? FileManager.default.removeItem(at: temporaryURL) }

        try displayOverride.propertyListData().write(to: temporaryURL, options: .atomic)

        let shellScript = installScript(
            sourcePath: temporaryURL.path,
            displayOverride: displayOverride,
            backupPath: backupPath
        )
        try runAdministratorScript(shellScript)
        return .success("installed override for \(displayOverride.vendorDirectoryName)/\(displayOverride.productFileName)")
    }

    /// Deletes the override file, leaving any other files in the vendor directory
    /// untouched. Missing destination is success.
    public static func remove(displayOverride: DisplayOverride) throws -> HelperResponse {
        let shellScript = removeScript(displayOverride: displayOverride)
        try runAdministratorScript(shellScript)
        return .success("removed override for \(displayOverride.vendorDirectoryName)/\(displayOverride.productFileName)")
    }

    /// Copies the backed-up override back over the live one.
    public static func restore(
        displayOverride: DisplayOverride,
        backupPath: String
    ) throws -> HelperResponse {
        let shellScript = restoreScript(
            displayOverride: displayOverride,
            backupPath: backupPath
        )
        try runAdministratorScript(shellScript)
        return .success("restored override for \(displayOverride.vendorDirectoryName)/\(displayOverride.productFileName)")
    }

    public static func installScript(
        sourcePath: String,
        displayOverride: DisplayOverride,
        backupPath: String?
    ) -> String {
        let destinationDirectory = "/Library/Displays/Contents/Resources/Overrides/\(displayOverride.vendorDirectoryName)"
        let destinationPath = "\(destinationDirectory)/\(displayOverride.productFileName)"
        let backupCommands: [String]

        if let backupPath {
            let backupDirectory = URL(fileURLWithPath: backupPath).deletingLastPathComponent().path
            backupCommands = [
                "if /bin/test -e \(shellQuoted(destinationPath)); then",
                "  /usr/bin/install -d -m 0755 -o \(uid()) -g \(gid()) \(shellQuoted(backupDirectory))",
                "  /bin/cp \(shellQuoted(destinationPath)) \(shellQuoted(backupPath))",
                "fi",
            ]
        } else {
            backupCommands = []
        }

        return ([
            "set -e",
            "/usr/bin/install -d -m 0755 \(shellQuoted(destinationDirectory))",
        ] + backupCommands + [
            "/bin/cp \(shellQuoted(sourcePath)) \(shellQuoted(destinationPath))",
            "/bin/chmod 0644 \(shellQuoted(destinationPath))",
            "/usr/sbin/chown root:wheel \(shellQuoted(destinationPath))",
        ]).joined(separator: "\n")
    }

    public static func removeScript(displayOverride: DisplayOverride) -> String {
        let destinationDirectory = "/Library/Displays/Contents/Resources/Overrides/\(displayOverride.vendorDirectoryName)"
        let destinationPath = "\(destinationDirectory)/\(displayOverride.productFileName)"

        return ([
            "if /bin/test -e \(shellQuoted(destinationPath)); then",
            "/bin/rm \(shellQuoted(destinationPath))",
            "fi",
        ]).joined(separator: "\n")
    }

    public static func restoreScript(
        displayOverride: DisplayOverride,
        backupPath: String
    ) -> String {
        let destinationDirectory = "/Library/Displays/Contents/Resources/Overrides/\(displayOverride.vendorDirectoryName)"
        let destinationPath = "\(destinationDirectory)/\(displayOverride.productFileName)"

        return ([
            "set -e",
            "/bin/cp \(shellQuoted(backupPath)) \(shellQuoted(destinationPath))",
            "/bin/chmod 0644 \(shellQuoted(destinationPath))",
            "/usr/sbin/chown root:wheel \(shellQuoted(destinationPath))",
        ]).joined(separator: "\n")
    }

    static func uid() -> UInt32 { getuid() }
    static func gid() -> UInt32 { getgid() }

    static func shellQuoted(_ value: String) -> String {
        "'\(value.replacingOccurrences(of: "'", with: "'\\''"))'"
    }

    /// Runs the shell script as root. Uses the keychain-stored administrator
    /// password when available (no prompt); falls back to the standard
    /// administrator prompt otherwise. A stored password that macOS rejects is
    /// removed and the prompt path retried, so a stale save never wedges
    /// renames.
    private static func runAdministratorScript(_ shellScript: String) throws {
        let stored = AdminAuthorization.storedPassword()
        do {
            try performAdministratorScript(shellScript, password: stored)
        } catch let error as InstallerError where stored != nil && isAuthenticationFailure(error) {
            AdminAuthorization.forget()
            try performAdministratorScript(shellScript, password: nil)
        }
    }

    private static func performAdministratorScript(_ shellScript: String, password: String?) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        // No arguments: osascript reads the program from standard input, so the
        // password never appears in the process argument list.
        process.standardInput = try appleScriptSource(for: shellScript, password: password)

        let errorPipe = Pipe()
        process.standardError = errorPipe
        process.standardOutput = Pipe()

        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus != 0 else { return }

        let message = String(
            data: errorPipe.fileHandleForReading.readDataToEndOfFile(),
            encoding: .utf8
        ) ?? ""
        throw InstallerError.osascriptFailed(message.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func isAuthenticationFailure(_ error: InstallerError) -> Bool {
        guard case let .osascriptFailed(message) = error else { return false }
        // osascript reports a wrong administrator password as error -60005.
        return message.contains("-60005") || message.contains("administrator user name or password was incorrect")
    }

    /// The AppleScript program, fed to osascript on stdin.
    static func appleScriptSource(for shellScript: String, password: String?) throws -> FileHandle {
        let passwordClause = password.map { " password \"\(appleScriptQuoted($0))\"" } ?? ""
        let source = "do shell script \"\(appleScriptQuoted(shellScript))\"\(passwordClause) with administrator privileges\n"

        let pipe = Pipe()
        try pipe.fileHandleForWriting.write(contentsOf: Data(source.utf8))
        pipe.fileHandleForWriting.closeFile()
        return pipe.fileHandleForReading
    }

    private static func appleScriptQuoted(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
    }
}

public enum DisplayReconnector {
    public enum ReconnectError: Error, LocalizedError {
        case beginConfiguration(CGError)
        case configure(displayID: CGDirectDisplayID, enabled: Bool, CGError)
        case complete(displayID: CGDirectDisplayID, enabled: Bool, CGError)

        public var errorDescription: String? {
            switch self {
            case .beginConfiguration(let error):
                return "Could not begin display refresh transaction: \(error.rawValue)."
            case .configure(let displayID, let enabled, let error):
                let action = enabled ? "enable" : "disable"
                return "Could not \(action) display \(displayID): \(error.rawValue)."
            case .complete(let displayID, let enabled, let error):
                let action = enabled ? "enable" : "disable"
                return "Could not complete \(action) transaction for display \(displayID): \(error.rawValue)."
            }
        }
    }

    public static func displayIDs(for displays: [DisplayInfo]) -> [CGDirectDisplayID] {
        displays
            .filter(\.hasPendingRename)
            .compactMap { UInt32($0.id) }
    }

    public static func reconnect(displays: [DisplayInfo]) throws {
        for displayID in displayIDs(for: displays) {
            try reconnect(displayID: displayID)
        }
    }

    public static func reconnect(displayID: CGDirectDisplayID, pauseMicroseconds: useconds_t = 500_000) throws {
        try setDisplay(displayID, enabled: false)
        usleep(pauseMicroseconds)

        // A display left disabled is far worse than a failed rename, so retry the
        // re-enable before surfacing any error.
        var lastError: Error?
        for attempt in 0..<3 {
            do {
                try setDisplay(displayID, enabled: true)
                lastError = nil
                break
            } catch {
                lastError = error
                usleep(pauseMicroseconds << attempt)
            }
        }
        if let lastError {
            throw lastError
        }
        usleep(pauseMicroseconds)
    }

    private static func setDisplay(_ displayID: CGDirectDisplayID, enabled: Bool) throws {
        var configuration: CGDisplayConfigRef?
        let beginError = CGBeginDisplayConfiguration(&configuration)
        guard beginError == .success else {
            throw ReconnectError.beginConfiguration(beginError)
        }

        let enabledValue: boolean_t = enabled ? 1 : 0
        let configureError = CGSConfigureDisplayEnabled(configuration, displayID, enabledValue)
        guard configureError == .success else {
            CGCancelDisplayConfiguration(configuration)
            throw ReconnectError.configure(displayID: displayID, enabled: enabled, configureError)
        }

        let completeError = CGCompleteDisplayConfiguration(configuration, .forSession)
        guard completeError == .success else {
            throw ReconnectError.complete(displayID: displayID, enabled: enabled, completeError)
        }
    }
}

extension HelperClient {
    public struct XPCTransport: Transport {
        public init() {}

        public func send(_ requestData: Data) throws -> Data {
            let connection = NSXPCConnection(machServiceName: HelperInstaller.serviceName, options: .privileged)
            connection.remoteObjectInterface = NSXPCInterface(with: HelperXPCServiceProtocol.self)
            connection.resume()
            defer { connection.invalidate() }

            guard let proxy = connection.remoteObjectProxyWithErrorHandler({ error in
                _ = error
            }) as? HelperXPCServiceProtocol else {
                throw HelperClient.HelperClientError.invalidResponse
            }

            return try proxy.handle(requestData)
        }
    }
}

@objc
private protocol HelperXPCServiceProtocol {
    func handle(_ requestData: Data) throws -> Data
}

extension JSONEncoder {
    fileprivate static var monikerHelper: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}

extension JSONDecoder {
    fileprivate static var monikerHelper: JSONDecoder {
        JSONDecoder()
    }
}
