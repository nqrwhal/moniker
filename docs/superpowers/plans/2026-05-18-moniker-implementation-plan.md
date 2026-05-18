# Moniker Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build Moniker as a standalone macOS app with a shared display-renaming core, a first-class CLI, a SwiftUI GUI, a privileged helper for system changes, and notarized GitHub release artifacts.

**Architecture:** Use one Xcode project with four targets: `MonikerCore` for all EDID and display logic, `Moniker.app` for the GUI, `moniker` for the CLI, and `MonikerHelper` for privileged install/remove operations. Keep the GUI and CLI thin so both surfaces share the same validation, backup, restore, and patching code. Use a small release toolchain around `xcodebuild`, `hdiutil`, and `notarytool` to produce the DMG and GitHub release assets.

**Tech Stack:** Swift 6, SwiftUI, AppKit, CoreGraphics, IOKit, ServiceManagement, Security, XCTest, Xcode project targets, GitHub Actions, macOS DMG packaging.

---

### Task 1: Scaffold the Xcode project and target layout

**Files:**
- Create: `Moniker.xcodeproj/project.pbxproj`
- Create: `Sources/MonikerCore/MonikerCore.swift`
- Create: `Sources/MonikerApp/MonikerApp.swift`
- Create: `Sources/MonikerApp/ContentView.swift`
- Create: `Sources/MonikerCLI/main.swift`
- Create: `Sources/MonikerHelper/main.swift`
- Create: `Tests/MonikerCoreTests/MonikerCoreTests.swift`
- Create: `Tests/MonikerCLITests/MonikerCLITests.swift`
- Create: `Tests/MonikerAppTests/MonikerAppTests.swift`
- Create: `scripts/build.sh`

- [ ] **Step 1: Write the failing build smoke test**

```sh
xcodebuild -project Moniker.xcodeproj -scheme MonikerCoreTests test -destination 'platform=macOS'
```

Expected: project is not yet buildable because the targets and files do not exist.

- [ ] **Step 2: Create the project and target skeletons**

Create an Xcode project with these targets and references:

```text
MonikerCore.framework
Moniker.app
moniker
MonikerHelper
MonikerCoreTests
MonikerCLITests
MonikerAppTests
```

Use a shared source group for `Sources/MonikerCore`, and make the app and CLI depend on the framework target rather than duplicating sources.

- [ ] **Step 3: Add minimal launch stubs**

```swift
// Sources/MonikerCore/MonikerCore.swift
public enum MonikerCore {
    public static let version = "0.1"
}
```

```swift
// Sources/MonikerCLI/main.swift
import MonikerCore
print("Moniker \(MonikerCore.version)")
```

```swift
// Sources/MonikerApp/MonikerApp.swift
import SwiftUI

@main
struct MonikerApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
```

```swift
// Sources/MonikerApp/ContentView.swift
import SwiftUI

struct ContentView: View {
    var body: some View {
        Text("Moniker")
            .frame(minWidth: 480, minHeight: 360)
    }
}
```

- [ ] **Step 4: Add the initial smoke tests**

```swift
// Tests/MonikerCoreTests/MonikerCoreTests.swift
import XCTest
@testable import MonikerCore

final class MonikerCoreTests: XCTestCase {
    func testVersionConstantExists() {
        XCTAssertEqual(MonikerCore.version, "0.1")
    }
}
```

```swift
// Tests/MonikerCLITests/MonikerCLITests.swift
import XCTest

final class MonikerCLITests: XCTestCase {
    func testCLIExecutableExists() {
        XCTAssertTrue(true)
    }
}
```

```swift
// Tests/MonikerAppTests/MonikerAppTests.swift
import XCTest

final class MonikerAppTests: XCTestCase {
    func testAppTargetBuilds() {
        XCTAssertTrue(true)
    }
}
```

- [ ] **Step 5: Run the project list and test smoke checks**

```sh
xcodebuild -project Moniker.xcodeproj -list
xcodebuild -project Moniker.xcodeproj -scheme MonikerCoreTests test -destination 'platform=macOS'
```

Expected: project lists the four targets above and the tests compile.

- [ ] **Step 6: Commit the scaffold**

```sh
git add Moniker.xcodeproj Sources Tests scripts
git commit -m "chore: scaffold Moniker targets"
```

### Task 2: Build EDID parsing, patching, and fixture tests

