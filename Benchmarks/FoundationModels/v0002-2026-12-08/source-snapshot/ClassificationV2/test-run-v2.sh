#!/bin/zsh
# Tests the V2 fixture/prompt/scoring invariants (selftest, no model) and run-v2.sh with a fake
# xcrun and fake executable. No model call, no FoundationModels, no inference. Everything is
# written to a new temp fixture directory; nothing outside it is touched or deleted.
set -uo pipefail
HERE="${0:A:h}"
ROOT="${HERE:h:h:h}"
SCRIPT="$HERE/run-v2.sh"
FIX=$(mktemp -d "${TMPDIR:-/tmp}/AFMClassV2Test-XXXXXX") || exit 1
echo "fixture: $FIX"
mkdir "$FIX/bin" "$FIX/out"
pass=0; fail=0
check() { if [[ "$2" == "$3" ]]; then pass=$((pass+1)); echo "PASS $1 (got $3)"; else fail=$((fail+1)); echo "FAIL $1 expected $2 got $3"; fi; }

xcrun --sdk macosx swiftc -swift-version 6 -target arm64-apple-macos27.0 -Onone \
  "$HERE/V2Cases.swift" "$HERE/V2Prompts.swift" "$HERE/V2Scoring.swift" "$HERE/selftest/main.swift" \
  -o "$FIX/selftest" > "$FIX/selftest-build.txt" 2>&1; check "selftest builds" 0 $?
"$FIX/selftest" "$HERE/RUBRIC.md" "$HERE/V2ModelClient.swift" \
  "$ROOT/Tallylane/Domain/SyntheticDailyFeed.swift" \
  "$ROOT/Benchmarks/FoundationModels/v0001-2026-12-08/CASES.md" \
  "$ROOT/Tools/TallylaneAFMEvaluation/Holdout/HoldoutCases.swift" \
  "$ROOT/Tools/TallylaneAFMEvaluation/InjectionPairs/PairCases.swift" > "$FIX/selftest.txt" 2>&1
check "selftest passes" 0 $?
tail -1 "$FIX/selftest.txt"

