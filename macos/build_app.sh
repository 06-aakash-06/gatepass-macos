#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP="$DIR/Gatepass.app"
BUILD="$DIR/build"
CACHE="${SWIFT_MODULE_CACHE:-/tmp/swift-module-cache}"

mkdir -p "$BUILD" "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "[1/4] Generating custom AppIcon.icns..."
swiftc -O -module-cache-path "$CACHE" "$DIR/macos/generate_icon.swift" -o "$BUILD/generate_icon"
"$BUILD/generate_icon" "$BUILD/Gatepass.iconset"
"$DIR/.venv/bin/python3" -c '
import struct, sys
from pathlib import Path
iconset = Path(sys.argv[1])
out = Path(sys.argv[2])
chunks = []
for ostype, fname in [
    (b"icp4", "icon_16x16.png"),
    (b"icp5", "icon_32x32.png"),
    (b"icp6", "icon_32x32@2x.png"),
    (b"ic07", "icon_128x128.png"),
    (b"ic13", "icon_128x128@2x.png"),
    (b"ic08", "icon_256x256.png"),
    (b"ic14", "icon_256x256@2x.png"),
    (b"ic09", "icon_512x512.png"),
    (b"ic10", "icon_512x512@2x.png"),
]:
    data = (iconset / fname).read_bytes()
    chunks.append(ostype + struct.pack(">I", len(data) + 8) + data)
body = b"".join(chunks)
out.write_bytes(b"icns" + struct.pack(">I", len(body) + 8) + body)
' "$BUILD/Gatepass.iconset" "$APP/Contents/Resources/AppIcon.icns"

echo "[2/4] Compiling Gatepass SwiftUI binary..."
swiftc -O -module-cache-path "$CACHE" \
  -framework AppKit \
  -framework SwiftUI \
  -framework ServiceManagement \
  "$DIR/macos/ThemeAndModels.swift" \
  "$DIR/macos/TicketView.swift" \
  "$DIR/macos/BackendBridge.swift" \
  "$DIR/macos/DialogsAndForms.swift" \
  "$DIR/macos/MenuBarMain.swift" \
  -o "$APP/Contents/MacOS/Gatepass"

echo "[3/4] Writing Info.plist..."
cat <<'EOF' > "$APP/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
"http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>Gatepass</string>
    <key>CFBundleDisplayName</key>
    <string>Gatepass</string>
    <key>CFBundleIdentifier</key>
    <string>com.example.gatepass.app</string>
    <key>CFBundleVersion</key>
    <string>5.1.0</string>
    <key>CFBundleShortVersionString</key>
    <string>5.1</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleExecutable</key>
    <string>Gatepass</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
</dict>
</plist>
EOF

echo "[4/4] Ad-hoc signing Gatepass.app..."
codesign --force --deep --sign - "$APP"
codesign --verify --verbose=2 "$APP"
echo "Built & signed: $APP"
