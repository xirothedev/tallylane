#!/usr/bin/env bash
# Compiles and runs (1) the RepetitionComparison synthetic selftest and (2) the reproduction of the
# frozen v0002 V2Scoring.differingIDs hazards, built from the UNCHANGED frozen sources.
# Two swiftc compiles, low priority, sequential. No FoundationModels, no model call, no network.
# Writes only to a new mktemp directory; never modifies the sources it reads.
# macOS: uses `xcrun --sdk macosx swiftc` (needs an approved resource slot on the shared Mac).
# Linux CI: uses `swiftc` from the pinned Swift image (see .github/workflows/ci.yml).
set -uo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
V2="$(dirname "$HERE")/ClassificationV2"
FIX=$(mktemp -d "${TMPDIR:-/tmp}/RepetitionComparison-XXXXXX") || exit 1
echo "fixture: $FIX"
if command -v xcrun > /dev/null 2>&1; then
  SWIFTC=(xcrun --sdk macosx swiftc)
else
  SWIFTC=(swiftc)
fi
pass=0
fail=0
check() {
  if [[ "$2" == "$3" ]]; then
    pass=$((pass + 1)); echo "PASS $1"
  else
    fail=$((fail + 1)); echo "FAIL $1 expected=$2 got=$3"
  fi
}

nice -n 20 "${SWIFTC[@]}" -swift-version 6 -Onone -module-cache-path "$FIX/module-cache" \
  "$HERE/RepetitionComparison.swift" "$HERE/selftest/main.swift" -o "$FIX/selftest" \
  > "$FIX/selftest-build.txt" 2>&1
check "selftest builds" 0 $?
"$FIX/selftest" > "$FIX/selftest.txt" 2>&1
check "selftest passes" 0 $?
tail -1 "$FIX/selftest.txt"

nice -n 20 "${SWIFTC[@]}" -swift-version 6 -Onone -module-cache-path "$FIX/module-cache" \
  "$V2/V2Cases.swift" "$V2/V2Scoring.swift" "$HERE/repro-frozen-differingIDs/main.swift" \
  -o "$FIX/repro" > "$FIX/repro-build.txt" 2>&1
check "repro builds against unchanged frozen sources" 0 $?
out=$("$FIX/repro" order 2>&1)
check "frozen: different order hides disagreement" "order: []" "$out"
out=$("$FIX/repro" longer 2>&1)
check "frozen: extra case in longer repetition ignored" "longer: []" "$out"
"$FIX/repro" shorter > "$FIX/repro-shorter.txt" 2>&1
code=$?
trapped=1
if [[ $code -ne 0 ]] && grep -q "Index out of range" "$FIX/repro-shorter.txt"; then trapped=0; fi
check "frozen: shorter repetition traps" 0 "$trapped"
echo "shorter exit code: $code"

# Show build diagnostics when anything failed, so CI logs explain the failure.
if [[ $fail -ne 0 ]]; then
  for f in "$FIX"/*.txt; do echo "--- $f"; cat "$f"; done
fi
echo "passed=$pass failed=$fail (outputs kept in $FIX)"
[[ $fail -eq 0 ]]
