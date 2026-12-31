# Proposed Tallylane architecture

> **Direction update (2026-12-30, [ADR 0026](docs/adr/0026-server-first-account-data-and-bank-hub.md)):** the Tallylane server is source of truth for account-scoped Work, Inbox, Chat, Automation, Memory, and Artifact records, and for SePay connections/normalized transactions ([ADR 0025](docs/adr/0025-sepay-user-webhook-ingest.md)). The app fetches account/transaction data over the network (no offline mode) with a durable GRDB Server cache whose rows are marked stale on failure and that can be invalidated. Earlier iCloud/Google Drive/client-encrypted hosted-sync directions are deprecated for account data. Bank Hub remains modeled behind a default-off flag, incoming-only, and unverified; no bank provider calls. On-device AI remains where supported.

> **Historical direction:** The earlier account-wide provider-sync and
> end-to-end-encryption/recovery statements are superseded for account data by
> [ADR 0026](docs/adr/0026-server-first-account-data-and-bank-hub.md). No
> end-to-end-encryption or provider-managed storage claim is made for
> Server account data.

This design document [I] follows the approved behavior in [PRODUCT.md](PRODUCT.md). A SwiftUI navigation scaffold has simulator build and smoke-test evidence; a synthetic-only local ledger repository and fixture prototype are implemented and unit-tested. The Server account data API, SePay connection/transaction API, iOS authenticated client, and durable GRDB Server cache have local API/simulator test evidence. Remaining prototype surfaces, AI, automation, and full UI integration are not complete or device-tested. API documentation [V] is recorded in [references](docs/research/references.md); actual checks and limitations are in [DEVICE-FINDINGS](docs/DEVICE-FINDINGS.md).

## Execution boundaries

The owner selected `completeUntilFirstUserAuthentication` (Class C) as the production design direction for app-owned local financial data on 2026-12-08. This does not authorize real-data storage or imply that a storage implementation has passed the device, SQLite sidecar, first-unlock, backup/restore, migration, or key-management gates. Keep the existing `LedgerStorage` experiment synthetic-only until those gates are independently met; do not alter existing files or protection classes implicitly. Cloud encryption and recovery remain separate, unverified designs. See [ADR 0003](docs/adr/0003-local-ledger-storage.md) and [DEVICE-FINDINGS](docs/DEVICE-FINDINGS.md).

Prefer on-device `SystemLanguageModel` for AI, checking model status and language before each relevant flow. Apple PCC is a planned cloud execution path when additional capability is needed or the on-device model is unavailable; it must not receive financial data until the security, privacy, disclosure, and platform gates in [COMPLIANCE.md](COMPLIANCE.md) are resolved. For devices that cannot run a supported local model, the optional third-party LLM path goes through the Tallylane API. Inference and storage permissions are independent. Account data and transactions use the Server account data direction in [ADR 0026](docs/adr/0026-server-first-account-data-and-bank-hub.md) (no offline mode; Server cache only); earlier iCloud/Google Drive sync directions are historical. See [PRODUCT.md](PRODUCT.md) and the [cloud routing decision](docs/adr/0022-route-optional-cloud-ai-through-tallylane.md).

V1 orchestration uses explicit steps, short instructions, and a finite set of utilities. The number of Swift packages is not settled. The 13-package `HF*` diagram in the research prompt is an earlier proposal, not a current scaffold requirement.

## Platforms and modular shape

Target iOS/iPadOS 27 first, with native size-adaptive presentation on iPhone and iPad and a later macOS milestone. Use one application with explicit presentation, domain/calculation, persistence, model, and system-integration boundaries [I]. Extract packages or targets only where testing, platform reuse, or system extensions justify them. The model and data layers must not depend on a particular screen size; platform presentation and capabilities can differ. The Tallylane API server is the account and account-data boundary ([ADR 0026](docs/adr/0026-server-first-account-data-and-bank-hub.md)); the app has no offline account-data mode. GRDB.swift 7.12.1 is used for the synthetic-only local SQLite ledger repository ([ADR 0003](docs/adr/0003-local-ledger-storage.md)) and the durable GRDB Server cache; the synthetic ledger schema and migration policy cover that synthetic slice only, and the Server cache is not an offline source.

Build the first UI prototype with fixtures, not persisted user data or a simulated claim of AI execution. The first real slice detects a recurring-spending candidate from fixtures, creates a sourced proposal, obtains approval, runs manually within the approved read-and-Inbox scope, and produces a cited result. User-facing confirmation and deterministic validation remain mandatory. The owner reviews iPhone and iPad UI before visual design is considered final.

