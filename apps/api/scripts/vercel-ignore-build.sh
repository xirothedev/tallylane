#!/usr/bin/env bash
set -euo pipefail

# Vercel skips a build on exit 0 and proceeds on exit 1.
case "${VERCEL_ENV:-}" in
  preview|production) ;;
  *) exit 1 ;;
esac

cd "$(git rev-parse --show-toplevel)" || exit 1
if [[ "$VERCEL_ENV" == preview && -z "${VERCEL_GIT_PULL_REQUEST_ID:-}" ]]; then
  # The ignored build step can omit the PR ID even on GitHub PR deployments.
  head=$(git rev-parse HEAD)
  if ! curl --fail --silent --show-error --max-time 10 \
    --header 'Accept: application/vnd.github+json' \
    "https://api.github.com/repos/xirothedev/tallylane/commits/$head/pulls" |
    node -e '
      const pulls = JSON.parse(require("node:fs").readFileSync(0, "utf8"));
      process.exit(pulls.some((pr) => pr.state === "open" && pr.head.sha === process.argv[1]) ? 0 : 1);
    ' "$head"; then
    echo 'Skipping API preview because no open pull request could be confirmed.'
    exit 0
  fi
fi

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
