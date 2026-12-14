# Production readiness

Owner decisions recorded on 2026-12-13. Start with a signed internal TestFlight using synthetic data. Follow with a local-first production release once the signed build and real-data gates pass. Apple and Google sign-in, selected-provider sync, and cloud processing each have their own release criteria. Use the handoffs below to assign work when those projects start.

| Surface | Current evidence | Next deliverable |
| --- | --- | --- |
| iOS and iPadOS | Adaptive SwiftUI app, fixture-backed Work and Inbox, Debug transaction ledger, real on-device Automation intake smoke-tested in English Simulator | Signed synthetic TestFlight, then a protected, recoverable local ledger and truthful feature availability |
| NestJS | Three synthetic milestones verified locally with compiled HTTP and PostgreSQL. Google, Apple emulator integration, broader Admin, diagnostics and hosted sync follow the approved plan. | [API handoff](../handoffs/nestjs-api.md) |
| Admin | Swagger/OpenAPI is the integration handoff | [Admin handoff](../handoffs/admin-ui.md) |
| Public web | A versioned release data contract is available. Public values await verified release evidence. | [Landing page checklist](../handoffs/web-landing.md) |

Read [PRODUCT.md](../../PRODUCT.md), [COMPLIANCE.md](../../COMPLIANCE.md), and the [iOS lifecycle audit](../qa/2026-12-13/ios-lifecycle-audit.md). The roadmap identifies research and device dependencies. Fixtures, emulator results, and Simulator runs are evidence only for the paths they exercised. [TODO.md](../../TODO.md), [Device findings](../DEVICE-FINDINGS.md)

## 1. Get a signed synthetic build to internal testers