The fixture Chat stores only its latest daily-greeting timestamp in the app's
own UserDefaults domain. Conversation contents, unfinished questions, queue
state, and Automation conversations remain in memory for the session. The
marker supports a daily greeting across ordinary app restarts; backup, restore,
device migration, clock changes, and multi-process races remain unverified.
It is not a persistence design for financial data or a guarantee that the
marker cannot move to another device through system restore.

## Data and decision flow

```mermaid
flowchart TD
    Input[Manual entry / CSV / Shortcuts] --> Validate[Parse data and validate amount, flow direction]
    Validate --> Match[Match sources and confirmed choices]
    Match --> Suggest[Foundation Models structured suggestions when needed]
    Suggest --> Review[Field review and financial meaning]
    Review --> Ledger[Sufficiently supported transactions]
    Ledger --> Compute[Swift utilities calculate reports and forecasts]
    Compute --> Analyze[Model analysis and explanation with sources]
    Analyze --> Inbox[Inbox item]
    Chat[Chat request] --> Draft[Automation draft]
    Analyze --> Draft
    Draft --> Inbox
    Inbox --> Approval[User approval]
    Approval --> Automation[Active Automation]
    Automation --> Runtime[Wait for a valid execution opportunity]
    Runtime --> Run[Automation run within approved scope]
    Run --> Compute
    Inbox --> Task[Task accepted by user]
```

These are logical boundaries [I], not yet an Xcode target or module structure.

## Data import, drafts, and field review

A single actionable Work item, **Bổ sung giao dịch** (Complete transaction), opens Transactions filtered to drafts. It appears while any drafts exist, disappears when none exist, and reappears when later drafts exist. It is not one Task per draft and is a derived work item distinct from a Suggested task and from an Automation until clarified; do not invent Task status or historical semantics for it.

Keep the original import event, interpretation, and validated transaction separate. Record the import source, spending account if known, time, certainty of each field, and evidence links. Use the bundle identifier to identify the source app when Shortcuts provides it; each field's behavior requires device testing [S]/[U] under original prompt §3.1.

Manual entry can start from direct input or a user-shared image. On-device Foundation Models may prefill recognized fields when available; missing or unrecognized fields remain blank for the user. PCC is a separately gated planned fallback; no model or image-support claim has been verified on a device. A manual entry may be explicitly saved as a **Transaction draft** even when incomplete; an automatically received incoming event missing required fields is saved as a draft automatically. Drafts are excluded from spending, totals, and forecasts until completed and are distinct from completed transactions. Completing a draft is intended to be atomic across interruption: after reopening, either the draft remains or the completed transaction exists, never a lost entry or a duplicate from retrying the same confirmation; two intentionally distinct transactions can be identical. In-process SQLite rollback is tested; process-termination and reopen behavior remain unverified.

A completed manual transaction (including an image-assisted one) requires a valid nonzero amount, a direction, and a financial meaning; category and note remain optional. For an image-assisted draft, a sign may suggest direction only and never meaning; a zero or unrecognized amount leaves the amount field blank. A typed zero is not cleared during editing but cannot complete a transaction. This does not adopt a new policy for automatically completing transactions or for nonzero imported items not decided by the owner.

Build specific parsers only from real samples with sensitive data removed. A string with multiple numbers can contain a transaction amount, balance, or fee; the model must identify the source span, and the validator confirms the amount before recording it. Without samples, keep a stub or send the data for review; do not invent bank formats.

Duplicate detection uses source evidence, event identifiers when available, and transaction matching. The source + content + minute hash formula in original prompt §6.4 is only [H]; it does not yet address imports across CSV/Shortcuts or two identical items in the same minute. Ambiguous transactions require review rather than automatic deletion.

Internal transfers can have two sides in two spending accounts, but do not assume both sides are always available. Specify matching rules, associated fees, and refunds across periods through fixtures before using them in official figures.

Every transaction change records a revision with before/after values, origin, and time. A revision is not an additional transaction. When an automatically received incoming event may duplicate an existing transaction and the evidence is ambiguous, send it to Inbox for the user to decide. For a manual suspected duplicate, when the user presses Save show a dialog with choices to review and overwrite with history, add separately with a warning and link, or cancel/back. If the user cancels that dialog from a draft, preserve the draft and return to editing with no overwrite and no new transaction. If multiple candidates exist, the user explicitly selects one candidate and previews changes before confirming overwrite. Overwrite previews changes and retains revisions and provenance; adding separately warns about double counting and links the possible match.

