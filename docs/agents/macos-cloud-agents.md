# macOS Cloud Agents environment

Runbook for the macOS Grok Cloud Agents environment used for iOS app builds and
Simulator runs. The Linux environment in [cloud-agents.md](cloud-agents.md)
stays the default for portable work; this one exists because Linux cannot build
the iOS app or run the iOS Simulator. See
[cross-platform-testing.md](cross-platform-testing.md) for what each platform
proves.

Dashboard: https://grok.com/dashboard/cloud-agents. Environment
`tallylane-macos` (personal, platform macOS beta, repository
`xirothedev/tallylane`).

## Machine and configuration

Every macOS agent runs on its own Apple-silicon VM with macOS 26 Tahoe:

- Xcode 27.2 (default) and Xcode 26.6, with iOS Simulator runtimes. watchOS,
  tvOS and visionOS runtimes are not preinstalled.
- Homebrew, Node.js (pnpm, Yarn), Python (uv), Ruby (CocoaPods), Go, Rust, Java,
  mise, Git LFS and GNU tools with a `g` prefix.
- Environment scripts run in `/bin/bash` (bash 3.2). The agent's shell is bash
  and the terminal tab is zsh. Repositories live under `/agent/repos/<repo>`.
- When an agent sleeps its files remain, but processes and terminal sessions
  end: restart any dev server or Simulator afterwards.

