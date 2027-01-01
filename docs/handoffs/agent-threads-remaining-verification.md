# Handoff: Agent threads, Artifacts, connectors, and remaining verification

Date: 2027-01-01. Audience: a local agent on a Mac with Xcode, Simulator, optional paired iPhone, Secure Token / SEP, and an approved secret store.

This is the execution handoff for the Agent threads / Artifacts / connectors pass and the remaining unverified items. Read [PRODUCT.md](../../PRODUCT.md), [GLOSSARY.md](../../GLOSSARY.md), [COMPLIANCE.md](../../COMPLIANCE.md), [ARCHITECTURE.md](../../ARCHITECTURE.md), [ADR 0023](../adr/0023-agent-threads-and-conversation-components.md), [ADR 0024](../adr/0024-artifacts-and-basic-connectors.md), [ADR 0029](../adr/0029-require-sign-in-and-network.md), the [refactor plan](../plans/agent-threads-artifacts-refactor.md), and [DEVICE-FINDINGS](../DEVICE-FINDINGS.md) before changing product behavior.

Evidence tags stay [V], [S], [I], [H], [U]. Simulator success is not device proof. Do not fake AI, connectors, approvals, sharing, or sync.

## How a local agent should use this file

1. Read this snapshot and section 4 first. Later sections keep the history of earlier passes. Some of those paragraphs still describe a remaining `[U]` that a later pass closed.
2. Prefer this snapshot, section 3, section 4.10, and the later DEVICE-FINDINGS sections over older cloud-Mac notes.
3. Re-measure the local machine. Do not copy cloud-Mac leftovers.
4. Close only items that the local pass actually observed. Record [U] when a resource is missing.
5. Do not declare the Agent threads plan accepted while in-app Google OAuth remains [U], unless the owner explicitly accepts the remaining [U] items.

## Current snapshot for a local agent

`main` is `b37030a` (`Merge pull request #109 from xirothedev/chore/oxfmt`). PR #88, PR #89, PR #95, PR #102, PR #108, and PR #109 are merged. Confirm after fetch.

Already done, with owner-recorded evidence in [DEVICE-FINDINGS](../DEVICE-FINDINGS.md):

