#!/usr/bin/env bash
# Enable the committed hooks in this clone.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

git config core.hooksPath .githooks
chmod +x .githooks/* 2>/dev/null || true

echo "Git hooks enabled: core.hooksPath=.githooks"
echo "Disable with: git config --unset core.hooksPath"