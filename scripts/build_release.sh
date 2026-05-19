#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${ROOT_DIR}/build"
RELEASE_DIR="${BUILD_DIR}/Release"
DMG_PATH="${BUILD_DIR}/Moniker.dmg"

# Cleanup
rm -rf "${BUILD_DIR}"
mkdir -p "${RELEASE_DIR}"

echo "--- Building Moniker ---"
xcodebuild \
    -project "${ROOT_DIR}/Moniker.xcodeproj" \
    -scheme Moniker \
    -configuration Release \
    -derivedDataPath "${BUILD_DIR}/DerivedData" \
    -destination "platform=macOS" \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    clean build

echo "--- Building moniker CLI ---"
xcodebuild \
    -project "${ROOT_DIR}/Moniker.xcodeproj" \
    -scheme moniker \
    -configuration Release \
    -derivedDataPath "${BUILD_DIR}/DerivedData" \
    -destination "platform=macOS" \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    build

# Copy artifacts to release directory
PRODUCTS_DIR="${BUILD_DIR}/DerivedData/Build/Products/Release"
cp -R "${PRODUCTS_DIR}/Moniker.app" "${RELEASE_DIR}/"
cp "${PRODUCTS_DIR}/moniker" "${RELEASE_DIR}/"

echo "--- Creating DMG ---"
hdiutil create \
    -volname "Moniker" \
    -srcfolder "${RELEASE_DIR}" \
    -ov \
    -format UDZO \
    "${DMG_PATH}"

echo "--- Release build complete: ${DMG_PATH} ---"
ls -lh "${DMG_PATH}"
