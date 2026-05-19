import Foundation
import MonikerCore

final class MonikerHelper {
    private let fileManager: FileManager
    private let overrideRoot: URL

    init(
        fileManager: FileManager = .default,
        overrideRoot: URL = URL(fileURLWithPath: "/Library/Displays/Contents/Resources/Overrides")
    ) {
        self.fileManager = fileManager
        self.overrideRoot = overrideRoot
    }

    func handle(_ request: HelperRequest) throws -> HelperResponse {
        switch request.action {
        case .install:
            if let displayOverride = request.displayOverride {
                try install(displayOverride, backupPath: request.backupPath)
                return .success("installed override for \(request.displayID)")
            }
            return .success("install request received for \(request.displayID)")
        case .remove:
            if let displayOverride = request.displayOverride {
                try remove(displayOverride)
                return .success("removed override for \(request.displayID)")
            }
            return .success("remove request received for \(request.displayID)")
        case .restore:
            if let displayOverride = request.displayOverride, let backupPath = request.backupPath {
                try restore(displayOverride, backupPath: backupPath)
                return .success("restored override for \(request.displayID)")
            }
            return .success("restore request received for \(request.displayID)")
        }
    }

    private func install(_ displayOverride: DisplayOverride, backupPath: String?) throws {
        let destination = overrideURL(for: displayOverride)
        let directory = destination.deletingLastPathComponent()
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        if let backupPath, fileManager.fileExists(atPath: destination.path) {
            let backupURL = URL(fileURLWithPath: backupPath)
            try fileManager.createDirectory(
                at: backupURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if fileManager.fileExists(atPath: backupURL.path) {
                try fileManager.removeItem(at: backupURL)
            }
            try fileManager.copyItem(at: destination, to: backupURL)
        }

        let data = try displayOverride.propertyListData()
        try data.write(to: destination, options: .atomic)
    }

    private func remove(_ displayOverride: DisplayOverride) throws {
        let destination = overrideURL(for: displayOverride)
        guard fileManager.fileExists(atPath: destination.path) else { return }
        try fileManager.removeItem(at: destination)
    }

    private func restore(_ displayOverride: DisplayOverride, backupPath: String) throws {
        let destination = overrideURL(for: displayOverride)
        let backupURL = URL(fileURLWithPath: backupPath)
        guard fileManager.fileExists(atPath: backupURL.path) else {
            try remove(displayOverride)
            return
        }

        let directory = destination.deletingLastPathComponent()
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        if fileManager.fileExists(atPath: destination.path) {
            try fileManager.removeItem(at: destination)
        }
        try fileManager.copyItem(at: backupURL, to: destination)
    }

    private func overrideURL(for displayOverride: DisplayOverride) -> URL {
        overrideRoot
            .appendingPathComponent(displayOverride.vendorDirectoryName, isDirectory: true)
            .appendingPathComponent(displayOverride.productFileName, isDirectory: false)
    }
}
