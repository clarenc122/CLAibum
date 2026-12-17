#!/bin/zsh
MELT_SDK="${MELT_SDK:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}"
set -euo pipefail
cd "${0:A:h}"
MELT_VERIFY_ROOT="${TMPDIR:-/tmp}/melt-regression"
mkdir -p "$MELT_VERIFY_ROOT/cache"
xcrun swiftc -sdk "$MELT_SDK" -module-cache-path "$MELT_VERIFY_ROOT/cache" -DMELT_PORTABLE -parse-as-library Sources/MELT/Models.swift Sources/MELT/Player.swift Sources/MELT/Localization.swift Sources/MELT/DesignSystem.swift Sources/MELT/AuraField.swift Sources/MELT/CrystalOptics.swift Sources/MELT/Effects/ParticleFlow.swift Sources/MELT/MotionMath.swift Sources/MELT/IgnitionTimeline.swift Sources/MELT/ReferenceControls.swift Sources/MELT/PointerTracking.swift Sources/MELT/PortablePersistence.swift Sources/MELT/SoundLabDSP.swift Tests/RegressionVerify.swift -o "$MELT_VERIFY_ROOT/verify"
"$MELT_VERIFY_ROOT/verify" "$PWD/Resources/Demo/Glass Tides.wav"
