import Darwin
import Foundation
import MonikerCore

enum CLICommand: Equatable {
    case help
    case list(json: Bool)
    case inspect(displayID: String)
    case rename(displayID: String, name: String)
    case restore(displayID: String)
    case export(displayID: String, outputPath: String)
    case devices(json: Bool)
    case renameDevice(deviceID: String, name: String)
    case restoreDeviceName(deviceID: String)
    case authSave
    case authForget
    case authStatus
    case version
}

do {
    let command = parseCommand(CommandLine.arguments)
    try run(command)
} catch {
    FileHandle.standardError.write(Data("Moniker: \(describe(error))\n".utf8))
    exit(1)
}

/// Prefers the human-readable LocalizedError message, falling back to the
/// default description for plain enum errors.
func describe(_ error: Error) -> String {
    (error as? LocalizedError)?.errorDescription ?? String(describing: error)
}

func run(_ command: CLICommand) throws {
    switch command {
    case .help:
        printUsage()
    case .version:
        print("Moniker \(MonikerCore.version)")
    case let .list(json):
        let displays = try DisplayEnumerator.enumerate()
        if displays.isEmpty {
            if json {
                print("[]")
            } else {
                print("No displays found.")
            }
            return
        }

        if json {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(displays.map(DisplayDescriptor.init(info:)))
            if let json = String(data: data, encoding: .utf8) {
                print(json)
            }
            return
        }

        for (index, display) in displays.enumerated() {
            let summary = DisplaySummary(info: display)
            let overrideMarker = OverrideManager.hasInstalledOverride(for: display) ? " [renamed]" : ""
            print("[\(index + 1)] \(summary.headline)\(overrideMarker)")
            for detail in summary.details {
                print("    \(detail)")
            }
            if display.edid != nil {
                print("    EDID: available (use `moniker export \(display.id)`)")
            }
            print("")
        }
    case let .inspect(displayID):
        let display = try findDisplay(displayID)
        let summary = DisplaySummary(info: display)
        print(summary.headline)
        for detail in summary.details {
            print("  \(detail)")
        }
        print("  Override installed: \(OverrideManager.hasInstalledOverride(for: display) ? "yes" : "no")")
        if let edid = display.edid {
            print("  EDID: \(edid.count) bytes")
            if let parsed = try? EDIDParser.parse(edid) {
                print("  EDID product name: \(parsed.productName)")
                print("  EDID vendor code: \(parsed.vendorName ?? "unknown")")
            }
        } else {
            print("  EDID: not exposed by this display")
        }
    case let .rename(displayID, name):
        let displays = try DisplayEnumerator.enumerate()
        let display = try findDisplay(displayID, in: displays)

        let result = try OverrideManager.applyRename(
            display: display,
            displays: displays,
            targetName: name
        )
        print(result.message)
        if !result.visibleImmediately {
            exit(2)
        }
    case let .restore(displayID):
        let displays = try DisplayEnumerator.enumerate()
        let display = try findDisplay(displayID, in: displays)

        let result = try OverrideManager.restoreOriginalName(
            display: display,
            displays: displays
        )
        print(result.message)
        if !result.visibleImmediately {
            exit(2)
        }
    case let .export(displayID, outputPath):
        let display = try findDisplay(displayID)
        guard let edid = display.edid else {
            throw CLIError.noEDID(displayID)
        }
        let url = URL(fileURLWithPath: outputPath)
        try edid.write(to: url)
        print("Wrote \(edid.count) bytes of EDID data to \(url.path)")
    case let .devices(json):
        let devices = try AVDeviceEnumerator.enumerate()
        if json {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(devices)
            if let json = String(data: data, encoding: .utf8) {
                print(json)
            }
            return
        }
        if devices.isEmpty {
            print("No microphone devices found.")
            return
        }
        for device in devices {
            let marker = device.customName != nil ? " [renamed]" : ""
            print("Microphone: \(device.name)\(marker)")
            print("    ID: \(device.id)")
            if let custom = device.customName {
                print("    Custom name: \(custom)")
            }
            if let display = device.owningDisplayLabel {
                print("    Part of: \(display)")
            }
            print("")
        }
    case let .renameDevice(deviceID, name):
        let result = try AVDeviceRenamer.rename(deviceID: deviceID, to: name)
        print(result.message)
    case let .restoreDeviceName(deviceID):
        let result = try AVDeviceRenamer.restoreOriginalName(deviceID: deviceID)
        print(result.message)
    case .authSave:
        guard let password = readHiddenLine(prompt: "Administrator password:"), !password.isEmpty else {
            FileHandle.standardError.write(Data("Moniker: no password entered.\n".utf8))
            exit(1)
        }
        guard let confirmation = readHiddenLine(prompt: "Re-enter to confirm:"), confirmation == password else {
            FileHandle.standardError.write(Data("Moniker: passwords did not match; nothing was saved.\n".utf8))
            exit(1)
        }
        try AdminAuthorization.save(password: password)
        print("Administrator password saved to the login keychain (\(AdminAuthorization.service)). Future renames will not prompt.")
    case .authForget:
        if AdminAuthorization.forget() {
            print("Administrator password removed from the keychain. Renames will prompt again.")
        } else {
            print("No stored administrator password to remove.")
        }
    case .authStatus:
        if AdminAuthorization.isStored {
            print("Administrator password: saved in the login keychain (renames run without prompting).")
        } else {
            print("Administrator password: not saved (each rename prompts once).")
        }
    }
}

