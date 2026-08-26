# Moniker

Custom names for your macOS displays, microphones, and cameras.

Moniker is a utility for macOS that lets you rename your external displays by generating and installing EDID overrides in `/Library/Displays/Contents/Resources/Overrides`, so the system recognizes your monitors by your preferred names. It can also give a Studio Display's microphone (and any other input device) a custom name that shows up system-wide.

## Features

- **GUI & CLI**: Easy-to-use desktop app and a full command-line interface.
- **Real display names**: Reads the same names macOS shows, including installed overrides and raw EDID.
- **Administrator Authorization**: Uses the standard macOS administrator prompt for system-level file modifications.
- **Backups & Restore**: Every display rename is backed up and reversible with one command.
- **Microphone naming**: Creates a persistent, system-wide named input for any microphone (see below for how this works).
- **Keychain-backed admin**: Optionally store the administrator password once so renames never prompt again.
- **Safety First**: Refuses ambiguous overrides, never toggles the built-in display, and verifies results after applying.

## Requirements

- macOS 14.0 or later (built and tested on macOS 26).
- Administrator privileges (required to install display overrides).

## Building from Source

```bash
git clone https://github.com/nqrwhal/moniker.git
cd Moniker

./scripts/build_and_run.sh build   # GUI app
./scripts/build_and_run.sh cli     # CLI
```

Build artifacts land in `.build/DerivedData/Build/Products/Debug/`.

## Usage

### Displays

```bash
# List all connected displays with their IDs
moniker list

# Inspect one display in detail (EDID, override status, identity)
moniker inspect <display-id>

# Rename a display (prompts for administrator authorization)
moniker rename <display-id> --name "New Name"

# Undo a rename and restore the previous state
moniker restore <display-id>

# Export the raw EDID of a display
moniker export <display-id> --out display.edid
```

Display renames take effect when macOS re-reads the override; Moniker forces a
reconnect for external displays automatically, and tells you when a replug or
reboot is still needed (for example for the built-in panel).

### Microphones

```bash
# List microphones with stable IDs
moniker devices

# Rename a microphone (e.g. a Studio Display's built-in mic)
moniker rename-device <device-id> --name "Studio Left Mic"

# Undo a microphone rename
moniker restore-device <device-id>
```

**How microphone naming works.** macOS does not allow renaming a hardware audio
device (Core Audio rejects it outright). The supported alternative — the same
mechanism Audio MIDI Setup uses — is a *public aggregate device*: Moniker
creates a persistent, system-wide input under your chosen name that carries the
audio of the underlying microphone. Every app (Zoom, FaceTime, Meet, …) lists
it. The original device entry also remains listed; that is a macOS limitation
and cannot be removed. Restoring removes the aggregate cleanly. Camera renaming
is not supported — macOS has no mechanism for it.

### Skipping the password prompt

Display renames normally show the administrator password prompt for every
operation. You can store the password once in your login keychain instead:

```bash
moniker auth save     # prompts once (input hidden), stores in the keychain
moniker auth status   # shows whether a password is stored
moniker auth forget   # removes it immediately
```

With a password stored, `moniker rename` / `moniker restore` and the app's
rename actions run without any prompt. Notes:

- The password is passed to `osascript` on standard input, never as a command
  line argument, so it does not leak through process listings.
- The Keychain entry is readable by the binary that saved it; the first time a
  *different* Moniker binary (app vs. CLI) reads it, macOS asks for a one-time
  keychain confirmation where you can choose "Always Allow".
- If the stored password stops being valid, Moniker detects the failure,
  deletes the stored copy, and falls back to the normal administrator prompt.

## Security

Moniker requests administrator authorization through the standard macOS
security prompt before writing display overrides. Override files are generated
locally and installed with root ownership and read-only permissions for
non-administrator users. Microphone renames use only public Core Audio APIs and
require no elevated privileges.

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.
