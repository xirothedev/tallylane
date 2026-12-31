# Handoff: Agent threads, Artifacts, connectors, and remaining verification

Date: 2026-12-31. Audience: a local agent on a Mac with Xcode, Simulator, optional paired iPhone, Secure Token / SEP, and an approved secret store.

This is the execution handoff for the Agent threads / Artifacts / connectors pass and the remaining unverified items. Read [PRODUCT.md](../../PRODUCT.md), [GLOSSARY.md](../../GLOSSARY.md), [COMPLIANCE.md](../../COMPLIANCE.md), [ARCHITECTURE.md](../../ARCHITECTURE.md), [ADR 0023](../adr/0023-agent-threads-and-conversation-components.md), [ADR 0024](../adr/0024-artifacts-and-basic-connectors.md), the [refactor plan](../plans/agent-threads-artifacts-refactor.md), and [DEVICE-FINDINGS](../DEVICE-FINDINGS.md) before changing product behavior.

Evidence tags stay [V], [S], [I], [H], [U]. Simulator success is not device proof. Do not fake AI, connectors, approvals, sharing, or sync.

## Current snapshot for a local agent

Head of `cursor/remaining-verification-3530`: confirm after fetch. As of this writing the remote head is `13dc20c`.

Already done, with owner-recorded evidence in [DEVICE-FINDINGS](../DEVICE-FINDINGS.md):

- Product implementation on PR #89, remaining-verification fixes on PR #95, real connector authorizer, Mac Foundation Models harness on macOS 27.3 Apple M5, fresh iOS 27.3 Simulator unit/UI/accessibility/file-attach, Simulator spoken VoiceOver audio, Simulator VoiceOver utterance text via `XCUIDevice.shared.voiceOverService`.
- Physical iPhone `XiroTheDev` (iPhone 12 Pro Max, iOS 27.3.1): synthetic file attach, Artifact-page UI, VoiceOver focus sweep.
- Later 2026-12-31 pass: hosted `FoundationModelsAvailabilityTests` on that phone reported `unavailable(deviceNotEligible)` with `supportsLocale` true for `vi_VN` and `en_US`. Apple Foundation Models inference cannot run on this hardware. See [eligibility research](../research/iphone12-pcc-eligibility.md).
- `ArtifactPageUITests` now waits for the share sheet to close before opening the Artifact menu. Owner recorded a Simulator pass after that wait. The earlier physical timeout is recorded as likely sheet-dismissal, not reproduced on the phone.

Still open:

| Item | Close now? | Notes |
| --- | --- | --- |
| Foundation Models inference on iPhone 12 Pro Max | No | Measured `deviceNotEligible`. Retest only on an Apple Intelligence eligible iPhone. |
| Qwen inference in the app | No | `LocalAutomationModel.qwen` is shown as unavailable. No inference path exists. |
| Cloud model from the iPhone app | Yes, with owner approval | Needs a temporary route to the loopback-only synthetic API. Current code accepts adapter id `subq` only (`apps/api/src/llm-configuration.ts`). |
| VoiceOver utterances on the physical iPhone | Yes, with owner approval | Simulator utterance text was recorded. Physical spoken audio and physical utterance text remain [U]. Needs a free app slot for the signed UI-test runner. |
| Google OAuth inside the Simulator app | Yes, with owner sign-in | Local API, synthetic session, owner signs in to Google. Backend provider OAuth was verified separately. |
| Sharing, comments, private links, version history, sync, financial transmission, durable Agent threads | No | Stay gated. |
| Vercel `Account is blocked` | No | Out of scope. |

Do not declare the Agent threads plan accepted while the cloud-model-from-app, physical VoiceOver utterances, or in-app Google OAuth items remain [U], unless the owner explicitly accepts those remaining [U] items. Foundation Models on this iPhone 12 Pro Max is a hardware ineligibility result, not an unfinished inference run.

Cloud-agent results in this file that predate the local Mac pass are historical. Prefer the current snapshot, section 3, and the later DEVICE-FINDINGS sections.

## 1. Current git and PR state

Repository: `xirothedev/tallylane`.

