#!/bin/zsh
# Builds the comparison runner once, then runs batches 1..3 strictly in sequence
# (21 synthetic on-device calls each, max 63). Each batch has a timeout (default 240 s),
# low priority, and its own new output files. Stops at the first batch that does not
# exit 0 and exits with that batch's code: 3 = model unavailable, 1 = experiment error,
# 124 = timeout, anything else = tool/start failure. A fully successful run exits 0.
# No retries, no background work.
#
# Usage: run-comparison.sh <new-output-dir>
#   The directory is created atomically with mkdir (no -p). The script fails if it
#   already exists or its parent is missing/unwritable, and never reuses or overwrites it.
#
# Test hooks (all optional; used only by test-run-comparison.sh with fake tools):
#   AFM_XCRUN (default xcrun), AFM_TIMEOUT (default timeout), AFM_BATCH_TIMEOUT (default 240)
set -uo pipefail
setopt noclobber

ROOT="${0:A:h:h:h:h}"
OUTD="${1:-}"
XCRUN="${AFM_XCRUN:-xcrun}"
TIMEOUT_BIN="${AFM_TIMEOUT:-timeout}"
BATCH_TIMEOUT="${AFM_BATCH_TIMEOUT:-240}"

[[ -n "$OUTD" && $# -eq 1 ]] || { echo "usage: $0 <new-output-dir>" >&2; exit 2; }
[[ "$BATCH_TIMEOUT" == <-> ]] || { echo "invalid AFM_BATCH_TIMEOUT" >&2; exit 2; }
# Check required tools before touching the filesystem, so a start failure leaves nothing.
for tool in "$XCRUN" "$TIMEOUT_BIN" nice mktemp; do
  command -v "$tool" > /dev/null 2>&1 || { echo "required tool not found: $tool" >&2; exit 127; }
done

# Atomic create: fails if the path exists (file, dir or symlink) or the parent is missing.
mkdir "$OUTD" || { echo "cannot create new output dir (exists or not writable): $OUTD" >&2; exit 2; }

log() {
  print -r -- "$1" >>| "$OUTD/status.txt" || { echo "cannot write status file" >&2; exit 74; }
  print -r -- "$1"
}

BUILD=$(mktemp -d "${TMPDIR:-/tmp}/AFMComparison-XXXXXX") || { log "mktemp failed"; exit 74; }
D="$ROOT/Tallylane/Domain"
nice -n 20 "$XCRUN" --sdk macosx swiftc -swift-version 6 -DDEBUG \
  -target arm64-apple-macos27.0 -Onone \
  "$D/Spending.swift" "$D/SyntheticDailyFeed.swift" "$D/SyntheticModelEvaluation.swift" \
  "$D/SyntheticFoundationModelExperiment.swift" \
  "$ROOT/Tools/TallylaneAFMEvaluation/Experiments/main.swift" \
  -o "$BUILD/comparison" 2> "$OUTD/build-stderr.txt"
code=$?
if [[ $code -ne 0 ]]; then log "build failed exit=$code"; exit $code; fi
[[ -x "$BUILD/comparison" ]] || { log "build produced no executable"; exit 1; }

for batch in 1 2 3; do
  start=$(date +%s)
  nice -n 20 "$TIMEOUT_BIN" "$BATCH_TIMEOUT" "$BUILD/comparison" $batch \
    > "$OUTD/batch$batch.json" 2> "$OUTD/batch$batch.stderr.txt"
  code=$?
  log "batch=$batch exit=$code wall_seconds=$(( $(date +%s) - start ))"
  if [[ $code -ne 0 ]]; then
    log "stopping after batch $batch (exit $code; 124 = timeout, 3 = model unavailable)"
    exit $code
  fi
done
log "complete: batches 1-3 exited 0"
exit 0