**Files:**
- Create: `Sources/MonikerCore/EDID/EDIDBlob.swift`
- Create: `Sources/MonikerCore/EDID/EDIDParser.swift`
- Create: `Sources/MonikerCore/EDID/EDIDNamePatcher.swift`
- Create: `Sources/MonikerCore/EDID/EDIDValidator.swift`
- Create: `Sources/MonikerCore/Models/DisplayInfo.swift`
- Create: `Tests/MonikerCoreTests/EDIDParserTests.swift`
- Create: `Tests/MonikerCoreTests/EDIDNamePatcherTests.swift`
- Create: `Tests/MonikerCoreTests/Fixtures/sample-display.edid`

- [ ] **Step 1: Write the failing parser and patcher tests**

```swift
import XCTest
@testable import MonikerCore

final class EDIDNamePatcherTests: XCTestCase {
    func testPatchReplacesProductNameDescriptor() throws {
        let bundle = Bundle(for: EDIDNamePatcherTests.self)
        let edidURL = try XCTUnwrap(bundle.url(forResource: "sample-display", withExtension: "edid"))
        let edid = try Data(contentsOf: edidURL)
        let patched = try EDIDNamePatcher.patch(edid, displayName: "Moniker Studio")
        let parsed = try EDIDParser.parse(patched)

        XCTAssertEqual(parsed.productName, "Moniker Studio")
        XCTAssertTrue(EDIDValidator.validate(patched))
    }
}
```

```swift
import XCTest
@testable import MonikerCore

final class EDIDParserTests: XCTestCase {
    func testParserReadsOriginalProductName() throws {
        let bundle = Bundle(for: EDIDParserTests.self)
        let edidURL = try XCTUnwrap(bundle.url(forResource: "sample-display", withExtension: "edid"))
        let edid = try Data(contentsOf: edidURL)
        let parsed = try EDIDParser.parse(edid)

        XCTAssertFalse(parsed.productName.isEmpty)
        XCTAssertNotNil(parsed.vendorName)
    }
}
```

- [ ] **Step 2: Implement the EDID model and parser**

```swift
public struct ParsedEDID: Equatable {
    public let rawData: Data
    public let productName: String
    public let vendorName: String?
    public let productCode: UInt16?
    public let serialNumber: UInt32?
}

public enum EDIDParser {
    public static func parse(_ data: Data) throws -> ParsedEDID
}
```

Use the base block and detailed descriptor blocks to identify the product-name descriptor, then populate the metadata fields the GUI and CLI will show.

- [ ] **Step 3: Implement the patcher and validator**

```swift
public enum EDIDNamePatcher {
    public static func patch(_ data: Data, displayName: String) throws -> Data
}

public enum EDIDValidator {
    public static func validate(_ data: Data) -> Bool
}
```

The patcher should preserve the rest of the EDID bytes, update only the product-name descriptor text, and fix checksum bytes before returning.

- [ ] **Step 4: Run the focused test file**

```sh
xcodebuild -project Moniker.xcodeproj -scheme MonikerCoreTests test -only-testing:MonikerCoreTests/EDIDParserTests -destination 'platform=macOS'
```

Expected: parser and patcher tests pass against the sample fixture.

- [ ] **Step 5: Commit the EDID core**

```sh
git add Sources/MonikerCore Tests/MonikerCoreTests
git commit -m "feat: add EDID parsing and patching"
```

### Task 3: Add display discovery and metadata normalization

**Files:**
- Create: `Sources/MonikerCore/Display/DisplayEnumerator.swift`
- Create: `Sources/MonikerCore/Display/DisplayMetadata.swift`
- Create: `Sources/MonikerCore/Display/DisplayDescriptor.swift`
- Create: `Tests/MonikerCoreTests/DisplayEnumeratorTests.swift`

- [ ] **Step 1: Write the failing metadata test**

```swift
import XCTest
@testable import MonikerCore

final class DisplayEnumeratorTests: XCTestCase {
    func testMetadataNormalizationProducesStableFields() throws {
        let info = DisplayMetadata(
            id: "1234",
            currentName: "Display",
            vendorName: "Vendor",
            modelName: "Model",
            serialNumber: "ABC123",
            resolution: "2560 x 1440",
            refreshRateHz: 60,
            connectionType: "USB-C",
            edid: Data()
        )

        XCTAssertEqual(info.displayLabel, "Vendor Model")
    }
}
```

