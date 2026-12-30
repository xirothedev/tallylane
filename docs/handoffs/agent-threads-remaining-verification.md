# Handoff: Agent threads, Artifacts, connectors, and remaining verification

Date: 2026-12-30. Audience: a local agent on a Mac with Xcode, Simulator, optional paired iPhone, Secure Token / SEP, and an approved secret store.

This is the execution handoff for the Agent threads / Artifacts / connectors pass and the remaining unverified items. Read [PRODUCT.md](../../PRODUCT.md), [GLOSSARY.md](../../GLOSSARY.md), [COMPLIANCE.md](../../COMPLIANCE.md), [ARCHITECTURE.md](../../ARCHITECTURE.md), [ADR 0023](../adr/0023-agent-threads-and-conversation-components.md), [ADR 0024](../adr/0024-artifacts-and-basic-connectors.md), the [refactor plan](../plans/agent-threads-artifacts-refactor.md), and [DEVICE-FINDINGS](../DEVICE-FINDINGS.md) before changing product behavior.

Evidence tags stay [V], [S], [I], [H], [U]. Simulator success is not device proof. Do not fake AI, connectors, approvals, sharing, or sync.

## 1. Current git and PR state

Repository: `xirothedev/tallylane`.

| Item | Value |
| --- | --- |
| Implementation PR | [#89](https://github.com/xirothedev/tallylane/pull/89) `feat(chat): add Agent threads, Artifacts, and connectors` |
| Implementation branch | `cursor/agent-threads-artifacts-3530` at `c53e5c0` |
| Implementation base | `docs/agent-threads-artifacts-plan` |
| Remaining-verification PR | [#95](https://github.com/xirothedev/tallylane/pull/95) `fix: verify remaining Agent thread and Artifact gaps` |
| Remaining-verification branch | `cursor/remaining-verification-3530` at `2d256ba` |
| Remaining-verification base | `cursor/agent-threads-artifacts-3530` |
| Plan PR | [#88](https://github.com/xirothedev/tallylane/pull/88) |

Stack, lowest first: plan branch → PR #89 → PR #95. Do not retarget #95 onto `main` unless the owner asks. Do not merge either PR unless the owner asks. Preserve human edits to PR titles and descriptions.

PR #95 head `2d256ba` is pushed. Required GitHub checks `title` and `label` passed. `stale` was skipped. Vercel `tallylane-web` and `tallylane-api` fail with `Account is blocked` on both PR #95 and its base. Leave Vercel alone.

PR #95 description on GitHub is stale. It does not yet mention the blocked macOS 27 install, the missing connector credentials, or the two review fixes in `2d256ba`. Two OpenCode review threads are still open:

- `discussion_r5095897177` on `PersonalDocumentDetail.swift`: keep Artifact change-request text when `sendAgentThread` fails. Fixed in `2d256ba`. Reply and resolve after confirming the head.
- `discussion_r5095897187` on `connector-links.ts`: treat an unreadable connector store as empty. Fixed in `2d256ba`. Reply and resolve after confirming the head.

`ManagePullRequest` timed out repeatedly from the cloud agent, so those replies and the description update did not land.

Working tree on the cloud checkout was clean at `2d256ba`. Local `main` was behind `origin/main`; do not use that stale local `main` as a base.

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

These results prove fallback and Simulator UI. They do not prove on-device Foundation Models inference, real Google/MCP authorization, spoken VoiceOver, sharing, sync, or financial transmission.

## 3. What is in progress

Nothing is mid-edit on the remaining-verification branch. The unfinished work is verification and PR follow-through:

1. Update PR #95 description to match `2d256ba` and the 2026-12-30 findings.
2. Reply to and resolve the two OpenCode review threads.
3. Recheck CI on the current head. Ignore Vercel unless the owner later unblocks that account.
4. Remaining runtime verification listed in section 4.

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

Confirm head `2d256ba` or a later commit on the same branch. Read the two review comments before changing code.

If the review fixes are present, reply on each thread with the actual code behavior and resolve the thread. Then update the PR #95 description. Keep the conventional-commit title. Do not rewrite human PR text.

### 4.2 Close PR follow-through

Required description facts:

- Live classify and summary fallback.
- Artifact change request keeps the typed text if send fails.
- Unreadable `CONNECTOR_LINK_STORE` starts empty.
- Default authorizer stays unavailable.
- Simulator VoiceOver focus was observed; spoken audio was not.
- macOS 27.3.1 downloaded on the cloud Mac and failed to install.
- No Google/MCP connector credentials were present.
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

Goal: replace fallback-only evidence with a real inference result, or record why the local machine still cannot run it.

1. If the local Mac is older than macOS 27, the harness will keep reporting `osTooOld`. Upgrading needs owner approval, enough disk, and a volume owner with Secure Token / SEP. The cloud Mac downloaded `macOS 27.3.1-26C91` and then failed with `Failed to authenticate`, `Password rejected (3)`, Secure Token disabled for every local user, and `No existing SEP credential`. Do not treat a downloaded update as an installed OS.
2. After a real macOS 27 host exists:

```bash
Tools/TallylaneAFMEvaluation/run.sh
```

3. Probe `SystemLanguageModel.default` availability, `supportsLocale` for `vi_VN` and `en_US`, and an actual `LanguageModelSession` response. Availability is not inference.
4. On Simulator, rerun the AFM probe in `FoundationModelsAvailabilityTests`. Current Simulator evidence is fallback: `AFM raw available=true`, classify/summary mapped to unavailable.
5. Physical iPhone Foundation Models remain [U]. Pairing or installing on a device needs separate owner approval. Use a new bundle ID. Do not overwrite `dev.xirothedev.tallylane` or `dev.xirothedev.TallylaneDeviceProbe`. See [DEVICE-FINDINGS](../DEVICE-FINDINGS.md) and `Tools/ios.sh build --physical-device`.
6. The cloud Mac previously reported `deviceNotEligible` even before the OS upgrade. A virtual Mac can stay ineligible after macOS 27. Record the actual local result.
7. Use only synthetic prompts. Do not send real financial data to the model, PCC, or any cloud provider.

If inference works, record SDK, OS, locale, prompt class, raw outcome, fallback path, and whether the reply was used in Chat. If it fails, keep the deterministic fallback and leave the claim [U].

### 4.5 Real connector authorizer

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

Simulator focus was verified after starting VoiceOverTouch. Spoken audio was not. A local agent with audio capture or a human listener can finish this:

1. Boot the target Simulator.
2. Enable VoiceOver and start `com.apple.VoiceOverTouch`. Preference-only is not enough.
3. Confirm the Gestures alert, then focus a Work row and an Agent/Artifact control.
4. Capture spoken output or record that audio is still unavailable.
5. Turn VoiceOver off when finished. `axe` UI dumps hung while VoiceOver was on; `simctl io screenshot` still worked.

Physical-device VoiceOver remains [U] until a paired device and owner approval exist.

### 4.7 File attach and Artifact page

Simulator file attach used a host-seeded file on On My iPhone. A local agent with a physical device can repeat attach with a document chosen on that device, using synthetic files only.

Re-run Artifact page UI after any further change to `PersonalDocumentDetail`. The success path must still open the bound thread. The failure path must keep `changeRequest`.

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
# from apps/api, with the repo's bun test runner
bun test test/connectors.test.ts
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

The local pass is complete only when each remaining item is either verified with recorded evidence or left [U] with the missing resource named:

- PR #95 description and review threads match the code.
- Foundation Models inference is either observed on a capable Mac or device, or still [U] with OS, eligibility, and Simulator results recorded.
- Connector linking stays unavailable, or a real authorizer is configured from the secret store and a real provider authorization is observed without printing secrets.
- Spoken VoiceOver is either captured or still [U].
- Sharing, sync, and financial transmission remain gated.
- Vercel remains untouched.
- DEVICE-FINDINGS and this handoff are updated with the new evidence.

Do not declare the whole Agent threads plan accepted while physical-device AFM, real connector authorization, or spoken VoiceOver remain unverified, unless the owner explicitly accepts those remaining [U] items.
