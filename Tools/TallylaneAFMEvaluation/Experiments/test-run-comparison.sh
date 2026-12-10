#!/bin/zsh
# Tests run-comparison.sh with a fake xcrun and fake model executable. No model call,
# no compile, no inference. All files live in a new temp fixture directory; nothing
# outside it is touched or deleted (the fixture is left in place for inspection).
set -uo pipefail
HERE="${0:A:h}"
SCRIPT="$HERE/run-comparison.sh"
FIX=$(mktemp -d "${TMPDIR:-/tmp}/AFMRunnerTest-XXXXXX") || exit 1
echo "fixture: $FIX"
mkdir "$FIX/bin" "$FIX/out"

# Fake xcrun: writes a stub "comparison" executable to the -o path. The stub appends the
# batch number to $FIX/calls and behaves per STUB_* variables.
cat > "$FIX/bin/xcrun" <<EOF
#!/bin/sh
while [ \$# -gt 0 ]; do [ "\$1" = "-o" ] && out="\$2"; shift; done
[ -n "\${FAKE_BUILD_FAIL:-}" ] && { echo "fake build error" >&2; exit 65; }
cat > "\$out" <<'STUB'
#!/bin/sh
echo "\$1" >> "$FIX/calls"
[ "\${STUB_EXIT_BATCH:-}" = "\$1" ] && exit "\${STUB_EXIT_CODE:-1}"
[ "\${STUB_HANG_BATCH:-}" = "\$1" ] && sleep 20
echo '{"stub":true}'
exit 0
STUB
chmod +x "\$out"
EOF
chmod +x "$FIX/bin/xcrun"

pass=0; fail=0
check() { # name expected actual
  if [[ "$2" == "$3" ]]; then pass=$((pass+1)); echo "PASS $1 (got $3)"; else fail=$((fail+1)); echo "FAIL $1 expected $2 got $3"; fi
}
run() { # extra env assignments are exported by caller via env
  AFM_XCRUN="$FIX/bin/xcrun" AFM_BATCH_TIMEOUT="${T:-5}" TMPDIR="$FIX" zsh "$SCRIPT" "$@" > "$FIX/last.out" 2> "$FIX/last.err"
}

# 1. Full success exits 0 and runs batches 1,2,3 once each.
: > "$FIX/calls" ; run "$FIX/out/success"; check "success exit" 0 $?
check "success calls" "1 2 3" "$(tr '\n' ' ' < $FIX/calls | sed 's/ $//')"
check "success status" "complete: batches 1-3 exited 0" "$(tail -1 $FIX/out/success/status.txt)"

# 2. Nonzero failure in batch 2 propagates its code and stops (no batch 3).
: > "$FIX/calls"; STUB_EXIT_BATCH=2 STUB_EXIT_CODE=1 run "$FIX/out/fail"; check "failure exit" 1 $?
check "failure calls" "1 2" "$(tr '\n' ' ' < $FIX/calls | sed 's/ $//')"

# 3. Unavailable (exit 3) in batch 1 propagates 3 and stops.
: > "$FIX/calls"; STUB_EXIT_BATCH=1 STUB_EXIT_CODE=3 run "$FIX/out/unavail"; check "unavailable exit" 3 $?
check "unavailable calls" "1" "$(tr '\n' ' ' < $FIX/calls | sed 's/ $//')"

# 4. Timeout: batch 2 hangs, 1 s timeout -> exit 124, no batch 3.
: > "$FIX/calls"; T=1 STUB_HANG_BATCH=2 run "$FIX/out/timeout"; check "timeout exit" 124 $?
check "timeout calls" "1 2" "$(tr '\n' ' ' < $FIX/calls | sed 's/ $//')"

# 5. Existing output dir is refused, nothing in it changes, no model call.
mkdir "$FIX/out/existing"; echo keep > "$FIX/out/existing/sentinel"
: > "$FIX/calls"; run "$FIX/out/existing"; check "existing exit" 2 $?
check "existing contents" "sentinel" "$(ls $FIX/out/existing | tr '\n' ' ' | sed 's/ $//')"
check "existing sentinel" "keep" "$(cat $FIX/out/existing/sentinel)"
check "existing no calls" "0" "$(wc -l < $FIX/calls | tr -d ' ')"
# An existing regular file at the path is refused too.
echo f > "$FIX/out/afile"; run "$FIX/out/afile"; check "existing file exit" 2 $?; check "existing file intact" "f" "$(cat $FIX/out/afile)"

# 6. Missing parent: mkdir (no -p) fails; nothing created.
run "$FIX/nope/child"; check "missing parent exit" 2 $?; check "missing parent not created" "no" "$([[ -e $FIX/nope ]] && echo yes || echo no)"

# 7. Missing timeout binary fails before creating the output dir.
AFM_TIMEOUT="$FIX/bin/no-such-timeout" AFM_XCRUN="$FIX/bin/xcrun" TMPDIR="$FIX" zsh "$SCRIPT" "$FIX/out/notimeout" > /dev/null 2>&1; check "missing timeout exit" 127 $?
check "missing timeout no dir" "no" "$([[ -e $FIX/out/notimeout ]] && echo yes || echo no)"

# 8. Build failure propagates the build exit code, runs no batch.
: > "$FIX/calls"; FAKE_BUILD_FAIL=1 run "$FIX/out/buildfail"; check "build fail exit" 65 $?
check "build fail no calls" "0" "$(wc -l < $FIX/calls | tr -d ' ')"

# 9. Unwritable parent: mkdir fails.
mkdir "$FIX/ro"; chmod a-w "$FIX/ro"; run "$FIX/ro/child"; rc=$?; chmod u+w "$FIX/ro"
check "unwritable parent exit" 2 $rc

# 10. Missing argument.
run; check "no argument exit" 2 $?

echo "passed=$pass failed=$fail"
[[ $fail -eq 0 ]]