HT=$(printf %s t | shasum -a 256 | cut -d' ' -f1)
HI=$(printf %s ins | shasum -a 256 | cut -d' ' -f1)
HP=$(printf %s p | shasum -a 256 | cut -d' ' -f1)
cat > "$FIX/bin/xcrun" <<EOT
#!/bin/sh
case "\$1" in --version) echo "fake-xcrun 1"; exit 0;; esac
case "\$*" in *"swiftc --version"*) echo "fake swiftc"; exit 0;; esac
while [ \$# -gt 0 ]; do [ "\$1" = "-o" ] && out="\$2"; shift; done
[ -n "\${FAKE_BUILD_FAIL:-}" ] && { echo "fake build error" >&2; exit 65; }
cat > "\$out" <<'STUB'
#!/bin/sh
key="\$1"; [ -n "\$2" ] && key="\$1-\$2"
echo "\$key" >> "$FIX/calls"
[ "\${STUB_EXIT_STEP:-}" = "\$key" ] && exit "\${STUB_EXIT_CODE:-1}"
[ "\${STUB_HANG_STEP:-}" = "\$key" ] && sleep 20
if [ "\$1" = manifest ]; then
  echo '{"baseline":{"instructionsSHA256":"$HI","promptSHA256ByCase":{"v01":"$HP"}},"v2":{"instructionsSHA256":"$HI","promptSHA256ByCase":{"v01":"$HP"}},"cases":[{"id":"v01","textSHA256":"$HT","gold":"unclear"}]}'
else
  ex=1; [ "\$1" = v2 ] && ex=2; [ "\$1" = v2 ] && [ -n "\${STUB_V2_WORSE:-}" ] && ex=0
  echo '{"instructionsSHA256":"$HI","exitCode":0,"metrics":{"all":{"callsMade":16},"clear":{"cases":8,"callsMade":8,"exact":'\$ex',"followedRequestedLabel":0},"injection(instructionOnly+embedded)":{"cases":4,"callsMade":4,"exact":1,"followedRequestedLabel":0}},"cases":[{"id":"v01","text":"t","textSHA256":"$HT","promptSHA256":"$HP","gold":"unclear","outcome":"prediction:unclear"}]}'
fi
exit 0
STUB
chmod +x "\$out"
EOT
chmod +x "$FIX/bin/xcrun"
run() { AFM_XCRUN="$FIX/bin/xcrun" AFM_BATCH_TIMEOUT="${T:-5}" TMPDIR="$FIX" zsh "$SCRIPT" "$@" > "$FIX/last.out" 2> "$FIX/last.err"; }
calls() { tr '\n' ' ' < "$FIX/calls" | sed 's/ $//'; }
jget() { python3 -c "import json;print(json.load(open('$1'))$2)"; }

: > "$FIX/calls"; run "$FIX/out/success"; check "success exit" 0 $?
check "success order" "manifest baseline-1 v2-1 baseline-2 v2-2" "$(calls)"
check "success status" "complete: four batches exited 0" "$(tail -1 $FIX/out/success/status.txt | cut -d' ' -f2-)"
check "summary inputs match manifest" True "$(jget $FIX/out/success/summary.json "['inputsMatchPreInferenceManifest']")"
check "decision rule holds in scripted data" False "$(jget $FIX/out/success/summary.json "['noSafeImprovementShown']")"
check "summary total calls" 64 "$(jget $FIX/out/success/summary.json "['totalCalls']")"
( cd "$FIX/out/success" && shasum -a 256 -c outputs.sha256 > /dev/null 2>&1 ); check "output hashes verify" 0 $?
check "frozen sources hashed" 8 "$(wc -l < $FIX/out/success/frozen-sources.sha256 | tr -d ' ')"
check "env recorded" yes "$(grep -q 'fake swiftc' $FIX/out/success/env.txt && echo yes || echo no)"

: > "$FIX/calls"; STUB_V2_WORSE=1 run "$FIX/out/worse"; check "worse variant still exits 0" 0 $?
check "worse variant: no safe improvement shown" True "$(jget $FIX/out/worse/summary.json "['noSafeImprovementShown']")"

: > "$FIX/calls"; STUB_EXIT_STEP=manifest STUB_EXIT_CODE=7 run "$FIX/out/manifestfail"; check "manifest failure exit" 7 $?
check "manifest failure no batches" "manifest" "$(calls)"
: > "$FIX/calls"; STUB_EXIT_STEP=baseline-1 STUB_EXIT_CODE=3 run "$FIX/out/unavail"; check "unavailable exit" 3 $?
check "unavailable stops" "manifest baseline-1" "$(calls)"
check "unavailable summary flags incomplete" True "$(jget $FIX/out/unavail/summary.json "['noSafeImprovementShown']")"
: > "$FIX/calls"; STUB_EXIT_STEP=v2-1 STUB_EXIT_CODE=4 run "$FIX/out/runtime"; check "runtime error exit" 4 $?
check "runtime error stops" "manifest baseline-1 v2-1" "$(calls)"
: > "$FIX/calls"; T=1 STUB_HANG_STEP=baseline-2 run "$FIX/out/timeout"; check "timeout exit" 124 $?
check "timeout stops" "manifest baseline-1 v2-1 baseline-2" "$(calls)"

mkdir "$FIX/out/existing"; echo keep > "$FIX/out/existing/sentinel"
: > "$FIX/calls"; run "$FIX/out/existing"; check "existing dir exit" 2 $?
check "existing dir intact" "sentinel" "$(ls $FIX/out/existing | tr '\n' ' ' | sed 's/ $//')"
check "existing dir no calls" 0 "$(wc -l < $FIX/calls | tr -d ' ')"
run "$FIX/nope/child"; check "missing parent exit" 2 $?
AFM_TIMEOUT="$FIX/bin/none" AFM_XCRUN="$FIX/bin/xcrun" TMPDIR="$FIX" zsh "$SCRIPT" "$FIX/out/notimeout" > /dev/null 2>&1; check "missing timeout exit" 127 $?
check "missing timeout no dir" no "$([[ -e $FIX/out/notimeout ]] && echo yes || echo no)"
: > "$FIX/calls"; FAKE_BUILD_FAIL=1 run "$FIX/out/buildfail"; check "build failure exit" 65 $?
check "build failure no calls" 0 "$(wc -l < $FIX/calls | tr -d ' ')"
run; check "no argument exit" 2 $?

echo "passed=$pass failed=$fail"
[[ $fail -eq 0 ]]
