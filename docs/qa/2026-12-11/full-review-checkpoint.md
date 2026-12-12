# Full prototype review checkpoint

This is an inventory and a blocked verification checkpoint, not UI approval.
The existing captures and test results in this directory and the 2026-12-10
directory retain their original dates and limitations.

## Screen and state inventory

| Surface | States and interactions still requiring current-source review |
| --- | --- |
| Shell | iPhone dock, secondary menu, iPad sidebar and selection; light and dark; adaptive windows |
| Work | List, empty and failure states, detail, edit and draft actions, citations, contextual Chat |
| Inbox | Read/unread and task states, list, detail, citations, approval, edit and dismiss actions |
| Chat | Main and Automation conversations, empty and populated timeline, draft and attachment, mentions, question card and submitted summary, urgent notice and sample component |
| Search | Empty, no results and results; Work, Inbox and transaction opening; retained query |
| Transactions | List, draft filter, transaction and source details |
| Manual entry | Form, validation, draft, preview, saved state, duplicate choices and overwrite preview |
| Forecast | Incomplete and calculated previews, source disclosure and time-zone change |
| Sync and Settings | Sync information, appearance choices and both unavailable deletion dialogs |

For each reachable state, review navigation and actions, Vietnamese and English
copy, visual hierarchy, accessibility and representative adaptive layouts.
Record unsupported or unreachable states rather than inferring a pass. The
existing nine-page screenshot test does not cover all of this inventory.

## Environment observations, 2026-12-11

- The connected Xcode workspace exposes `TallylanePrototype`, not the app
  scheme. Its most recent build reports success; that is not an app build.
- No `xcodebuild` or `xctest` process was found before the attempted baseline.
- `xcrun simctl list devices available` failed to connect to Core Simulator;
  `xcodebuild -list -project Tallylane.xcodeproj` also reported simulator
  connection failure and package resolution failed with
  `sandbox-exec: sandbox_apply: Operation not permitted`. No app build or UI
  test ran in that attempt.
- An Xcode device interaction session showed an existing iPhone hierarchy but
  reported the application as `NotRun`; repeated taps did not change it.
  The installed app's source identity and search or deletion behavior could
  not be verified. This is not a passing interaction test.
- The app project declares `vi` as its development region and `vi`, `en`, and
  `Base` as known regions; the string catalog declares `vi` as its source
  language. The package workspace's editable-language list alone does not
  establish the app project's localization configuration.

The existing iPad adaptivity test checks draft text during rotation and
navigation; it does not establish resizable-window transitions, marked-text
composition, attachment, selection, or scroll preservation. Manual spoken
VoiceOver, Accessibility Inspector triage, keyboard/pointer, physical-device
verification, and owner review remain outstanding. Do not treat this inventory
or source inspection as evidence that those checks pass.

## App-scheme XCUITest retry, 2026-12-11 18:32 +0700

After the owner opened the app project and supplied the booted iOS 27.2
simulator `20A6BA64-9151-45B5-BCFF-AC5D39FBDB7B`, an agent-side
`xcodebuild test` run targeted the Search and Settings deletion tests with
`-jobs 1 -parallel-testing-enabled NO`. The sandboxed attempt could not
resolve packages or connect to Core Simulator. An approved host-access retry
resolved packages and compiled the app and test targets, but the UI test runner
failed to launch with `IDEPseudoTerminalDomain` code 7, errno 1 (`Operation not
permitted`). No test case ran. Result bundle:
`~/Library/Developer/Xcode/DerivedData/Tallylane-dyviajbeqmqyjldjpjtraccjtubw/Logs/Test/Test-Tallylane-2026.12.11_18-32-03-+0700.xcresult`.

The owner reported a separate host-shell UI suite run with 82 of 83 tests
passing and a subsequent fix for the flaky failure. That report is not a result
of the agent-side retry and has not been independently inspected here. Neither
result establishes that the two selected tests passed on the current source.

## Host-shell XCUITest run, 2026-12-11 18:59 +0700

