#!/usr/bin/env bash
# Offline tests for verify-frozen.sh on a temporary COPY of the repository's frozen evidence.
# The real checkout is only read. No build, no model, no network.
# Usage (from the repository root): Tools/FrozenEvidence/test-verify-frozen.sh
set -uo pipefail
ROOT=$PWD
[[ -f "$ROOT/Tools/FrozenEvidence/verify-frozen.sh" ]] || { echo "run from the repository root" >&2; exit 2; }
T=$(mktemp -d "${TMPDIR:-/tmp}/frozen-evidence-test-XXXXXX") || exit 1
pass=0; fail=0
check() { if [[ "$2" == "$3" ]]; then pass=$((pass+1)); echo "PASS $1"; else fail=$((fail+1)); echo "FAIL $1 expected=$2 got=$3"; fi; }

fresh() {
  rm -rf "$T/repo" && mkdir -p "$T/repo/Benchmarks/FoundationModels" "$T/repo/Tools"
  cp -R "$ROOT/Benchmarks/FoundationModels/v0001-2026-12-08" "$ROOT/Benchmarks/FoundationModels/v0002-2026-12-08" \
    "$T/repo/Benchmarks/FoundationModels/"
  cp -R "$ROOT/Tools/TallylaneAFMEvaluation" "$ROOT/Tools/FrozenEvidence" "$T/repo/Tools/"
  cp "$ROOT/.swiftlint.yml" "$T/repo/.swiftlint.yml"
}
verify() { (cd "$T/repo" && Tools/FrozenEvidence/verify-frozen.sh > "$T/out.txt" 2>&1); echo $?; }

fresh; check "unchanged copy passes" 0 "$(verify)"

fresh; printf ' ' >> "$T/repo/Tools/TallylaneAFMEvaluation/ClassificationV2/V2Scoring.swift"
check "edit to live frozen V2Scoring.swift fails" 1 "$(verify)"

fresh; printf ' ' >> "$T/repo/Benchmarks/FoundationModels/v0002-2026-12-08/source-snapshot/ClassificationV2/V2Scoring.swift"
check "edit to archived snapshot fails" 1 "$(verify)"

fresh; printf ' ' >> "$T/repo/Benchmarks/FoundationModels/v0001-2026-12-08/BENCHMARK.md"
check "edit to v0001 file fails" 1 "$(verify)"

fresh; rm "$T/repo/Tools/TallylaneAFMEvaluation/Holdout/HoldoutCases.swift"
check "deleted frozen file fails" 1 "$(verify)"

fresh; perl -pi -e 's#^(  - Tools/TallylaneAFMEvaluation/ClassificationV2/V2Scoring\.swift)$#$1\n  - Tools/TallylaneAFMEvaluation/RepetitionComparison/RepetitionComparison.swift#' "$T/repo/.swiftlint.yml"
grep -q "RepetitionComparison.swift" "$T/repo/.swiftlint.yml"; check "fixture: unfrozen exclusion inserted" 0 $?
check "excluding a non-frozen file fails" 1 "$(verify)"

fresh; perl -pi -e 's#^  - Tools/TallylaneAFMEvaluation/ClassificationV2/V2Scoring\.swift$#  - Tools/TallylaneAFMEvaluation/ClassificationV2#' "$T/repo/.swiftlint.yml"
check "excluding a whole directory fails (exact files only)" 1 "$(verify)"

echo "passed=$pass failed=$fail (temp copy in $T)"
[[ $fail -eq 0 ]]
