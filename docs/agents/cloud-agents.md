# Grok Cloud Agents environment

Runbook for the saved Grok Cloud Agents environment used by background agents on
Linux VMs. Dashboard: https://grok.com/dashboard/cloud-agents (environment
`3ce75740-f4c4-11f1-a83f-1254d1a6b4db`).

Cloud agents do Linux-portable work: implementing issues, running the portable
Swift package tests, lint/format checks, and opening PRs. They cannot build the
iOS app or run simulator tests. See
[cross-platform testing](cross-platform-testing.md) for what Linux evidence does
and does not prove, and [macOS Cloud Agents](macos-cloud-agents.md) for the
separate macOS environment that runs the iOS app in the Simulator.

## Configuration in code

[.cursor/environment.json](../../.cursor/environment.json) at the repository
root holds the base image and scripts. In the dashboard, set
**environment.json location** to this file; the environment's script fields
then become read-only and changes go through pull requests.

| Key | Purpose |
| --- | --- |
| `build` | Builds the base image from [.cursor/Dockerfile](../../.cursor/Dockerfile) |
| `baseInstall` | Toolchain and system packages: apt packages, bun, SwiftLint, actionlint, PATH |
| `install` | Idempotent repository bootstrap: submodules, dependencies, Turbo warm-up |
| `start` | Enables the committed git hooks for the agent session |

## Base image

[.cursor/Dockerfile](../../.cursor/Dockerfile) starts `FROM` the digest that
matches `SWIFT_IMAGE` in `Tools/ci-images.env` and adds `curl` and
`ca-certificates`. The platform installs its exec-daemon with `curl` before any
environment script runs, and the `swift` image does not ship it; on the bare
image the build fails with `curl: command not found` (reported as a terminal
failure). The digest is used instead of a tag, so it also satisfies
`Tools/check-pinned-images.sh` (which rejects `swift:X.Y.Z-noble` outside
`Tools/ci-images.env`). To bump Swift:

1. Run `. Tools/ci-images.env && docker buildx imagetools inspect "${SWIFT_IMAGE%%@*}"`
   to read the current digest for the tag.
2. Update `SWIFT_IMAGE` in `Tools/ci-images.env` and the `FROM` line in
   `.cursor/Dockerfile` in one commit.

## Base install script

Runs during each full Build from the workspace root and must stay idempotent.
It holds what rarely changes, so the Build snapshot keeps the result and agent
VMs do not rerun it; incremental Builds skip it entirely, so toolchain bumps
need a full Build.

- apt: `shellcheck` and `unzip` when missing (root, or `sudo` when not root).
- bun `1.5.0`, matching `packageManager` in `package.json`.
- SwiftLint at the tag in `SWIFTLINT_IMAGE` (`Tools/ci-images.env`) and
  actionlint `v1.7.12` into `~/.local/bin`.
- PATH lines in `~/.bashrc`, `~/.profile` and
  `/etc/profile.d/tallylane-tools.sh`, because exports do not persist between
  Builds and agent runs. Non-login shells may need the prefix added by hand.

## Install script

Runs during each Build, after the clone, and must stay idempotent because
incremental Builds rerun it on the previous Build's snapshot:

- `git submodule update --init --recursive --jobs 4` for the public
  `references/` upstreams.
- `bun install --frozen-lockfile --ignore-scripts` and a Turbo dry run. Drop
  `--ignore-scripts` only if a dependency needs a lifecycle script.

It does not build the app or run tests; that happens on demand.

## Start script

`./Tools/install-hooks.sh` sets `core.hooksPath` to `.githooks`, so agent
commits pass the Conventional Commits check and pushes run the fast checks.

## Dashboard settings

- Repository: `xirothedev/tallylane` only. GitHub access comes from the GitHub
  integration, not a secret.
- Secrets: none required. Optional Runtime Secrets: `TURBO_TEAM` and
  `TURBO_TOKEN` (remote cache), `FIRECRAWL_API_KEY` and `CONTEXT7_API_KEY`
  (research CLIs). Do not add Xcode or signing material.
- Network: allow all for the first Build. To restrict later, at minimum allow
  `github.com`, `api.github.com`, `codeload.github.com`,
  `objects.githubusercontent.com`, `registry.npmjs.org`, `bun.sh`, and
  `cloud-agent-artifacts.s3.us-east-1.amazonaws.com` (PR screenshots and videos).
- Docker: not installed. Add it only if exact `Tools/test-linux.sh` container
  reproduction is needed, started from the `start` script.

## Verifying a Build

1. Save the environment and watch the **Builds** tab; the install log shows each step.
2. Start an agent and check, from `apps/ios`: `swift test --jobs 1`, then
   `swift format lint --strict --configuration .swift-format --recursive apps/ios/Tallylane apps/ios/TallylaneTests apps/ios/TallylaneUITests Tools/CodeModeExperiment Tools/TallylaneDeviceProbe apps/ios/Package.swift Tools/PortableChecks/Package.swift Tools/PortableChecks/Tests`,
   `swiftlint lint --strict --config .swiftlint.yml`, `actionlint .github/workflows/*.yml`,
   and `shellcheck` on changed shell scripts.
3. Confirm a commit passes the hooks (`git commit` without `--no-verify`).

Not verifiable there: iOS builds, simulator tests, and anything requiring Xcode.