Preserve the ADR 0002 rule for an independent incoming event awaiting duplicate review: deleting a candidate removes that candidate's links but keeps the independent pending event and its other candidate links. If the last candidate is removed, the input remains pending for explicit review; it is not automatically recorded or declared unique. Before deleting a transaction and its history, disclose that any independent pending automatic duplicate-review input remains and may contain similar content, and allow the user to open and remove that pending input separately. Do not imply physical erasure or automatic deletion of that independent pending input.

Deletion and source changes must not leave citations pretending to reference unchanged available data. Define atomic writes, failure recovery, and deletion behavior before implementation; see [ADR 0002](docs/adr/0002-transaction-revisions.md).

## Screenshot and Shortcuts boundaries

Treat a user-shared screenshot as sensitive, untrusted input. A Share extension or other public entry point passes it to a review flow using a narrowly scoped, protected temporary handoff [I]; exact extension lifecycle and cleanup need SDK/device tests. Model vision input is documented and image attachment symbols exist in the local iOS 27 SDK [V-doc]/[V-SDK]; actual availability, Vietnamese quality, extracted text accuracy, resource limits, and locked-device behavior are [U-device]. OCR or alternative extraction is a design option, not a guarantee. Validate all proposed fields and require explicit user confirmation for each selected transaction. Show the information for a payment handoff and obtain confirmation before leaving Tallylane.

Users choose whether each processed original image is kept locally or deleted. Canceling removes app-owned temporary data, subject to verified system behavior. Deleted originals cannot be presented as still viewable; keep minimal provenance only. Do not store real screenshots in fixtures, logs, tickets, or QA artifacts. A review interrupted by the OS can be resumed; retain the protected local temporary original until review is completed or the owner explicitly cancels or deletes it, subject to technical verification and resource limits. If the original is deleted while drafts remain, retain the drafts and saved fields with minimal provenance and indicate accurately that the original is unavailable. Do not claim physical deletion of system copies or automatically sync originals.

App Shortcuts are available after installation and `ShortcutsLink` opens the app's Shortcuts page [V-doc]. A shared shortcut template and a user-configured Personal Automation are separate artifacts; test delivery, user consent, triggers, permissions, and data fields. A user-initiated synthetic setup test can record a received invocation [I]; no reviewed public API established general enumeration of installed user shortcuts or proof of ongoing trigger execution [U]. A test result must not be presented as proof of future execution.

Payment handoff is an allowlisted, explicitly user-initiated platform adapter, not an executor for payments. Require publicly documented provider support, any necessary permission, and verified recipient/amount mapping. Treat provider URLs and received content as untrusted; never assume a provider is supported merely because its app exists. Official provider APIs are a later scope decision.

## Foundation Models and utilities

The owner requested a synthetic Code Mode experiment: model-generated JavaScript composes calls through a single broker, and interactive components are chosen from app-provided shapes with validated data. Investigate a bundled interpreter with resource controls and no direct filesystem or network capability; the broker authorizes each tool independently. Candidate evidence, iOS SDK limits and App Review uncertainty are recorded in [Code Mode research](docs/research/code-mode-ios-runtime-policy-20261209.md). A language VM is not an operating-system security boundary. Do not use real financial data, enable public web access, claim a secure production sandbox, or enable model-generated executable Automation behavior without completing the applicable security, privacy, platform and review gates. The owner approved real AFM testing on a Mac with synthetic data; Mac evidence does not verify iOS behavior. The existing prototype and any proposed experiment must be reported separately.

The Debug Simulator prototype can run a fixed synthetic example from its
explicitly enabled demo menu. Its total component is created only from a
broker-validated result. The example does not invoke a model. The separate
Mac experiment checks one real Foundation Models output against both the
research runner and the prototype runtime. The interpreter is disabled for
Release and physical iOS builds; these checks are not production isolation or
App Review evidence. QuickJSCore remains an unconditional SwiftPM dependency,
so Release binary size and on-device behavior still require measurement.

Apple documentation confirms `LanguageModelSession`, structured generation with `@Generable`, instructions, and `Tool` [V-doc]. A data type matching the schema does not prove the content is correct; sources, fields, and action permissions must be validated.

