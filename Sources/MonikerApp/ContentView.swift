import MonikerCore
import SwiftUI

struct ContentView: View {
    private enum SidebarSelection: Hashable {
        case display(String)
        case device(String)
    }

    @State private var displays: [DisplayInfo] = []
    @State private var devices: [AVDeviceInfo] = []
    @State private var displayStatus: [String: String] = [:]
    @State private var deviceStatus: [String: String] = [:]
    @State private var pendingDeviceName: [String: String] = [:]
    @State private var selection: SidebarSelection?
    @State private var statusMessage = "Loading displays..."
    @State private var isApplying = false

    // Administrator password (keychain) management.
    @State private var adminPasswordDraft = ""
    @State private var adminPasswordStatus = ""

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section("Displays") {
                    ForEach(displays) { info in
                        sidebarDisplayRow(info)
                            .tag(SidebarSelection.display(info.id))
                    }
                }
                Section("Microphones") {
                    ForEach(devices) { device in
                        sidebarDeviceRow(device)
                            .tag(SidebarSelection.device(device.id))
                    }
                }
            }
            .navigationTitle("Moniker")
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(statusMessage)
                        .foregroundStyle(.secondary)

                    if displays.isEmpty && devices.isEmpty {
                        ContentUnavailableView(
                            "No devices found",
                            systemImage: "display",
                            description: Text("Connect a display to inspect and rename it.")
                        )
                    } else {
                        detailBody
                    }

                    adminPasswordSection
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .toolbar {
            Button {
                loadDisplays()
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
        }
        .task {
            loadDisplays()
        }
    }

    @ViewBuilder
    private var detailBody: some View {
        switch selection {
        case let .display(displayID):
            ForEach($displays) { $display in
                if display.id == displayID {
                    DisplayRow(
                        display: $display,
                        status: displayStatus[display.id],
                        isApplying: isApplying,
                        onApply: { Task { await doApplyRename(display) } },
                        onRestore: { Task { await doRestoreDisplay(display) } }
                    )
                }
            }
        case let .device(deviceID):
            ForEach(devices) { device in
                if device.id == deviceID {
                    DeviceRow(
                        device: device,
                        status: deviceStatus[device.id],
                        isApplying: isApplying,
                        newName: Binding(
                            get: { pendingDeviceName[device.id] ?? device.customName ?? "" },
                            set: { pendingDeviceName[device.id] = $0 }
                        ),
                        onRename: { Task { await doRenameDevice(device) } },
                        onRestore: { Task { await doRestoreDevice(device) } }
                    )
                }
            }
        case nil:
            overviewBody
        }
    }

    @ViewBuilder
    private var overviewBody: some View {
        if !displays.isEmpty {
            Text("Displays")
                .font(.title2.weight(.semibold))
            ForEach($displays) { $display in
                DisplayRow(
                    display: $display,
                    status: displayStatus[display.id],
                    isApplying: isApplying,
                    onApply: { Task { await doApplyRename(display) } },
                    onRestore: { Task { await doRestoreDisplay(display) } }
                )
            }
        }
        if !devices.isEmpty {
            Text("Microphones")
                .font(.title2.weight(.semibold))
            Text("Renaming a microphone adds a system-wide entry with your name that carries its audio; the original stays listed because macOS does not allow removing it.")
                .font(.caption)
                .foregroundStyle(.secondary)
            ForEach(devices) { device in
                DeviceRow(
                    device: device,
                    status: deviceStatus[device.id],
                    isApplying: isApplying,
                    newName: Binding(
                        get: { pendingDeviceName[device.id] ?? device.customName ?? "" },
                        set: { pendingDeviceName[device.id] = $0 }
                    ),
                    onRename: { Task { await doRenameDevice(device) } },
                    onRestore: { Task { await doRestoreDevice(device) } }
                )
            }
        }
    }

    private var adminPasswordSection: some View {
        GroupBox("Administrator Password") {
            VStack(alignment: .leading, spacing: 10) {
                if AdminAuthorization.isStored {
                    Label("Saved in the login keychain — renames run without prompting.", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                    Button("Remove saved password") {
                        AdminAuthorization.forget()
                        adminPasswordDraft = ""
                        adminPasswordStatus = "Password removed. Renames will prompt again."
                    }
                } else {
                    Text("Save your administrator password once and display renames stop prompting for it. It is stored in your login keychain; remove it any time.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        SecureField("Administrator password", text: $adminPasswordDraft)
                            .onSubmit(saveAdminPassword)
                        Button("Save") { saveAdminPassword() }
                            .buttonStyle(.borderedProminent)
                            .disabled(adminPasswordDraft.isEmpty)
                    }
                }
                if !adminPasswordStatus.isEmpty {
                    Text(adminPasswordStatus)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func saveAdminPassword() {
        do {
            try AdminAuthorization.save(password: adminPasswordDraft)
            adminPasswordDraft = ""
            adminPasswordStatus = "Saved. Renames will run without prompting."
        } catch {
            adminPasswordStatus = "Could not save to the keychain: \(error.localizedDescription)"
        }
    }

    private func sidebarDisplayRow(_ info: DisplayInfo) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(info.displayLabel)
                    .font(.headline)
                if OverrideManager.hasInstalledOverride(for: info) {
                    Text("renamed")
                        .font(.caption2)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(.tint.opacity(0.2)))
                }
            }
            Text(info.connectionType ?? "Unknown connection")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private func sidebarDeviceRow(_ device: AVDeviceInfo) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "mic.fill")
                    .foregroundStyle(.secondary)
                Text(device.customName ?? device.name)
                    .font(.headline)
                if device.customName != nil {
                    Text("renamed")
                        .font(.caption2)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(.tint.opacity(0.2)))
                }
                if device.isOrphanedWrapper {
                    Text("unplugged")
                        .font(.caption2)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(.orange.opacity(0.2)))
                }
            }
            if device.customName != nil {
                Text("Originally: \(device.name)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let display = device.owningDisplayLabel {
                Text("Part of: \(display)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private func loadDisplays() {
        do {
            displays = try DisplayEnumerator.enumerate()
            for index in displays.indices {
                displays[index].targetName = displays[index].currentName
            }
            devices = (try? AVDeviceEnumerator.enumerate()) ?? []
            statusMessage = displays.isEmpty && devices.isEmpty
                ? "No active displays or devices were found."
                : "Ready."
        } catch {
            statusMessage = "Failed to load displays: \(error.localizedDescription)"
        }
    }

    @MainActor
    private func doApplyRename(_ display: DisplayInfo) async {
        guard display.hasPendingRename else { return }
        isApplying = true
        defer { isApplying = false }

        do {
            let allDisplays = displays
            let targetName = display.targetName
            let result = try await Task.detached(priority: .userInitiated) {
                try OverrideManager.applyRename(
                    display: display,
                    displays: allDisplays,
                    targetName: targetName
                )
            }.value

            displayStatus[display.id] = result.message
            loadDisplays()
        } catch {
            displayStatus[display.id] = "⚠︎ \(error.localizedDescription)"
        }
    }

    @MainActor
    private func doRestoreDisplay(_ display: DisplayInfo) async {
        isApplying = true
        defer { isApplying = false }

        do {
            let allDisplays = displays
            let result = try await Task.detached(priority: .userInitiated) {
                try OverrideManager.restoreOriginalName(display: display, displays: allDisplays)
            }.value

            displayStatus[display.id] = result.message
            loadDisplays()
        } catch {
            displayStatus[display.id] = "⚠︎ \(error.localizedDescription)"
        }
    }

    @MainActor
    private func doRenameDevice(_ device: AVDeviceInfo) async {
        let name = (pendingDeviceName[device.id] ?? "").trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        isApplying = true
        defer { isApplying = false }

        do {
            let result = try await Task.detached(priority: .userInitiated) {
                try AVDeviceRenamer.rename(deviceID: device.id, to: name)
            }.value
            deviceStatus[device.id] = result.message
            pendingDeviceName[device.id] = nil
            loadDisplays()
        } catch {
            deviceStatus[device.id] = "⚠︎ \(error.localizedDescription)"
        }
    }

    @MainActor
    private func doRestoreDevice(_ device: AVDeviceInfo) async {
        isApplying = true
        defer { isApplying = false }

        do {
            let result = try await Task.detached(priority: .userInitiated) {
                try AVDeviceRenamer.restoreOriginalName(deviceID: device.id)
            }.value
            deviceStatus[device.id] = result.message
            loadDisplays()
        } catch {
            deviceStatus[device.id] = "⚠︎ \(error.localizedDescription)"
        }
    }
}

private struct DisplayRow: View {
    @Binding var display: DisplayInfo
    let status: String?
    let isApplying: Bool
    let onApply: () -> Void
    let onRestore: () -> Void

    var body: some View {
        GroupBox(display.displayLabel) {
            VStack(alignment: .leading, spacing: 10) {
                LabeledContent("Current", value: display.currentName)
                HStack {
                    TextField("New name", text: $display.targetName)
                    Button(isApplying ? "Applying…" : "Rename") { onApply() }
                        .buttonStyle(.borderedProminent)
                        .disabled(!display.hasPendingRename || isApplying)
                }
                HStack {
                    if let status {
                        Text(status)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(3)
                    }
                    Spacer()
                    Button("Restore original name") { onRestore() }
                        .disabled(isApplying || !OverrideManager.hasInstalledOverride(for: display))
                }
                if let vendorID = display.vendorID, let productID = display.productID {
                    Text("Vendor \(vendorID) · Product \(productID)" + (display.resolution.map { " · \($0)" } ?? ""))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.vertical, 2)
        }
    }
}

private struct DeviceRow: View {
    let device: AVDeviceInfo
    let status: String?
    let isApplying: Bool
    let newName: Binding<String>
    let onRename: () -> Void
    let onRestore: () -> Void

    var body: some View {
        GroupBox(device.owningDisplayLabel.map { "Microphone — \($0)" } ?? "Microphone") {
            VStack(alignment: .leading, spacing: 10) {
                LabeledContent("Current", value: device.name)
                if device.isRenamable {
                    HStack {
                        TextField("New name", text: newName)
                        Button(isApplying ? "Working…" : "Rename") { onRename() }
                            .buttonStyle(.borderedProminent)
                            .disabled(isApplying || newName.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty)
                        Button("Restore") { onRestore() }
                            .disabled(isApplying || device.customName == nil)
                    }
                    Text("Creates a system-wide input under your name carrying this microphone's audio.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    HStack {
                        Text("This entry's device is unplugged; restore removes the leftover rename.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("Restore") { onRestore() }
                            .disabled(isApplying)
                    }
                }
                if let status {
                    Text(status)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(4)
                }
            }
            .padding(.vertical, 2)
        }
    }
}
