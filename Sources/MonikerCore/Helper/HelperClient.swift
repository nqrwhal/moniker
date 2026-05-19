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
                "  /usr/bin/install -d -m 0755 \(shellQuoted(backupDirectory))",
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

    static func shellQuoted(_ value: String) -> String {
        "'\(value.replacingOccurrences(of: "'", with: "'\\''"))'"
    }

    private static func runAdministratorScript(_ shellScript: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = [
            "-e",
            "do shell script \"\(appleScriptQuoted(shellScript))\" with administrator privileges",
        ]

        let errorPipe = Pipe()
        process.standardError = errorPipe
        process.standardOutput = Pipe()

        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let message = String(
                data: errorPipe.fileHandleForReading.readDataToEndOfFile(),
                encoding: .utf8
            ) ?? ""
            throw InstallerError.osascriptFailed(message.trimmingCharacters(in: .whitespacesAndNewlines))
        }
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
        try setDisplay(displayID, enabled: true)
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
