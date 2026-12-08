#!/bin/zsh
# Builds and runs the fixed-case on-device evaluation on this Mac. One swiftc
# invocation, no xcodebuild, no Simulator, no device. Usage: run.sh [reps 1-5] [greedy|default]
set -euo pipefail
ROOT="${0:A:h:h:h}"
OUT="${TMPDIR:-/tmp}/TallylaneAFMEvaluation"
mkdir -p "$OUT"
nice -n 20 xcrun --sdk macosx swiftc -swift-version 6 -DDEBUG \
  -target arm64-apple-macos27.0 -Onone \
  "$ROOT/Tallylane/Domain/Spending.swift" \
  "$ROOT/Tallylane/Domain/SyntheticDailyFeed.swift" \
  "$ROOT/Tallylane/Domain/SyntheticModelEvaluation.swift" \
  "$ROOT/Tallylane/Domain/SyntheticFoundationModelExperiment.swift" \
  "$ROOT/Tallylane/Domain/SyntheticFoundationModelOnDeviceClient.swift" \
  "$ROOT/Tools/TallylaneAFMEvaluation/main.swift" \
  -o "$OUT/run"
"$OUT/run" "${1:-1}" "${2:-default}"
