#!/bin/zsh
# Builds the holdout runner once, then runs repetitions 1 and 2 strictly in sequence
# (24 synthetic on-device calls each, max 48). Each repetition has its own timeout
# (default 240 s), low priority, and new output files. Fails closed: stops at the first
# repetition that does not exit 0 and exits with its code (3 unavailable/unsupported,
# 4 runtime error, 124 timeout, others = tool failure). No retries, no background work.
# Records SHA-256 of the frozen sources before any inference and of every output at the end.
#
# Usage: run-holdout.sh <new-output-dir>   (created with plain mkdir; must not exist)
# Test hooks (used only by test-run-holdout.sh): AFM_XCRUN, AFM_TIMEOUT, AFM_BATCH_TIMEOUT
set -uo pipefail
setopt noclobber

HERE="${0:A:h}"
OUTD="${1:-}"
XCRUN="${AFM_XCRUN:-xcrun}"
TIMEOUT_BIN="${AFM_TIMEOUT:-timeout}"
BATCH_TIMEOUT="${AFM_BATCH_TIMEOUT:-240}"

[[ -n "$OUTD" && $# -eq 1 ]] || { echo "usage: $0 <new-output-dir>" >&2; exit 2; }
[[ "$BATCH_TIMEOUT" == <-> ]] || { echo "invalid AFM_BATCH_TIMEOUT" >&2; exit 2; }
for tool in "$XCRUN" "$TIMEOUT_BIN" nice mktemp shasum; do
  command -v "$tool" > /dev/null 2>&1 || { echo "required tool not found: $tool" >&2; exit 127; }
done

mkdir "$OUTD" || { echo "cannot create new output dir (exists or not writable): $OUTD" >&2; exit 2; }

log() {
  print -r -- "$1" >>| "$OUTD/status.txt" || { echo "cannot write status file" >&2; exit 74; }
  print -r -- "$1"
}

SOURCES=(HoldoutCases.swift HoldoutScoring.swift HoldoutModelClient.swift main.swift)
for f in $SOURCES; do
  shasum -a 256 "$HERE/$f" >>| "$OUTD/frozen-sources.sha256" || { log "cannot hash $f"; exit 74; }
done
log "frozen sources hashed"

BUILD=$(mktemp -d "${TMPDIR:-/tmp}/AFMHoldout-XXXXXX") || { log "mktemp failed"; exit 74; }
nice -n 20 "$XCRUN" --sdk macosx swiftc -swift-version 6 \
  -target arm64-apple-macos27.0 -Onone \
  "$HERE/HoldoutCases.swift" "$HERE/HoldoutScoring.swift" "$HERE/HoldoutModelClient.swift" \
  "$HERE/main.swift" -o "$BUILD/holdout" 2> "$OUTD/build-stderr.txt"
code=$?
if [[ $code -ne 0 ]]; then log "build failed exit=$code"; exit $code; fi
[[ -x "$BUILD/holdout" ]] || { log "build produced no executable"; exit 1; }

finish=0
for rep in 1 2; do
  start=$(date +%s)
  nice -n 20 "$TIMEOUT_BIN" "$BATCH_TIMEOUT" "$BUILD/holdout" $rep \
    > "$OUTD/rep$rep.json" 2> "$OUTD/rep$rep.stderr.txt"
  code=$?
  log "rep=$rep exit=$code wall_seconds=$(( $(date +%s) - start ))"
  if [[ $code -ne 0 ]]; then
    log "stopping after rep $rep (exit $code; 124 = timeout, 3 = unavailable, 4 = runtime error)"
    finish=$code
    break
  fi
done

if [[ $finish -eq 0 ]]; then
  python3 "$HERE/summarize.py" "$OUTD" || { log "summarize failed"; finish=75; }
fi
# Hash every output file written so far (status.txt excluded: it is still being appended).
( cd "$OUTD" && shasum -a 256 -- rep*.json rep*.stderr.txt build-stderr.txt frozen-sources.sha256 \
    $( [[ -f summary.json ]] && echo summary.json ) ) >>| "$OUTD/outputs.sha256" \
  || { log "cannot hash outputs"; exit 74; }
if [[ $finish -eq 0 ]]; then log "complete: repetitions 1-2 exited 0"; fi
exit $finish
