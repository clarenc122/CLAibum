#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
sdk="${MELT_SDK:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}"
out="$PWD/.build/playback-check"
mkdir -p "$out"
xcrun swiftc -sdk "$sdk" -swift-version 6 -DMELT_PORTABLE -DPLAYBACK_VERIFICATION \
  -parse-as-library -whole-module-optimization -num-threads 5 -Onone Sources/MELT/**/*.swift \
  Tests/PlaybackVerify.swift -o "$out/verify-playback"
"$out/verify-playback"
