#!/bin/zsh
# Assembles MediaConverter.app from the SwiftPM build (no Xcode on this machine).
#   scripts/build-app.sh [debug|release]
set -e
cd "$(dirname "$0")/.."
CONFIG="${1:-release}"
SCRATCH="/private/var/folders/zq/d9jdy1794ws7zl4dznc4zwwh0000gn/T/opencode/app-build"

swift build -c "$CONFIG" --scratch-path "$SCRATCH"
BIN="$SCRATCH/$CONFIG/PermuteClone"
[[ -x "$BIN" ]] || { echo "missing $BIN"; exit 1; }

APP="dist/MediaConverter.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>            <string>Media Converter</string>
  <key>CFBundleDisplayName</key>     <string>Media Converter</string>
  <key>CFBundleIdentifier</key>      <string>local.clone.media-converter</string>
  <key>CFBundleExecutable</key>      <string>PermuteClone</string>
  <key>CFBundlePackageType</key>     <string>APPL</string>
  <key>CFBundleShortVersionString</key> <string>0.1.0</string>
  <key>CFBundleVersion</key>         <string>1</string>
  <key>LSMinimumSystemVersion</key>  <string>14.0</string>
  <key>NSHighResolutionCapable</key> <true/>
  <key>NSPrincipalClass</key>        <string>NSApplication</string>
</dict>
</plist>
PLIST

cp "$BIN" "$APP/Contents/MacOS/PermuteClone"
codesign --force --sign - "$APP" 2>/dev/null || true
echo "built $PWD/$APP — open it with: open $APP"