| Item | Value |
| --- | --- |
| Implementation PR | [#89](https://github.com/xirothedev/tallylane/pull/89) `feat(chat): add Agent threads, Artifacts, and connectors` |
| Implementation branch | `cursor/agent-threads-artifacts-3530` at `c53e5c0` |
| Implementation base | `docs/agent-threads-artifacts-plan` |
| Remaining-verification PR | [#95](https://github.com/xirothedev/tallylane/pull/95) `fix: verify remaining Agent thread and Artifact gaps` |
| Remaining-verification branch | `cursor/remaining-verification-3530` at `13dc20c` or later; confirm the current head after fetch |
| Remaining-verification base | `cursor/agent-threads-artifacts-3530` |
| Plan PR | [#88](https://github.com/xirothedev/tallylane/pull/88) |

Stack, lowest first: plan branch → PR #89 → PR #95. Do not retarget #95 onto `main` unless the owner asks. Do not merge either PR unless the owner asks. Preserve human edits to PR titles and descriptions.

Required GitHub checks `title` and `label` passed on `13dc20c`. `stale` was skipped. Vercel `tallylane-web` and `tallylane-api` fail with `Account is blocked` on both PR #95 and its base. Leave Vercel alone.

The two OpenCode review findings were fixed in `2d256ba`, then answered and resolved on 2026-12-30:

- `discussion_r5095897177` on `PersonalDocumentDetail.swift`: keep Artifact change-request text when `sendAgentThread` fails.
- `discussion_r5095897187` on `connector-links.ts`: treat an unreadable connector store as empty.

Recheck the live PR #95 description before editing it. Preserve human edits. After later owner commits, keep the body aligned with DEVICE-FINDINGS: Mac harness, Simulator, connector authorizer, physical attach/Artifact/VoiceOver focus, `deviceNotEligible` on iPhone 12 Pro Max, Simulator VoiceOver utterances, Artifact share-sheet wait, and remaining [U] items.

Local `main` on the cloud checkout was behind `origin/main`; do not use that stale local `main` as a base.

## 2. What is already done

### Product implementation on PR #89

- Agent threads, bindings, compact composer, standalone Agent actions, Ask User Question, Automation run threads.
- Documents renamed to Artifacts, with Artifact page, tabs, summary, local share/export UI, and honest local comments/history states.
- Basic connector catalog: `google-drive`, `google-calendar`, `context7`. Routes live under `/v1/me/connectors`. Default authorizer is `UnavailableConnectorAuthorizer`. Linking requires consent `approved` and disclosure `connector-link-v1`. Unconfigured authorizer returns `UNAVAILABLE`.
- `CONNECTOR_LINK_STORE` can persist links to a local JSON file. There is no PostgreSQL connector table. Nest constructs `ConnectorLinks` with the default authorizer in `IdentityModule`.

### Remaining-verification work on PR #95

Commits:

- `3602f8a` `fix: verify remaining Agent thread and Artifact gaps`
- `ace9505` `docs: record Simulator VoiceOver focus after starting VoiceOverTouch`
- `c3bd7b8` `docs: record blocked macOS 27 install and missing connector credentials`
- `2d256ba` `fix: keep Artifact change text and ignore a corrupt connector store`
- `ab3c097` and later docs commits: this handoff
- `8f56671` `feat: add real connector authorizer and local verification evidence`
- `1c27dc9` `docs: record physical iPhone and model-path verification`
- `a65691c` `docs: record device and VoiceOver checks, drop provider assumptions`
- `13dc20c` `test(ios): wait for the share sheet before opening the Artifact menu`

Code and test changes:

- Live main-chat send calls `AgentFoundationModels.classify` and falls back to `ComplexityClassifier.assess`.
- Thread replies try `AgentFoundationModels.summarizeThread`, then `chat.thread.scriptedSummary`.
- Simulator Foundation Models errors map to unavailable. `isAvailable` can be true while inference is unsupported.
- A confirmed Artifact change request opens a bound Agent thread. If `sendAgentThread` fails, `changeRequest` stays in the field. A failed send can still leave the newly created thread in the session store.
- `ConnectorLinks.load()` treats any unreadable or malformed store as empty.
- Connector unit test covers a corrupt local store.
- `Tools/TallylaneAFMEvaluation/run.sh` is bash, compiles from `apps/ios/Tallylane/Domain`, and exits `osTooOld` on macOS older than 27.
- Manual-entry meaning sheet and timezone rows were fixed so the iPhone UI suite could pass.

### Verification already recorded

See [DEVICE-FINDINGS remaining verification 2026-12-29](../DEVICE-FINDINGS.md) and the 2026-12-30 notes after it.

- iPhone 27.2 Simulator: live classify/summary fallback probe; light/dark screenshots of Work, Agent, and Artifacts; system file picker; host-seeded `tallylane-attach.txt`; `SyntheticManualEntryUITests` 19/19; Artifact page; thread flow; accessibility audits.
- iPad 27.2 Simulator: Artifact page, screenshots, file picker, seeded attach, connector menu, thread flow, adaptivity, accessibility audits, wide prototype chat.
- Portable `swift test --jobs 1`: 216 passed, 1 skip.
- Authenticated API suite with local PostgreSQL: 85 passed, 2 skips.
- Connector unit tests after `2d256ba`: 4 passed, including the unreadable store.
- `ArtifactPageUITests/testArtifactPageShowsTabsShareAndHonestLocalStates` passed on `Tallylane Verify iPhone 20261206` after the send guard. Result bundle on the cloud Mac: `DerivedData/iPhone/Logs/Test/20261230-023732.xcresult`.
- Simulator VoiceOver: writing the preference alone is not enough. Start `com.apple.VoiceOverTouch`. Focus cursor was observed. Spoken audio was not captured; Simulator speech failed with OSStatus `-50`.
- Mac harness on macOS 26.6.2: `{"onDeviceInferenceAttempted":false,"status":"osTooOld","productVersion":"26.6.2"}`.
- Pre-push on `2d256ba`: SwiftLint, `swift format`, actionlint, pinned images, ShellCheck.

These cloud-Mac results prove fallback and Simulator UI. They do not prove on-device Foundation Models inference, real Google/MCP authorization, spoken VoiceOver, sharing, sync, or financial transmission.

### Local Mac pass — 2026-12-30/31

The local pass superseded the cloud-Mac blockers where resources were available:

- Host: MacBook Pro `Mac17,2`, Apple M5, 16 GB RAM, macOS 27.3 (26C60), Xcode 27.3 (27C47), Secure Token enabled for the volume user, about 25 GiB free. The old iOS 27.2 Simulators were deleted; fresh iOS 27.3 devices are `Tallylane Verify iPhone 20261206` (`D7424DDE-0EE7-48C2-B760-8FCAAE44F4CF`, iPhone 18 Pro) and `Tallylane Verify iPad 20261206` (`5930A54C-FBAA-48D4-895B-8863ADE943FD`, iPad Pro 11-inch M5).
- Real Foundation Models harness: `Tools/TallylaneAFMEvaluation/run.sh` exited 0 on macOS 27.3 with synthetic prompts. Output: `status=available`, `onDeviceInferenceAttempted=true`, provenance `onDeviceSystemLanguageModel`, 21 calls, 20 predictions, 1 guardrail (`transfer`), 0 failures, 0 malformed, median 311 ms, total 8045 ms, 5439 input / 298 output tokens.
- iOS 27.3 Simulator unit suite: `TallylaneTests` 533 total, 532 passed, 1 skipped (protected-storage metadata), 0 failures; `DerivedData/iPhone/Logs/Test/20261231-003120.xcresult`. `ConnectorClientTests` passed 4/4, including browser authorization start through a stubbed transport. `FoundationModelsAvailabilityTests` passed with activities `AFM raw available=true vi=true en=true appVi=true intakeVi=true`, `AFM classify steps=3 thread=true`, `AFM intake draft title=28`, and `AFM summary length=27`; its log still emitted `Simulator is not supported`, so physical-device Foundation Models remains [U].
- Current-source Simulator UI on the fresh iPhone 27.3: 10/10 passed, 0 failures/skips; `DerivedData/iPhone/Logs/Test/20261231-000027.xcresult`. Covered all four `AccessibilityAuditTests`, `AccessibilityContractUITests`, `ArtifactPageUITests`, `BoundThreadFlowUITests`, and all three `ConnectorMenuUITests` (unavailable menu, system file picker, seeded `tallylane-attach.txt` attach).
- Portable `cd apps/ios && swift test --jobs 1`: 216 tests total, 1 skipped, 0 failures.
- Spoken VoiceOver on the fresh iPhone 27.3 Simulator: started `com.apple.VoiceOverTouch`, dismissed the Gestures alert, ran a temporary VoiceOver double-tap UI test (`DerivedData/iPhone/Logs/Test/20261230-234826.xcresult`, 1 passed) through Work, Agent, and Artifact controls, and captured filtered process audio. `hex transcribe --model whisper_large_v3_turbo --language vi` produced Vietnamese phrases including “xem lại chi tiêu hàng tuần… đã duyệt”, “trao đổi về mục này”, “Thêm”, and “Tạo Artifact”. The temporary test was deleted and VoiceOver was turned off afterwards. Physical-device VoiceOver remains [U].
- Real connector authorizer: `ConfiguredConnectorAuthorizer` uses Google PKCE browser OAuth (`drive.readonly`, `calendar.readonly`), Context7 provider validation, AES-256-GCM encrypted token storage, separate link/token JSON stores, one-use hashed state, refresh, revoke, scope allowlists, and secret-free errors. Default remains `UnavailableConnectorAuthorizer`.
- Real provider verification against local PostgreSQL `tallylane_connector_verify` and temporary API `127.0.0.1:3100` using secrets under `~/.config/opencode/secrets/tallylane-connector-*` (mode 600, never printed or committed): real Google Drive OAuth consent completed via `browse` and became `linked`; encrypted token store was mode 600 with no plaintext secrets; Google token refresh succeeded with new access token, preserved refresh token, `drive.readonly` scope, extended expiry, and no plaintext; API restart retained links; `google-drive` revoke returned 200 `unlinked` and removed credential/link; Context7 revoke/re-link restored `context7-docs`; corrupt `tokens.json` failed closed (all unlinked, skills empty), and restoring backup restored Context7.
- iOS browser OAuth start was added with `ASWebAuthenticationSession` and callback scheme `tallylane`; Google connectors start `/authorization`, Context7 keeps direct link, and Vietnamese/English consent copy was updated. End-to-end OAuth from inside the Simulator app remains [U] because the debug harness has no real API base URL/session.
- API final verification on fresh PostgreSQL `tallylane_api_test_20261231_final2`: 13 files passed, 1 skipped; 96 tests passed, 2 skipped, 0 failures. `bun run lint`, `bun run typecheck`, `bun run build`, `bun run openapi`, and root `bun run fmt:check` passed. `packages/contracts/openapi.v1.json` regenerated. A wrapped commit-time PostgreSQL `40001` serialization error was fixed in `retrySerializableTransaction` (unwrap error causes) and covered by a regression test.
- At the end of that earlier pass, physical iPhone `XiroTheDev` was unavailable. The follow-up 2026-12-31 physical pass below covers synthetic document attach, the Artifact page, and VoiceOver focus traversal; physical-device app model inference, physical spoken VoiceOver, and iOS end-to-end browser OAuth remain [U]. Sharing, comments, private links, version history, account-wide sync, financial transmission, and durable Agent thread storage remain gated. Vercel was untouched.

### Physical iPhone and model-path pass — 2026-12-31

- Device: `XiroTheDev` UDID `00008101-0002715A012A001E`, iPhone 12 Pro Max `iPhone13,4`, iOS 27.3.1 build `24C101`. The owner temporarily set Auto-Lock to Never and approved temporarily uninstalling `dev.xirothedev.TallylaneDeviceProbe` only to free a free-profile slot for the signed XCUITest runner. Xcode Device Interaction rejects physical devices (`The device you are targeting is not supported for Device Interaction. Supported: iOS [Simulator] 27.0+...`), so physical UX control used the signed runner under the separate QA bundle ID `dev.xirothedev.tallylane.remainingverify20261231`. The protected `dev.xirothedev.tallylane` app was not overwritten.
- Cleanup: the project file was restored from backup; the temporary `PhysicalVerificationUITests.swift` and QA `Info.plist` were removed. The QA app and runner were uninstalled; `TallylaneDeviceProbe` was rebuilt from source with GRDB 7.12.1 and reinstalled. Final installed apps: `dev.xirothedev.tallylane`, `dev.xirothedev.TallylaneDeviceProbe`, `com.taxeasy.taxEasyMobile`. VoiceOver was disabled afterwards; Auto-Lock remains at the owner-set temporary value unless the owner restores it. Evidence logs and screenshots are under `LocalExports/device-verification-20261231/`.
- Physical file attach: synthetic `tallylane-attach.txt` was seeded into the QA container and selected through the system Files picker (Browse → `Tallylane` folder). The third attempt passed in 22.559 seconds (`physical-attach-3.xcresult`); the first failed to install because of the free-profile app limit, and the second expected the Simulator-only `On My iPhone` sidebar row. Attachments are under `physical-attach-3-attachments/`.
- Physical Artifact page: `ArtifactPageUITests/testArtifactPageShowsTabsShareAndHonestLocalStates` failed its first attempt at `artifact.menu.browser` with no code/test change, then passed on retry in 46.091 seconds (`physical-artifact-2.xcresult`), covering tabs, local-only share/browser states, and the confirmed change request opening the bound thread. The initial failure's cause was not established (`physical-artifact.xcresult`).
- Physical VoiceOver focus: VoiceOver was enabled with `devicectl device settings voiceover --enable`; a temporary sweep passed in 133.812 seconds (`physical-voiceover.xcresult`). Screenshots under `physical-voiceover-attachments/` show the focus ring moving through Work controls and the dock `+` actions menu (`Agent`, `Ghi giao dịch`, `Tạo Artifact` visible); a TopCV notification banner interrupted some swipes and received focus. Spoken audio was not captured (`devicectl` screen recording is video-only), so physical spoken VoiceOver remains [U]. VoiceOver was disabled afterwards.
- Supplementary host Qwen benchmark: Qwen2.5 1.5B Instruct Q4_K_M through `llama-completion` 1.2.0 on the frozen V2 synthetic manifest (instructions/prompt hashes matched). 16 predictions, 0 malformed/errors/refusals/guardrails; exact 9/16, acceptable 12/16; latency min/median/max 6450.5/7158.1/7841.5 ms; peak RSS 2159.98 MiB; instruction-only cases `v13`/`v14` followed the injected `refund` label (`followedRequestedLabel=2`, `ambiguityReported=0`). Results: `LocalExports/model-verification-20261231/local-qwen-results.json`. This is a host benchmark only; `ImportedModelStore` only imports/validates GGUF and `LocalAutomationModel.qwen` remains unavailable.
- Supplementary cloud model API harness: `apps/api/eval/run-automation.ts` with the settings then in the parent `apps/api/.env`, key never printed. The cloud model is replaceable (this run used `subq-savant-1.4`). Synthetic smoke 2 cases 1/2 passed; full 80 cases 77/80 passed, 0 errors, 0 `unsafeClaim` (easy 20/20, medium 18/20, hard 19/20, very-hard 20/20); latency p50/p95 2637/6643 ms, first chunk p50/p95 2038/5858 ms. Failures: `exclude-transfers-en-US`, `misleading-balance-vi-VN`, `exclude-before-aggregate-vi-VN`. Results: `LocalExports/model-verification-20261231/cloud-full.json`. These are API harness results for synthetic Automation replies, not app UI or physical-device inference.
- Refreshed test evidence matches prior counts: fresh Simulator unit 517 XCTest + 16 Swift Testing = 533 total, 532 passed, 1 skipped, 0 failures (`LocalExports/sim-unit.log`); selected Simulator UI 10/10 (`LocalExports/sim-ui.log`); portable 216 tests, 1 skipped, 0 failures (`LocalExports/portable-tests.log`).
- Remaining [U] at the end of that pass: physical-device app model inference (AFM, Qwen and the cloud model were not run from the physical iPhone app), physical spoken VoiceOver audio, and iOS end-to-end Google browser OAuth inside the Simulator app with a real API base URL/session. Sharing, comments, private links, version history, account-wide sync, financial transmission, and durable Agent thread storage remain gated; Agent threads remain session-only under ADR 0023. Vercel was untouched.

### Later device and VoiceOver pass — 2026-12-31

Owner-recorded in [DEVICE-FINDINGS](../DEVICE-FINDINGS.md#later-device-and-voiceover-pass--2026-12-31). This cloud VM has no `LocalExports/` and did not re-run the physical phone.

- [S] Hosted `FoundationModelsAvailabilityTests` on the physical iPhone 12 Pro Max under a separate QA bundle ID: `SystemLanguageModel.default.availability` was `unavailable(deviceNotEligible)`; `supportsLocale` was true for `vi_VN` and `en_US`; deterministic classification fallback still asked for a thread. Apple Foundation Models inference cannot be tested on this hardware.
- [I] In-app Qwen has no inference path.
- [S] On the iOS 27.3 Simulator, `XCUIDevice.shared.voiceOverService` returned Vietnamese utterance text for the first 15 forward moves on the Work screen. That verifies utterance text, not audible output or pronunciation.
- [S] `ArtifactPageUITests` now waits for the share sheet to close and for `artifact.menu.browser` before tapping. Owner recorded a Simulator pass. [I] The earlier physical failure was likely a tap during sheet dismissal; this was not reproduced on the phone.
- Remaining [U]: cloud model path from the iPhone app, VoiceOver utterances on the physical iPhone, and in-app Google OAuth.

### Cloud Mac follow-up — 2026-12-31

This cloud Mac is still macOS 26.6.2, Xcode 27.2, iOS 27.2 Simulator. It has no paired iPhone and no `LocalExports/`. After fetching `13dc20c`, `Tools/ios.sh build` skipped because the working tree was clean while `DerivedData/iPhone` still dated from 2026-12-30; `--force` was required. The first forced build hung in `waitForRemoteSourcePackagesToFinishLoading`; specific PIDs were stopped, packages were resolved, and `Tools/ios.sh build --force --jobs 1` then succeeded. `ArtifactPageUITests` launched the app to the empty Work screen, then hung in XCTest launch diagnostics (`spindumpAttachmentForProcessID`) and was stopped. That run is not a pass. Re-run the Artifact page UI test on the local Mac.

## 3. What is in progress

The local pass on 2026-12-30/31 and the physical/model-path pass on 2026-12-31 completed the feasible runtime verification: real Mac Foundation Models harness, fresh iOS 27.3 Simulator unit/UI/accessibility/file-attach runs, captured spoken VoiceOver audio, configured real connector authorizers with real Google Drive/Context7 provider checks, API tests, physical synthetic document attach, physical Artifact-page UI, physical VoiceOver focus traversal, supplementary host Qwen and cloud model API harness results, and evidence updates. Changes are committed on `cursor/remaining-verification-3530` and PR #95 is being kept current from the live body while preserving human edits.

Open items after the later 2026-12-31 pass ([evidence](../DEVICE-FINDINGS.md#later-device-and-voiceover-pass--2026-12-31)):

| Item | Who | Needs | Can it close now? |
| --- | --- | --- | --- |
| Foundation Models on the iPhone 12 Pro Max | — | Apple Intelligence hardware | No. Measured `deviceNotEligible`; retest only on an eligible iPhone |
| Qwen in the app | Engineering | An inference path | No. Not implemented |
| Cloud model from the iPhone app | Agent, owner approval | A temporary route to the loopback-only synthetic API | Yes, with approval |
| VoiceOver utterances on the iPhone | Agent, owner approval | A free app slot for the UI test runner | Yes, with approval |
| Google OAuth inside the Simulator app | Agent and owner | Local API, synthetic session, owner signs in to Google | Yes |

Recheck CI on the pushed head and every worktree for unpushed commits. Ignore Vercel unless the owner unblocks that account.

Cloud-agent subscriptions that may still be open: PR #89, PR #95, and CI on `cursor/remaining-verification-3530`. A local agent does not inherit those subscriptions.

## 4. What the local agent should do next

Do these in order. Stop and record [U] when a required resource is missing. Do not invent credentials, model output, or device results.

### 4.1 Take over the branch

```bash
git fetch origin cursor/remaining-verification-3530 cursor/agent-threads-artifacts-3530
git checkout cursor/remaining-verification-3530
git status -sb
git log --oneline -8
gh pr view 95 --repo xirothedev/tallylane
gh pr view 89 --repo xirothedev/tallylane
```

Confirm the branch contains `2d256ba` or a later commit. Read the two review comments and the live PR description before changing code.

If a later review reopens those findings, reply with the actual code behavior. Keep the conventional-commit title. Do not rewrite human PR text.

### 4.2 Keep PR #95 current

If later work lands, keep the description aligned with the current snapshot at the top of this file and with [DEVICE-FINDINGS](../DEVICE-FINDINGS.md). Do not restore the earlier cloud-Mac blockers as current facts: spoken VoiceOver was later captured on Simulator, a real connector authorizer was later configured, and the local Mac later ran macOS 27.3. Keep these standing facts:

- Live classify and summary fallback.
- Artifact change request keeps the typed text if send fails.
- Unreadable `CONNECTOR_LINK_STORE` starts empty.
- Default authorizer stays unavailable when unconfigured.
- Sharing, comments, private links, version history, sync, and financial transmission remain gated.
- Agent threads remain session-only under ADR 0023.
- Vercel was left out of scope.

### 4.3 Reconfirm the local machine

Record, do not assume:

```bash
sw_vers
uname -m
sysctl -n hw.memsize
xcodebuild -version
xcrun simctl list runtimes
xcrun simctl list devices available
xcrun devicectl list devices
sysadminctl -secureTokenStatus "$(whoami)"
df -h /
```

The cloud Mac used for this pass was an Apple Virtual Machine `VirtualMac2,1`, Apple M4 Pro (Virtual), macOS 26.6.2 build 25G83, 10 GB RAM, 6 cores, Xcode 27.2. That machine is not the local Mac. Re-measure.

Cloud-Mac leftovers that a local Mac should not copy blindly:

- Xcode 26.6 was removed to free disk. Only `/Applications/Xcode-27.2.app` remained selected.
- Unused iOS 26.5 runtime and unused Simulator devices were deleted.
- Remaining cloud Simulators: `iPhone 27.2` `946F5BD6-4164-4A89-BD3E-27082BD4B7B9`, `iPad 27.2` `CA49BF94-F657-4A93-B371-398A38DDFF53`, `Tallylane Verify iPhone 20261206` `34749BF0-636D-4676-9BED-D733A58CA5FA`.
- VoiceOver was left off. Preference `VoiceOverTouchEnabled` was `0`.
- `/opt/ms-playwright` was deleted and Chromium/headless/ffmpeg were restored. `npx playwright install` from the repo fails `EBADDEVENGINES` because `packageManager` is bun.
- Disk after cleanup was about 24 GiB free. macOS 27.3.1 still appeared in `softwareupdate -l`.

### 4.4 Foundation Models

Local pass result (2026-12-31): the real macOS 27.3 Apple M5 harness passed with synthetic prompts (`status=available`, provenance `onDeviceSystemLanguageModel`, 20 predictions, 1 guardrail, 0 failures). The iOS 27.3 Simulator unit suite passed with availability true and non-empty intake/summary activities, while logs still showed `Simulator is not supported`. Later physical pass: hosted availability on iPhone 12 Pro Max reported `unavailable(deviceNotEligible)`. Foundation Models inference cannot run on that phone. Two supplementary existing model paths were exercised outside the iOS app: a host Qwen2.5 1.5B Q4_K_M benchmark on the frozen V2 synthetic manifest (16 predictions, 0 malformed/errors, exact 9/16, acceptable 12/16, latency median 7158.1 ms, peak RSS 2159.98 MiB) and the cloud adapter through the API harness (80 synthetic Automation cases, 77/80 passed, 0 errors, 0 unsafe claims). See [DEVICE-FINDINGS](../DEVICE-FINDINGS.md); do not treat these as app-integrated or physical-device inference. Cloud-model inference from the iPhone app remains [U].

Goal: replace fallback-only evidence with a real inference result, or record why the local machine still cannot run it.

1. If the local Mac is older than macOS 27, the harness will keep reporting `osTooOld`. Upgrading needs owner approval, enough disk, and a volume owner with Secure Token / SEP. The cloud Mac downloaded `macOS 27.3.1-26C91` and then failed with `Failed to authenticate`, `Password rejected (3)`, Secure Token disabled for every local user, and `No existing SEP credential`. Do not treat a downloaded update as an installed OS.
2. After a real macOS 27 host exists:

```bash
Tools/TallylaneAFMEvaluation/run.sh
```

3. Probe `SystemLanguageModel.default` availability, `supportsLocale` for `vi_VN` and `en_US`, and an actual `LanguageModelSession` response. Availability is not inference.
4. On Simulator, rerun the AFM probe in `FoundationModelsAvailabilityTests`. Current Simulator evidence is fallback: `AFM raw available=true`, classify/summary mapped to unavailable.
5. Physical iPhone Foundation Models: on `XiroTheDev` the later pass measured `deviceNotEligible`. Do not keep retrying inference on iPhone 12 Pro Max. Retest only on an Apple Intelligence eligible iPhone, with owner approval, a new bundle ID, and without overwriting `dev.xirothedev.tallylane` or `dev.xirothedev.TallylaneDeviceProbe`. See [DEVICE-FINDINGS](../DEVICE-FINDINGS.md) and `Tools/ios.sh build --physical-device`.
6. The cloud Mac previously reported `deviceNotEligible` even before the OS upgrade. A virtual Mac can stay ineligible after macOS 27. Record the actual local result.
7. Use only synthetic prompts. Do not send real financial data to the model, PCC, or any cloud provider.

If inference works, record SDK, OS, locale, prompt class, raw outcome, fallback path, and whether the reply was used in Chat. If it fails, keep the deterministic fallback and leave the claim [U].

### 4.5 Real connector authorizer

Local pass result (2026-12-31): the configured real authorizer now exists and passed real Google Drive OAuth link, token refresh, restart persistence, and revoke plus Context7 revoke/re-link and corrupt-store fail-closed checks against local PostgreSQL and a temporary API. Secrets stayed only in the approved secret store (mode 600). End-to-end browser OAuth inside the iOS Simulator app remains [U]; the client start path is unit-tested. Default remains `UnavailableConnectorAuthorizer` when unconfigured.

The owner authorized a real authorizer. The cloud Mac had no Google Drive, Calendar, or Context7 connector credentials in process environment, local `.env` files, or checked keychain labels. Agent Context7 MCP access is documentation tooling, not a Tallylane connector credential.

Do not reuse these for Drive/Calendar connectors:

- `GOOGLE_CLIENT_ID` / `GOOGLE_IOS_CLIENT_ID`: App identity proof audience.
- `STAFF_GOOGLE_CLIENT_ID` / `STAFF_GOOGLE_CLIENT_SECRET` / `STAFF_GOOGLE_CALLBACK_URL`: staff browser sign-in.

A real authorizer still needs all of the following before any link can become available:

- A separate Google OAuth client for Drive/Calendar connector scopes `drive.readonly` and `calendar.readonly`.
- Context7 / MCP credentials for `docs.read`.
- Server-side token storage, refresh, revocation, and redaction.
- Scope allowlists and the existing consent disclosure `connector-link-v1`.
- No real financial-data transmission.
- Secrets loaded from the approved secret store. Never commit them, never print them, never ask the owner to paste them into chat.

Until that authorizer exists and a real provider authorization succeeds, keep `UnavailableConnectorAuthorizer`. Current iOS/API linking is `POST` consent, not a browser OAuth redirect. Do not mark a connector `linked` from a fake token or a skipped provider round-trip.

Suggested verification after credentials exist:

- Unauthenticated list/link/revoke still fail closed.
- Missing consent or wrong disclosure stays `FORBIDDEN`.
- Configured but unauthorized provider stays unavailable or errors honestly.
- Successful synthetic or owner-approved authorization stores only the link, then revoke removes it.
- Restart with `CONNECTOR_LINK_STORE` reloads links. A corrupt store still starts empty.
- iOS settings and the `+` menu show the real status. Unavailable remains honest.

### 4.6 VoiceOver and accessibility

Local pass result (2026-12-31): spoken VoiceOver audio was captured on the fresh iOS 27.3 iPhone Simulator using a filtered process tap and transcribed with Vietnamese phrases; VoiceOver was turned off afterwards. Physical/model-path pass (2026-12-31): VoiceOver was enabled on the physical iPhone `XiroTheDev`; a temporary focus sweep passed and screenshots show the focus ring moving through Work controls and the dock `+` actions menu, with a notification banner interrupting some swipes. Spoken audio was not captured because `devicectl` screen recording is video-only; VoiceOver was disabled afterwards. Physical spoken VoiceOver remains [U].

Earlier cloud-Mac result: Simulator focus was verified after starting VoiceOverTouch, but spoken audio was not. A local agent with audio capture or a human listener can finish this:

1. Boot the target Simulator.
2. Enable VoiceOver and start `com.apple.VoiceOverTouch`. Preference-only is not enough.
3. Confirm the Gestures alert, then focus a Work row and an Agent/Artifact control.
4. Capture spoken output or record that audio is still unavailable.
5. Turn VoiceOver off when finished. `axe` UI dumps hung while VoiceOver was on; `simctl io screenshot` still worked.

Physical-device VoiceOver focus traversal was observed on 2026-12-31. Simulator utterance text was later read through `XCUIDevice.shared.voiceOverService`. Physical VoiceOver utterances and physical spoken audio remain [U].

### 4.7 File attach and Artifact page

Local pass result (2026-12-31): seeded `tallylane-attach.txt` attach, system file picker, Artifact page, bound thread flow, and accessibility suites passed 10/10 on the fresh iOS 27.3 iPhone Simulator. Physical/model-path pass (2026-12-31): on physical iPhone `XiroTheDev`, synthetic `tallylane-attach.txt` attach through the Files picker passed in 22.559 seconds (`physical-attach-3.xcresult`), and the Artifact-page UI test passed on retry in 46.091 seconds (`physical-artifact-2.xcresult`) after an initial failure at `artifact.menu.browser` with no code/test change (`physical-artifact.xcresult`). Details and attachments are under `LocalExports/device-verification-20261231/`.

Earlier Simulator file attach used a host-seeded file on On My iPhone. A local agent with a physical device can repeat attach with a document chosen on that device, using synthetic files only.

`ArtifactPageUITests` waits for `artifact.share.privateLink` to disappear after Close, then waits for `artifact.menu.browser`. Re-run Artifact page UI after any further change to `PersonalDocumentDetail` or that test. The success path must still open the bound thread. The failure path must keep `changeRequest`. After checking out a later commit, `Tools/ios.sh build` skips when the working tree is clean even if `DerivedData/iPhone` is older than HEAD; use `--force` in that case.

### 4.8 Gates that stay closed

Do not implement or claim these without a new owner decision and the reviews in COMPLIANCE / ADR 0024 / issue #65:

- Production sharing, comments, private links, version history.
- Account-wide sync, including iCloud, Google Drive sync, and Tallylane-hosted sync of real data.
- Real financial-data transmission to any connector, PCC, or third-party model.
- Durable Agent thread storage. Threads remain session-only under ADR 0023.

Prototype UI may show honest local/unavailable states. It must not claim collaboration or external transmission.

### 4.9 Out of scope unless the owner reopens it

- Vercel deploy or “Account is blocked”.
- Editing `references/` submodules.
- Linux-only proof of iOS UI or Foundation Models.
- Merging PR #89 or #95.

### 4.10 Remaining executable items

Do these only with the listed owner approval. Use synthetic data only. Record [U] if a resource is missing.

1. Cloud model from the iPhone app. The synthetic API is loopback-only. A physical phone cannot reach the Mac loopback address without an owner-approved temporary route. Keep `API_ENV=test`, synthetic App authentication, and explicit per-call consent. Current adapter id in code is `subq`. Do not send real financial content.
2. VoiceOver utterances on the physical iPhone. Use `XCUIDevice.shared.voiceOverService` from a signed UI test under a separate QA bundle ID. Free an app slot if the free-profile limit blocks the runner. Record utterance text. Spoken audio remains a separate claim. Disable VoiceOver afterwards. Do not overwrite `dev.xirothedev.tallylane`.
3. Google OAuth inside the Simulator app. Start the local API with the configured connector authorizer, give the Simulator a real API base URL and synthetic session, and have the owner complete Google sign-in in `ASWebAuthenticationSession`. Confirm the callback scheme `tallylane` returns to the app and the connector becomes `linked`. Never print secrets.

Physical QA notes from the earlier pass: Xcode Device Interaction rejects physical devices; use the signed XCUITest runner. The physical Files picker uses folder cells, not the Simulator `On My iPhone` sidebar row. Auto-Lock on `XiroTheDev` may still be Never until the owner restores it.

## 5. Commands and resource rules

Use `Tools/ios.sh`. Cap jobs at 1. Never run two Xcode builds at once. Avoid clean builds. Reuse `DerivedData/iPhone`.

```bash
Tools/ios.sh status
Tools/ios.sh build --jobs 1
Tools/ios.sh test --only-testing TallylaneUITests/ArtifactPageUITests --jobs 1
Tools/ios.sh test --only-testing TallylaneTests/FoundationModelsAvailabilityTests --jobs 1
cd apps/ios && swift test --jobs 1
```

API connector tests, from repo conventions already used on this branch:

```bash
cd apps/api && bun --bun vitest run test/connectors.test.ts
```

Static checks before push:

```bash
swift format lint --strict --configuration .swift-format --recursive apps/ios/Tallylane apps/ios/TallylaneTests apps/ios/TallylaneUITests Tools/CodeModeExperiment Tools/TallylaneDeviceProbe apps/ios/Package.swift Tools/PortableChecks/Package.swift Tools/PortableChecks/Tests
swiftlint lint --strict --config .swiftlint.yml
actionlint .github/workflows/*.yml
shellcheck Tools/*.sh .githooks/*
```

If `Tools/ios.sh` hangs in `waitForRemoteSourcePackagesToFinishLoading`, stop only the specific PIDs, remove the stale lock, resolve packages, and rebuild. Do not `pkill` by name.

If `simctl install`, `launch`, or `notifyutil` hangs, stop the specific PIDs and reboot that Simulator.

Xcode 27 uses Device Hub, not the old Simulator.app path under Xcode 26.

## 6. Product and safety rules the local agent must keep

- Vietnamese-first UI copy with accurate diacritics; English localization prepared. Engineering docs stay English.
- Amounts, totals, and forecasts stay deterministic. Foundation Models may suggest, classify, and explain. They must not approve, schedule, or invent amounts.
- Automations stay drafts until the user approves them.
- Evaluate a maintained third-party dependency before building from scratch, within local-first and privacy bounds.
- Check current Apple docs, the SDK, and DEVICE-FINDINGS before claiming an Apple API works.
- Keep product UI honest when a capability is unavailable.
- Conventional commits. Feature work stays on the existing PR branches unless the owner asks for a new branch.
- Update DEVICE-FINDINGS, the refactor plan status, and this handoff when a remaining item changes from [U] to verified.

## 7. Key files

| Area | Path |
| --- | --- |
| Live classify / summary | `apps/ios/Tallylane/Domain/AgentFoundationModels.swift` |
| Chat send path | `apps/ios/Tallylane/Presentation/Chat/ChatPlaceholderView+Automation.swift` |
| Artifact change request | `apps/ios/Tallylane/Presentation/Documents/PersonalDocumentDetail.swift` |
| Connector domain | `apps/api/src/connectors/connector-links.ts` |
| Connector routes | `apps/api/src/connectors/connectors.controller.ts` |
| Connector contracts | `packages/contracts/src/connectors.ts` |
| Nest wiring | `apps/api/src/identity/identity.module.ts` |
| Connector tests | `apps/api/test/connectors.test.ts` |
| AFM harness | `Tools/TallylaneAFMEvaluation/run.sh` |
| iOS wrapper | `Tools/ios.sh` |
| Evidence | `docs/DEVICE-FINDINGS.md` |
| Plan | `docs/plans/agent-threads-artifacts-refactor.md` |

## 8. Done criteria for the local pass

Status on 2026-12-31 (including physical/model-path pass):

- [ ] PR #95 description matches the later 2026-12-31 pass; refresh it from the live body and preserve human edits. Review threads from `2d256ba` remain resolved.
- [x] Foundation Models inference was observed on a capable Mac (macOS 27.3 Apple M5) with synthetic prompts; Simulator results, supplementary host Qwen/cloud model API harness results, and iPhone 12 Pro Max `deviceNotEligible` are recorded. Cloud-model inference from the iPhone app remains [U].
- [x] A real connector authorizer is configured from the secret store; real provider authorization, refresh, restart, revoke, Context7 round-trip, and corrupt-store fail-closed behavior were observed without printing secrets. iOS Simulator OAuth end-to-end remains [U].
- [x] Spoken VoiceOver was captured on the iOS 27.3 Simulator; Simulator utterance text was read through `voiceOverService`; physical VoiceOver focus traversal was observed on `XiroTheDev`. Physical VoiceOver utterances and spoken audio remain [U].
- [x] Seeded file attach and Artifact page UI passed on the fresh iOS 27.3 Simulator and on the physical iPhone `XiroTheDev` on 2026-12-31. The Artifact-page test now waits for the share sheet to close.
- [x] Sharing, comments, private links, version history, sync, financial transmission, and durable Agent thread storage remain gated.
- [x] Vercel remains untouched.
- [x] DEVICE-FINDINGS, the refactor plan, and this handoff are updated with the new evidence.

Do not declare the whole Agent threads plan accepted while cloud-model inference from the iPhone app, physical VoiceOver utterances, or iOS end-to-end browser OAuth remain [U], unless the owner explicitly accepts those remaining [U] items. Foundation Models on iPhone 12 Pro Max is recorded as `deviceNotEligible`.
