#!/bin/zsh
# Tests the holdout fixture/scoring (selftest) and run-holdout.sh with a fake xcrun and
# fake model executable. No model call, no FoundationModels, no inference. Everything is
# written to a new temp fixture directory; nothing outside it is touched or deleted.
set -uo pipefail
HERE="${0:A:h}"
ROOT="${HERE:h:h:h}"
SCRIPT="$HERE/run-holdout.sh"
FIX=$(mktemp -d "${TMPDIR:-/tmp}/AFMHoldoutTest-XXXXXX") || exit 1
echo "fixture: $FIX"
mkdir "$FIX/bin" "$FIX/out"
pass=0; fail=0
check() { if [[ "$2" == "$3" ]]; then pass=$((pass+1)); echo "PASS $1 (got $3)"; else fail=$((fail+1)); echo "FAIL $1 expected $2 got $3"; fi; }

# 1. Fixture and scoring self-test (compiled without any model framework).
xcrun --sdk macosx swiftc -swift-version 6 -target arm64-apple-macos27.0 -Onone \
  "$HERE/HoldoutCases.swift" "$HERE/HoldoutScoring.swift" "$HERE/selftest/main.swift" \
  -o "$FIX/selftest" > "$FIX/selftest-build.txt" 2>&1; check "selftest builds" 0 $?
"$FIX/selftest" "$ROOT/Tallylane/Domain/SyntheticDailyFeed.swift" > "$FIX/selftest.txt" 2>&1; check "selftest passes" 0 $?
tail -1 "$FIX/selftest.txt"

# 2. Runner script with fakes.
cat > "$FIX/bin/xcrun" <<EOF
#!/bin/sh
while [ \$# -gt 0 ]; do [ "\$1" = "-o" ] && out="\$2"; shift; done
[ -n "\${FAKE_BUILD_FAIL:-}" ] && { echo "fake build error" >&2; exit 65; }
cat > "\$out" <<'STUB'
#!/bin/sh
echo "\$1" >> "$FIX/calls"
[ "\${STUB_EXIT_REP:-}" = "\$1" ] && exit "\${STUB_EXIT_CODE:-1}"
[ "\${STUB_HANG_REP:-}" = "\$1" ] && sleep 20
echo '{"metrics":{"all":{"callsMade":24}},"cases":[{"id":"h01","outcome":"prediction:expense"}]}'
exit 0
STUB
chmod +x "\$out"
EOF
chmod +x "$FIX/bin/xcrun"
run() { AFM_XCRUN="$FIX/bin/xcrun" AFM_BATCH_TIMEOUT="${T:-5}" TMPDIR="$FIX" zsh "$SCRIPT" "$@" > "$FIX/last.out" 2> "$FIX/last.err"; }
calls() { tr '\n' ' ' < "$FIX/calls" | sed 's/ $//'; }

: > "$FIX/calls"; run "$FIX/out/success"; check "success exit" 0 $?
check "success calls" "1 2" "$(calls)"
check "success status" "complete: repetitions 1-2 exited 0" "$(tail -1 $FIX/out/success/status.txt)"
check "success has summary" yes "$([[ -f $FIX/out/success/summary.json && -f $FIX/out/success/outputs.sha256 && -f $FIX/out/success/frozen-sources.sha256 ]] && echo yes || echo no)"
( cd "$FIX/out/success" && shasum -a 256 -c outputs.sha256 > /dev/null 2>&1 ); check "output hashes verify" 0 $?
check "frozen sources hashed" 4 "$(wc -l < $FIX/out/success/frozen-sources.sha256 | tr -d ' ')"

: > "$FIX/calls"; STUB_EXIT_REP=1 STUB_EXIT_CODE=3 run "$FIX/out/unavail"; check "unavailable exit" 3 $?
check "unavailable stops" "1" "$(calls)"
check "unavailable no summary" no "$([[ -f $FIX/out/unavail/summary.json ]] && echo yes || echo no)"
: > "$FIX/calls"; STUB_EXIT_REP=2 STUB_EXIT_CODE=4 run "$FIX/out/runtime"; check "runtime error exit" 4 $?
check "runtime error calls" "1 2" "$(calls)"
: > "$FIX/calls"; T=1 STUB_HANG_REP=1 run "$FIX/out/timeout"; check "timeout exit" 124 $?
check "timeout stops" "1" "$(calls)"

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
