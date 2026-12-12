# Cross-platform test routing

Use Linux for a fast feedback loop on the same portable code and tests that the
Apple targets use. Linux success is evidence about the tested Linux environment,
not proof of equivalent macOS or iOS behavior. Select the verification required
by the change before running tests; keep platform-dependent gates on Apple
platforms even when Linux is green.

## 1. Classify the change

| Changed behavior | Fast feedback | Required platform evidence |
| --- | --- | --- |
| Pure Swift state, validation, calculations, or parsing | Run the actual shared package tests on Linux when the changed sources and tests are included | Run the relevant shared tests on macOS or the iOS simulator at a suitable checkpoint; verify app integration on iOS when it changes |
| Source localization catalog | Run the portable catalog check on Linux | Run app-bundle localization tests on an iOS simulator when localization or resource compilation changes |
| SwiftUI/UIKit, assets, navigation, layout, or accessibility | Portable logic checks where relevant | Build the app and run targeted iOS simulator tests; review both device families when the change affects adaptive UI |
| Apple frameworks, system integration, protected storage, model, background execution, sync, or permissions | Only genuinely portable logic and explicit fakes | Check the relevant Apple SDK and simulator; use a physical device where behavior requires it, following [device findings](../DEVICE-FINDINGS.md) |
| Documentation or test infrastructure only | Check the affected files and commands | Build or simulator tests only when the change affects their configuration or the user requests them |

Fakes verify the app's decisions around an integration; they do not verify the
system integration. If the relevant source or test belongs only to the Xcode
app target, the existing Linux package does not cover it. Use the Xcode tests or,
when within task scope, extract a genuinely platform-independent module and
connect it to both the app and shared tests. Do not label a test-only reimplementation
or a copy of business logic as testing the app's implementation.

## 2. Establish the exact test inputs

1. Inspect `git status --short`, the package manifest, relevant source/test
   imports, and available machines. `swift package describe` shows the actual
   target membership; read `Tools/test-linux.sh` for its current commands,
   image, mounts, and limits. A test filter does not prevent SwiftPM from
   compiling other files in the same test target.
2. Prefer `homelab` when reachable and suitable. Confirm the pinned image is
   available; use the setup in [README](../../README.md#portable-prototype-checks).
   Do not assume an old directory on the machine is a current checkout.
3. Test the current working-tree snapshot, including relevant uncommitted and
   untracked files, deletions, package manifests, tests, resources, and fixtures.
   Record the commit when one exists, plus a file-path, file-type, executable-bit,
   and content-hash manifest for the complete selected input set. Verify the manifest on both machines
   after transfer and ensure the local inputs have not changed during the run;
   otherwise repeat against a fresh snapshot. A commit hash or `git diff` alone
   does not establish equality for untracked or modified files.
4. Transfer an explicit allowlist into a new agent-owned temporary directory;
   preserve relative paths and executable bits; reject unexpected symlinks or
   links outside the allowlist. Include no secrets, signing
   material, personal financial data, real screenshots, user home directories,
   or build caches. Use synthetic or reviewed fixtures. Never overwrite, clean,
   or reset an existing remote checkout or another agent's files. Treat a
   snapshot as stale for the next run unless its inputs are reverified.

The runner script does not synchronize the repository. If the current snapshot
is unavailable on Linux, or its required files cannot be transferred safely,
run the appropriate tests locally if possible and report the missed offload.

## 3. Run and compare

1. Run `./Tools/test-linux.sh` in the verified Linux snapshot. It builds and
   tests the package and then checks the source catalog; if the first command
   fails, the later command did not run. Preserve the exit code and relevant
   output. Do not treat a zero-test run, a skipped test, a crash, or a compile
   error as a pass. If another portable target is added, explicitly run its
   tests too; the script does not automatically cover every repository test.
2. Reuse the same source, test cases, fixtures, and expected outcomes for the
   corresponding Apple-platform check. Make test inputs deterministic: supply
   explicit time, time zone, locale, calendar, ordering and seeds where relevant;
   use exact currency units and specified rounding. Exercise boundary cases,
   including overflow and month/time-zone transitions, where the change needs
   them. Do not change assertions or silently skip cases to force parity; a
   deliberate platform-specific difference needs its own explicit expectation.
3. Record Swift/compiler versions and target architectures on both hosts; match
   toolchains when feasible. Differences in Swift, Foundation, locale/ICU,
   time-zone data, file systems, SQLite, or concurrency can cause divergence.
   Investigate any mismatch on both platforms before claiming equivalent
   behavior; use the Apple SDK/device result as authority for Apple-specific
   behavior. A Linux-only pass is not an Apple-platform pass.
4. At the appropriate checkpoint run the relevant package or Xcode tests on the
   Mac. For an iOS build or simulator test, use the resource limits in root
   `AGENTS.md`, reuse build products, and do not run simultaneous local builds
   or take over a simulator already used by another worker. Test actual app
   integration and device behavior when the classification above requires it.

The Linux container limits in `Tools/test-linux.sh` help conserve resources; it
is not a security boundary for untrusted code on a self-hosted machine with
Docker or access to private services. Do not run untrusted PRs there without an
approved isolated execution environment. Do not transfer credentials or use
real financial data to make a test pass.

## Current package boundary

`apps/ios/Package.swift` currently defines `TallylanePrototype`; its source is the
fixture-backed prototype, not all of `apps/ios/Tallylane/Domain`. The app-bundle
localization test and UI tests are separate from portable catalog validation.
Recheck membership before every run rather than assuming old test counts or
using a previously green snapshot.

On 2026-12-05, the current `apps/ios/TallylaneTests` directory contained additional
app-only tests while the package test target excluded only
`LocalizationTests.swift`. An unchanged snapshot of `Tools/test-linux.sh`
failed compiling `SidebarSelectionTests.swift` because Linux has no `UIKit`;
the catalog check therefore did not run. Treat this as a package/test-target
configuration blocker, not as a passing prototype test or proof of a product
regression. Correct the target boundary only when that work is in scope, retain
the Apple tests, and rerun the actual suite. Other newly included files can have
additional blockers after the first is fixed.

On 2026-12-06, the package excludes `SidebarSelectionTests.swift`,
`SyntheticManualEntryTests.swift`, `LocalizationTests.swift`, and the app-only
`ChatComposerMarkedTextPolicyTests.swift` and `ChatComposerSyncTests.swift`.
After the last exclusion was added, the local Linux ARM64 container ran the
shared package (19 tests) and catalog
check (one test), all passing. This does not cover the excluded iOS tests or
the other app-only tests guarded by `canImport(Tallylane)`; see
`docs/research/synthetic-background-verification-plan.md` for snapshot and run
limits. Recheck target membership when files change.

## Report

State the snapshot identity, machine/OS, Swift and architecture, commands,
test counts and failures/skips for each environment. Distinguish Linux shared
tests, macOS package tests, iOS build, simulator, and physical device. List
unavailable or unrun checks and any version mismatch; never infer parity or
real-device validation from Linux or simulator results.