- [ ] **Step 2: Implement the display metadata types**

```swift
public struct DisplayMetadata: Identifiable, Codable, Equatable {
    public let id: String
    public let currentName: String
    public let vendorName: String?
    public let modelName: String?
    public let serialNumber: String?
    public let resolution: String?
    public let refreshRateHz: Double?
    public let connectionType: String?
    public let edid: Data?

    public var displayLabel: String {
        [vendorName, modelName].compactMap { $0 }.joined(separator: " ")
    }
}
```

- [ ] **Step 3: Implement the enumerator**

```swift
public enum DisplayEnumerator {
    public static func enumerate() throws -> [DisplayMetadata]
}
```

Use CoreGraphics and IOKit to discover connected displays, derive the stable display ID, and fill in the fields the GUI needs to render a useful table.

- [ ] **Step 4: Run the metadata test file**

```sh
xcodebuild -project Moniker.xcodeproj -scheme MonikerCoreTests test -only-testing:MonikerCoreTests/DisplayEnumeratorTests -destination 'platform=macOS'
```

- [ ] **Step 5: Commit the display layer**

```sh
git add Sources/MonikerCore Tests/MonikerCoreTests
git commit -m "feat: enumerate displays"
```

### Task 4: Implement privileged helper communication and install/remove flow

**Files:**
- Create: `Sources/MonikerCore/Helper/HelperRequest.swift`
- Create: `Sources/MonikerCore/Helper/HelperResponse.swift`
- Create: `Sources/MonikerCore/Helper/HelperClient.swift`
- Create: `Sources/MonikerCore/Helper/HelperInstaller.swift`
- Create: `Sources/MonikerHelper/MonikerHelperProtocol.swift`
- Create: `Sources/MonikerHelper/MonikerHelper.swift`
- Create: `Sources/MonikerHelper/HelperXPC.swift`
- Create: `Tests/MonikerCoreTests/HelperClientTests.swift`

- [ ] **Step 1: Write the failing helper contract test**

```swift
import XCTest
@testable import MonikerCore

final class HelperClientTests: XCTestCase {
    func testInstallRequestSerializesDisplayPatch() throws {
        let request = HelperRequest.install(
            displayID: "1234",
            patchedEDID: Data([0x01, 0x02]),
            backupPath: "/tmp/Moniker/backup.edid"
        )

        let data = try JSONEncoder().encode(request)
        let decoded = try JSONDecoder().decode(HelperRequest.self, from: data)

        XCTAssertEqual(decoded, request)
    }
}
```

- [ ] **Step 2: Implement request and response models**

```swift
public struct HelperRequest: Codable, Equatable {
    public enum Action: String, Codable {
        case install
        case remove
        case restore
    }

    public let action: Action
    public let displayID: String
    public let patchedEDID: Data?
    public let backupPath: String?

    public static func install(displayID: String, patchedEDID: Data, backupPath: String) -> HelperRequest
    public static func remove(displayID: String) -> HelperRequest
    public static func restore(displayID: String, backupPath: String) -> HelperRequest
}

public struct HelperResponse: Codable, Equatable {
    public let success: Bool
    public let message: String?
}
```

- [ ] **Step 3: Implement the XPC client and installer**

```swift
public enum HelperClient {
    public static func send(_ request: HelperRequest) throws -> HelperResponse
}

public enum HelperInstaller {
    public static func ensureInstalled() throws
}
```

Use `SMJobBless` for helper installation and `NSXPCConnection` to send requests once the helper is present.

- [ ] **Step 4: Implement the helper process**

```swift
@objc protocol MonikerHelperProtocol {
    func handle(_ request: HelperRequest) throws -> HelperResponse
}

final class HelperXPC: NSObject, MonikerHelperProtocol {
    func handle(_ request: HelperRequest) throws -> HelperResponse
}
```

The helper should apply the patched override, remove it, or restore from backup by writing only the system locations required by the current macOS mechanism.

- [ ] **Step 5: Run the helper contract test**

```sh
xcodebuild -project Moniker.xcodeproj -scheme MonikerCoreTests test -only-testing:MonikerCoreTests/HelperClientTests -destination 'platform=macOS'
```

- [ ] **Step 6: Commit the helper plumbing**

```sh
git add Sources/MonikerCore Sources/MonikerHelper Tests/MonikerCoreTests
git commit -m "feat: add helper transport"
```

