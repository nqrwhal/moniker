# Moniker Design Spec

## Goal
Build **Moniker**, a standalone macOS app for renaming connected displays by modifying the display EDID/name metadata and applying the change system-wide in one click.

Moniker must ship as:
- a GUI app for interactive use
- a first-class CLI for scripted use
- a shared core library for all EDID and install logic
- a small privileged helper for the system-level apply/remove path
- notarized release artifacts distributed through GitHub Releases

The project is MIT licensed.

## Non-goals
- No dependency on Better Display or any other third-party display app.
- No generic display-management suite.
- No attempt to reimplement monitor tuning, scaling, or brightness features.
- No support for multiple operating systems.

## Product Shape
Moniker is a single codebase with three runtime surfaces:

1. `MonikerCore`
   - Shared library that handles display discovery, EDID parsing, name replacement, validation, backup generation, restore, and request assembly for the privileged helper.
2. `Moniker.app`
   - GUI for browsing attached displays, editing target names, and applying changes.
3. `moniker`
   - CLI with the same functional capabilities as the GUI.

The GUI and CLI both call into the same core API. They do not duplicate EDID logic.

## User Experience
### GUI
The GUI shows all connected displays in a list or table. Each display row includes:
- current display name
- vendor/model/serial when available
- resolution and refresh rate when available
- connection type when available
- hardware identifiers and EDID-derived metadata when available
- an editable field for the target display name

Actions:
- rename one display
- apply changes to all edited displays in sequence
- export raw EDID for inspection
- restore the previous name or override

The batch UI may present the operation as simultaneous, but the implementation must process displays one at a time so failures can be reported clearly and rollback can be handled deterministically.

### CLI
The CLI is first-class and should expose the same capability set:
- list displays
- inspect a display
- rename a display
- batch rename specified displays
- export EDID
- restore previous state

The CLI output should be structured enough to support automation. Human-readable defaults are fine, but JSON output should be available for scripted use.

## Data Flow
1. Enumerate connected displays.
2. Read the current EDID and derived metadata.
3. Locate the product-name descriptor or equivalent name-bearing field.
4. Patch the display name.
5. Validate the modified EDID.
6. Back up the original state.
7. Send the install request to the privileged helper.
8. Trigger display refresh or re-enumeration.
9. Report success or failure with per-display detail.

Restore is the inverse path: remove the override and reapply the original state from backup when available.

## Privileged Helper
Some display override operations may require privileges the main app should not hold directly. Moniker should use a small helper for:
- installing the custom display override
- removing the custom override
- restoring the previous state
- any file or system location writes that require authorization

The app should request authorization only when needed. If the system path can be changed without helper installation in a given macOS version, the helper can be a thin compatibility layer rather than a hard dependency. The shipped product must still support the one-click flow.

## Core Responsibilities
`MonikerCore` owns:
- display enumeration and metadata normalization
- EDID parsing
- product-name descriptor detection and replacement
- validation of the patched EDID
- backup and restore metadata
- command serialization for the helper
- shared result/error types used by both frontends

Core code must be deterministic and testable without the GUI.

## CLI Surface
Planned commands:
- `moniker list`
- `moniker inspect <display>`
- `moniker rename <display> --name "New Name"`
- `moniker rename-all --config <file>` or equivalent batch input form
- `moniker export <display> --out <path>`
- `moniker restore <display>`

The exact argument shape can be adjusted during implementation, but the command set should remain stable and mirror GUI behavior.

## GUI Surface
The GUI should favor a utilitarian, information-dense layout:
- a display list on the left or top
- a detail pane or inline inspector on the right
- editable name fields per display
- explicit `Apply`, `Apply All`, and `Restore` controls
- clear per-display status and error reporting

The GUI should not hide failures behind a single generic toast. Users need to know exactly which display applied successfully and which did not.

## Release And Packaging
Distribution requirements:
- GitHub Releases as the canonical release channel
- notarized `.dmg` for the GUI
- CLI included in the release artifact set, either bundled inside the app package or alongside the DMG contents
- release automation in CI for tagged builds

Release artifacts should preserve the ability to inspect, test, and use the CLI independently.

## Testing Strategy
Coverage should include:
- EDID parsing fixtures
- name replacement against sample EDIDs
- validation of malformed and well-formed inputs
- helper request serialization
- CLI command behavior
- core error mapping
- integration tests for the rename flow where the environment allows it

The core should be testable with fixture data without requiring a live display mutation on every test run.

## Risks
- The exact macOS mechanism for applying a renamed display may vary by OS version.
- Some displays may not expose a name-bearing descriptor in a consistent place.
- Helper authorization and notarization requirements may affect the final install path.

The implementation should isolate these risks behind the helper and core interfaces so the GUI and CLI remain stable even if the underlying system path changes.