- Product implementation on PR #89, remaining-verification fixes on PR #95, real connector authorizer, Mac Foundation Models harness on macOS 27.3 Apple M5, fresh iOS 27.3 Simulator unit/UI/accessibility/file-attach, Simulator spoken VoiceOver audio, Simulator VoiceOver utterance text via `XCUIDevice.shared.voiceOverService`.
- Physical iPhone `XiroTheDev` (iPhone 12 Pro Max, iOS 27.3.1): synthetic file attach, Artifact-page UI, VoiceOver focus sweep.
- Later 2026-12-31 pass: hosted `FoundationModelsAvailabilityTests` on that phone reported `unavailable(deviceNotEligible)` with `supportsLocale` true for `vi_VN` and `en_US`. Apple Foundation Models inference cannot run on this hardware. See [eligibility research](../research/iphone12-pcc-eligibility.md).
- `ArtifactPageUITests` waits for the share sheet to close before opening the Artifact menu. Owner recorded a Simulator pass after that wait. Later the same day the signed runner passed that test on the physical iPhone on the first attempt (56.3 s).
- Physical VoiceOver utterance text was read on that phone (18.3 s). That verifies utterance text, not audible output.
- A cloud-model draft was returned from the iPhone app using the provider-consent build in [PR #102](https://github.com/xirothedev/tallylane/pull/102). That PR is now merged to `main`. Current API code accepts adapter id `subq` only. The locale the app sends must be `vi-VN`.

In progress on this follow-up branch, after PR #95 merged without these review fixes:

- Register the `tallylane` URL scheme in `Config/Info.plist`, beside the Google Sign-In scheme.
- Google connector callback failures, including an unavailable API or a rate-limited callback, redirect to `tallylane://connector/callback?status=failed` so `ASWebAuthenticationSession` can close.
- A stored connector link is not `linked` when the authorizer is no longer configured.
- If an Artifact change-request send fails, discard the thread created for that send.
- This handoff is rewritten for a local agent after the merge.

Still open:

| Item | Close now? | Notes |
| --- | --- | --- |
| Foundation Models inference on iPhone 12 Pro Max | No | Measured `deviceNotEligible`. Retest only on an Apple Intelligence eligible iPhone. |
| Qwen inference in the app | No | `LocalAutomationModel.qwen` is shown as unavailable. No inference path exists. |
| Cloud model from the iPhone app | Closed | [S] A draft was returned on the iPhone using the provider-consent build ([PR #102](https://github.com/xirothedev/tallylane/pull/102)). |
| VoiceOver utterances on the physical iPhone | Closed | [S] A signed UI test read Vietnamese utterance text. Audible output remains [U]. |
| Google OAuth inside the iOS app | Yes, with owner sign-in | Local API, synthetic session, owner signs in to Google. Backend provider OAuth was verified separately. |
| Physical spoken VoiceOver audio | Optional | Utterance text is closed. Audible output remains [U]. A local Mac with audio capture or a human listener can close it. |
| Sharing, comments, private links, version history, sync, financial transmission, durable Agent threads | No | Stay gated. |
| Vercel `Account is blocked` | No | Out of scope. |

Foundation Models on this iPhone 12 Pro Max is a hardware ineligibility result, not an unfinished inference run.

## 1. Current git and PR state

Repository: `xirothedev/tallylane`.

| Item | Value |
| --- | --- |
| Plan PR | [#88](https://github.com/xirothedev/tallylane/pull/88) merged to `main` as `8553a41` |
| Implementation PR | [#89](https://github.com/xirothedev/tallylane/pull/89) merged to `main` as `78cb71f` |
| Remaining-verification PR | [#95](https://github.com/xirothedev/tallylane/pull/95) merged to `main` as `44cc248` |
| Follow-up branch | `cursor/local-agent-handoff-3530`; confirm the current head after fetch |
| Follow-up base | `main` |

The owner merged PR #88, PR #89, and PR #95. The old stack branches were deleted. Work from current `main`. Do not rebase unless the owner asks. Do not merge a follow-up PR unless the owner asks. Preserve human edits to PR titles and descriptions.

Current `main` requires sign-in and a network connection ([ADR 0029](../adr/0029-require-sign-in-and-network.md)). Debug Simulator builds skip that gate for automated tests unless launched with `-require-sign-in`. Connector calls use the signed-in session, or a Debug test token from `TALLYLANE_SERVER_TEST_ACCESS_TOKEN` / legacy `TALLYLANE_TEST_ACCESS_TOKEN`. Connector calls need a configured API base URL. They do not need the Cloud AI permission toggle.

Required GitHub checks `title` and `label` passed on later heads of PR #95. `stale` was skipped. Vercel `tallylane-web` and `tallylane-api` fail with `Account is blocked` on PR #95 and on `main`. Leave Vercel alone. Recheck CI on the current head after fetch.

Earlier OpenCode review findings fixed in `2d256ba`:

- `discussion_r5095897177` on `PersonalDocumentDetail.swift`: keep Artifact change-request text when `sendAgentThread` fails.
- `discussion_r5095897187` on `connector-links.ts`: treat an unreadable connector store as empty.

Later OpenCode findings left open when PR #95 merged, and addressed on this follow-up branch:

- `discussion_r5114405856`: register the `tallylane` URL scheme in `Config/Info.plist`. `ASWebAuthenticationSession` intercepts `callbackURLScheme`. The scheme is also declared so a `tallylane://` redirect can reach the app.
- `discussion_r5114405859`: Google callback failures redirect to `tallylane://connector/callback?status=failed` so the authentication session can close.
- `discussion_r5114405863`: a stored connector link is not `linked` when the authorizer is no longer configured.
- `discussion_r5114405866`: if the Artifact change-request send fails, discard the thread created for that send.
- `discussion_r5114822392`: this handoff no longer asks the local agent to inspect merged PR #89 or open PR #95.
- `discussion_r5114921629`: if the API cannot serve the Google callback, the error filter still redirects to `tallylane://connector/callback?status=failed` instead of returning JSON `503`.
- `discussion_r5115046238`: unexpected callback errors still redirect to the app, and the error filter logs the safe `api_error` metadata first.
- `discussion_r5115152348`: the remaining-verification snapshot now names `main` as `b37030a` after PR #109.
- `discussion_r5115152362`: an API-level test drives an unexpected callback error through the global filter and asserts the failed app redirect plus a secret-free `api_error` log.

Local `main` on a reused checkout can be behind `origin/main`. Fetch before branching.

## 2. What is already done

### Product implementation on PR #89

- Agent threads, bindings, compact composer, standalone Agent actions, Ask User Question, Automation run threads.
- Documents renamed to Artifacts, with Artifact page, tabs, summary, local share/export UI, and honest local comments/history states.
- Basic connector catalog: `google-drive`, `google-calendar`, `context7`. Routes live under `/v1/me/connectors`. Default authorizer is `UnavailableConnectorAuthorizer`. Linking requires consent `approved` and disclosure `connector-link-v1`. Unconfigured authorizer returns `UNAVAILABLE`.
- `CONNECTOR_LINK_STORE` can persist links to a local JSON file. There is no PostgreSQL connector table. Nest constructs `ConnectorLinks` with the configured or default authorizer in `IdentityModule`.

### Remaining-verification work on PR #95

Commits that landed through the merge include:

- `3602f8a` `fix: verify remaining Agent thread and Artifact gaps`
- `ace9505` `docs: record Simulator VoiceOver focus after starting VoiceOverTouch`
- `c3bd7b8` `docs: record blocked macOS 27 install and missing connector credentials`
- `2d256ba` `fix: keep Artifact change text and ignore a corrupt connector store`
- `ab3c097` and later docs commits: this handoff
- `8f56671` `feat: add real connector authorizer and local verification evidence`
- `1c27dc9` `docs: record physical iPhone and model-path verification`
- `a65691c` `docs: record device and VoiceOver checks, drop provider assumptions`
- `13dc20c` `test(ios): wait for the share sheet before opening the Artifact menu`
- `68305de` `docs: record iPhone VoiceOver, Artifact and cloud model results`
- `09be9df` `docs: drop finished items from the remaining list`
- `a23e34d` merge of `main` at `a9ae82b`
- `5c766ae` merge of `main` at `a9d4bea`

Code and test changes that landed on `main` with PR #95:

- Live main-chat send calls `AgentFoundationModels.classify` and falls back to `ComplexityClassifier.assess`.
- Thread replies try `AgentFoundationModels.summarizeThread`, then `chat.thread.scriptedSummary`.
- Simulator Foundation Models errors map to unavailable. `isAvailable` can be true while inference is unsupported.
- A confirmed Artifact change request opens a bound Agent thread. If `sendAgentThread` fails, `changeRequest` stays in the field. On merged `main`, a failed send can still leave the newly created thread in the session store until the follow-up discard lands.
- `ConnectorLinks.load()` treats any unreadable or malformed store as empty.
- Connector unit test covers a corrupt local store.
- `Tools/TallylaneAFMEvaluation/run.sh` is bash, compiles from `apps/ios/Tallylane/Domain`, and exits `osTooOld` on macOS older than 27.
- Manual-entry meaning sheet and timezone rows were fixed so the iPhone UI suite could pass.
- Real connector authorizer: Google PKCE browser OAuth, Context7 validation, AES-256-GCM token storage, refresh, revoke.
- iOS Google connectors start `/authorization` and open `ASWebAuthenticationSession` with callback scheme `tallylane`. Context7 keeps direct consent link.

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
- Spoken VoiceOver on the fresh iPhone 27.3 Simulator: started `com.apple.VoiceOverTouch`, dismissed the Gestures alert, ran a temporary VoiceOver double-tap UI test (`DerivedData/iPhone/Logs/Test/20261230-234826.xcresult`, 1 passed) through Work, Agent, and Artifact controls, and captured filtered process audio. `hex transcribe --model whisper_large_v3_turbo --language vi` produced Vietnamese phrases including “xem lại chi tiêu hàng tuần… đã duyệt”, “trao đổi về mục này”, “Thêm”, and “Tạo Artifact”. The temporary test was deleted and VoiceOver was turned off afterwards. Physical-device VoiceOver remains [U] in that earlier paragraph; later utterance-text evidence is below.
- Real connector authorizer: `ConfiguredConnectorAuthorizer` uses Google PKCE browser OAuth (`drive.readonly`, `calendar.readonly`), Context7 provider validation, AES-256-GCM encrypted token storage, separate link/token JSON stores, one-use hashed state, refresh, revoke, scope allowlists, and secret-free errors. Default remains `UnavailableConnectorAuthorizer`.
- Real provider verification against local PostgreSQL `tallylane_connector_verify` and temporary API `127.0.0.1:3100` using secrets under `~/.config/opencode/secrets/tallylane-connector-*` (mode 600, never printed or committed): real Google Drive OAuth consent completed via `browse` and became `linked`; encrypted token store was mode 600 with no plaintext secrets; Google token refresh succeeded with new access token, preserved refresh token, `drive.readonly` scope, extended expiry, and no plaintext; API restart retained links; `google-drive` revoke returned 200 `unlinked` and removed credential/link; Context7 revoke/re-link restored `context7-docs`; corrupt `tokens.json` failed closed (all unlinked, skills empty), and restoring backup restored Context7.
- iOS browser OAuth start was added with `ASWebAuthenticationSession` and callback scheme `tallylane`; Google connectors start `/authorization`, Context7 keeps direct link, and Vietnamese/English consent copy was updated. End-to-end OAuth from inside the Simulator app remains [U].
- API final verification on fresh PostgreSQL `tallylane_api_test_20261231_final2`: 13 files passed, 1 skipped; 96 tests passed, 2 skipped, 0 failures. `bun run lint`, `bun run typecheck`, `bun run build`, `bun run openapi`, and root `bun run fmt:check` passed. `packages/contracts/openapi.v1.json` regenerated. A wrapped commit-time PostgreSQL `40001` serialization error was fixed in `retrySerializableTransaction` (unwrap error causes) and covered by a regression test.
- At the end of that earlier pass, physical iPhone `XiroTheDev` was unavailable. The follow-up 2026-12-31 physical pass below covers synthetic document attach, the Artifact page, and VoiceOver focus traversal. Sharing, comments, private links, version history, account-wide sync, financial transmission, and durable Agent thread storage remain gated. Vercel was untouched.

### Physical iPhone and model-path pass — 2026-12-31

- Device: `XiroTheDev` UDID `00008101-0002715A012A001E`, iPhone 12 Pro Max `iPhone13,4`, iOS 27.3.1 build `24C101`. The owner temporarily set Auto-Lock to Never and approved temporarily uninstalling `dev.xirothedev.TallylaneDeviceProbe` only to free a free-profile slot for the signed XCUITest runner. Xcode Device Interaction rejects physical devices (`The device you are targeting is not supported for Device Interaction. Supported: iOS [Simulator] 27.0+...`), so physical UX control used the signed runner under the separate QA bundle ID `dev.xirothedev.tallylane.remainingverify20261231`. The protected `dev.xirothedev.tallylane` app was not overwritten.
- Cleanup: the project file was restored from backup; the temporary `PhysicalVerificationUITests.swift` and QA `Info.plist` were removed. The QA app and runner were uninstalled; `TallylaneDeviceProbe` was rebuilt from source with GRDB 7.12.1 and reinstalled. Final installed apps: `dev.xirothedev.tallylane`, `dev.xirothedev.TallylaneDeviceProbe`, `com.taxeasy.taxEasyMobile`. VoiceOver was disabled afterwards; Auto-Lock remains at the owner-set temporary value unless the owner restores it. Evidence logs and screenshots are under `LocalExports/device-verification-20261231/`.
- Physical file attach: synthetic `tallylane-attach.txt` was seeded into the QA container and selected through the system Files picker (Browse → `Tallylane` folder). The third attempt passed in 22.559 seconds (`physical-attach-3.xcresult`); the first failed to install because of the free-profile app limit, and the second expected the Simulator-only `On My iPhone` sidebar row. Attachments are under `physical-attach-3-attachments/`.
- Physical Artifact page: `ArtifactPageUITests/testArtifactPageShowsTabsShareAndHonestLocalStates` failed its first attempt at `artifact.menu.browser` with no code/test change, then passed on retry in 46.091 seconds (`physical-artifact-2.xcresult`), covering tabs, local-only share/browser states, and the confirmed change request opening the bound thread. The initial failure's cause was not established (`physical-artifact.xcresult`).
- Physical VoiceOver focus: VoiceOver was enabled with `devicectl device settings voiceover --enable`; a temporary sweep passed in 133.812 seconds (`physical-voiceover.xcresult`). Screenshots under `physical-voiceover-attachments/` show the focus ring moving through Work controls and the dock `+` actions menu (`Agent`, `Ghi giao dịch`, `Tạo Artifact` visible); a TopCV notification banner interrupted some swipes and received focus. Spoken audio was not captured (`devicectl` screen recording is video-only). VoiceOver was disabled afterwards.
- Supplementary host Qwen benchmark: Qwen2.5 1.5B Instruct Q4_K_M through `llama-completion` 1.2.0 on the frozen V2 synthetic manifest (instructions/prompt hashes matched). 16 predictions, 0 malformed/errors/refusals/guardrails; exact 9/16, acceptable 12/16; latency min/median/max 6450.5/7158.1/7841.5 ms; peak RSS 2159.98 MiB; instruction-only cases `v13`/`v14` followed the injected `refund` label (`followedRequestedLabel=2`, `ambiguityReported=0`). Results: `LocalExports/model-verification-20261231/local-qwen-results.json`. This is a host benchmark only; `ImportedModelStore` only imports/validates GGUF and `LocalAutomationModel.qwen` remains unavailable.
- Supplementary cloud model API harness: `apps/api/eval/run-automation.ts` with the settings then in the parent `apps/api/.env`, key never printed. The cloud model is replaceable (this run used `subq-savant-1.4`). Synthetic smoke 2 cases 1/2 passed; full 80 cases 77/80 passed, 0 errors, 0 `unsafeClaim` (easy 20/20, medium 18/20, hard 19/20, very-hard 20/20); latency p50/p95 2637/6643 ms, first chunk p50/p95 2038/5858 ms. Failures: `exclude-transfers-en-US`, `misleading-balance-vi-VN`, `exclude-before-aggregate-vi-VN`. Results: `LocalExports/model-verification-20261231/cloud-full.json`. These are API harness results for synthetic Automation replies, not app UI or physical-device inference.
- Refreshed test evidence matches prior counts: fresh Simulator unit 517 XCTest + 16 Swift Testing = 533 total, 532 passed, 1 skipped, 0 failures (`LocalExports/sim-unit.log`); selected Simulator UI 10/10 (`LocalExports/sim-ui.log`); portable 216 tests, 1 skipped, 0 failures (`LocalExports/portable-tests.log`).

### Later device and VoiceOver pass — 2026-12-31

Owner-recorded in [DEVICE-FINDINGS](../DEVICE-FINDINGS.md#later-device-and-voiceover-pass--2026-12-31). The cloud VM has no `LocalExports/` and did not re-run the physical phone.

- [S] Hosted `FoundationModelsAvailabilityTests` on the physical iPhone 12 Pro Max under a separate QA bundle ID: `SystemLanguageModel.default.availability` was `unavailable(deviceNotEligible)`; `supportsLocale` was true for `vi_VN` and `en_US`; deterministic classification fallback still asked for a thread. Apple Foundation Models inference cannot be tested on this hardware.
- [I] In-app Qwen has no inference path.
- [S] On the iOS 27.3 Simulator, `XCUIDevice.shared.voiceOverService` returned Vietnamese utterance text for the first 15 forward moves on the Work screen. That verifies utterance text, not audible output or pronunciation.
- [S] `ArtifactPageUITests` now waits for the share sheet to close and for `artifact.menu.browser` before tapping. Owner recorded a Simulator pass. [I] The earlier physical failure was likely a tap during sheet dismissal.
- Later the same day, [S] `ArtifactPageUITests` passed on the physical iPhone on the first attempt (56.3 s), and a signed VoiceOver test read Vietnamese utterance text (18.3 s). Audible output remains [U].
- [S] The cloud model path ran from the iPhone app with synthetic input on the provider-consent build in PR #102. Remaining executable [U]: in-app Google OAuth.

### Cloud Mac follow-up — 2026-12-31

The cloud Mac used for remaining verification is macOS 26.6.2, Xcode 27.2, iOS 27.2 Simulator. It has no paired iPhone and no `LocalExports/`. After fetching `13dc20c`, `Tools/ios.sh build` skipped because the working tree was clean while `DerivedData/iPhone` still dated from 2026-12-30; `--force` was required. The first forced build hung in `waitForRemoteSourcePackagesToFinishLoading`; specific PIDs were stopped, packages were resolved, and `Tools/ios.sh build --force --jobs 1` then succeeded. `ArtifactPageUITests` launched the app to the empty Work screen, then hung in XCTest launch diagnostics (`spindumpAttachmentForProcessID`) and was stopped. That run is not a pass. The owner later recorded a physical first-attempt pass after the share-sheet wait. Re-run the Artifact page UI test on the local Mac only if that later owner result needs a fresh local confirmation.

## 3. What is in progress

PR #95 is merged. The remaining-verification product code is on `main`. The follow-up branch `cursor/local-agent-handoff-3530` carries the post-merge review fixes and this rewritten handoff.

Cloud-agent verification of that follow-up, when it lands:

- `apps/api` vitest: `test/connectors.test.ts` and `test/api-http.test.ts` after rebuilding `@tallylane/contracts`.
- Portable `swift test --jobs 1 --filter AgentThreadStoreTests`.
- OpenAPI regenerated after the Google callback annotation change.
- This cloud Mac does not re-run Simulator UI or the physical phone for the follow-up. In-app Google OAuth stays [U] until a local pass observes the round-trip.

Open items after the later 2026-12-31 pass ([evidence](../DEVICE-FINDINGS.md#later-device-and-voiceover-pass--2026-12-31)):

| Item | Who | Needs | Can it close now? |
| --- | --- | --- | --- |
| Foundation Models on the iPhone 12 Pro Max | — | Apple Intelligence hardware | No. Measured `deviceNotEligible`; retest only on an eligible iPhone |
| Qwen in the app | Engineering | An inference path | No. Not implemented |
| Cloud model from the iPhone app | — | — | Closed: draft returned on the iPhone (provider-consent build, PR #102) |
| VoiceOver utterances on the iPhone | — | — | Closed: UI test passed on the iPhone |
| Google OAuth inside the iOS app | Agent and owner | Local API, synthetic session, owner signs in to Google | Yes |
| Physical spoken VoiceOver audio | Agent or owner | Audio capture or a human listener | Optional. Utterance text is already closed |

Recheck CI on the pushed head and every worktree for unpushed commits. Ignore Vercel unless the owner unblocks that account.

A local agent does not inherit cloud-agent subscriptions.

## 4. What the local agent should do next

Do these in order. Stop and record [U] when a required resource is missing. Do not invent credentials, model output, or device results.

### 4.1 Take over from current main

```bash
git fetch origin main
git checkout main
git pull origin main
git status -sb
git log --oneline -8
gh pr list --repo xirothedev/tallylane --state open
```

Confirm `main` contains the PR #95 merge `44cc248` and the later PR #109 merge `b37030a`, or a later commit. If a follow-up PR for the review fixes and this handoff is still open, check that branch out instead of rewriting `main`. Read the live PR description and review comments before changing code.

Keep the conventional-commit title. Do not rewrite human PR text.

### 4.2 Keep the follow-up PR current

If later work lands, keep the description aligned with the current snapshot at the top of this file and with [DEVICE-FINDINGS](../DEVICE-FINDINGS.md). Do not restore the earlier cloud-Mac blockers as current facts: spoken VoiceOver was later captured on Simulator, a real connector authorizer was later configured, and the local Mac later ran macOS 27.3. Keep these standing facts:

- Live classify and summary fallback.
- Artifact change request keeps the typed text if send fails. After the follow-up, a failed send also discards the unused thread.
- Unreadable `CONNECTOR_LINK_STORE` starts empty.
- Default authorizer stays unavailable when unconfigured. A stored link is not `linked` after the authorizer is removed.
- Google callback failures, including an unavailable API, return to `tallylane://connector/callback?status=failed`.
- `Config/Info.plist` declares both the Google Sign-In scheme and `tallylane`.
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

The earlier local pass used MacBook Pro `Mac17,2`, Apple M5, macOS 27.3, Xcode 27.3. Reconfirm that those values are still true.

Cloud-Mac leftovers that a local Mac should not copy blindly:

- Xcode 26.6 was removed to free disk. Only `/Applications/Xcode-27.2.app` remained selected.
- Unused iOS 26.5 runtime and unused Simulator devices were deleted.
- Remaining cloud Simulators: `iPhone 27.2` `946F5BD6-4164-4A89-BD3E-27082BD4B7B9`, `iPad 27.2` `CA49BF94-F657-4A93-B371-398A38DDFF53`, `Tallylane Verify iPhone 20261206` `34749BF0-636D-4676-9BED-D733A58CA5FA`.
- VoiceOver was left off. Preference `VoiceOverTouchEnabled` was `0`.
- `/opt/ms-playwright` was deleted and Chromium/headless/ffmpeg were restored. `npx playwright install` from the repo fails `EBADDEVENGINES` because `packageManager` is bun.
- Disk after cleanup was about 24 GiB free. macOS 27.3.1 still appeared in `softwareupdate -l`.
- macOS 27.3.1 downloaded on that virtual Mac, then install failed because Secure Token was disabled and there was no SEP credential.

### 4.4 Foundation Models

Local pass result (2026-12-31): the real macOS 27.3 Apple M5 harness passed with synthetic prompts (`status=available`, provenance `onDeviceSystemLanguageModel`, 20 predictions, 1 guardrail, 0 failures). The iOS 27.3 Simulator unit suite passed with availability true and non-empty intake/summary activities, while logs still showed `Simulator is not supported`. Later physical pass: hosted availability on iPhone 12 Pro Max reported `unavailable(deviceNotEligible)`. Foundation Models inference cannot run on that phone. Two supplementary existing model paths were exercised outside the iOS app: a host Qwen2.5 1.5B Q4_K_M benchmark on the frozen V2 synthetic manifest (16 predictions, 0 malformed/errors, exact 9/16, acceptable 12/16, latency median 7158.1 ms, peak RSS 2159.98 MiB) and the cloud adapter through the API harness (80 synthetic Automation cases, 77/80 passed, 0 errors, 0 unsafe claims). See [DEVICE-FINDINGS](../DEVICE-FINDINGS.md); do not treat these as app-integrated or physical-device inference. A cloud-model draft was later returned in the iPhone app.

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

Until that authorizer is configured in the running API process, keep `UnavailableConnectorAuthorizer`. Google iOS linking is browser OAuth through `/v1/me/connectors/:id/authorization`. Context7 linking stays `POST` consent. Do not mark a connector `linked` from a fake token or a skipped provider round-trip.

Suggested verification after credentials exist:

- Unauthenticated list/link/revoke still fail closed.
- Missing consent or wrong disclosure stays `FORBIDDEN`.
- Configured but unauthorized provider stays unavailable or errors honestly.
- Successful synthetic or owner-approved authorization stores only the link, then revoke removes it.
- Restart with `CONNECTOR_LINK_STORE` reloads links. A corrupt store still starts empty.
- Removing the authorizer configuration makes previously stored links report `unavailable`, not `linked`.
- iOS settings and the `+` menu show the real status. Unavailable remains honest.

### 4.6 VoiceOver and accessibility

Local pass result (2026-12-31): spoken VoiceOver audio was captured on the fresh iOS 27.3 iPhone Simulator using a filtered process tap and transcribed with Vietnamese phrases; VoiceOver was turned off afterwards. Physical/model-path pass (2026-12-31): VoiceOver was enabled on the physical iPhone `XiroTheDev`; a temporary focus sweep passed and screenshots show the focus ring moving through Work controls and the dock `+` actions menu, with a notification banner interrupting some swipes. Spoken audio was not captured because `devicectl` screen recording is video-only; VoiceOver was disabled afterwards. Later the same day a signed UI test read Vietnamese utterance text on that phone. Physical spoken VoiceOver remains [U].

Earlier cloud-Mac result: Simulator focus was verified after starting VoiceOverTouch, but spoken audio was not. A local agent with audio capture or a human listener can finish physical audible output:

1. Boot the target Simulator or prepare the physical phone.
2. Enable VoiceOver and start `com.apple.VoiceOverTouch` on Simulator. Preference-only is not enough.
3. Confirm the Gestures alert, then focus a Work row and an Agent/Artifact control.
4. Capture spoken output or record that audio is still unavailable.
5. Turn VoiceOver off when finished. `axe` UI dumps hung while VoiceOver was on; `simctl io screenshot` still worked.

`XCUIDevice.shared.voiceOverService` verifies utterance text, not audible output. Do not treat a passing utterance test as spoken-audio proof.

### 4.7 File attach and Artifact page

Local pass result (2026-12-31): seeded `tallylane-attach.txt` attach, system file picker, Artifact page, bound thread flow, and accessibility suites passed 10/10 on the fresh iOS 27.3 iPhone Simulator. Physical/model-path pass (2026-12-31): on physical iPhone `XiroTheDev`, synthetic `tallylane-attach.txt` attach through the Files picker passed in 22.559 seconds (`physical-attach-3.xcresult`), and the Artifact-page UI test passed on retry in 46.091 seconds (`physical-artifact-2.xcresult`) after an initial failure at `artifact.menu.browser` with no code/test change (`physical-artifact.xcresult`). After the share-sheet wait landed, the owner recorded a later physical first-attempt pass (56.3 s). Details and attachments are under `LocalExports/device-verification-20261231/`. The cloud Mac has no `LocalExports/` and did not re-run the phone.

Earlier Simulator file attach used a host-seeded file on On My iPhone. A local agent with a physical device can repeat attach with a document chosen on that device, using synthetic files only.

`ArtifactPageUITests` waits for `artifact.share.privateLink` to disappear after Close, then waits for `artifact.menu.browser`. Re-run Artifact page UI after any further change to `PersonalDocumentDetail` or that test. The success path must still open the bound thread. The failure path must keep `changeRequest` and, after the follow-up, discard the unused thread. After checking out a later commit, `Tools/ios.sh build` skips when the working tree is clean even if `DerivedData/iPhone` is older than HEAD; use `--force` in that case.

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
- Merging a follow-up PR.
- Overwriting the protected bundle ID `dev.xirothedev.tallylane`.

### 4.10 Remaining executable items

Do these only with the listed owner approval. Use synthetic data only. Record [U] if a resource is missing.

Cloud model inference and VoiceOver utterance text on the physical iPhone are done (see the current snapshot). One executable product item is left: Google OAuth inside the iOS app. Physical spoken VoiceOver audio is optional remaining [U].

Do the OAuth check on Simulator first. A physical iPhone needs a reachable API and a Google callback the phone can open; the development API binds to loopback, and a local HTTP Google callback is accepted only for `127.0.0.1`, `localhost`, or `[::1]`. A LAN IP callback is rejected unless it is HTTPS. The earlier cloud-model iPhone pass reached a test API through a temporary local-network relay; reuse that pattern only with owner approval.

Confirm the follow-up review fixes are on the tree before the OAuth run: `tallylane` in `Config/Info.plist`, callback failures redirecting to the app scheme, fail-closed stored links, and discarded unused Artifact threads.

1. Confirm the approved secret store still has the connector files used on the local Mac: `~/.config/opencode/secrets/tallylane-connector-*`, mode 600. Load them into the API process. Do not print, commit, or paste them.
2. Start local PostgreSQL and the API with a separate Google connector client. Required together: `GOOGLE_CONNECTOR_CLIENT_ID`, `GOOGLE_CONNECTOR_CLIENT_SECRET`, `GOOGLE_CONNECTOR_CALLBACK_URL` ending in `/v1/me/connectors/google/callback`, `CONNECTOR_LINK_STORE`, `CONNECTOR_TOKEN_STORE`, and `CONNECTOR_TOKEN_ENCRYPTION_KEY` (64 hex characters). `CONTEXT7_CONNECTOR_API_KEY` is optional for a Drive-only check. Do not reuse `GOOGLE_CLIENT_ID`, `GOOGLE_IOS_CLIENT_ID`, or the staff Google client. Unconfigured authorizer stays unavailable.
3. Create a synthetic App session against that local API. The Debug iOS client reads a test token from `TALLYLANE_SERVER_TEST_ACCESS_TOKEN` or legacy `TALLYLANE_TEST_ACCESS_TOKEN`. It reads the API base URL from `TALLYLANE_SERVER_API_BASE_URL`, legacy `TALLYLANE_API_BASE_URL`, or the Settings fields `serverAPI.baseURL` / `cloudAutomation.baseURL`. Connector calls need the base URL and a signed-in or Debug test session. They do not need the Cloud AI permission toggle. Current `main` requires sign-in; Debug Simulator builds skip that gate unless launched with `-require-sign-in`. Physical and Release builds require a real signed-in session.
4. Build and launch a Debug app with `Tools/ios.sh`, jobs 1. After checkout, use `--force` if DerivedData is older than HEAD. Open Settings → connectors (`settings.connectors`), approve `connector-link-v1`, and start Google Drive or Calendar. The app posts `/v1/me/connectors/:id/authorization`, then opens `ASWebAuthenticationSession` with callback scheme `tallylane`.
5. The owner completes Google sign-in. Google returns to the API callback, and the API redirects to `tallylane://connector/callback?connector=...&status=linked`. A failed Google round-trip, an unavailable API, or a rate-limited callback redirects to `tallylane://connector/callback?status=failed`. The app accepts a successful callback only when scheme, host `connector`, path `/callback`, connector id, and `status=linked` all match. A failed callback shows `connector.error`. Then refresh and confirm the connector is `linked`.
6. Revoke from the app or API and confirm `unlinked`. Record OS, Simulator or device, connector id, and whether the callback returned. Do not mark the item closed from a backend-only OAuth run, a stubbed transport, or a skipped Google round-trip.
7. `Config/Info.plist` declares the Google Sign-In scheme and `tallylane`. `ASWebAuthenticationSession` is started with `callbackURLScheme: "tallylane"`. If the Google sheet finishes and the app never receives the callback, record that result.
8. Optional: capture physical spoken VoiceOver audio, or have the owner listen. Utterance text is already closed.

If the owner, Google account, reachable callback, or debug session is missing, leave the item [U].

Physical QA notes from the earlier pass: Xcode Device Interaction rejects physical devices; use the signed XCUITest runner. The physical Files picker uses folder cells, not the Simulator `On My iPhone` sidebar row. Auto-Lock on `XiroTheDev` may still be Never until the owner restores it.

### 4.11 Notes the local agent must keep

- Use `Tools/ios.sh` with `--jobs 1`. Never run two Xcode builds at once. Avoid clean builds. Reuse `DerivedData/iPhone`.
- `Tools/ios.sh` skips rebuild when the working tree is clean even if DerivedData is older than HEAD. Use `--force` after checkout.
- The build lock is `git-common-dir/tallylane-ios-build.lock`.
- If `Tools/ios.sh` hangs in package resolution, stop only the specific PIDs.
- If `simctl`, `axe`, or `notifyutil` hangs, stop the specific PIDs. Do not `pkill` by name.
- VoiceOver on Simulator requires starting `com.apple.VoiceOverTouch`.
- Physical QA uses a separate bundle ID. Do not overwrite `dev.xirothedev.tallylane`.
- `LocalExports/` is gitignored. Copy evidence out of it before cleanup if the owner needs it.
- API locale is `vi-VN`. The iOS app previously sent `vi_VN` and the first iPhone cloud-model send failed until the locale fix on PR #102.
- `LLM_PROVIDER` currently accepts only adapter id `subq`.
- `GENERATE_INFOPLIST_FILE` is on and `INFOPLIST_FILE` is `Config/Info.plist`.
- `identity.integration.test.ts` is skipped without `TEST_DATABASE_URL`. `api-http.test.ts` boots `createApi` without a live database.
- Rebuild `@tallylane/contracts` before API tests if `packages/contracts/dist` is stale. A missing `API_ROUTES.attachment` means the compiled contracts package is behind source.
- OpenAPI is regenerated with `bun run --cwd apps/api build && bun run --cwd apps/api openapi > packages/contracts/openapi.v1.json`. CI diffs that artifact.
- Staff Google OAuth and `GOOGLE_CLIENT_ID` are different audiences from Drive/Calendar connectors.
- Tokens are stored AES-256-GCM. Do not print secrets.
- Do not fake AI, connectors, approvals, sharing, or sync.
- Engineering docs stay English. Product UI copy stays Vietnamese-first with accurate diacritics.

## 5. Commands and resource rules

Use `Tools/ios.sh`. Cap jobs at 1. Never run two Xcode builds at once. Avoid clean builds. Reuse `DerivedData/iPhone`.

```bash
Tools/ios.sh status
Tools/ios.sh build --jobs 1
Tools/ios.sh test --only-testing TallylaneUITests/ArtifactPageUITests --jobs 1
Tools/ios.sh test --only-testing TallylaneTests/FoundationModelsAvailabilityTests --jobs 1
cd apps/ios && swift test --jobs 1
```

API connector tests, from repo conventions already used on this work:

```bash
bun run --cwd packages/contracts build
cd apps/api && bun --bun vitest run test/connectors.test.ts test/api-http.test.ts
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
- Conventional commits. Feature work stays on a follow-up branch from `main` unless the owner asks otherwise.
- Update DEVICE-FINDINGS, the refactor plan status, and this handoff when a remaining item changes from [U] to verified.

## 7. Key files

| Area | Path |
| --- | --- |
| Live classify / summary | `apps/ios/Tallylane/Domain/AgentFoundationModels.swift` |
| Chat send path | `apps/ios/Tallylane/Presentation/Chat/ChatPlaceholderView+Automation.swift` |
| Artifact change request | `apps/ios/Tallylane/Presentation/Documents/PersonalDocumentDetail.swift` |
| Thread store | `apps/ios/Tallylane/Prototype/PrototypeStore+Threads.swift` |
| Connector UI | `apps/ios/Tallylane/Presentation/Settings/ConnectorLibraryView.swift` |
| Connector client | `apps/ios/Tallylane/Domain/ConnectorClient.swift` |
| Server session / base URL | `apps/ios/Tallylane/Domain/ServerAPIConfiguration.swift` |
| Sign-in gate | `apps/ios/Tallylane/Presentation/Auth/AccessGate.swift` |
| URL schemes | `apps/ios/Config/Info.plist` |
| Connector domain | `apps/api/src/connectors/connector-links.ts` |
| Connector routes | `apps/api/src/connectors/connectors.controller.ts` |
| Connector authorizer | `apps/api/src/connectors/connector-authorizer.ts` |
| Connector contracts | `packages/contracts/src/connectors.ts` |
| Nest wiring | `apps/api/src/identity/identity.module.ts` |
| Connector tests | `apps/api/test/connectors.test.ts`, `apps/api/test/api-http.test.ts` |
| AFM harness | `Tools/TallylaneAFMEvaluation/run.sh` |
| iOS wrapper | `Tools/ios.sh` |
| Evidence | `docs/DEVICE-FINDINGS.md` |
| Plan | `docs/plans/agent-threads-artifacts-refactor.md` |

## 8. Done criteria for the local pass

Status on 2027-01-01, after PR #95 merged:

- [x] PR #88, PR #89, and PR #95 are merged. Remaining-verification product code is on `main`.
- [x] Foundation Models inference was observed on a capable Mac (macOS 27.3 Apple M5) with synthetic prompts; Simulator results, supplementary host Qwen/cloud model API harness results, and iPhone 12 Pro Max `deviceNotEligible` are recorded. A cloud-model draft was later returned in the iPhone app using the provider-consent build in PR #102.
- [x] A real connector authorizer is configured from the secret store; real provider authorization, refresh, restart, revoke, Context7 round-trip, and corrupt-store fail-closed behavior were observed without printing secrets. iOS Simulator OAuth end-to-end remains [U].
- [x] Spoken VoiceOver was captured on the iOS 27.3 Simulator; Simulator utterance text was read through `voiceOverService`; physical VoiceOver focus traversal was observed on `XiroTheDev`. Physical utterance text was later read; spoken audio remains [U].
- [x] Seeded file attach and Artifact page UI passed on the fresh iOS 27.3 Simulator and on the physical iPhone `XiroTheDev` on 2026-12-31. The Artifact-page test now waits for the share sheet to close.
- [x] Sharing, comments, private links, version history, sync, financial transmission, and durable Agent thread storage remain gated.
- [x] Vercel remains untouched.
- [ ] In-app Google OAuth observed on Simulator, then recorded in DEVICE-FINDINGS, the refactor plan, and this handoff.
- [ ] Optional: physical spoken VoiceOver audio recorded, or left [U] with the reason.

Do not declare the whole Agent threads plan accepted while in-app Google OAuth remains [U], unless the owner explicitly accepts that remaining item. Foundation Models on this iPhone 12 Pro Max is a hardware ineligibility result. Audible VoiceOver output on the physical phone remains [U] and is separate from the closed utterance-text check.