func findDisplay(_ displayID: String) throws -> DisplayInfo {
    try findDisplay(displayID, in: DisplayEnumerator.enumerate())
}

func findDisplay(_ displayID: String, in displays: [DisplayInfo]) throws -> DisplayInfo {
    guard let display = displays.first(where: { $0.id == displayID }) else {
        throw CLIError.displayNotFound(displayID, validIDs: displays.map(\.id))
    }
    return display
}

func parseCommand(_ arguments: [String]) -> CLICommand {
    guard arguments.count > 1 else { return .help }
    let json = arguments.contains("--json")

    func value(after flag: String, in args: [String]) -> String? {
        guard let index = args.firstIndex(of: flag), args.indices.contains(index + 1) else { return nil }
        return args[index + 1]
    }

    switch arguments[1] {
    case "list":
        return .list(json: json)
    case "inspect":
        guard arguments.count > 2 else { return .help }
        return .inspect(displayID: arguments[2])
    case "rename":
        guard arguments.count > 2,
              let name = value(after: "--name", in: Array(arguments.dropFirst(3)))
        else { return .help }
        return .rename(displayID: arguments[2], name: name)
    case "restore":
        guard arguments.count > 2 else { return .help }
        return .restore(displayID: arguments[2])
    case "export":
        guard arguments.count > 2 else { return .help }
        let out = value(after: "--out", in: Array(arguments.dropFirst(3))) ?? "display-\(arguments[2]).edid"
        return .export(displayID: arguments[2], outputPath: out)
    case "devices":
        return .devices(json: json)
    case "rename-device":
        guard arguments.count > 2,
              let name = value(after: "--name", in: Array(arguments.dropFirst(3)))
        else { return .help }
        return .renameDevice(deviceID: arguments[2], name: name)
    case "restore-device":
        guard arguments.count > 2 else { return .help }
        return .restoreDeviceName(deviceID: arguments[2])
    case "auth":
        switch arguments.indices.contains(2) ? arguments[2] : "" {
        case "save", "store":
            return .authSave
        case "forget", "remove", "delete":
            return .authForget
        case "status":
            return .authStatus
        default:
            return .help
        }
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
        Moniker \(MonikerCore.version) — custom names for your macOS displays.

        Usage:
          moniker list [--json]                       List displays and their IDs
          moniker inspect <display-id>                Show detail for one display
          moniker rename <display-id> --name "Name"   Rename a display (admin prompt)
          moniker restore <display-id>                Undo a rename (admin prompt)
          moniker export <display-id> --out <file>    Dump the display's raw EDID
          moniker devices [--json]                    List microphones
          moniker rename-device <device-id> --name "Name"
                                                     Rename a microphone
          moniker restore-device <device-id>          Undo a microphone rename
          moniker auth save                           Save admin password to keychain
          moniker auth forget                         Remove the saved password
          moniker auth status                         Show whether a password is saved
          moniker version

        Display IDs come from `moniker list`. With a saved password, renames run
        without prompting; a wrong saved password is dropped automatically and
        the normal prompt appears instead.
        """
    )
}

/// Reads a line from the terminal with echo disabled so the password is not
/// shown or left in terminal scrollback.
func readHiddenLine(prompt: String) -> String? {
    print(prompt, terminator: " ")
    fflush(stdout)

    var original = termios()
    let haveTerminal = tcgetattr(STDIN_FILENO, &original) == 0
    if haveTerminal {
        var masked = original
        masked.c_lflag &= ~UInt(ECHO)
        tcsetattr(STDIN_FILENO, TCSAFLUSH, &masked)
    }
    defer {
        if haveTerminal {
            tcsetattr(STDIN_FILENO, TCSAFLUSH, &original)
            print()
        }
    }

    return readLine()
}

enum CLIError: Error, CustomStringConvertible {
    case displayNotFound(String, validIDs: [String])
    case noEDID(String)

    var description: String {
        switch self {
        case let .displayNotFound(displayID, validIDs):
            let hint = validIDs.isEmpty
                ? ""
                : " (valid IDs: \(validIDs.joined(separator: ", ")))"
            return "display not found: \(displayID)\(hint)"
        case let .noEDID(displayID):
            return "this display does not expose EDID data through the IOKit registry (common for built-in panels and on Apple Silicon): \(displayID)"
        }
    }
}
