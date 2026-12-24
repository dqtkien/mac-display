#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="release"
if [[ "${1:-}" == "--debug" ]]; then
    CONFIG="debug"
fi

echo "Building MacDisplay (${CONFIG})..."
cd "${ROOT_DIR}"
swift build -c "${CONFIG}" --product MacDisplay

BIN_DIR="$(swift build -c "${CONFIG}" --show-bin-path)"
EXECUTABLE="${BIN_DIR}/MacDisplay"
APP_DIR="${ROOT_DIR}/build/MacDisplay.app"
CONTENTS_DIR="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

rm -rf "${APP_DIR}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

cp "${EXECUTABLE}" "${MACOS_DIR}/MacDisplay"
chmod +x "${MACOS_DIR}/MacDisplay"

ICON_SRC="${ROOT_DIR}/Resources/AppIcon.icns"
ICON_PLIST_ENTRY=""
if [[ -f "${ICON_SRC}" ]]; then
    cp "${ICON_SRC}" "${RESOURCES_DIR}/AppIcon.icns"
    ICON_PLIST_ENTRY="    <key>CFBundleIconFile</key>
    <string>AppIcon</string>"
fi

cat > "${CONTENTS_DIR}/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>MacDisplay</string>
    <key>CFBundleDisplayName</key>
    <string>MacDisplay</string>
    <key>CFBundleIdentifier</key>
    <string>com.macdisplay.app</string>
    <key>CFBundleExecutable</key>
    <string>MacDisplay</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
${ICON_PLIST_ENTRY}
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
PLIST

echo "Ad-hoc signing ${APP_DIR}..."
codesign --force --deep --options runtime --sign - "${APP_DIR}"
touch "${APP_DIR}"

echo "Built: ${APP_DIR}"
