# Moniker

Custom names for your macOS displays.

Moniker is a utility for macOS that allows you to rename your external displays. It works by generating and installing EDID overrides in `/Library/Displays/Contents/Resources/Overrides`, allowing the system to recognize your monitors by your preferred names.

## Features

- **GUI & CLI**: Easy-to-use desktop app and a powerful command-line interface.
- **Privileged Helper**: Securely handles system-level file modifications.
- **EDID Parsing**: Automatically extracts display metadata to generate correct overrides.
- **Safety First**: Supports backing up and restoring original display configurations.

## Requirements

- macOS 14.0 or later.
- Administrator privileges (required to install display overrides).

## Building from Source

```bash
# Clone the repository
git clone https://github.com/user/Moniker.git
cd Moniker

# Build the app and CLI
./scripts/build_and_run.sh build
./scripts/build_and_run.sh cli
```

The build artifacts will be located in `.build/DerivedData/Build/Products/`.

## Usage

### CLI

```bash
# List all connected displays
moniker list

# Rename a display
moniker rename "DISPLAY_ID" "New Name"
```

## Security

Moniker uses a privileged helper tool to write to system directories. The helper communicates over XPC and validates requests using JSON-encoded structures. For production use, ensure the app and helper are properly signed and notarized.

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.
