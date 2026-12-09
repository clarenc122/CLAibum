#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"

REBUILD_WEBUI=0
for arg in "$@"; do
  if [[ "$arg" == "--rebuild-webui" ]]; then
    REBUILD_WEBUI=1
  fi
done

if [[ "$REBUILD_WEBUI" -eq 1 || ! -f "Resources/WebUI/index.html" ]]; then
  if [[ -d "WebUI" ]] && command -v npm >/dev/null 2>&1; then
    print "Building WebUI..."
    [[ -d "WebUI/node_modules" ]] || npm --prefix WebUI install
    npm --prefix WebUI run build
    rm -rf Resources/WebUI
    mkdir -p Resources/WebUI
    cp -R WebUI/dist/. Resources/WebUI/
  fi
fi

MELT_BUILD_ROOT="${TMPDIR:-/tmp}/melt-native-build"
MELT_SDK="${MELT_SDK:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}"
mkdir -p "$MELT_BUILD_ROOT/cache"
export CLANG_MODULE_CACHE_PATH="$MELT_BUILD_ROOT/cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$MELT_BUILD_ROOT/cache"
swift build -Xswiftc -DMELT_PORTABLE --sdk "$MELT_SDK" --build-system native --disable-sandbox --scratch-path "$MELT_BUILD_ROOT/build" --cache-path "$MELT_BUILD_ROOT/cache" -c release
APP_NAME=CRYSTAL
mkdir -p "$APP_NAME.app/Contents/MacOS"
MELT_BINARY_DIR=$(swift build -Xswiftc -DMELT_PORTABLE --sdk "$MELT_SDK" --build-system native --disable-sandbox --scratch-path "$MELT_BUILD_ROOT/build" --cache-path "$MELT_BUILD_ROOT/cache" -c release --show-bin-path)
cp "$MELT_BINARY_DIR/MELT" "$APP_NAME.app/Contents/MacOS/MELT"
cp Info.plist "$APP_NAME.app/Contents/Info.plist"
mkdir -p "$APP_NAME.app/Contents/Resources"
cp -R Resources/. "$APP_NAME.app/Contents/Resources/"
cp Sources/MELT/Resources/sweep.html "$APP_NAME.app/Contents/Resources/sweep.html"
cp -R ThirdParty "$APP_NAME.app/Contents/Resources/ThirdParty"
rm -rf "$APP_NAME.app/Contents/_CodeSignature"
codesign --force --sign - "$APP_NAME.app"
print "Built $APP_NAME.app"
