#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="$SCRIPT_DIR/build"
APP_NAME="NekoCursor"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
SOURCES=(
  "$SCRIPT_DIR/Sources/PetRig.swift"
  "$SCRIPT_DIR/Sources/PetAnimations.swift"
  "$SCRIPT_DIR/Sources/PetRenderer.swift"
  "$SCRIPT_DIR/Sources/PetAudio.swift"
  "$SCRIPT_DIR/Sources/main.swift"
)

rm -rf "$BUILD_DIR"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

echo "[1/5] Compiling native Swift binary (arm64 + x86_64 Universal)..."
SDK_PATH="$(xcrun --show-sdk-path)"
swiftc -O -sdk "$SDK_PATH" -target arm64-apple-macosx13.0 \
  "${SOURCES[@]}" -framework AppKit -framework CoreGraphics \
  -o "$BUILD_DIR/${APP_NAME}_arm64"

if swiftc -O -sdk "$SDK_PATH" -target x86_64-apple-macosx13.0 \
  "${SOURCES[@]}" -framework AppKit -framework CoreGraphics \
  -o "$BUILD_DIR/${APP_NAME}_x86_64" 2>/dev/null; then
  lipo -create -output "$APP_BUNDLE/Contents/MacOS/$APP_NAME" \
    "$BUILD_DIR/${APP_NAME}_arm64" "$BUILD_DIR/${APP_NAME}_x86_64"
  echo "  -> Built Universal binary (arm64 + x86_64)"
else
  cp "$BUILD_DIR/${APP_NAME}_arm64" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
  echo "  -> Built Apple Silicon (arm64) binary"
fi
rm -f "$BUILD_DIR/${APP_NAME}_arm64" "$BUILD_DIR/${APP_NAME}_x86_64"

echo "[2/5] Generating Retina App Icon (.icns)..."
ICONSET="$BUILD_DIR/AppIcon.iconset"
mkdir -p "$ICONSET"
"$APP_BUNDLE/Contents/MacOS/$APP_NAME" --icon "$BUILD_DIR/icon_1024.png"
for sz in 16 32 128 256 512; do
  sips -z $sz $sz "$BUILD_DIR/icon_1024.png" --out "$ICONSET/icon_${sz}x${sz}.png" >/dev/null
  dbl=$((sz * 2))
  sips -z $dbl $dbl "$BUILD_DIR/icon_1024.png" --out "$ICONSET/icon_${sz}x${sz}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET" "$BUILD_DIR/icon_1024.png"

echo "[3/5] Writing Info.plist..."
cat > "$APP_BUNDLE/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>zh_CN</string>
  <key>CFBundleExecutable</key>
  <string>NekoCursor</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>io.github.cklxx.nekocursor</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>NekoCursor</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
PLIST

echo "[4/5] Ad-hoc signing NekoCursor.app..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "[5/5] Packaging .zip and .dmg..."
(cd "$BUILD_DIR" && ditto -c -k --sequesterRsrc --keepParent "$APP_NAME.app" "$APP_NAME-macOS-Universal.zip")

DMG_STAGE="$BUILD_DIR/dmg_stage"
mkdir -p "$DMG_STAGE"
cp -R "$APP_BUNDLE" "$DMG_STAGE/"
ln -s /Applications "$DMG_STAGE/Applications"
hdiutil create -volname "$APP_NAME" -srcfolder "$DMG_STAGE" -ov -format UDZO "$BUILD_DIR/$APP_NAME-macOS-Universal.dmg" >/dev/null
rm -rf "$DMG_STAGE"

echo "Done! Artifacts:"
ls -lh "$BUILD_DIR/$APP_NAME-macOS-Universal.zip" "$BUILD_DIR/$APP_NAME-macOS-Universal.dmg"
file "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

if [[ "${1:-}" == "--run" ]]; then
  echo "Launching $APP_BUNDLE..."
  open "$APP_BUNDLE"
fi
