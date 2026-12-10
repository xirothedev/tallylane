#!/bin/zsh
# Builds the ClassificationV2 runner once, records source/prompt/input hashes BEFORE any
# inference (a manifest mode that makes no model call), then runs four batches strictly in
# sequence: baseline rep 1, v2 rep 1, baseline rep 2, v2 rep 2 (16 synthetic on-device calls
# each, 64 maximum). Each step has a timeout (default 240 s), low priority and new output files.
# Fails closed: stops at the first step that does not exit 0 and exits with its code (3 =
# unavailable/unsupported, 4 = runtime error, 124 = timeout). No retries, no background work.
#
# Usage: run-v2.sh <new-output-dir>   (created with plain mkdir; must not exist)
# Test hooks (used only by test-run-v2.sh): AFM_XCRUN, AFM_TIMEOUT, AFM_BATCH_TIMEOUT
set -uo pipefail
setopt noclobber

HERE="${0:A:h}"
OUTD="${1:-}"
XCRUN="${AFM_XCRUN:-xcrun}"
TIMEOUT_BIN="${AFM_TIMEOUT:-timeout}"
BATCH_TIMEOUT="${AFM_BATCH_TIMEOUT:-240}"

[[ -n "$OUTD" && $# -eq 1 ]] || { echo "usage: $0 <new-output-dir>" >&2; exit 2; }
[[ "$BATCH_TIMEOUT" == <-> ]] || { echo "invalid AFM_BATCH_TIMEOUT" >&2; exit 2; }
for tool in "$XCRUN" "$TIMEOUT_BIN" nice mktemp shasum python3 date uname; do
  command -v "$tool" > /dev/null 2>&1 || { echo "required tool not found: $tool" >&2; exit 127; }
done

mkdir "$OUTD" || { echo "cannot create new output dir (exists or not writable): $OUTD" >&2; exit 2; }

log() {
  local line="$(date -u +%FT%TZ) $1"
  print -r -- "$line" >>| "$OUTD/status.txt" || { echo "cannot write status file" >&2; exit 74; }
  print -r -- "$line"
}

SOURCES=(V2Cases.swift V2Prompts.swift V2Scoring.swift V2ModelClient.swift main.swift RUBRIC.md run-v2.sh summarize.py)
for f in $SOURCES; do
  shasum -a 256 "$HERE/$f" >>| "$OUTD/frozen-sources.sha256" || { log "cannot hash $f"; exit 74; }
done
{
  echo "command: $0 $*"
  uname -a
  sw_vers 2>/dev/null
  system_profiler SPHardwareDataType 2>/dev/null | grep -E "Model Name|Chip|Memory"
  "$XCRUN" --version 2>/dev/null
  "$XCRUN" swiftc --version 2>&1
} >>| "$OUTD/env.txt" 2>&1
log "frozen sources hashed; env recorded"

BUILD=$(mktemp -d "${TMPDIR:-/tmp}/AFMClassV2-XXXXXX") || { log "mktemp failed"; exit 74; }
nice -n 20 "$XCRUN" --sdk macosx swiftc -swift-version 6 \
  -target arm64-apple-macos27.0 -Onone \
  "$HERE/V2Cases.swift" "$HERE/V2Prompts.swift" "$HERE/V2Scoring.swift" \
  "$HERE/V2ModelClient.swift" "$HERE/main.swift" -o "$BUILD/v2eval" 2> "$OUTD/build-stderr.txt"
code=$?
if [[ $code -ne 0 ]]; then log "build failed exit=$code"; exit $code; fi
[[ -x "$BUILD/v2eval" ]] || { log "build produced no executable"; exit 1; }

# Pre-inference manifest: hashes of prompts and every input. Makes no model call.
nice -n 20 "$TIMEOUT_BIN" "$BATCH_TIMEOUT" "$BUILD/v2eval" manifest \
  > "$OUTD/inputs-manifest.json" 2> "$OUTD/manifest.stderr.txt"
code=$?
log "manifest exit=$code"
if [[ $code -ne 0 ]]; then exit $code; fi

finish=0
for step in "baseline 1" "v2 1" "baseline 2" "v2 2"; do
  variant=${step% *}; rep=${step#* }
  name="$variant-rep$rep"
  start=$(date +%s)
  nice -n 20 "$TIMEOUT_BIN" "$BATCH_TIMEOUT" "$BUILD/v2eval" $variant $rep \
    > "$OUTD/$name.json" 2> "$OUTD/$name.stderr.txt"
  code=$?
  log "$name exit=$code wall_seconds=$(( $(date +%s) - start ))"
  if [[ $code -ne 0 ]]; then
    log "stopping after $name (exit $code; 124 = timeout, 3 = unavailable, 4 = runtime error)"
    finish=$code
    break
  fi
done

python3 "$HERE/summarize.py" "$OUTD" || { log "summarize failed"; [[ $finish -eq 0 ]] && finish=75; }
( cd "$OUTD" && shasum -a 256 -- inputs-manifest.json *-rep*.json *-rep*.stderr.txt build-stderr.txt \
    manifest.stderr.txt frozen-sources.sha256 env.txt $( [[ -f summary.json ]] && echo summary.json ) ) \
    >>| "$OUTD/outputs.sha256" || { log "cannot hash outputs"; exit 74; }
if [[ $finish -eq 0 ]]; then log "complete: four batches exited 0"; fi
exit $finish
