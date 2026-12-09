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
trap 'rm -rf "$STAGE_DIR"' EXIT

ditto "$APP_NAME.app" "$STAGE_DIR/$APP_NAME.app"
ln -s /Applications "$STAGE_DIR/Applications"

VERSIONED_DMG="$OUT_DIR/${APP_NAME}-v${VERSION}-macos-${ARCH}.dmg"
LATEST_DMG="$OUT_DIR/${APP_NAME}-macos-${ARCH}.dmg"

print "Creating compressed macOS disk image..."
hdiutil create \
  -volname "$APP_NAME $VERSION" \
  -srcfolder "$STAGE_DIR" \
  -ov \
  -format UDZO \
  -imagekey zlib-level=9 \
  "$VERSIONED_DMG"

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

(
  cd "$OUT_DIR"
  shasum -a 256 "$(basename "$VERSIONED_DMG")" "$(basename "$LATEST_DMG")" > SHA256SUMS.txt
)

print "Release artifacts ready in $OUT_DIR:"
ls -lh "$OUT_DIR"