| Area                        | Responsibility                                                                                                                 |
| --------------------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| Confirmed rules and choices | Reuse clear classifications before asking the model                                                                            |
| Model                       | Suggest categories/meanings, identify behavior, draft proposals, select suitable utilities, and explain                        |
| Swift utilities             | Read data within scope, filter, group, calculate amounts, forecast, identify recurrence patterns, and execute approved actions |
| Validator                   | Validate data, permissions, citations, inputs, and action scope                                                                |
| UI                          | Show figures from validated results, sources, and edit/approval controls                                                       |

Initial utility set [I]: read transactions within the allowed scope; total by period/category; calculate forecasts; find recurring-item candidates; draft proposals; create approved reminders; retrieve sources for a result. Bill calculation or lookup utilities are added once inputs, permissions, and sources meet the requirements.

The model has no unrestricted write access. Drafting uses permission to create proposals; activation requires evidence of user approval. The app checks permissions for each tool call. Because Apple allows concurrent tool calls [V-doc], write actions need duplicate prevention and concurrency control.

Notifications, CSV, lookup responses, and quoted content are input data. Keep them separate from app instructions and tool scope. Include only the data needed for the task in context. Use user-confirmed information and utility results for personalization; do not rely on claims that the model remembers or fine-tunes itself.

When the on-device model is unavailable or insufficient, PCC is a planned alternative only after its security, privacy, disclosure, entitlement, availability, and platform gates are resolved. Otherwise fall back to direct controls and existing deterministic results. Do not silently switch to an unapproved cloud provider. A V1.1 third-party cloud path needs its own provider and data-handling decisions. Context truncation, utilities per run, timeouts, and Vietnamese quality require measurement [U].

For suggestion coverage, the owner wants broad useful coverage, improved against synthetic evaluation and Apple/Kiro Foundation Models guidance; when several interpretations are plausible, show them with reasons for owner selection. Generated confidence is not a calibrated probability, and the model has no action authority. Chat and citation behavior for stale sources remains undecided pending a separate synthetic Kiro experiment that reports counts and failure modes; do not invent data or choose the policy.

## Automation definitions and Automation runs

A proposed definition [I] stores a name, instructions, inputs, a condition or schedule with a time zone, permitted actions, origin, version, and approval trail. The definition is validated configuration data, not a script supplied by the model or the network.

| Definition state [I] | Meaning                                           |
| -------------------- | ------------------------------------------------- |
| draft                | Being drafted or missing information; not running |
| awaitingApproval     | Sent to Inbox for user review                     |
| active               | Has valid configuration and user approval         |
| paused               | Stops creating new runs until resumed             |
| archived             | Kept for reference; no longer creates new runs    |

Each run separately stores its scheduled time, actual time, definition version, data used, result, errors, and any reason for delay or skipping. States such as pending/running/succeeded/failed/deferred/skipped are design details [I] to check when writing the schema. Successful dispatch does not mean the model or action has completed.

Changes to the data read or actions performed require renewed approval. Implementation must further specify schedule and instruction changes, edits during execution, and pausing an ongoing run. Previous approval does not automatically authorize a new scope.

Changes to the schedule or condition also require showing the difference and renewed approval. For the first manual recurring-spending slice, permitted actions are reading the approved transaction scope, deterministic calculation, and creating a cited Inbox result; transaction changes, external transmission, and reminders are outside that approval.

Runs and actions have duplicate-prevention keys based on the automation, version, and processing window or event. Save results before redelivering them through the UI; retries must not create duplicate transactions, Tasks, or Inbox items. Do not promise exactly-once execution from end to end without evidence.

## Background execution and scheduling

Apple describes non-streaming `respond` as more suitable for background use [V-doc]. This does not grant runtime. `BGTaskRequest.earliestBeginDate` does not guarantee a start time, and background tasks and App Intents can expire or terminate [V-doc].

| Execution opportunity     | Proposed use [I]                                                       |
| ------------------------- | ---------------------------------------------------------------------- |
| Foreground                | Chat, requested analysis, and processing outstanding data              |
| New data from an intent   | Validate input, record it safely, and analyze within permitted runtime |
| iOS grants a BGTask       | Bounded work with checkpoints and expiration handling                  |
| User-configured Shortcuts | Invoke an approved automation; no SLA for latency or completion        |
| UserNotifications         | Deliver reminders with prepared content; do not start a new AI run     |

Store the intended schedule, time zone, and last execution time to detect missed runs. At the next valid opportunity, process outstanding data and state its freshness. For missed daily runs, perform at most one catch-up for the latest relevant period when the OS grants an opportunity, mark earlier missed periods, and do not send a backlog of notifications. If a manual request arrives while the same automation or run is in progress, join the active run instead of starting an identical simultaneous run; allow an explicit later rerun. Policies for expiring work that is no longer useful, time-zone changes, and rate limits must still be settled before enabling automatic execution; do not blindly replay all old reminders.