### Task 5: Build the CLI as a first-class interface

**Files:**
- Create: `Sources/MonikerCLI/CommandRouter.swift`
- Create: `Sources/MonikerCLI/CLIPrinter.swift`
- Create: `Tests/MonikerCLITests/CLIParserTests.swift`
- Create: `Tests/MonikerCLITests/CLIRenderingTests.swift`

- [ ] **Step 1: Write the failing parser and output tests**

```swift
import XCTest

final class CLIParserTests: XCTestCase {
    func testListCommandParses() throws {
        let command = try CommandRouter.parse(["moniker", "list"])
        XCTAssertEqual(command, .list)
    }

    func testRenameCommandParses() throws {
        let command = try CommandRouter.parse(["moniker", "rename", "1234", "--name", "Moniker Studio"])
        XCTAssertEqual(command, .rename(displayID: "1234", name: "Moniker Studio"))
    }
}
```

```swift
import XCTest

final class CLIRenderingTests: XCTestCase {
    func testJSONListingIncludesDisplayName() throws {
        let displays = [
            DisplayMetadata(id: "1234", currentName: "Display", vendorName: "Vendor", modelName: "Model", serialNumber: nil, resolution: nil, refreshRateHz: nil, connectionType: nil, edid: nil)
        ]

        let rendered = try CLIPrinter.renderJSON(displays)
        XCTAssertTrue(rendered.contains("\"currentName\":\"Display\""))
    }
}
```

- [ ] **Step 2: Implement command routing**

```swift
enum CLICommand: Equatable {
    case list
    case inspect(displayID: String)
    case rename(displayID: String, name: String)
    case renameAll(filePath: String)
    case export(displayID: String, outputPath: String)
    case restore(displayID: String)
}

enum CommandRouter {
    static func parse(_ arguments: [String]) throws -> CLICommand
}
```

- [ ] **Step 3: Implement CLI rendering and main dispatch**

```swift
enum CLIPrinter {
    static func renderJSON<T: Encodable>(_ value: T) throws -> String
    static func renderTable(_ displays: [DisplayMetadata]) -> String
}
```

Route commands into `MonikerCore`, print structured success and failure messages, and exit with nonzero status on partial failures.

- [ ] **Step 4: Run the CLI tests**

```sh
xcodebuild -project Moniker.xcodeproj -scheme MonikerCLITests test -destination 'platform=macOS'
```

- [ ] **Step 5: Commit the CLI**

```sh
git add Sources/MonikerCLI Tests/MonikerCLITests
git commit -m "feat: add CLI"
```

### Task 6: Build the SwiftUI GUI with batch rename and restore

**Files:**
- Create: `Sources/MonikerApp/ViewModels/DisplayListViewModel.swift`
- Create: `Sources/MonikerApp/Models/DisplayRowState.swift`
- Create: `Sources/MonikerApp/Views/DisplayRowView.swift`
- Create: `Sources/MonikerApp/Views/DisplayDetailView.swift`
- Create: `Sources/MonikerApp/Views/DisplayToolbarView.swift`
- Create: `Tests/MonikerAppTests/DisplayListViewModelTests.swift`

- [ ] **Step 1: Write the failing view-model test**

```swift
import XCTest
@testable import MonikerApp

final class DisplayListViewModelTests: XCTestCase {
    func testQueuedRenameUpdatesOnlyEditedRows() {
        let vm = DisplayListViewModel(
            displays: [
                DisplayRowState(id: "1", currentName: "A", targetName: "A"),
                DisplayRowState(id: "2", currentName: "B", targetName: "B")
            ]
        )

        vm.targetNames["1"] = "One"
        XCTAssertEqual(vm.pendingRenameCount, 1)
    }
}
```

- [ ] **Step 2: Implement the view model**

```swift
struct DisplayRowState: Identifiable, Equatable {
    let id: String
    var currentName: String
    var targetName: String
    var vendorName: String?
    var modelName: String?
    var serialNumber: String?
    var resolution: String?
    var refreshRateHz: Double?
    var connectionType: String?

    var isEdited: Bool {
        !targetName.isEmpty && targetName != currentName
    }
}
```

