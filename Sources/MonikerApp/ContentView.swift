import SwiftUI
import MonikerCore

struct ContentView: View {
    @State private var displays: [DisplayInfo] = []
    @State private var statusMessage = "Loading displays..."
    @State private var isApplying = false

    var body: some View {
        NavigationSplitView {
            List {
                Section("Displays") {
                    ForEach(displays.indices, id: \.self) { index in
                        let info = displays[index]
                        VStack(alignment: .leading, spacing: 6) {
                            Text(info.displayLabel)
                                .font(.headline)
                            Text(info.currentName)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Text(info.connectionType ?? "Unknown connection")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("Moniker")
        } detail: {
            VStack(alignment: .leading, spacing: 16) {
                Text("Rename queue")
                    .font(.title2.weight(.semibold))

                Text(statusMessage)
                    .foregroundStyle(.secondary)

                if displays.isEmpty {
                    ContentUnavailableView("No displays", systemImage: "display", description: Text("Connect a display to inspect and rename it."))
                } else {
                    Form {
                        ForEach($displays) { $display in
                            Section(display.displayLabel) {
                                TextField("Target name", text: $display.targetName)
                                LabeledContent("Current", value: display.currentName)
                                LabeledContent("Target", value: display.targetName)
                                LabeledContent("Vendor ID", value: display.vendorID.map(String.init) ?? "Unknown")
                                LabeledContent("Product ID", value: display.productID.map(String.init) ?? "Unknown")
                                LabeledContent("Resolution", value: display.resolution ?? "Unknown")
                            }
                        }
                    }

                    Button(isApplying ? "Applying..." : "Apply Renames") {
                        Task {
                            await applyRenames()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!hasPendingRenames || isApplying)
                }
            }
            .padding()
        }
        .task {
            loadDisplays()
        }
    }

    private func loadDisplays() {
        do {
            displays = try DisplayEnumerator.enumerate()
            for index in displays.indices {
                displays[index].targetName = displays[index].currentName
            }
            statusMessage = displays.isEmpty ? "No active displays were found." : "Ready."
        } catch {
            statusMessage = "Failed to load displays: \(error.localizedDescription)"
        }
    }

    private var hasPendingRenames: Bool {
        displays.contains { $0.hasPendingRename }
    }

    @MainActor
    private func applyRenames() async {
        isApplying = true
        defer { isApplying = false }

        do {
            let pending = displays.filter { $0.hasPendingRename }
            guard !pending.isEmpty else {
                statusMessage = "No pending renames."
                return
            }

            statusMessage = "Requesting administrator permission to write display overrides..."

            for display in pending {
                let displayOverride = try DisplayOverride(display: display, productName: display.targetName)
                let affectedIDs = DisplayOverride.affectedDisplayIDs(for: display, in: displays)
                if affectedIDs.count > 1 {
                    statusMessage = "Duplicate warning: this override affects displays \(affectedIDs.joined(separator: ", "))."
                    return
                }

                let backupPath = backupPath(for: displayOverride)
                let response = try await Task.detached(priority: .userInitiated) {
                    try AdminDisplayOverrideInstaller.install(
                        displayOverride: displayOverride,
                        backupPath: backupPath
                    )
                }.value

                if !response.success {
                    statusMessage = response.message ?? "Failed to apply rename."
                    return
                }
            }

            statusMessage = "Override installed. Reinitializing display connection..."
            try await Task.detached(priority: .userInitiated) {
                try DisplayReconnector.reconnect(displays: pending)
            }.value

            statusMessage = "Rename applied and display connection refreshed."
            loadDisplays()
        } catch {
            statusMessage = "Failed to apply rename: \(error.localizedDescription)"
        }
    }

    private func backupPath(for displayOverride: DisplayOverride) -> String {
        let root = FileManager.default
            .homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Moniker/Backups", isDirectory: true)
        return root.appendingPathComponent(displayOverride.defaultBackupFileName).path
    }
}
