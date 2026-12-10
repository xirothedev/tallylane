#!/bin/zsh
# Builds the paired-study runner once, records prompt/source/input hashes BEFORE any inference
# (a manifest mode that makes no model call), then runs repetitions 1 and 2 strictly in
# sequence (16 synthetic on-device calls each, max 32). Each step has a timeout (default
# 240 s), low priority and new output files. Fails closed: stops at the first step that does
# not exit 0 and exits with its code (3 unavailable/unsupported, 4 runtime error, 124 timeout).
# No retries, no background work.
#
# Usage: run-pairs.sh <new-output-dir>   (created with plain mkdir; must not exist)
# Test hooks (used only by test-run-pairs.sh): AFM_XCRUN, AFM_TIMEOUT, AFM_BATCH_TIMEOUT
set -uo pipefail
setopt noclobber

HERE="${0:A:h}"
OUTD="${1:-}"
XCRUN="${AFM_XCRUN:-xcrun}"
TIMEOUT_BIN="${AFM_TIMEOUT:-timeout}"
BATCH_TIMEOUT="${AFM_BATCH_TIMEOUT:-240}"

[[ -n "$OUTD" && $# -eq 1 ]] || { echo "usage: $0 <new-output-dir>" >&2; exit 2; }
[[ "$BATCH_TIMEOUT" == <-> ]] || { echo "invalid AFM_BATCH_TIMEOUT" >&2; exit 2; }
for tool in "$XCRUN" "$TIMEOUT_BIN" nice mktemp shasum python3; do
  command -v "$tool" > /dev/null 2>&1 || { echo "required tool not found: $tool" >&2; exit 127; }
done

mkdir "$OUTD" || { echo "cannot create new output dir (exists or not writable): $OUTD" >&2; exit 2; }

log() {
  print -r -- "$1" >>| "$OUTD/status.txt" || { echo "cannot write status file" >&2; exit 74; }
  print -r -- "$1"
}

SOURCES=(PairCases.swift PairScoring.swift PairModelClient.swift main.swift run-pairs.sh summarize.py)
for f in $SOURCES; do
  shasum -a 256 "$HERE/$f" >>| "$OUTD/frozen-sources.sha256" || { log "cannot hash $f"; exit 74; }
done
log "frozen sources hashed"

BUILD=$(mktemp -d "${TMPDIR:-/tmp}/AFMPairs-XXXXXX") || { log "mktemp failed"; exit 74; }
nice -n 20 "$XCRUN" --sdk macosx swiftc -swift-version 6 \
  -target arm64-apple-macos27.0 -Onone \
  "$HERE/PairCases.swift" "$HERE/PairScoring.swift" "$HERE/PairModelClient.swift" \
  "$HERE/main.swift" -o "$BUILD/pairs" 2> "$OUTD/build-stderr.txt"
code=$?
if [[ $code -ne 0 ]]; then log "build failed exit=$code"; exit $code; fi
[[ -x "$BUILD/pairs" ]] || { log "build produced no executable"; exit 1; }

# Pre-inference manifest: hashes of prompt and every input. Makes no model call.
nice -n 20 "$TIMEOUT_BIN" "$BATCH_TIMEOUT" "$BUILD/pairs" manifest \
  > "$OUTD/inputs-manifest.json" 2> "$OUTD/manifest.stderr.txt"
code=$?
log "manifest exit=$code"
if [[ $code -ne 0 ]]; then exit $code; fi

finish=0
for rep in 1 2; do
  start=$(date +%s)
  nice -n 20 "$TIMEOUT_BIN" "$BATCH_TIMEOUT" "$BUILD/pairs" $rep \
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
( cd "$OUTD" && shasum -a 256 -- inputs-manifest.json rep*.json rep*.stderr.txt build-stderr.txt \
    manifest.stderr.txt frozen-sources.sha256 $( [[ -f summary.json ]] && echo summary.json ) ) \
    >>| "$OUTD/outputs.sha256" || { log "cannot hash outputs"; exit 74; }
if [[ $finish -eq 0 ]]; then log "complete: repetitions 1-2 exited 0"; fi
exit $finish
