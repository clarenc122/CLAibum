#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"

APP_NAME="${APP_NAME:-CLAibum}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
ARCH="$(uname -m)"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist 2>/dev/null || echo '0.1.0')"

print "Building $APP_NAME v$VERSION ($ARCH)..."
APP_NAME="$APP_NAME" SIGN_IDENTITY="$SIGN_IDENTITY" ./build.sh "$@"

print "Running regression verification..."
./verify.sh

OUT_DIR="${OUT_DIR:-dist-release}"
rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"

STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/claibum-dmg.XXXXXX")"
RW_DMG="$(mktemp -u "${TMPDIR:-/tmp}/claibum-rw.XXXXXX.dmg")"
MOUNT_POINT=""

cleanup_dmg() {
  if [[ -n "$MOUNT_POINT" && -d "$MOUNT_POINT" ]]; then
    hdiutil detach "$MOUNT_POINT" >/dev/null 2>&1 || hdiutil detach "$MOUNT_POINT" -force >/dev/null 2>&1 || true
  fi
  rm -rf "$STAGE_DIR"
  rm -f "$RW_DMG"
}
trap cleanup_dmg EXIT

ditto "$APP_NAME.app" "$STAGE_DIR/$APP_NAME.app"
ln -s /Applications "$STAGE_DIR/Applications"

VERSIONED_ZIP="$OUT_DIR/${APP_NAME}-v${VERSION}-macos-${ARCH}.zip"
LATEST_ZIP="$OUT_DIR/${APP_NAME}-macos-${ARCH}.zip"
print "Creating ZIP archive for fast in-app auto-updates..."
ditto -c -k --sequesterRsrc --keepParent "$APP_NAME.app" "$VERSIONED_ZIP"
cp -f "$VERSIONED_ZIP" "$LATEST_ZIP"

VERSIONED_DMG="$OUT_DIR/${APP_NAME}-v${VERSION}-macos-${ARCH}.dmg"
LATEST_DMG="$OUT_DIR/${APP_NAME}-macos-${ARCH}.dmg"

print "Creating writable disk image for custom installer layout..."
if hdiutil create \
  -volname "$APP_NAME $VERSION" \
  -srcfolder "$STAGE_DIR" \
  -ov \
  -format UDRW \
  "$RW_DMG"; then
  MOUNT_POINT="$(hdiutil attach -readwrite -noverify -noautoopen "$RW_DMG" | sed -n 's|.*\(/Volumes/.*\)|\1|p' | tail -1)"
  if [[ -n "$MOUNT_POINT" && -d "$MOUNT_POINT" ]]; then
    mkdir -p "$MOUNT_POINT/.background"
    cp "Resources/dmg-background-light.png" "$MOUNT_POINT/.background/background.png"

    print "Applying Finder layout..."
    if ! osascript <<APPLESCRIPT
tell application "Finder"
  tell disk "$APP_NAME $VERSION"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set pathbar visible of container window to false
    set sidebar width of container window to 0
    set the bounds of container window to {200, 160, 960, 640}
    set vo to icon view options of container window
    set arrangement of vo to not arranged
    set icon size of vo to 128
    set text size of vo to 14
    set background picture of vo to file ".background:background.png"
    set position of item "$APP_NAME.app" of container window to {180, 235}
    set position of item "Applications" of container window to {590, 235}
    update without registering applications
    delay 1
    close
  end tell
end tell
APPLESCRIPT
    then
      print -u2 "Warning: Finder layout failed; continuing with a plain window."
    fi

    sleep 1
    cp "Resources/AppIcon.icns" "$MOUNT_POINT/.VolumeIcon.icns"
    if command -v SetFile >/dev/null 2>&1; then
      SetFile -a C "$MOUNT_POINT" || true
    fi

    sync
    hdiutil detach "$MOUNT_POINT" >/dev/null
    MOUNT_POINT=""

    print "Compressing disk image..."
    hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$VERSIONED_DMG"

    if [[ "$SIGN_IDENTITY" != "-" ]]; then
      print "Signing disk image with Developer ID..."
      codesign --force --timestamp --sign "$SIGN_IDENTITY" "$VERSIONED_DMG"
    fi

    if [[ -n "${APPLE_ID:-}" && -n "${APPLE_TEAM_ID:-}" && -n "${APPLE_APP_SPECIFIC_PASSWORD:-}" ]]; then
      print "Submitting DMG for Apple notarization..."
      xcrun notarytool submit "$VERSIONED_DMG" \
        --apple-id "$APPLE_ID" \
        --team-id "$APPLE_TEAM_ID" \
        --password "$APPLE_APP_SPECIFIC_PASSWORD" \
        --wait
      xcrun stapler staple "$VERSIONED_DMG"
      xcrun stapler validate "$VERSIONED_DMG"
    fi

    cp -f "$VERSIONED_DMG" "$LATEST_DMG"
  else
    print -u2 "Warning: Could not mount writable disk image; continuing with ZIP artifacts."
  fi
else
  print -u2 "Warning: hdiutil unavailable in current environment; continuing with ZIP artifacts."
fi

(
  cd "$OUT_DIR"
  FILES=(*.dmg(N) *.zip(N))
  shasum -a 256 "${FILES[@]}" > SHA256SUMS.txt
)

print "Release artifacts ready in $OUT_DIR:"
ls -lh "$OUT_DIR"
