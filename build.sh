#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
MELT_BUILD_ROOT="${TMPDIR:-/tmp}/melt-native-build"
MELT_SDK="${MELT_SDK:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}"
mkdir -p "$MELT_BUILD_ROOT/cache"
export CLANG_MODULE_CACHE_PATH="$MELT_BUILD_ROOT/cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$MELT_BUILD_ROOT/cache"
swift build -Xswiftc -DMELT_PORTABLE --sdk "$MELT_SDK" --build-system native --disable-sandbox --scratch-path "$MELT_BUILD_ROOT/build" --cache-path "$MELT_BUILD_ROOT/cache" -c release
mkdir -p MELT.app/Contents/MacOS
MELT_BINARY_DIR=$(swift build -Xswiftc -DMELT_PORTABLE --sdk "$MELT_SDK" --build-system native --disable-sandbox --scratch-path "$MELT_BUILD_ROOT/build" --cache-path "$MELT_BUILD_ROOT/cache" -c release --show-bin-path)
cp "$MELT_BINARY_DIR/MELT" MELT.app/Contents/MacOS/MELT
cp Info.plist MELT.app/Contents/Info.plist
mkdir -p MELT.app/Contents/Resources
cp -R Resources/. MELT.app/Contents/Resources/
cp Sources/MELT/Resources/sweep.html MELT.app/Contents/Resources/sweep.html
cp -R ThirdParty MELT.app/Contents/Resources/ThirdParty
codesign --force --sign - MELT.app
print 'Built MELT.app'
