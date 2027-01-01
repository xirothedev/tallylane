# Roadmap and verification gaps

This is a work map for the next step, not a list of GitHub Issues already created. When splitting work into tickets, use the [issue tracker conventions](docs/agents/issue-tracker.md). Interim owner for every item: **TBD**.

For the release sequence, current iOS gates, and handoffs for NestJS, Admin, and the public landing page, see [Production readiness](docs/plans/production-readiness.md).

## Approved milestones

1. Capture the architecture and evidence, review Swift agent resources, and verify Kiro can load the Foundation Models plugin before assigning Foundation Models code.
2. Scaffold iOS/iPadOS 27 and build an adaptive iPhone/iPad fixture prototype. Configure project-scoped tooling after reviewing sources. Capture synthetic-data screenshots and obtain owner UI/UX approval.
3. Implement the on-device core: manual entry, screenshot sharing/review, Shortcuts setup and connection test, Work/Inbox/Chat, transaction revisions and duplicate review, and the sourced recurring-spending draft → approval → manual run flow.
4. After core features, evaluate Apple/Google account linking and the owner's requested default account-wide synchronization, with separate opt-in backup, conflict/deletion handling, and cross-device execution safeguards. Provider authorization, encryption/key recovery, privacy, and security gates remain unresolved. Deliver changes as soon as the OS permits, without promising immediate delivery.
5. Complete later V1 import, background scheduling, verified payment handoff, and device testing. Design a macOS milestone separately. No provider-specific support is promised before verification.

The iPhone/iPad UI approval gate does not by itself validate Foundation Models, Shortcuts triggers, iCloud, or background runtime on real hardware.

## 0. SePay ingest (ADR 0025)

- [x] Record ADR 0025 and align COMPLIANCE/PRODUCT/README/GLOSSARY for user-owned SePay webhook ingest.
- [x] Add server-side SePay webhook normalize/dedup seam (bank alias + reference dedup) with tests.
- [x] Persist SePay webhook events in Postgres (idempotent by provider transaction id / bank reference).
- [x] Add authenticated client endpoint/feed for normalized transactions.
- [x] Verify SePay Test Mode setup and simulated incoming transaction delivery to the local API (sandbox only, 2026-12-31); no Live/bank calls or real transfers.
- [ ] Verify SePay webhook signature/secret scheme in production config (server-side only); Test Mode API-key delivery is verified locally, production deployment verification remains.
- [x] Build iOS authenticated server client, durable GRDB Server cache, SePay connection UI (one-time URL + API key copy), server-sourced transaction list by source with possible-duplicate review, and Server account data sync status UI; simulator tests cover client/cache/model seams.
- [ ] Complete owner UI review and real-device verification of SePay/transactions/sync screens; production SePay webhook secret/signature verification remains deployment-specific.
- [x] Model Bank Hub behind default-off `BANK_HUB_ENABLED` with authenticated status route returning incoming-only/unverified state and no provider calls.
- [ ] Verify Bank Hub "incoming only" banks (none verified yet; public documentation candidates are listed in [docs/bank-verification/README.md](docs/bank-verification/README.md), but not contract/coverage verification), partner terms, contract/pricing, retention, and legal/security review before support; keep disabled until then.

## 0b. Server account data (ADR 0026)

- [x] Add server-scoped Work/Inbox/Chat/Automation/Memory/Artifact records with optimistic revisions, tombstones, replayable change feed, account lock, and account-deletion cascade.
- [x] Add contracts, Prisma migration, authenticated routes (`/v1/me/account-data`, `/v1/me/account-data/changes`, `/v1/me/account-data/:kind/:id`), and HTTP integration tests.
- [x] Add iOS account-data API client, durable GRDB Server cache with persisted stale marking, revision/tombstone handling, and invalidation, feed replay model, and Sync UI.
- [x] Supersede/deprecate earlier iCloud/hosted-encrypted sync direction (ADR 0016) and update PRODUCT/ARCHITECTURE/COMPLIANCE/GLOSSARY/README/plan docs.
- [ ] Wire remaining Work/Inbox/Chat/Automation/Memory/Artifact prototype surfaces to Server account data and verify end-to-end UI with real sign-in auth.
- [ ] Verify production auth/session transport, cache/DB protection, deletion/backup/retention, and legal/privacy gates before real user data; keep AI on-device.

## 1. Platform verification and scaffolding

