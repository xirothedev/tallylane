#!/usr/bin/env bash
# Builds and runs the fixed-case on-device evaluation on this Mac. One swiftc
# invocation, no xcodebuild, no Simulator, no device. Usage: run.sh [reps 1-5] [greedy|default]
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SRC="$ROOT/apps/ios/Tallylane/Domain"
OUT="${TMPDIR:-/tmp}/TallylaneAFMEvaluation"
os_version=$(sw_vers -productVersion)
os_major=${os_version%%.*}
if [ "$os_major" -lt 27 ]; then
  printf '{"onDeviceInferenceAttempted":false,"status":"osTooOld","productVersion":"%s"}\n' "$os_version"
  exit 0
fi
mkdir -p "$OUT"
nice -n 20 xcrun --sdk macosx swiftc -swift-version 6 -DDEBUG \
  -target arm64-apple-macos27.0 -Onone \
  "$SRC/Spending.swift" \
  "$SRC/SyntheticDailyFeed.swift" \
  "$SRC/SyntheticModelEvaluation.swift" \
  "$SRC/SyntheticFoundationModelExperiment.swift" \
  "$SRC/SyntheticFoundationModelExperiment+Report.swift" \
  "$SRC/SyntheticFoundationModelExperiment+JSON.swift" \
  "$SRC/SyntheticFoundationModelOnDeviceClient.swift" \
  "$ROOT/Tools/TallylaneAFMEvaluation/main.swift" \
  -o "$OUT/run"
"$OUT/run" "${1:-1}" "${2:-default}"