Draft-completion reminders are a separate owner-decided case: at draft creation, create its actionable Inbox item immediately. Each draft has one Inbox reminder entry updated on subsequent reminders, with an action that directly opens the draft. For the candidate drafts in a **Transaction edit conflict**, the single Inbox conflict item is the reminder entry: the weekly reminder updates it and no separate per-draft reminder items are created, while each candidate remains separately reviewable and the single derived Work item remains. The default reminder interval is weekly; the user can change or disable it. The first external notification is sent after a week if the draft is still incomplete, subject to system permission and runtime/notification limits. External reminders use system notifications only (no in-app banner), with generic privacy-safe copy containing no amount or source; tapping opens the relevant content. Respect system notification permission. If permission is denied, Work and Inbox continue to show draft-completion information; do not claim guaranteed scheduling, notification delivery, or background execution. When several drafts are due, at most one external notification opens the draft-filtered list, while Inbox retains and updates an actionable entry per draft. Grouping external notices beyond this rule and draft-reminder missed-run policy remain undecided.

The iOS 27 documentation describes `LongRunningIntent` for lengthy work, but integration, actual runtime, and locked-device behavior remain [U-SDK/device]. `BGContinuedProcessingTaskRequest` continues work the user initiated in the foreground [V-doc]; it does not replace an autonomous scheduler.

The openbot study ([research](docs/research/openbot-proactive-and-routines-20261212.md), [ADR 0010](docs/adr/0010-automation-schedule-and-missed-runs.md), [ADR 0011](docs/adr/0011-proactive-delivery-and-inbox-lifecycle.md)) settles these details: a schedule is normalized with its own IANA time zone; a recurring Automation defaults to one catch-up run for the latest missed occurrence, with earlier occurrences recorded as **Missed run** entries the user can inspect, and the user may choose to skip instead; a due occurrence is revalidated against the stored definition before it runs; each Automation has at most one live run; a scheduled run with nothing to report posts no chat message but stays in run history; and a deterministic pre-check may skip a run when its source data has not changed. The first slice supports once, interval, daily, weekly, and monthly schedules with a 15-minute minimum interval [I]; weekdays, custom cron, and webhook conditions are deferred. A hold-window file across restarts is not adopted: the persisted last-run and next-due values are enough on iOS.

Lessons from OpenCode v2: separate definitions, triggers, state, and results; save instructions with enough context to run independently. The proposal → Inbox → approval flow and Citations are Tallylane-specific requirements. Do not carry shell/code executors or desktop assumptions of an always-running service into iOS.

## Result provenance and feedback

A Citation can point to a transaction, data scope, calculation, Automation run, or external document. Accept only sources that exist, are within the read scope, and were actually used in the result. Store enough time, version, and input information to check the calculation; rules for edited or deleted sources must be specified before beta.

The UI renders amounts from validated utility results. The model can explain them but must not create new financial figures. Observations without valid sources are held for handling or replaced with a message that evidence is insufficient.

Helpful/not-helpful feedback, category corrections, and personal rules are stored on device. Whether any task-relevant part may be transmitted to PCC is an open data-scope and privacy decision, not implied by local storage. Persistent rules can be viewed, edited, and deleted; retroactive application requires a separate user action.

## Storage and calculations

The research proposed SwiftData with a CloudKit private database as a design direction [I]. On 2026-12-09, [ADR 0003](docs/adr/0003-local-ledger-storage.md) selected GRDB.swift 7.12.1 for the synthetic-only local ledger repository because it supplies explicit transactions and migrations. The Server account data path below is implemented at the API/cache seam; older provider sync remains unimplemented and deprecated for account data. Before real-data use, verify auth, conflict handling, deletion propagation, separation of local-only data, and device/protection gates.

The Tallylane API server owns account-scoped `AccountRecord` rows for Work, Inbox, Chat, Automation, Memory, and Artifacts. Each record has an optimistic revision and JSON payload; every write appends an `AccountDataChange` outbox row with a `seq` cursor. Authenticated routes under `/v1/me/account-data` list/create/read/update/delete records; stale `baseRevision` writes return 409, deletes are soft tombstones that remain in the feed and are idempotent on repeat, and account deletion cascades to records and changes. Writes serialize per account through a row lock and recheck the session. SePay connections, normalized ledger transactions, and source evidence use the server-owned seam from [ADR 0025](docs/adr/0025-sepay-user-webhook-ingest.md).