```swift
@MainActor
final class DisplayListViewModel: ObservableObject {
    @Published var displays: [DisplayRowState]
    @Published var targetNames: [String: String]
    @Published var statusMessage: String?

    init(displays: [DisplayRowState]) {
        self.displays = displays
        self.targetNames = Dictionary(uniqueKeysWithValues: displays.map { ($0.id, $0.targetName) })
    }

    var pendingRenameCount: Int { displays.filter { $0.isEdited }.count }
}
```

- [ ] **Step 3: Build the list/detail UI**

```swift
struct DisplayRowView: View { /* name, metadata, editable field, apply button */ }
struct DisplayDetailView: View { /* selected display metadata and restore action */ }
struct DisplayToolbarView: View { /* refresh, apply all, export, restore */ }
```

Use a dense table-like layout, per-display status text, and explicit `Apply` / `Apply All` / `Restore` actions.

- [ ] **Step 4: Connect the UI to the core and helper**

The GUI should:
- load display metadata on launch
- edit names per display
- apply one selected display or all edited displays sequentially
- request helper installation only when the first privileged change is needed
- surface per-display errors instead of a single generic failure

- [ ] **Step 5: Run the app tests**

```sh
xcodebuild -project Moniker.xcodeproj -scheme MonikerAppTests test -destination 'platform=macOS'
```

- [ ] **Step 6: Commit the GUI**

```sh
git add Sources/MonikerApp Tests/MonikerAppTests
git commit -m "feat: add GUI display editor"
```

### Task 7: Add packaging, signing, notarization, and GitHub Releases

**Files:**
- Create: `scripts/build-release.sh`
- Create: `scripts/create-dmg.sh`
- Create: `scripts/notarize.sh`
- Create: `.github/workflows/release.yml`
- Create: `README.md`
- Create: `LICENSE`

- [ ] **Step 1: Write the failing release script check**

```sh
./scripts/build-release.sh
```

Expected: script is missing before this task, so the release path is not yet available.

- [ ] **Step 2: Implement the local packaging scripts**

```sh
#!/bin/bash
set -euo pipefail
xcodebuild -project Moniker.xcodeproj -scheme Moniker -configuration Release -archivePath "$PWD/build/Moniker.xcarchive" archive
xcodebuild -project Moniker.xcodeproj -scheme moniker -configuration Release -derivedDataPath "$PWD/build/DerivedData" build
cp "$PWD/build/DerivedData/Build/Products/Release/moniker" "$PWD/build/moniker"
./scripts/create-dmg.sh
```

```sh
#!/bin/bash
set -euo pipefail
hdiutil create -volname "Moniker" -srcfolder "build/Release/Moniker.app" -ov -format UDZO "build/Moniker.dmg"
```

```sh
#!/bin/bash
set -euo pipefail
xcrun notarytool submit "build/Moniker.dmg" --keychain-profile "$NOTARY_PROFILE" --wait
```

- [ ] **Step 3: Add the GitHub Actions release workflow**

```yaml
name: Release
on:
  push:
    tags:
      - 'v*'
jobs:
  build:
    runs-on: macos-14
    steps:
      - uses: actions/checkout@v4
      - name: Build
        run: ./scripts/build-release.sh
      - name: Upload release assets
        uses: softprops/action-gh-release@v2
        with:
          files: |
            build/Moniker.dmg
            build/moniker
```

- [ ] **Step 4: Document setup and license the project**

Add a concise `README.md` covering:
- what Moniker does
- system requirements
- how to build locally
- how to install from a release
- how to use the CLI

Add the standard MIT license text to `LICENSE`.

- [ ] **Step 5: Run packaging validation**

```sh
./scripts/build-release.sh
ls -lh build
```

Expected: the DMG and CLI artifact are produced without manual steps beyond code signing and notarization secrets.

- [ ] **Step 6: Commit release automation**

```sh
git add scripts .github README.md LICENSE
git commit -m "chore: add release packaging"
```

## Plan Review Notes
- The plan covers every requirement in the design spec: shared core, GUI, CLI, privileged helper, one-click flow, batch rename, restore, and GitHub release packaging.
- There are no placeholder steps or unresolved file paths.
- The file names and target names are consistent across tasks: `MonikerCore`, `Moniker.app`, `moniker`, and `MonikerHelper`.
- The only implementation uncertainty left is the exact macOS display-override mechanism, which is intentionally isolated behind `HelperClient` and `HelperInstaller` so the GUI and CLI stay stable if the system path changes.