Requested by the owner after the agent-side pseudo-terminal failure. Run from
the repository root with `xcodebuild test -project apps/ios/Tallylane.xcodeproj
-scheme Tallylane -destination 'platform=iOS Simulator,id=20A6BA64-9151-45B5-BCFF-AC5D39FBDB7B'
-jobs 1 -parallel-testing-enabled NO` and `-only-testing` for the two tests
below. The simulator was iOS 27.2 (24B8117), iPhone 18 Pro "Tallylane QA 27.2",
Vietnamese locale, synthetic sample data.

- `QAScreenshotTests/testSearchOpensMatchingWorkAndTransaction`: passed (33.284 s)
- `SettingsDeletionUITests/testDeletionChoicesOnlyShowUnavailableDialog`: passed (37.449 s)

Both selected tests passed on the current source: 2 executed, 0 failures
(`** TEST SUCCEEDED **`). Result bundle:
`/private/var/folders/gs/h6f9nkc50716wx9vzfr70mt00000gn/T/opencode/tallylane-qa-two-build/Logs/Test/Test-Tallylane-2026.12.11_18-59-23-+0700.xcresult`
(a temporary path). The first attempt failed package resolution in a fresh
DerivedData directory; the retry reused the existing package checkout. That
failure was environmental and ran no test.

This records simulator evidence only. It does not establish spoken VoiceOver
order, Accessibility Inspector triage, keyboard or pointer behavior,
physical-device behavior, or owner UI approval. The agent-side
`IDEPseudoTerminalDomain` limitation remains specific to that sandboxed
environment.

## Agent-side XCUITest failure: cause and working path (2026-12-11 21:05 +0700)

Debugged from the host. Findings:

- The Xcode coding agent runs shell commands inside a Seatbelt sandbox whose
  permission profile is managed by Xcode (`permission_profile` type
  `managed` in the agent's session record: broad file writes, network
  enabled). Under that sandbox `xcodebuild` cannot reach
  CoreSimulatorService or `simdiskimaged`; a host-side reproduction under
  the same profile logged `mach-lookup
  com.apple.CoreSimulator.CoreSimulatorService` denials and failed before
  testing. After an approved escalated retry the build and simulator
  connection worked, but the UI-test runner launch still failed with
  `IDEPseudoTerminalDomain` code 7, errno 1.
- Basic PTY primitives (`openpty`, `setsid` + `TIOCSCTTY`) succeed under the
  same sandbox in isolation, so the block is in the simulator launch path,
  not a simple PTY permission. The exact denied operation was not isolated.
- The identical `xcodebuild test` command on the host passes, so this is an
  execution-environment restriction, not a project defect.
- The agent has Xcode MCP tools, including `RunSomeTests`, `GetTestList`,
  `XcodeSwitchScheme` and `XcodeSwitchRunDestination`, which execute inside
  Xcode rather than in the agent shell sandbox.

Verified working path: `RunSomeTests` through Xcode MCP on the open workspace
`apps/ios/Tallylane.xcodeproj`, scheme `Tallylane`, destination
`Tallylane QA 27.2` (iOS 27.2), target `TallylaneUITests`:

- `QAScreenshotTests/testSearchOpensMatchingWorkAndTransaction()`: Passed
- `SettingsDeletionUITests/testDeletionChoicesOnlyShowUnavailableDialog()`: Passed

2 tests: 2 passed, 0 failed. Result bundle:
`/var/folders/gs/h6f9nkc50716wx9vzfr70mt00000gn/T/ActionArtifacts/default/RunSomeTests/Test-Tallylane-2026.12.11_21-05-55-+0700.xcresult`
(temporary).

Recommendation: the agent should run XCUITest through the xcode-tools MCP
`RunSomeTests` tool instead of shell `xcodebuild`; the shell path remains
restricted by the sandbox. This is simulator evidence only and does not cover
spoken VoiceOver order, Accessibility Inspector triage, keyboard or pointer
behavior, physical-device behavior, or owner UI approval.