- [ ] Record Xcode, Swift, SDK and device versions. The scaffold uses iOS/iPadOS 27. Verify the owner's updated iPhone target of iOS 18 or later and capture with MB Bank SMS alerts disabled. [Compatibility plan](docs/plans/ios-18-compatibility.md)
- [ ] Try SystemLanguageModel, the Vietnamese locale, guided generation, and tool calling; measure errors, quality, tokens, speed, and data access while the device is locked.
- [ ] Run the [DEVICE-FINDINGS](docs/DEVICE-FINDINGS.md) checklist, especially Notification/Message/Wallet fields, App Intent, background execution, iCloud, and permissions.
- [ ] Run the bank capture pilot (MBBank, Techcombank, Vietcombank, Timo, MoMo): install the capture intent, configure the Shortcuts automations, and record redacted samples in [docs/bank-verification/matrix.md](docs/bank-verification/matrix.md); claim parsed support only after 20 samples per app.
- [ ] Compare documented APIs with the SDK, including LongRunningIntent and uncertain retrieval APIs. Provide fallbacks and flags for untested capabilities.
- [ ] Choose a target/module structure sufficient for the core flow; do not generate the 13 HF* packages from the earlier prompt yet.

## 1b. Private Cloud Compute access (after Apple Developer Program registration)

Deferred by the owner until Apple Developer Program registration is complete. Evidence and Apple's documented requirements are in [PCC data handling](docs/research/pcc-third-party-request-data-handling-20261210.md) and [iPhone 12 Pro Max PCC eligibility](docs/research/iphone12-pcc-eligibility.md).

- [ ] Confirm the account is enrolled in the App Store Small Business Program and that first-time downloads from any app are below 2 million; then request the `com.apple.developer.private-cloud-compute` entitlement at https://developer.apple.com/contact/request/private-cloud-compute/ (capability help: https://developer.apple.com/help/account/capabilities/capability-requests).
- [ ] After the entitlement is assigned: add it to the app's entitlements and regenerate the provisioning profile. This Mac's probe currently reports `availability: available` but the request fails with `ModelManagerError` code 1046; device support for Apple Intelligence and network access are also required.
- [ ] Before any real financial data is sent: resolve the privacy, disclosure, legal, and App Review gates in [COMPLIANCE.md](COMPLIANCE.md). Apple's documented no-retention of PCC request content is not by itself authorization to transmit financial data.

## 2. Data flow, reports, and forecasts

- [ ] Implement and verify the owner's Class C production protection direction for local financial data and its database sidecars/temporary copies, with explicit first-unlock, migration, backup/restore, and key-lifecycle checks; keep real data blocked until the gates pass.

- [ ] Settle the spending account, import source, and transaction models, including source-linking rules when account identifiers are missing.
- [ ] Collect real samples with sensitive data removed before writing bank/wallet parsers; do not invent formats from memory. Keep the generic parser and review queue as the default path for any app without a verified parser, and report support per app in the agreed levels (captured, parsed, categorized).
- [ ] Specify certainty per field, automatic acceptance criteria, and editing permissions; the 0.8 threshold in the original prompt is [H].
- [ ] Specify duplicate detection across sources and handling of two identical items; use evidence-based fixtures.
- [ ] Settle internal transfers, associated transfer fees, cash deposits/withdrawals, refunds within/across periods, and credit card repayments.
- [ ] Implement deterministic money calculations; test overflow, rounding, foreign currencies, and time zones.
- [ ] Settle forecast actual/remaining components, recurring-item/bill matching, and prevention of double counting.
- [ ] Evaluate the history window, minimum data requirements, and forecast intervals [H]; do not treat 2 months as a verified fact.

## 3. Chat, Inbox, Tasks, and Automations

- [ ] Prototype a unified Work list, grouped Inbox review, one account-bound Chat, Search and the adaptive navigation described in `docs/design/README.md`; preserve citations, per-transaction confirmation, and Automation approval.
- [ ] Implement and evaluate light/dark design, text sizes, accessibility, and empty/error states on iPhone and iPad.
- [ ] Build utilities for reading/calculating within scope; the model drafts structured proposals, and the executor validates permissions and data.
- [ ] Specify the approval lifecycle, configuration changes, edits during execution, pause/cancellation, and logs for each run.
- [ ] Settle overdue scheduling: useful lifetime, coalescing missed occurrences, time-zone changes, retries, and events that cannot be replayed.
- [ ] Prevent duplicate actions and Inbox items on retry; distinguish dispatch from actual completion.
- [ ] Specify Citations for transactions, calculations, documents, and edited/deleted sources; do not show invalid citations.
- [ ] Settle frequency limits, suggestion coalescing, and helpful/not-helpful feedback to avoid repetition.
- [ ] Define when a transaction edit creates a future rule; support viewing, editing, deletion, and retroactive application through an explicit action.

