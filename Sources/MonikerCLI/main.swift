import Foundation
import MonikerCore

enum CLICommand: Equatable {
    case help
    case list
    case version
    case rename(displayID: String, name: String)
}

do {
    let command = parseCommand(CommandLine.arguments)
    try run(command)
} catch {
    FileHandle.standardError.write(Data("Moniker: \(error)\n".utf8))
    exit(1)
}

func run(_ command: CLICommand) throws {
    switch command {
    case .help:
        printUsage()
    case .version:
        print("Moniker \(MonikerCore.version)")
    case let .rename(displayID, name):
        let displays = try DisplayEnumerator.enumerate()
        guard let display = displays.first(where: { $0.id == displayID }) else {
            throw CLIError.displayNotFound(displayID)
        }

        let displayOverride = try DisplayOverride(display: display, productName: name)
        let affectedIDs = DisplayOverride.affectedDisplayIDs(for: display, in: displays)
        if affectedIDs.count > 1 {
            throw CLIError.duplicateDisplayIdentity(affectedIDs)
        }
        guard let numericDisplayID = UInt32(display.id) else {
            throw CLIError.invalidDisplayID(display.id)
        }

        let response = try AdminDisplayOverrideInstaller.install(
            displayOverride: displayOverride,
            backupPath: backupPath(for: displayOverride)
        )
        if !response.success {
            throw CLIError.installFailed(response.message ?? "failed to install display override")
        }
        try DisplayReconnector.reconnect(displayID: numericDisplayID)
        print(response.message ?? "Override installed.")
    case .list:
        let displays = try DisplayEnumerator.enumerate()
        if displays.isEmpty {
            print("No displays found.")
            return
        }

        if CommandLine.arguments.contains("--json") {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(displays)
            if let json = String(data: data, encoding: .utf8) {
                print(json)
            }
            return
        }

        for (index, display) in displays.enumerated() {
            let summary = DisplaySummary(info: display)
            print("[\(index + 1)] \(summary.headline)")
            for detail in summary.details {
                print("    \(detail)")
            }
            print("")
        }
    }
}

func parseCommand(_ arguments: [String]) -> CLICommand {
    guard arguments.count > 1 else { return .help }

    switch arguments[1] {
    case "list":
        return .list
    case "rename":
        guard arguments.count > 4 else { return .help }
        let displayID = arguments[2]
        guard
            let nameFlagIndex = arguments.firstIndex(of: "--name"),
            arguments.indices.contains(nameFlagIndex + 1)
        else {
            return .help
        }
        return .rename(displayID: displayID, name: arguments[nameFlagIndex + 1])
    case "version", "--version", "-v":
        return .version
    case "help", "--help", "-h":
        fallthrough
    default:
        return .help
    }
}

func printUsage() {
    print(
        """
        Moniker

        Usage:
          moniker list
          moniker rename <display-id> --name "New Name"
          moniker version
        """
    )
}

enum CLIError: Error, CustomStringConvertible {
    case displayNotFound(String)
    case duplicateDisplayIdentity([String])
    case installFailed(String)
    case invalidDisplayID(String)

    var description: String {
        switch self {
        case let .displayNotFound(displayID):
            return "display not found: \(displayID)"
        case let .duplicateDisplayIdentity(displayIDs):
            return "macOS override would affect multiple matching displays: \(displayIDs.joined(separator: ", ")). Use EDID fallback support for per-unit duplicate monitor renames."
        case let .installFailed(message):
            return message
        case let .invalidDisplayID(displayID):
            return "display ID is not a Core Graphics display ID: \(displayID)"
        }
    }
}

func backupPath(for displayOverride: DisplayOverride) -> String {
    let root = FileManager.default
        .homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Moniker/Backups", isDirectory: true)
    return root.appendingPathComponent(displayOverride.defaultBackupFileName).path
}