1. Assign an owner for the Apple Developer team, App Store Connect app record, bundle IDs and signing. Verify the archive's configuration, entitlements, version/build number, minimum supported OS, and the runner's accepted SDK. Configure the `ios-internal-testflight` GitHub environment and its `ASC_PRIVATE_KEY`, `ASC_KEY_ID`, and `ASC_ISSUER_ID` secrets. The `xcode-27` runner needs an authorized signing identity and matching provisioning. Keep the repository variable `TESTFLIGHT_ENABLED` disabled until this setup is approved.
2. Verify that the signed Release build cannot open the real ledger or accept raw Shortcuts input. Its shell identifies itself as a test build with sample data. Keep that scope in tester notes. If Debug-only transaction tests must be available to testers, add an isolated synthetic configuration and sandbox before enabling those flows. Push a new TestFlight tag as described below, then record the processed build and tester access. [Apple's internal TestFlight guidance](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers)
3. Smoke test clean install, upgrade, offline launch, iPhone and iPad navigation, Work/Inbox/Agent, VoiceOver and large text. Check unavailable states for manual entry, model, network, sync and Shortcuts. Keep synthetic fixtures out of the real-data configuration. Preserve existing user installations when arranging device checks.

### Trigger an internal TestFlight release

After signing and the environment are configured and `TESTFLIGHT_ENABLED` is enabled, tag an approved commit on the default branch. Use `testflight/<build-number>` with a new positive integer for the current marketing version. If the environment limits deployments to selected refs, allow the tag pattern `testflight/*`.

```sh
git fetch origin main
git tag -a testflight/123 origin/main -m "Internal TestFlight build 123"
git push origin refs/tags/testflight/123
```

The tag workflow validates ancestry and runs the full CI suite on the tagged commit. The signed Release archive starts only after all required CI jobs pass, including the Swift simulator build and unit tests. Upload follows a successful archive and its resource and privacy checks. The tag number supplies `CURRENT_PROJECT_VERSION`. Rerun a failed workflow to retry the same commit. Use a new tag for code changes and leave existing release tags in place. [Internal TestFlight workflow](../../.github/workflows/release-testflight.yml)

## 2. Open the real local-data path

| Workstream | Exit criteria |
| --- | --- |
| Protected storage and recovery | Verify Class C for the ledger, journals, sidecars, and temporary copies in a signed build. Test first unlock, subsequent locked operation, actual upgrade from each supported schema, interrupted write, backup/restore, deletion across owned copies, and a customer-recoverable unavailable state. Maintain the real-data gate until evidence passes. |
| Transactions and accounts | Promote the confirmed manual/photo editor from the fixture lifecycle to the real ledger. Own durable Spending accounts, Import sources, currency, direction, meaning, category and timestamp explicitly. Preserve revisions and atomic draft completion. Show unresolved duplicates and conflicts for review. Evaluate CSV import, retained-item semantics, refund matching and internal transfer treatment against fixtures. |
| Shortcuts | Inspect and delete stored captures on device. Add setup guidance and an observed connection test. Exercise the bank/wallet matrix on signed devices with redacted evidence. The later ledger handoff must create a single recoverable draft per capture and remove raw text only after an idempotent commit. Unrecognized text remains reviewable. Gate format claims per provider. |
| Work, Inbox and Agent | Persist Task status, due dates, provenance, Inbox state, the main conversation and Automation conversations. Replace scripted general responses with scoped model/tool calls or an honest unavailable state. Use stable source references and handle deleted evidence. Verify Vietnamese and English, fallback behavior, and permissions on eligible hardware. |
| Automations and reminders | Persist versioned definitions, approvals, scopes and runs. Provide a real approved manual run with a cited result. Verify scheduler behavior, missed runs, retries, idempotent outputs and the designated-device policy before offering schedules. Connect notification controls only to producers that deliver. Test permission denial and generic notification content. |
| Calculations and Search | Calculate reporting totals in integer minor units per currency. Verify refund, transfer and partial-payment cases and data-coverage labels. Confirm draft exclusion and revision invalidation. Use durable Search and link every result to the authoritative record, including unavailable/deleted state. Gate forecast claims until sources and assumptions are verified. |
| Settings, accessibility and release review | Connect Privacy and Support URLs, approved deletion paths, actual sync status and accessibility checks. Validate Dynamic Type, VoiceOver, contrast, Reduce Motion and Reduce Transparency on the signed build. Finish privacy labels, SDK manifest review, support contact, screenshots, reviewer notes, and a staged rollout with rollback ownership. |

A local-first release can keep sign-in and sync unavailable until their acceptance tests pass. If account creation ships, users must be able to initiate account deletion in-app. Verify App Review and local privacy obligations for the actual release scope. [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/), [Apple account deletion guidance](https://developer.apple.com/support/offering-account-deletion-in-your-app/)

## 3. Enable connected features in stages

- **Identity.** Approve a service and deploy its contract in staging. Verify Apple/Google login and existing-account linking on a signed build. Confirm an account's original method before a protected change. Handle revoked providers, reauthentication, session expiry, offline usability, recovery, and deletion.
- **Provider sync and backup.** Verify actual provider consent, migration, account-wide dataset coverage and offline conflicts with the selected provider. Keep backup distinct. Verify deletion propagation and privacy wording before marketing either feature. NestJS owns identity and bounded operations. The selected provider owns the approved sync data path. [Provider protection decision](../adr/0004-provider-managed-cloud-protection.md)
- **Telemetry.** Start from the iOS opt-in, local event counter. Introduce a versioned remote path only after the server contract, privacy review and device-side transport acceptance tests pass. Keep remote enablement separately gated. [Diagnostic telemetry decision](../adr/0014-aggregate-diagnostic-telemetry.md)
- **PCC and other planned capabilities.** Evaluate them individually. Confirm entitlement, legitimate scope, and data handling before transmission. Claim only capabilities tested on the actual hardware, locale and provider configuration.

## Implementation in this pass

- Added a Settings → Privacy destination for existing Shortcuts captures. Inspect the received time and original text, review suggested amount and direction when recognized, or confirm deletion of one or all captures. The Release App Intent returns unavailable before reading or storing forwarded input.
- Coordinated capture store operations and prevented append from treating an unreadable log as empty. Capture inspection stays separate from ledger writes.
- Added an optional, default-off local diagnostic counter with fixed event kinds and no network code. The preference survives a relaunch. In-memory counters are cleared on opt-out or process exit.
- Replaced the TestFlight placeholder with an internal-only workflow. Added `Tools/ios.sh build --release` for unsigned Release Simulator compilation. A signed archive, upload, and device install remain unverified.

## Verification on 2026-12-13

- iPhone 18 Pro Simulator on iOS 27.2 passed nine focused tests covering opt-in and session resets, capture intake, concurrent store instances, per-record removal, and handling unreadable data without overwriting it. Separate processes and device protection were outside this run. Local XCTest result `20261213-011756.xcresult`.
- Exercised Vietnamese Settings with two synthetic captures. Observed the suggested outflow of 20,000 VND, confirmed deletion of that record, verified the other remained, then confirmed clearing the remaining record and observed the empty state. Toggled diagnostics on and off through the UI. The fixture was seeded in Simulator and did not arrive from Shortcuts.
- Two iPhone UI regression tests passed for Settings history confirmation and the durable synthetic draft lifecycle. Two iPad Pro 11-inch (M5) Simulator checks passed for Work/Inbox selection in wide layout and Agent availability after an appearance change. Local XCTest results `20261213-012613.xcresult` and `20261213-012806.xcresult`.
- Built and launched the unsigned Release configuration. The Vietnamese sample-data label appeared on the launch screen. The workflow passed lint and its export options parse with internal testing enabled. App Store Connect processing, signed-device verification, and runtime Shortcuts invocation remain open.
