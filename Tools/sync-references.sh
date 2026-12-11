#!/bin/sh
# Update every reference submodule to its upstream default branch.
set -eu
cd "$(dirname "$0")/.."
git submodule sync --recursive
git submodule update --init --recursive --remote
git status --short references