The iOS app fetches these records and transactions through `ServerAPIClient` with the current App access token. `ServerCache` is a durable GRDB **Server cache** storing connections, transactions, account records, and feed cursors; a successful refresh replaces or updates cache rows, a failed refresh persists a stale mark on cached rows, and invalidation clears rows and cursors so the next refresh replays the server change feed. The Server cache is never an offline mode. Personal work (Tasks, Projects, Artifacts) is read and written through `ServerPersonalWork`, which holds only an in-memory copy; attached files use `/v1/me/attachments/:id`. `AccountDataSyncModel` replays the feed, removes tombstones, and ignores older revisions. AI processing stays on-device where supported.

Earlier iCloud/Google Drive provider sync and [ADR 0016](docs/adr/0016-opt-in-tallylane-hosted-encrypted-sync.md) client-encrypted hosted sync are deprecated for account data; no end-to-end encryption claim is made for Server account data. Account deletion fences writes immediately, and the existing hosted storage cleanup step remains part of the deletion worker for the historical prototype. Real account-data storage still requires production auth, device/protection, backup/restore, deletion, and legal review before real user data.

Bank Hub is modeled in the API as an incoming-only adapter with `verification: unverified`. `BANK_HUB_ENABLED` defaults to false, and authenticated `GET /v1/me/bank-hub/status` always reports `enabled: false` and `verification: unverified` (reason `disabled` or `contract_terms_coverage_unverified`) without calling any bank or SePay provider. The published contract stays disabled and unverified until recorded contract, per-bank coverage, retention, security, and legal evidence updates the adapter and contract. [Server account data decision](docs/adr/0026-server-first-account-data-and-bank-hub.md) · [NestJS API plan](docs/plans/nestjs-api.md)

Money uses integer minor units and an ISO currency code; VND uses đồng units [I]. Multiplication by measured quantities or exchange rates needs explicit Decimal, rounding, and overflow rules. Transaction and schedule dates retain their time zones; the default for the Vietnamese market is `Asia/Ho_Chi_Minh` [I].

Proposed domain records: transactions, transaction drafts, spending accounts, import sources, categories, recurring items, estimates/forecasts, Automation draft/definition/run, Task/Suggested task, Inbox item, Citation, and feedback. These are responsibility groups, not a confirmed schema. Transaction drafts are distinct from completed transactions and from Automation drafts.

Personal work has a distinct local GRDB database. Metadata, stable document links, and attachment bytes commit together, and the workspace revision prevents a stale scene from overwriting another scene's writes. The financial ledger retains its separate release gate. [ADR 0020](docs/adr/0020-local-personal-work-and-documents.md)

For forecasts, the calculator returns actual/remaining components and the relationships needed to remove double counting. Provenance can combine multiple inputs; do not force a figure derived from several sources into a single label that loses its supporting evidence.

## Boundaries to isolate and verify

| Capability                   | Proposed boundary                       | Before real use                                                        |
| ---------------------------- | --------------------------------------- | ---------------------------------------------------------------------- |
| On-device model              | Model client by task                    | Availability, locale, schema, tokens, errors, and background use       |
| Clock and time zones         | Time provider for scheduling            | Month end, time-zone changes, missed schedules                         |
| Notifications/Calendar/Alarm | Planning and platform adapters          | Permissions, pending limits, cancellation, and rescheduling            |
| Storage/sync                 | Server account-data API + GRDB Server cache | Auth, revision conflicts, deletion cascade, cache invalidation/stale states, device protection, no-offline claims |
| Lookup/secrets               | Fetcher, data mapping, and secret store | Endpoint, rate limit, Keychain, transmitted data                       |
| Knowledge retrieval          | Retriever and answer policy             | Sources, licenses, Citations, refusals, SDK                            |

Create abstractions only when needed to isolate uncertain APIs or verify important behavior. Do not generate every wrapper, target, and dependency merely because it appears in the earlier prompt.

## Checks when coding begins

Prioritize evidence-based fixtures for amounts/flow direction, internal transfers, refunds, duplicate imports, field review, actual + remaining forecasts, the automation approval lifecycle, retries, and Inbox sources. Use spies to check that work stays within scope and invalid sources are not attached to results.

Evaluate the model and background execution on real devices; test money and schedules with deterministic utilities. This document does not confirm that any app tests have run.
