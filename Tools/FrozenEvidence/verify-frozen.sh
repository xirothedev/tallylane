#!/usr/bin/env bash
# Verifies that frozen Foundation Models benchmark evidence is byte-for-byte unchanged, and that
# every path excluded from SwiftLint as frozen evidence is covered by one of these manifests.
# Read-only: no build, no model, no network. Works with sha256sum (Linux) or shasum (macOS).
# Usage (from the repository root): Tools/FrozenEvidence/verify-frozen.sh
set -euo pipefail

if command -v sha256sum > /dev/null 2>&1; then
  check() { sha256sum --check --strict --quiet "$@"; }
elif command -v shasum > /dev/null 2>&1; then
  check() { shasum -a 256 --check --strict --quiet "$@"; }
else
  echo "no sha256sum or shasum found" >&2
  exit 127
fi

[[ -f .swiftlint.yml && -d Benchmarks/FoundationModels ]] || {
  echo "run from the repository root" >&2
  exit 2
}

failures=0
covered=$(mktemp)
trap 'rm -f "$covered"' EXIT

# Directory manifests: paths are relative to the manifest's own directory.
for dir in Benchmarks/FoundationModels/v0001-2026-12-08 Benchmarks/FoundationModels/v0002-2026-12-08; do
  if (cd "$dir" && check SHA256SUMS); then
    echo "OK   $dir/SHA256SUMS"
  else
    echo "FAIL $dir/SHA256SUMS" >&2
    failures=$((failures + 1))
  fi
  sed -E 's#^[0-9a-f]{64}  (\./)?#'"$dir"'/#' "$dir/SHA256SUMS" >> "$covered"
done

# FROZEN.txt manifests: first line is a header; paths are relative to the repository root.
for frozen in Tools/TallylaneAFMEvaluation/ClassificationV2/FROZEN.txt \
  Tools/TallylaneAFMEvaluation/Holdout/FROZEN.txt \
  Tools/TallylaneAFMEvaluation/InjectionPairs/FROZEN.txt; do
  if grep -E '^[0-9a-f]{64}  ' "$frozen" | check -; then
    echo "OK   $frozen"
  else
    echo "FAIL $frozen" >&2
    failures=$((failures + 1))
  fi
  grep -E '^[0-9a-f]{64}  ' "$frozen" | sed -E 's#^[0-9a-f]{64}  ##' >> "$covered"
done

# Every SwiftLint exclusion listed under the frozen-evidence marker must be a checksummed file.
# The marker block ends at the first line that is not a list item.
in_block=0
while IFS= read -r line; do
  if [[ "$line" == *"FROZEN-EVIDENCE-EXCLUSIONS-BEGIN"* ]]; then in_block=1; continue; fi
  if [[ "$line" == *"FROZEN-EVIDENCE-EXCLUSIONS-END"* ]]; then in_block=0; continue; fi
  [[ $in_block -eq 1 ]] || continue
  path=$(sed -E 's/^[[:space:]]*-[[:space:]]*//' <<< "$line")
  [[ -n "$path" ]] || continue
  if grep -Fxq -- "$path" "$covered"; then
    echo "OK   lint exclusion is checksummed: $path"
  else
    echo "FAIL lint exclusion is not a checksummed frozen file: $path" >&2
    failures=$((failures + 1))
  fi
done < .swiftlint.yml

if [[ $failures -ne 0 ]]; then
  echo "frozen evidence check failed: $failures problem(s)" >&2
  exit 1
fi
echo "frozen evidence unchanged"
