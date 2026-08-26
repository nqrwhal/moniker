import AppKit
import CoreGraphics
import Foundation

/// High-level orchestration for display renames. Both the CLI and the GUI go
/// through this type so the apply/restore/verify flow cannot drift apart.
public enum OverrideManager {
    public enum ManagerError: Error, LocalizedError {
        case duplicateDisplayIdentity(displayIDs: [String])
        case missingDisplayIdentity(displayID: String)
        case overrideNotInstalled(displayID: String)
        case notRenamable(displayID: String, reason: String)

        public var errorDescription: String? {
            switch self {
            case let .duplicateDisplayIdentity(displayIDs):
                return "macOS override would affect multiple matching displays: \(displayIDs.joined(separator: ", ")). Rename them together or use per-unit identities."
            case let .missingDisplayIdentity(displayID):
                return "Display \(displayID) has no stable vendor/product identity, so macOS cannot match an override to it."
            case let .overrideNotInstalled(displayID):
                return "Override file was not present on disk after installation for display \(displayID)."
            case let .notRenamable(displayID, reason):
                return "Display \(displayID) cannot be renamed: \(reason)"
            }
        }
    }

    public struct ApplyResult: Equatable, Sendable {
        public let message: String
        /// True when the live session already reports the new name; false when the
        /// override is installed but the display still needs a replug to re-read it.
        public let visibleImmediately: Bool

        public init(message: String, visibleImmediately: Bool) {
            self.message = message
            self.visibleImmediately = visibleImmediately
        }
    }

    public static let backupRoot: URL = FileManager.default
        .homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Moniker/Backups", isDirectory: true)

    public static func backupPath(for displayOverride: DisplayOverride) -> String {
        backupRoot
            .appendingPathComponent(displayOverride.defaultBackupFileName)
            .path
    }

    /// True when macOS has an override installed for this display's identity.
    public static func hasInstalledOverride(for display: DisplayInfo) -> Bool {
        guard let vendorID = display.vendorID, let productID = display.productID else { return false }
        return DisplayOverride.installedProductName(vendorID: vendorID, productID: productID) != nil
    }

    /// Installs an override renaming `display` to `targetName`, refreshes the
    /// display connection when possible, and verifies the result. The on-disk
    /// override is authoritative; the live screen name decides whether the
    /// rename is already visible or needs a replug.
    @discardableResult
    public static func applyRename(
        display: DisplayInfo,
        displays: [DisplayInfo],
        targetName: String
    ) throws -> ApplyResult {
        guard let vendorID = display.vendorID, let productID = display.productID else {
            throw ManagerError.missingDisplayIdentity(displayID: display.id)
        }

        let affectedIDs = displays
            .filter { $0.vendorID == vendorID && $0.productID == productID }
            .map(\.id)
        guard affectedIDs.count == 1 else {
            throw ManagerError.duplicateDisplayIdentity(displayIDs: affectedIDs)
        }

        let displayOverride = try DisplayOverride(
            vendorID: vendorID,
            productID: productID,
            productName: targetName
        )

        let response = try AdminDisplayOverrideInstaller.install(
            displayOverride: displayOverride,
            backupPath: backupPath(for: displayOverride)
        )
        guard response.success else {
            throw ManagerError.notRenamable(
                displayID: display.id,
                reason: response.message ?? "administrator authorization failed"
            )
        }

        guard DisplayOverride.installedProductName(vendorID: vendorID, productID: productID) != nil else {
            throw ManagerError.overrideNotInstalled(displayID: display.id)
        }

        try refresh(display: display)

        let liveName = liveScreenName(vendorID: vendorID, productID: productID)
        if caseInsensitiveEqual(liveName, targetName) {
            return ApplyResult(
                message: "Renamed \"\(display.currentName)\" to \"\(targetName)\".",
                visibleImmediately: true
            )
        }

        return ApplyResult(
            message: "Override installed for \"\(targetName)\". The new name appears after the display reconnects (replug the cable or reboot if it has not).",
            visibleImmediately: false
        )
    }

    /// Removes the override for `display`, restoring the backed-up override when
    /// one exists (i.e. a pre-Moniker override put in place by another tool).
    @discardableResult
    public static func restoreOriginalName(
        display: DisplayInfo,
        displays: [DisplayInfo]
    ) throws -> ApplyResult {
        guard
            let vendorID = display.vendorID,
            let productID = display.productID
        else {
            throw ManagerError.missingDisplayIdentity(displayID: display.id)
        }

        // Removal only needs the vendor/product identity; the placeholder name
        // satisfies DisplayOverride's non-blank invariant without being written.
        let displayOverride = try DisplayOverride(
            vendorID: vendorID,
            productID: productID,
            productName: "restore"
        )

        let affectedIDs = DisplayOverride.affectedDisplayIDs(for: display, in: displays)
        guard affectedIDs.count == 1 else {
            throw ManagerError.duplicateDisplayIdentity(displayIDs: affectedIDs)
        }

        guard hasInstalledOverride(for: display) else {
            return ApplyResult(message: "No override installed for this display.", visibleImmediately: true)
        }

        let backup = backupPath(for: displayOverride)
        let backupExists = FileManager.default.fileExists(atPath: backup)
        let response: HelperResponse
        if backupExists {
            response = try AdminDisplayOverrideInstaller.restore(
                displayOverride: displayOverride,
                backupPath: backup
            )
        } else {
            response = try AdminDisplayOverrideInstaller.remove(displayOverride: displayOverride)
        }
        guard response.success else {
            throw ManagerError.notRenamable(
                displayID: display.id,
                reason: response.message ?? "administrator authorization failed"
            )
        }

        let stillInstalled = DisplayOverride.installedProductName(vendorID: vendorID, productID: productID)
        if !backupExists && stillInstalled != nil {
            throw ManagerError.overrideNotInstalled(displayID: display.id)
        }

        try refresh(display: display)

        let base = backupExists
            ? "Override removed and the previous override restored."
            : "Override removed; the display reports its factory name again."
        let liveName = liveScreenName(vendorID: vendorID, productID: productID)
        let liveShowsOverride = caseInsensitiveEqual(liveName, stillInstalled ?? "")
        let message = liveShowsOverride && !backupExists
            ? base + " The change appears after the display reconnects (replug the cable or reboot if it has not)."
            : base

        return ApplyResult(message: message, visibleImmediately: !liveShowsOverride || backupExists)
    }

    /// Forces macOS to re-read display overrides. The built-in panel is skipped:
    /// toggling it with private CGS calls risks a blank session, and it picks up
    /// overrides on reboot/wake anyway.
    private static func refresh(display: DisplayInfo) throws {
        guard
            let numericID = UInt32(display.id),
            CGDisplayIsBuiltin(numericID) == 0
        else { return }
        try DisplayReconnector.reconnect(displayID: numericID)
    }

    /// The name the live window server session reports for the display with this
    /// identity, or nil when no online screen matches.
    private static func liveScreenName(vendorID: UInt32, productID: UInt32) -> String? {
        for screen in NSScreen.screens {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? Int else {
                continue
            }
            let id = CGDirectDisplayID(number)
            if CGDisplayVendorNumber(id) == vendorID, CGDisplayModelNumber(id) == productID {
                return screen.localizedName
            }
        }
        return nil
    }

    private static func caseInsensitiveEqual(_ lhs: String?, _ rhs: String) -> Bool {
        guard let lhs else { return false }
        return lhs.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(
            rhs.trimmingCharacters(in: .whitespacesAndNewlines)
        ) == .orderedSame
    }
}
