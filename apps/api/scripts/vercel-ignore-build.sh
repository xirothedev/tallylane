#!/usr/bin/env bash
set -eu

# Vercel skips a build on exit 0 and proceeds on exit 1.
case "${VERCEL_ENV:-}" in
  preview)
    if [[ -z "${VERCEL_GIT_PULL_REQUEST_ID:-}" ]]; then
      echo 'Skipping API previews outside a pull request.'
      exit 0
    fi
    ;;
  production) ;;
  *) exit 1 ;;
esac

cd "$(git rev-parse --show-toplevel)" || exit 1
base="${VERCEL_GIT_PREVIOUS_SHA:-}"
if [[ "$base" =~ ^[0-9a-f]{40}$ ]]; then
  if ! git cat-file -e "$base^{commit}" 2>/dev/null; then
    git fetch --no-tags --depth=1 origin "$base" || exit 1
  fi
elif [[ "$VERCEL_ENV" == preview ]]; then
  # Compare a first preview with the PR's branch point, including earlier commits.
  git fetch --no-tags --depth=50 origin main || exit 1
  if ! base=$(git merge-base HEAD FETCH_HEAD); then
    git fetch --no-tags --deepen=50 origin main || exit 1
    base=$(git merge-base HEAD FETCH_HEAD) || exit 1
  fi
else
  echo 'No previous production deployment is available for comparison.'
  exit 1
fi

if git diff --quiet "$base" HEAD -- +  apps/api packages/contracts package.json bun.lock bunfig.toml turbo.json +  ':(exclude)apps/api/README.md' ':(exclude)packages/contracts/README.md'; then
  echo 'No deployable API inputs changed. Skipping the Vercel build.'
  exit 0
fi

echo 'Deployable API inputs changed or could not be compared. Running the Vercel build.'
exit 1