The environment is configured in the dashboard (its environment.json location
is **None**), so its scripts are not in this repository. Do not point it at
`.cursor/environment.json`: that file builds a Linux Dockerfile base and is
invalid on macOS. Start agents by selecting the saved `tallylane-macos`
environment in the composer (Run on Cloud; the OS selector is locked to the
environment's OS). Do not switch the Linux `tallylane` environment to macOS -
that removes its Dockerfile base.

Dashboard scripts:

| Script | What it does |
| --- | --- |
| Base install | `shellcheck` via Homebrew; bun `1.5.0`, SwiftLint at `SWIFTLINT_IMAGE` and actionlint `v1.7.12` into `~/.local/bin`; PATH lines in bash and zsh startup files. |
| Install | submodules, `bun install --frozen-lockfile --ignore-scripts`, Xcode and SwiftPM package resolution, Turbo dry run. |
| Start | `./Tools/install-hooks.sh`. |

Homebrew runs as the normal user (no sudo). Set PATH in every script: exports
do not persist between scripts or agent runs.

## Running the tests

Run one Xcode build at a time. `Tools/ios.sh` is the mandated wrapper: it takes
a shared build lock, reuses `DerivedData/iPhone` and caps compile jobs.

```bash
Tools/ios.sh build                      # build-for-testing; skips when nothing changed
Tools/ios.sh test --all                 # run TallylaneTests + TallylaneUITests
Tools/ios.sh test --only-testing TallylaneTests/LedgerCalculationTests
Tools/ios.sh test --only-testing TallylaneUITests/AppShellTests --keep-booted
Tools/ios.sh status                    # lock, DerivedData size, simulators, xctestrun
Tools/ios.sh cleanup                   # shut down the Tallylane Verify simulators
```

- `build` accepts `--force`, `--release`, `--jobs N`, `--device NAME`;
  `test` accepts `--jobs N`, `--device NAME`, `--keep-booted`.
- The default simulator is `Tallylane Verify iPhone 20261206`; QA uses
  `Tallylane QA 27.2` and `Tallylane QA iPad`.
- List what this VM actually has before choosing a device:

  ```bash
  xcrun simctl list runtimes
  xcrun simctl list devices available
  ```

  Xcode 27.2 ships iOS 27 simulators. On 2026-12-20 the VM had iOS 26.5 and
  iOS 27.2 only (no iOS 18.x runtime), so an iOS 18 launch stays [U]. The
  wrapper's default device `Tallylane Verify iPhone 20261206` is not
  preinstalled; the environment's start script creates it, or pass
  `--device "iPhone 18 Pro"`.
- Portable Swift package tests (fast, also pass on Linux): `swift test --jobs 1`
  from `apps/ios`.
- Static checks, from the repository root:

  ```bash
  swift format lint --strict --configuration .swift-format --recursive apps/ios/Tallylane apps/ios/TallylaneTests apps/ios/TallylaneUITests Tools/CodeModeExperiment Tools/TallylaneDeviceProbe apps/ios/Package.swift Tools/PortableChecks/Package.swift Tools/PortableChecks/Tests
  swiftlint lint --strict --config .swiftlint.yml
  actionlint .github/workflows/*.yml
  shellcheck Tools/*.sh .githooks/*
  ```

- Export Simulator evidence with
  `xcrun xcresulttool export attachments --path <xcresult> --output-path LocalExports/ios-qa/current-run`.

## Test inventory

| Target | Where | Size |
| --- | --- | --- |
| `TallylaneTests` (unit) | `apps/ios/TallylaneTests` | 71 files, ~495 cases |
| `TallylaneUITests` (UI) | `apps/ios/TallylaneUITests` | 21 files, ~109 cases |
| `TallylanePrototypeTests` | `apps/ios/Packages` via `Package.swift` | Swift package target |
| `PortableChecksTests` | `Tools/PortableChecks/Tests` | 2 files (fixtures, localization) |
| `TallylaneDeviceProbeTests` + UI test | `Tools/TallylaneDeviceProbe` | 17 files + 1 UI test |
| `RedactionKitTests` | `apps/ios/Packages/RedactionKit/Tests` | 4 files |
| `apps/api` and `apps/web` tests | `apps/api/test`, `apps/web/src/app/__tests__` | TypeScript, not Xcode |

The shared `Tallylane` scheme tests `TallylaneTests` and `TallylaneUITests` with
`parallelizable="NO"`. There is no `.xctestplan`; add one if a device/OS matrix
needs per-destination configuration.

Unit tests by domain: capture and input, notifications, chat, automations,
ledger/inbox/personal work, synthetic prototype and Foundation Models,
shell/settings/localization/redaction. UI tests cover the app shell,
accessibility audits and contracts, chat, automations, iPad adaptivity,
personal work, settings deletion, the synthetic and prototype flows, manual
entry and transaction lifecycle.

## User flows to cover

From `PRODUCT.md`, `GLOSSARY.md` and `docs/design/README.md`:

- **Work**: unified list of Tasks, Automations and suggestions; the derived
  draft item.
- **Inbox**: findings, anomalies, Automation drafts/results, duplicate review,
  read state, citations and actions.
- **Chat**: the main conversation plus one per Automation; question cards,
  @-mentions, attachments, sections.
- **Transactions and ledger**: manual entry, photo capture, drafts, revisions,
  duplicate review, spending and forecast previews.
- **Automations**: draft, explicit approval, scheduled or manual run, cited
  results, cloud intake.
- **Personal work and Documents**: Tasks, Projects, Documents, Search.
- **Shell and settings**: iPhone dock (Inbox, Work, Transactions, More, Add),
  iPad sidebar, Settings, notifications, sync status, accessibility
  (VoiceOver, Dynamic Type, Reduce Motion/Transparency), Shortcuts and photo
  capture.

UI copy is Vietnamese-first with English localization; check both languages.

## Device matrix

The app is iPhone and iPad (`TARGETED_DEVICE_FAMILY = "1,2"`) with a
deployment target of iOS 18.0. The QA matrix in
`docs/plans/ios-18-compatibility.md` asks for:

- iOS 18.x Simulator and a physical iPhone (minimum target),
- two iPhones on iOS 26.x (Apple Intelligence eligible and not),
- an iPhone on iOS 27.x,
- an iPad on the minimum and the current OS.

In the cloud VM: Simulator runs are possible, physical devices are not. Report
which runtimes the VM actually had, and mark the rest [U].

## The test-and-improve loop

1. **Baseline.** `Tools/ios.sh build` then `Tools/ios.sh test --all`. Record
   failures per test class and keep the `.xcresult`.
2. **Triage.** Split failures into app-code, test-code, environment (missing
   runtime, flaky timing) and generated-file noise. Never "fix" a failure by
   weakening an assertion.
3. **Test first.** For a behavior bug, add or extend the failing test, then fix
   the smallest thing that makes it pass (see the `tdd` skill).
4. **Targeted then full.** Re-run `--only-testing` for the touched class, then
   the full suite before claiming success.
5. **Evidence.** Quote commands, exit codes and counts. Tag claims [V] (primary
   source opened), [S] (secondary), [I] (inference), [H] (hypothesis needing
   evaluation), [U] (unverified). Simulator success never proves real-device
   behavior.
6. **Record the model.** If a behavior or term changed, update
   `GLOSSARY.md`, `PRODUCT.md` or an ADR in `docs/adr/` in the same change.
7. **Ship.** Conventional commit, push, PR. Attach screenshots or an xcresult
   summary for UI changes. Follow `AGENTS.md` and the design docs before
   changing displayed copy.

## Smoke check (2026-12-20)

First run on the macOS VM, after the environment's first successful Build:

- Host: Darwin 25.6.0 arm64, Xcode 27.2 (27B52), Swift 6.4.2
  (arm64-apple-macosx26.0), bun 1.5.0, actionlint 1.7.12, shellcheck 0.12.0.
- Simulator runtimes: iOS 26.5 and iOS 27.2. Available iPhones on 27.2:
  iPhone 18 Pro, iPhone 18 Pro Max, iPhone 17e, iPhone Air, iPhone 17;
  iPads: iPad mini (A20 Pro), iPad Pro 13-inch (M5), iPad Pro 11-inch (M5),
  iPad 27.2, iPad Air 13-inch (M4), iPad Air 11-inch (M4), iPad (A16).
- Unit tests on iPhone 18 Pro / iOS 27.2: 490 XCTest cases (1 skipped) plus
  11 Swift Testing cases, 0 failures. The skip is
  `LedgerRepositoryTests.testSyntheticProtectedDirectoryAndSQLiteSidecarsHaveProtectionMetadata`
  (protection metadata is unavailable).
- `TallylaneUITests/AppShellTests`: 9 executed, 6 passed, 3 failed on the
  first run. After the fixes below all three pass on a local Mac. The two send
  tests failed because a sent message opens the draft review in place of the
  composer (`chat.composer.draftReview`, closed with `draft.review.close`);
  the tests now close it first. The multiline draft test hit `chat.open`
  timeouts on the slow VM, so the helper waits are now 5s and 10s.
- SwiftLint: the `SwiftLint.<arch>.zip` release asset is a Windows binary; the
  macOS binary is `portable_swiftlint.zip` (universal). The environment install
  now uses it.

## Known state and traps

- Prototype stage: Work, Inbox and Chat are mostly sample data; manual entry,
  photo capture, drafts and the ledger run only in Debug; Release is a
  sample-data shell; Automation runs are mocks; CSV import, sync, sign-in and
  capture-to-ledger are not shipped.
- On a fresh `swift test` run, `swiftlint` can scan nested generated
  `.build` directories (for example `apps/ios/.build`). `.swiftlint.yml`
  now excludes them; keep the list current when adding a Swift package.
  Tracked sources are clean.
- `swift format lint` paths resolve from the repository root; running it from
  `apps/ios` silently lints nothing.
- The platform wraps `core.hooksPath` (it may read
  `.../agent-hooks/<encoded repo path>` instead of `.githooks`). The wrapper
  delegates to the committed hooks, so verify with an actual commit, not the
  config value.
- The local checkout may have dirty submodule pointers under `references/`;
  never commit those.
- Do not run two Xcode builds at once, and avoid clean builds: the wrapper
  handles both.
- A Build can end with "Couldn't save the build snapshot" after the scripts
  succeeded (install exit 0). That is platform-side: retry later instead of
  changing the scripts. While it persists, agents keep using the last active
  Build, and the start script repairs SwiftLint if that snapshot predates a
  fix.
