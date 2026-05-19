#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
DERIVED_DATA="${ROOT_DIR}/.build/DerivedData"
APP_BUNDLE="${DERIVED_DATA}/Build/Products/Debug/Moniker.app"
APP_BIN="${APP_BUNDLE}/Contents/MacOS/Moniker"

kill_existing() {
    pgrep -x Moniker >/dev/null 2>&1 && pkill -x Moniker || true
}

build_app() {
    env DEVELOPER_DIR="${DEVELOPER_DIR}" \
        xcodebuild \
        -project "${ROOT_DIR}/Moniker.xcodeproj" \
        -scheme Moniker \
        -destination "platform=macOS" \
        -derivedDataPath "${DERIVED_DATA}" \
        CODE_SIGNING_ALLOWED=NO \
        CODE_SIGNING_REQUIRED=NO \
        build
}

launch_app() {
    open -n "${APP_BUNDLE}"
}

case "${1:-run}" in
    run)
        kill_existing
        build_app
        launch_app
        ;;
    build)
        build_app
        ;;
    cli)
        env DEVELOPER_DIR="${DEVELOPER_DIR}" \
            xcodebuild \
            -project "${ROOT_DIR}/Moniker.xcodeproj" \
            -scheme moniker \
            -destination "platform=macOS" \
            -derivedDataPath "${DERIVED_DATA}" \
            CODE_SIGNING_ALLOWED=NO \
            CODE_SIGNING_REQUIRED=NO \
            build
        ;;
    *)
        echo "Usage: $0 [run|build|cli]"
        exit 2
        ;;
esac