## 4. Sync, privacy, and beta

- [ ] Evaluate Apple/Google identity linking for the Tallylane account; earlier iCloud/Google Drive/hosted-encrypted sync provider selection is deprecated (ADR 0026). Do not enable production transmission before required approvals.
- [ ] Design and test server-owned Automation definitions with one designated execution device, no automatic failover, and review of uncertain outcomes.
- [ ] Define full Chat and memory Server account data surfaces, local-only original images, account switching, consent, deletion, and conflict handling; do not claim offline operation or pending delivery before confirmation.
- [ ] Test local/provider/backup and derived-data deletion; check encryption and key-recovery wording against the actual configuration.
- [ ] Complete the manifest, privacy label worksheet, and usage descriptions from actual code.
- [ ] Review Vietnamese legal requirements, AI labels, advice boundaries, the publishing entity, and App Review before beta.
- [ ] Evaluate the model on labeled Vietnamese samples, with/without confirmed personal choices; measure the false-confident rate.
- [ ] Settle metrics, a consenting cohort, beta duration, and continuation criteria; the original prompt's weeks and kill criteria are [H].

## 5. Additional capabilities as needed

- [ ] Bill calculation utilities: enable only for a suitable request/automation once sources/formulas meet the requirements.
- [ ] Public lookup: a fixed set of data mappings, rate limits, user secrets, and a Shortcuts path; no proxy or remote code.
- [ ] Knowledge Q&A: licensing, sources, retrieval, refusals, Citations, and AI labels; do not treat this as a mandatory part of V1 data chat.
- [ ] Evaluate receipt capture beyond shared screenshots, report export, StoreKit/pricing, and paid plans after the core flow. Pricing is unsettled [H].
- [ ] Evaluate international markets after Vietnam; FinanceKit/Gmail implementation is not authorized for V1.

## Gap register inherited from original prompt §10.1

Each row retains its corresponding number so no research gap is lost as the product design changes.

| # | Evidence level / work required | Owner | Done |
| --- | --- | --- | --- |
| 1 | [U] Vietnamese legal counsel opinion on personal budgeting, user protection, credit, and loans | TBD | [ ] |
| 2 | [U] Read CFPB/FINRA positions before entering the US market | TBD | [ ] |
| 3 | [U] Current insurance advice conditions after changes to Điều 143 / Luật 139/2025 | TBD | [ ] |
| 4 | [U] Reuse terms for SBV, SJC, Petrolimex, NSO/GSO, and Vietcombank XML | TBD | [ ] |
| 5 | [S]/[U] Check electricity/water prices against signed documents; electricity VAT, rounding, mid-period price changes | TBD | [ ] |
| 6 | [S] The UserNotifications limit of 64 pending notifications is only inferred from legacy/community documentation | TBD | [ ] |
| 7 | [U] Vietnamese embeddings in NLEmbedding/NLContextualEmbedding if retrieval is needed | TBD | [ ] |
| 8 | [U] Client-only Gmail and CASA requirements if integration is considered later | TBD | [ ] |
| 9 | [S]/[U] Consumer export capabilities of Shopee/Lazada/Tiki | TBD | [ ] |
| 10 | [U] Notification trigger: verify execution, fields, EU-related details, and behavior per app | TBD | [ ] |
| 11 | [U] Message/Wallet trigger: actual fields, Apple Pay cards in Vietnam, and behavior | TBD | [ ] |
| 12 | [U] Real notification samples; app/bank/wallet and parsers remain unverified | TBD | [ ] |
| 13 | [U] Share of target users' devices that support Apple Intelligence | TBD | [ ] |
| 14 | [U] Required-reason APIs/privacy manifest; research Server API only if scope expands | TBD | [ ] |
| 15 | [S]/[U] PDPL/ND356 provision citations, sensitive financial data, and QĐ149 | TBD | [ ] |
| 16 | [U] Token cost and Vietnamese quality on the actual model/SDK | TBD | [ ] |
| 17 | [U] Remote data updates and 2.5.2; initial direction is bundling with app releases | TBD | [ ] |
| 18 | [H] Pricing, monetization, detection thresholds, the 6–8 week schedule, and kill criteria remain untested | TBD | [ ] |
| 19 | [S]/[U] Image input/OCRTool from WWDC26 notes requires an SDK check when used | TBD | [ ] |

## What this context set has not confirmed

- Rights to use the Tallylane name, trademark, domain, bundle ID, and App Store Connect name.
- Behavior of the latest OpenCode version beyond the public V2 documentation and checked reference commit.
- Any build results, app tests, device sync results, bank parsers, or actual bills.
