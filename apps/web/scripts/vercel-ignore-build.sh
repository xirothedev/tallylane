#!/usr/bin/env bash
set -euo pipefail

# Vercel skips a build on exit 0 and proceeds on exit 1.
case "${VERCEL_ENV:-}" in
  preview|production) ;;
  *) exit 1 ;;
esac

cd "$(git rev-parse --show-toplevel)" || exit 1

# Vercel can clone GitHub without configuring any Git remotes.
source_repository=$(git remote get-url origin 2>/dev/null || echo 'https://github.com/xirothedev/tallylane.git')
head=$(git rev-parse HEAD)

# Previews build only for open pull requests that target main.
if [[ "$VERCEL_ENV" == preview ]]; then
  decision=build
  if response=$(curl --fail --silent --show-error --max-time 10 \
    --header 'Accept: application/vnd.github+json' \
    "https://api.github.com/repos/xirothedev/tallylane/commits/$head/pulls" 2>/dev/null); then
    status=0
    printf '%s' "$response" | node -e '
      const head = process.argv[1];
      let pulls;
      try {
        pulls = JSON.parse(require("node:fs").readFileSync(0, "utf8"));
      } catch {
        process.exit(2);
      }
      if (!Array.isArray(pulls)) process.exit(2);
      process.exit(
        pulls.some((pr) => pr.state === "open" && pr.head.sha === head && pr.base.ref === "main")
          ? 0
          : 1
      );
    ' "$head" || status=$?
    if [[ "$status" -eq 1 ]]; then
      decision=skip
    fi
  fi
  if [[ "$decision" == skip ]]; then
    echo 'Skipping landing preview because no open pull request targets main.'
    exit 0
  fi
fi

base="${VERCEL_GIT_PREVIOUS_SHA:-}"
if [[ "$base" =~ ^[0-9a-f]{40}$ ]]; then
  if ! git cat-file -e "$base^{commit}" 2>/dev/null; then
    git fetch --no-tags --depth=1 "$source_repository" "$base" || exit 1
  fi
elif [[ "$VERCEL_ENV" == preview ]]; then
  # Fetch both sides so a shallow checkout has the PR's earlier commits.
  main_ref=refs/vercel/main
  git fetch --no-tags --depth=50 "$source_repository" "main:$main_ref" "$head" || exit 1
  if ! base=$(git merge-base "$head" "$main_ref"); then
    git fetch --no-tags --deepen=50 "$source_repository" "main:$main_ref" "$head" || exit 1
    base=$(git merge-base "$head" "$main_ref") || exit 1
  fi
else
  echo 'No previous production deployment is available for comparison.'
  exit 1
fi

if git diff --quiet "$base" HEAD -- \
  apps/web docs/handoffs/release-data.v1.json docs/handoffs/release-data.schema.v1.json \
  package.json bun.lock bunfig.toml turbo.json \
  ':(exclude)apps/web/README.md'; then
  echo 'No deployable landing inputs changed. Skipping the Vercel build.'
  exit 0
fi

echo 'Deployable landing inputs changed or could not be compared. Running the Vercel build.'
exit 1