Follow-up (21:10 +0700): the agent's xcode-tools MCP connection is scoped to
the TallylanePrototype workspace, so its GetTestList/RunSomeTests cannot see
the Tallylane app scheme or TallylaneUITests (`XcodeSwitchScheme`: "No scheme
named 'Tallylane'"; `RunSomeTests`: "Test target 'TallylaneUITests' not
found"). From this host session the same Xcode instance registers
`workspace-YDXnk4zQU0` for `apps/ios/Tallylane.xcodeproj` and
`windowtab-TyUPqOwxPv` for `apps/ios`, but an absolute path is rejected as a
`workspaceIdentifier` ("Unknown workspace identifier"). Rebind options: open
the app project in the Xcode window that hosts the chat, start a new agent
conversation from that project window, or call `XcodeOpenWorkspace` from the
agent if that tool is available in its session.

Update (21:35 +0700): the agent's xcode-tools session is bound to the workspace
`windowtab-TyUPqOwxPv` (`/Users/xirothedev/workspace/tallylane/apps/ios`), which
exposes only the TallylanePrototype package scheme. Its tool schema has no
`workspaceIdentifier`, `XcodeListWorkspaces` or `XcodeOpenWorkspace`, so it
cannot target the app-project workspace (`workspace-YDXnk4zQU0`,
`apps/ios/Tallylane.xcodeproj`) registered in the same Xcode MCP service.
`RunSomeTests` on that workspace was verified from the host session: both
selected UI tests passed. The session-to-workspace binding is created when the
conversation starts, so rebinding requires starting a new agent conversation
from the app-project workspace rather than switching tabs in the existing one.

## Current-source full-suite attempt, 2026-12-11 23:22 +0700

The current Xcode tools session is bound to the app project. Xcode 27.2
(27B52) lists the shared `Tallylane` scheme, 466 enabled tests in total, and
92 `TallylaneUITests` cases. The active destination is the iPhone simulator
`Tallylane QA 27.2`, iOS 27.2, UUID
`20A6BA64-9151-45B5-BCFF-AC5D39FBDB7B`; `Tallylane QA iPad`, iOS 27.2, is
also eligible. Both test targets are marked `parallelizable="NO"` in the
shared scheme. One Xcode `RunSomeTests` action selected all 92 UI-test
identifiers, but the build failed before tests started: Xcode reported
`Missing package product 'TallylanePrototype'` for the app and unit-test
targets. Thus 0 tests executed; no pass, failure, or skip counts for the
requested suite were produced. Build log:
`/var/folders/gs/h6f9nkc50716wx9vzfr70mt00000gn/T/ActionArtifacts/5026CCFB-B022-41C1-9AD5-B0C5438209A5/GetBuildLog/712F4408-72BF-413F-9E5E-ECCC51EF635F.txt`
(temporary). Xcode's device interaction install-and-run action also failed
to establish a launch session. The interaction session was closed.

The local `Package.swift` declares the named product and the project references
the local package. A separate shell `swift package describe` could not validate
the manifest because `sandbox-exec` failed with `sandbox_apply: Operation not
permitted`; it does not establish a manifest defect. No source fix was inferred
from these errors. No shell `xcodebuild` build or test was attempted. The
project settings declare a generated launch screen and all four iPad
orientations; no `UIRequiresFullScreen` declaration was found in the searched
project and app plist/config files. This source check does not verify resizing.

No current-source screen/state review, accessibility-audit triage, iPad
resizing, marked-text composition, attachments, selection, scroll preservation,
keyboard, or pointer interactions were verified in this attempt. All inventory
items above remain outstanding. Spoken VoiceOver, physical-device checks, and
owner UI approval remain unverified. Prior successful selected-test results
remain historical evidence only and do not make this full-suite attempt green.

### Retry after owner intervention

The app-project Xcode session again listed the `Tallylane` scheme and 92 UI
tests, with `Tallylane QA 27.2` active. A single `RunSomeTests` action selected
all 92; the build failed before execution, so 0 tests ran and no suite result
counts were produced. Xcode reported missing `TallylanePrototype`, `GRDB`, and
`pii_NewmeanPII.NewmeanPII` products. Its Issue Navigator also reports the
fresh configuration issue: `Couldn't load ios because it is already opened
from another project or workspace`. This identifies a workspace conflict to
resolve before retrying; it does not prove the cause of every missing product.
Build log:
`/var/folders/gs/h6f9nkc50716wx9vzfr70mt00000gn/T/ActionArtifacts/5026CCFB-B022-41C1-9AD5-B0C5438209A5/GetBuildLog/4CFA1252-8D03-4777-8570-0353F7579EA1.txt`
(temporary). The review and verification limitations above remain unchanged.

### Full-suite retry

A further Xcode `RunSomeTests` action selected all 92 UI tests on the same
`Tallylane QA 27.2` simulator. The build again failed before test execution:
0 tests ran. Xcode still reports the `ios` workspace conflict and missing
`TallylanePrototype`, `GRDB`, and `pii_NewmeanPII.NewmeanPII` products. Build
log: `/var/folders/gs/h6f9nkc50716wx9vzfr70mt00000gn/T/ActionArtifacts/5026CCFB-B022-41C1-9AD5-B0C5438209A5/GetBuildLog/BD562279-F3B3-4611-9FDA-EFEB9EB96703.txt`
(temporary). No new simulator review was verified.

### Full-suite retry after package recovery

Xcode's app-project session listed all four package dependencies and the
`Tallylane` scheme. One `RunSomeTests` action selected all 92 UI tests on
`Tallylane QA 27.2` (iOS 27.2). The build ran and the result reported **26
passed, 2 failed, 0 skipped, 64 not run**. The failures were
`ChatGreetingUITests/testDailyGreetingDoesNotRepeatAfterRelaunch()` (signal
kill) and `IPadAdaptivityUITests/testChatDraftSurvivesWideCompactTransitionsAtAccessibilityXXXL()`
(signal term); their cause is not established. The four scoped
`AccessibilityAuditTests` passed, but `QAScreenshotTests/testAccessibilityAuditMainPages()`
was not run. Result bundle:
`/var/folders/gs/h6f9nkc50716wx9vzfr70mt00000gn/T/ActionArtifacts/BC3B1E41-2A06-43ED-AC23-945325CEE0ED/RunSomeTests/Test-Tallylane-2026.12.11_23-48-05-+0700.xcresult`
(temporary).

A subsequent single Xcode test action selected the two failures and the main
pages accessibility audit. Xcode reported a successful build but could not read
the resulting bundle because its `Info.plist` was missing. The Issue Navigator
reported that the audit could not launch because the built `Tallylane.app` was
missing from DerivedData; the app bundle was also absent when checked afterward.
No reliable counts or results are available for this retry. No cause for the
missing files was established. The remaining screen review, iPad interaction,
spoken VoiceOver, physical-device checks, and owner approval remain unverified.

### Diagnosis retry, 2026-12-12

An Xcode `RunSomeTests` action targeting only
`ChatGreetingUITests/testDailyGreetingDoesNotRepeatAfterRelaunch()` failed at
build preparation: Xcode reported missing `GRDB` and
`pii_NewmeanPII.NewmeanPII` package products. No test ran. The project-specific
DerivedData `SourcePackages` directory was absent when inspected, as was the
previously reported app bundle. This is consistent with missing Xcode build
and package state, but does not establish what removed it or the cause of the
earlier test signals. No code or package configuration was changed. Build log:
`/var/folders/gs/h6f9nkc50716wx9vzfr70mt00000gn/T/ActionArtifacts/BC3B1E41-2A06-43ED-AC23-945325CEE0ED/GetBuildLog/E466A66B-F598-42DC-8210-121E71A0383B.txt`
(temporary). Restoring package resolution is required before the test failure
can be reproduced and diagnosed.

## Missing package product: resolution repaired (2026-12-11 23:30 +0700)

The agent's full-suite attempt failed to build with `Missing package product
'TallylanePrototype'`. Diagnosed from the host: `apps/ios/Package.swift` is
valid (`swift package dump-package` succeeds and lists the product) and the
project references the local package `.`. Package resolution was stale in
Xcode's DerivedData. Re-running
`xcodebuild -resolvePackageDependencies -project apps/ios/Tallylane.xcodeproj
-scheme Tallylane -derivedDataPath ~/Library/Developer/Xcode/DerivedData/Tallylane-dyviajbeqmqyjldjpjtraccjtubw`
resolved `TallylanePrototype: /Users/xirothedev/workspace/tallylane/apps/ios @ local`
(plus GRDB, NewmeanPII and RedactionKit). A follow-up
`xcodebuild build-for-testing` on the same DerivedData and the iOS 27.2
simulator then reported `** TEST BUILD SUCCEEDED **` (63.9 s). No source
changes were made; only the DerivedData package state was repaired. If the
running Xcode process still reports the stale product, reopen the project or
clean the build folder before retrying the suite.

The duplicate `apps/ios` workspace that Xcode reported as "already open in
another project" was later closed. Xcode then listed only the app project
workspace, with the `Tallylane` scheme active and 466 tests visible to the
test-list action, so the suite retry can proceed.

## Full-suite audit run (host, exclusive), 2026-12-12 00:36 +0700

`xcodebuild test` on `Tallylane QA 27.2` (iOS 27.2, 24B8117), scheme
`Tallylane`, `-jobs 1 -parallel-testing-enabled NO`, temporary DerivedData:

- `TallylaneTests`: 369 executed, 1 skipped, 0 failures.
- `TallylaneUITests`: 92 executed, 10 skipped, 0 failures (2113.6 s).

`** TEST SUCCEEDED **`. The two UI tests that stopped on signals in the
earlier concurrent runs (`ChatGreetingUITests/testDailyGreetingDoesNotRepeatAfterRelaunch`
and `IPadAdaptivityUITests/testChatDraftSurvivesWideCompactTransitionsAtAccessibilityXXXL`)
passed here; the signals did not reproduce when the simulator was used
exclusively. Static audit found no sleeps, no `try!`, no empty assertions,
no duplicate test names and no network use in tests.

## iPad branch run, 2026-12-12 01:07 +0700

`xcodebuild test` on `Tallylane QA iPad` (iOS 27.2), scheme `Tallylane`,
`-jobs 1 -parallel-testing-enabled NO`. A build blocker was fixed first:
`Prototype/InboxOrdering.swift` was swept into the app target by the
synchronized folder while it belongs to the package (its tests use
`@testable import TallylanePrototype`); it was added to the app target's
membership exceptions.

- `TallylaneTests`: passed (same 369 executed, 1 skipped, 0 failures as on iPhone).
- `TallylaneUITests`: 92 executed, 16 skipped, **7 failed** (1799 s).
  - `AccessibilityAuditTests/testSyntheticManualEntryAccessibilityAudit`: Done button not scrollable into view (AX action failure).
  - `AccessibilityAuditTests/testWorkInboxAndChatAccessibilityAudit`: `chat.open` button not found.
  - `AccessibilityContractUITests/testKeySurfacesExposeLabelsStatesAndHitTargets`: work row minY equals navigation button minY on iPad (86.0), expected strictly less.
  - `MainTriggerUITests/testUrgentNoticeOpensInboxWithoutRemovingQueuedItemOrDraft`: `chat.composer` not found after opening chat.
  - `SyntheticDraftFlowUITests/testRepeatedDraftSavesKeepOneWorkAndInboxEntry` and `testSavedDraftIsReachableFromWorkAndInboxAfterLeavingForm`: Done button not scrollable into view.
  - `SyntheticManualEntryUITests/testEnglishSyntheticPreviewAndCancel`: rendered amount "120000" not found in the inspected region.

These are iPad-specific UI-test findings: several are likely iPhone-layout
assumptions in the tests (Done-button AX scroll, strict minY ordering), while
the missing `chat.composer`/`chat.open` identifiers after opening chat need
product-side investigation. None has been fixed or retriaged yet.
