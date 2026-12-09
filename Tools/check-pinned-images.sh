#!/usr/bin/env sh
# Fail when a container image is pinned outside the single source of truth.
set -eu

root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"

matches=$(
  grep -rn \
    --exclude-dir=.git --exclude-dir=DerivedData --exclude-dir=.build \
    --exclude-dir=node_modules --exclude-dir=LocalExports --exclude-dir=references \
    -E 'swift:[0-9]+\.[0-9]+(\.[0-9]+)?-noble|swiftlint:[0-9]+\.[0-9]+' . \
    | grep -v '^./Tools/ci-images.env:' || true
)

if [ -n "$matches" ]; then
  printf '%s\n' "$matches"
  echo "Move pinned images into Tools/ci-images.env (single source of truth)." >&2
  exit 1
fi