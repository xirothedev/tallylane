# Evidence: proactive agent, persistent memory, and consolidation

> **Later product changes:** The owner has since clarified account-linked
> Chat, Apple/Google sign-in, desired default sync, memory sources, and a
> daily-when-idle dreaming goal. Earlier open questions below document the
> research-time state; see `PRODUCT.md` for subsequent decisions and gates.

Research date: **2026-12-07**. This is research, not an implementation, an ADR,
or a change to product behavior. Read with
[single-conversation context evidence](single-conversation-context-evidence.md),
[PRODUCT](../../PRODUCT.md), [ARCHITECTURE](../../ARCHITECTURE.md),
[COMPLIANCE](../../COMPLIANCE.md), and [ADR 0002](../adr/0002-transaction-revisions.md).

**Labels:** [V-doc] is a statement verified in an accessible first-party
document, scoped to what its author says; it is not independent verification
of a service's implementation. [V-SDK] is a declaration inspected in the
installed Apple SDK, not runtime behavior. [S] identifies an unverified
secondary-source claim or lead. [I] is a proposed inference or design option.
[H] is an untested hypothesis. [U] is unknown or not verified. Dates below
are publication dates where available; mutable pages were accessed 2026-12-07.
No real user or financial data was used in research requests. This session ran
no build, simulator test, device operation, model inference, or network example.

## Decision-relevant answer

- [I] A single **account-bound visible conversation** is compatible with
  separately stored, bounded working context and optional persistent memory.
  Account identity is not yet defined; neither an account server nor cross-device
  synchronization follows from the phrase “per account.” Chat is local, and
  Chat sync has a separate optional choice under current product documents.
- [V-doc] OpenAI describes Dots as using a **cloud computer**, including
  background proactive research; it describes Pulse's 2025 preview as
  asynchronously researching at night. Neither documents a design that is
  necessarily reproducible as always-on inference on an iPhone. [I] Avoid a
  24/7 or nightly completion promise for a local-first Tallylane.
- [I] “Dreaming” has no agreed definition here. It could mean extracting and
  reconciling memories, compressing context, checking freshness, or generating
  proactive findings. These are different functions with different permissions
  and retention. None entails training or changing model weights.
- [I] Prefer to investigate incremental, interruptible work on foreground use
  or permitted data arrival, with deferred background work only when iOS grants
  runtime. Use Inbox, source links, last-run/data times, a no-new-finding state,
  and recovery on a later opportunity. This is a candidate, not a product
  commitment or evidence of execution.
- [U] The owner must decide memory scope, retention, deletion consequences,
  controls, account changes, consolidation triggers, and sync semantics before
  implementation. A generated memory is neither a financial fact nor approval.

## What primary sources actually establish about other products

| Claim / question | Evidence and limit |
| --- | --- |
| Dots proactive work and execution | [V-doc] OpenAI's [Introducing dots](https://openai.com/index/introducing-dots/) (2026-09-29, updated 2026-11-03; the supplied [Romanian version](https://openai.com/ro-RO/index/introducing-dots/) was also accessible) describes each dot's own cloud computer, feedback-informed preferences, work across channels, and proactive research while the user is not actively working with it. It calls this “always-on” and describes tools for proactive research as **read-only** with respect to connected apps; separately, Dots can undertake other actions with rules and review. It describes user-controlled app permissions, custom action rules, Activity View, and approvals. These are OpenAI's product descriptions, not independently tested behavior, a published internal algorithm, or iOS background guarantees. |
| Dots memory boundaries | [V-doc] OpenAI's mutable [Memory in ChatGPT](https://help.openai.com/en/articles/8590148-memory-faq) says a dot has its **own memory**, which remains on if ChatGPT Memory is turned off; turning that off stops new ChatGPT chat/file memories reaching the dot, but direct dot conversations can still be remembered. It states the eligible Work/Codex cloud chats are limited to those the dot started. Do not equate one Memory toggle with deletion or disabling every dot memory; see that page for current scope and account availability. |
| Pulse and “nightly” | [V-doc] [Introducing ChatGPT Pulse](https://openai.com/index/introducing-chatgpt-pulse/) (2025-09-25) describes the **then-preview**: nightly asynchronous synthesis from memory, chat history, and direct feedback; next-day visual updates; optional connected Gmail/Calendar; curation and feedback; and items available for a day unless saved or followed up. It warns that suggestions may be wrong or stale. This is historical launch documentation, not proof of today's availability, current retention, an actual device-local scheduler, or a published memory-consolidation algorithm. The supplied `https://help-lb.openai.com/en/articles/12293630-chatgpt-pulse` and the equivalent `help.openai.com` path both returned **404** on the research date. Current Help Center details are therefore [U], not inferred from that URL. |
| Grok Bot | [V-doc] The accessible first-party [xAI home page](https://x.ai/) describes Grok Bot as a colleague with its own computer to which one gives a role and tools, and links to [its product page](https://grok.com/product/bot). The linked page returned **403** to this research client. [U] Its actual memory controls, persistent-memory architecture, “dreaming,” scheduling, permissions, deletion, and delivery behavior were not established. Do not conflate Grok Bot with other Grok products or treat an accessible name/marketing sentence as proof of the owner's detailed description. |
| Secondary leads | [S]/[U] Tesla North, StudioMeyer, and Cursor forum are leads, not primary proof of proprietary internals or current feature controls. No source in this review establishes a specific sleep cycle, memory schema, memory consolidation implementation, always-on iOS behavior, or unqualified feature parity from those leads. Lack of accessible confirmation is not proof the feature does not exist. |

### Memory controls: evidence and lessons, not a feature-copy requirement

[V-doc] OpenAI's [Memory in ChatGPT](https://help.openai.com/en/articles/8590148-memory-faq)
says availability differs by plan, region, platform, and workspace. Depending on
the experience, a person can inspect/correct a memory summary or individual
saved memories, ask what is remembered, delete memories, change memory
settings, and inspect some Sources. It explicitly says the summary and Sources
may **not** be complete inventories. “Don't mention this again” is not source
deletion. Saved memory is separate from chat: deleting a chat does not
necessarily delete saved memory, and deleting a memory does not remove its
mentions from chats. To remove information, users may need to address each
source and memory. OpenAI says propagation can take time and deleted
saved-memory logs may be kept up to 30 days for safety/debugging. These are
OpenAI's stated semantics, not a recommendation to copy its retention period.

[V-doc] That same document describes a changing “improved memory” summary
versus legacy saved memories. It does not disclose the internal extraction,
ranking, source graph, compaction schedule, or validation algorithm. The
separate [Pulse launch](https://openai.com/index/introducing-chatgpt-pulse/)
reports feedback-based personalization, but does not prove that every proposed
item becomes a memory or how consolidation is implemented.

[I] For a financial app, a useful design question is whether **pause use**,
**stop generating**, **correct**, **forget**, **delete source**, and **delete
Chat** are distinguishable and comprehensible. A view that omits derived
entries must not be presented as a complete memory/deletion inventory. A user
who requests “forget” should be told what is deleted versus merely suppressed,
and whether existing source content could regenerate it. Exact behavior and
whether suppression requires retaining sensitive negative information remain
open decisions; prefer not to store the forgotten content as a hidden
suppression rule.

## Apple runtime and privacy evidence

| Mechanism | Documented fact, not a scheduling promise |
| --- | --- |
| Deferred work | [V-doc] Apple says [`BGAppRefreshTask`](https://developer.apple.com/documentation/backgroundtasks/choosing-background-strategies-for-your-app) is for short refresh work; the system chooses when to launch and the cited guide describes up to 30 seconds. [`BGProcessingTask`](https://developer.apple.com/documentation/backgroundtasks/bgprocessingtask) is for deferred maintenance/processing; tasks may run for minutes, only while the device is idle, and the system terminates them when the user starts using the device. [`earliestBeginDate`](https://developer.apple.com/documentation/backgroundtasks/bgtaskrequest/earliestbegindate) is a lower bound, not a promised start. An expiration handler and completion handling are necessary for interrupted work. |
| User-started long work | [V-doc] [Continued processing](https://developer.apple.com/documentation/backgroundtasks/performing-long-running-tasks-on-ios-and-ipados) starts in the foreground in response to a person's action and can continue after backgrounding, subject to system resources and user cancellation. It is not an unattended nightly scheduler. GPU use has separate resource and entitlement conditions; this does not prove Foundation Models can execute a particular workload in that mode. |
| Inference | [V-doc] Apple recommends non-streaming `respond` when running in the background to reduce the likelihood of rate limiting, in the [stream response documentation](<https://developer.apple.com/documentation/foundationmodels/languagemodelsession/streamresponse(to:options:)>). This does **not** grant background runtime, ensure model availability, guarantee completion, or authorize cloud fallback. [U-device] Vietnamese quality, runtime, energy, rate limiting, and lock-state behavior remain unverified for this design. |
| Notifications | [V-doc] [Local notifications](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app) schedule content for system delivery. [I] A prepared notification is not evidence of new model inference at delivery time. Permissions, system behavior and the already-decided generic draft-reminder copy still apply. |
| File accessibility | [V-doc] Apple's [Data Protection classes](https://support.apple.com/guide/security/data-protection-overview-secb010e978a/web) says Complete Protection makes protected data inaccessible after lock under the described conditions; Protected Until First User Authentication has different lock and reboot behavior. [I] Choosing background readability changes the privacy tradeoff; do not silently weaken protection to make consolidation run. Handle unavailable protected data by deferring. Actual database files, WAL/SHM, indexes, temporary data, keys, backup and lock behavior require validation. |
| Optional synchronization | [V-doc] Apple's [CloudKit change-token documentation](https://developer.apple.com/documentation/cloudkit/ckserverchangetoken) describes tracking creation, modification and deletion events. Apple's [`encryptedValues`](https://developer.apple.com/documentation/cloudkit/ckrecord/encryptedvalues) describes on-device encryption of selected fields and states the key-access condition when Advanced Data Protection is enabled; there are schema and query restrictions. Neither source proves that a proposed Tallylane schema is encrypted end-to-end, that every metadata field/backup is protected equivalently, or that deletion conflicts are automatically safe. CloudKit is an option to evaluate, not an approved implementation. |

[V-SDK] Inspected Xcode **27.0 (27A266a)**, iPhoneOS **27.0** SDK headers
`BackgroundTasks.framework/Headers/BGTask.h`, `BGTaskRequest.h`, and
`BGTaskScheduler.h`, and `UserNotifications.framework/Headers/`. They declare
the cited task/request classes, `earliestBeginDate`, expiration handling and
notification request/trigger types. The continued-processing request header
says its `earliestBeginDate` is ignored. Declarations do not establish
scheduling or actual inference. Current [device findings](../DEVICE-FINDINGS.md)
contain prior limited synthetic experiments, including file-protection metadata
and host-side locked-copy observations; they do **not** establish actual
background scheduling, inference, app access while locked, before-first-unlock,
backup/restore, or this research design. No new device check was performed.

[U] Force-quit behavior, reboot-before-unlock, Background App Refresh settings,
battery/thermal pressure, language/model availability and device-specific
runtime need current platform-specific verification. Do not infer an exact
frequency or a fixed timeout for every task from general documentation.

## Candidate memory and “dreaming” strategies

All entries in this section are [I] or [H], not facts about Apple, OpenAI, xAI,
or implemented Tallylane functionality.

### Synthetic invalidation experiment

`SyntheticMemoryEpochProbe` is a DEBUG-only, in-memory test harness using
random fixture account/source identifiers and versions. It does not store
memory content, call a model, schedule work, publish an Inbox item, or access
the network or ledger. A source change, account activation, explicit
invalidation, or disabling the harness invalidates outstanding attempts; a
single actor accepts any one attempt at most once after checking its fixture
account, epoch, and supplied source versions. Four tests passed within the
portable Linux package (29 package tests and one catalog test overall;
`LocalExports/MemoryEpochLinux-97B3A6C6-651F-4613-A00B-6FF4ED7EFC5F.log`,
unchanged input-manifest SHA-256
`d3350c080264e7df37cfb99a807d26e4ab659bf51a6c04c1d0709867c8af8465`).
The same four tests and six existing fake-scheduler tests passed on iPhone
Simulator (`LocalExports/MemoryEpochPhone-3AE79502-0AD8-474F-88D3-C6C94AF7D1CA.xcresult`,
unchanged selected input-manifest SHA-256
`9cfdc2ac623bce1c9a943b00592acf16ceae0e2652d2947b0004059116e660cd`).

This is not implemented memory, account isolation, durable deletion, an
authorization check, or a production commit protocol. Its synthetic source
versions are caller-supplied, its atomicity ends at the actor boundary, and it
does not simulate a crash, other processes/devices, stale backups, model
cancellation, or a write after acceptance. Those boundaries and the open
consent, retention, and recovery decisions below remain release blockers.

1. **Separate authority and scope.** Keep the visible Chat, ledger and
   confirmed decisions, explicit user rules, and disposable model context
   logically distinct. A memory record might carry account scope, purpose,
   source references and versions, author/origin (user versus model),
   timestamps, confidence/uncertainty, and review state. These are candidates,
   not a settled schema. Source-backed current domain data wins over a
   narrative summary; a generated memory never grants permission.
2. **Retrieval without consolidation.** Start with user-authored rules plus
   relevant, authorized records and a bounded recent Chat window. This avoids
   automatically creating persistent inferred memories but may recall poorly
   and costs context/time. Retrieve current ledger facts through deterministic
   access rather than storing financial facts in opaque prose. Evaluate recall
   and privacy on synthetic Vietnamese cases [H].
3. **Explicit memory, optionally suggested.** Allow the user to create or
   correct durable preferences and rules; optionally propose sourced candidates
   that require review. Separate draft/suggested memory from user-confirmed
   rules. Auto-extraction, if ever considered, needs explicit policy on
   visibility, opt-out, sensitive details, and retention; a model's confidence
   is not evidence of truth. Scope a correction to its actual object; do not
   silently apply it to historical transactions or approve an Automation.
4. **Consolidation as reversible maintenance.** A candidate “dream” job
   could deduplicate similar memories, mark contradictions/staleness, and
   produce a bounded working summary from authorized source versions. Keep
   originals or an independently reviewable provenance trail according to
   the eventual retention policy; do not claim reversibility after source
   deletion. On contradiction, present uncertainty or request review, rather
   than taking the latest model assertion as fact. A summary can lose details
   and amplify false conclusions. See Apple's warning in the
   [existing context evidence](single-conversation-context-evidence.md).
5. **Proactive findings are separate from memory.** A bounded, read-only
   analysis may produce a sourced Inbox suggestion or an Automation **draft**.
   Deduplicate or update materially unchanged findings without hiding required
   individual reviews. Compute money deterministically from confirmed data,
   validate sources and permissions again before publishing, and keep draft
   activation behind user approval. An agent can make no suggestion when
   evidence is inadequate. Thresholds, grouping, notification frequency, and
   missed-run policy remain open.
6. **Opportunistic execution.** On explicit request, app foreground, or an
   authorized local data event, consider a small incremental work queue; use
   system-granted deferred time only as an optional opportunity. Save safe
   progress at coherent boundaries, handle cancellation and expiration, avoid
   partial publishing and duplicates, and label analysis time and source data
   time. Next launch can process outstanding work if still authorized. No
   automatic nightly run, server, webhook, polling loop, or background push is
   assumed. The chosen triggers and battery budget need owner review.

Potential value is [H]: better recall, fewer repeated questions, and more useful
Inbox items. Potential harm includes hallucinated personal facts, outdated
information, prompt injection in imported text, privacy leakage, noise, repeated
findings, unfair categorization, and financial decisions based on unconfirmed
data. Measure both utility and failure, not only recall or number of items.

## Account, privacy, and optional sync boundaries

- [I] One conversation per account needs an explicit identity and lifecycle
  definition: local profile versus Apple/account identity, sign-out, account
  switching, shared devices, reinstallation, and what happens without an account.
  Partition Chat, memories, summaries, queues, indexes, and pending jobs by that
  identity; fail closed on an ambiguous account switch. Do not assume an
  identity service or create a backend as a consequence.
- [I] Distinguish locally stored content, ordinary device backup, optional
  iCloud data sync, separately opted-in Chat sync, derived memory sync, and
  model processing. Each has its own scope, notice, protection, and deletion
  policy. **Whether memories or summaries follow Chat sync is not decided.**
  Do not infer consent to sync them from another switch or from the phrase
  “account-bound.” After account change, revoke or segregate in-flight work
  and credentials; define whether local data is retained and how it can be
  deleted.
- [I] If sync is later chosen, resolve offline edits/deletions, late devices,
  queued uploads, reinstalls and backup restores. Versioned deletion markers
  or account-scoped epochs are possible techniques, not a complete guarantee;
  their retention, expiry, privacy cost, and conflict recovery are open. Never
  re-upload stale Chat, derived memory, or a deleted Transaction simply because
  an offline device returns. Product already prioritizes Transaction deletion
  over an offline edit, without a hidden copy of that edit. The narrow ADR 0002
  independent pending-input exception must remain separately disclosed.
- [I] If the dependency cannot be traced safely, invalidate/rebuild a wider
  derived set instead of claiming precise deletion. Distinguish a device that
  has not yet synced from one confirmed updated. Surface pending/failed sync
  only when observable; no remote-erasure promise for offline devices, exports,
  or system backups.
- [V-doc]/[I] PCC is a distinct cloud path and current project gates prohibit
  sending financial data until security, privacy, disclosure and platform
  reviews are satisfied. A memory, summary, query, embedding, source title or
  notification may itself reveal financial data. Do not imply “never leaves
  the device” if a permitted sync or future cloud path is enabled. See
  [COMPLIANCE](../../COMPLIANCE.md) and
  [Apple's PCC overview](https://security.apple.com/blog/private-cloud-compute/);
  Apple's general description does not settle a third-party integration.

## Deletion and concurrency safety checklist

These are proposed safety properties [I], not claims of completed behavior:

1. Define what **delete Chat**, **forget one memory**, **disable memory**,
   **delete a Transaction/source**, **delete an account**, and **disable sync**
   each mean. Chat deletion must preserve Transactions, Work items, and confirmed
   decisions. Whether independent, user-confirmed rules survive Chat deletion
   needs an explicit owner decision; do not silently erase them or retain
   Chat-derived personal content by accident.
2. Inventory all app-owned copies: visible messages including copied quotations,
   drafts/attachments, memories, summaries, embeddings/indexes, model session
   transcripts, tool results, Inbox outputs, queues, local notification content,
   temporary files, logs, exports and opted-in sync/backup material. Define
   whether an existing visible answer is redacted, marked stale, or retained
   after source deletion; provenance alone cannot delete quoted content.
3. Use source IDs **and versions** to invalidate dependent context after edits
   or deletion; recheck immediately before retrieval, action, and commit.
   Invalidate active model sessions as needed. Deleted material must not be
   revived by later consolidation or retrieval from an older summary.
4. Give each account/Chat generation an epoch or equivalent check. A deletion,
   correction, permission change or account switch must invalidate or reject
   in-flight generation, pending writes and scheduled publication from an old
   snapshot, even if cancellation arrives too late. Coordinate atomically
   where feasible, with explicit interrupted-write/crash recovery and retry
   idempotency; do not confuse a submitted job with a completed commit.
5. On “forget,” address both derived copies and a possible regeneration path
   from retained sources. A toggle or a “do not mention” suppression is not
   physical deletion. Show limits and resolve conflicts with source retention
   and explicit user rules, including the possibility that full forgetting
   requires deleting or editing the original source.
6. Logical removal is not verified physical erasure from database pages,
   sidecars, app/OS caches, backups, exports, or unsynced devices. Avoid claims
   beyond observable scope; seek decisions before retaining any identifying
   tombstone, suppression entry, or conflict copy. ADR 0002's random
   transaction UUID citation tombstone and independent pending-input exception
   have narrow, documented purposes.

## Evaluation and open questions

- [U] Define “dreaming”: target output, allowed inputs, whether user-visible,
  timing, control defaults, sensitive-category exclusions, maximum retention,
  whether memory is created automatically, and how users inspect/correct/delete
  it. Clarify what “persistent” means across restarts, accounts, devices,
  reinstall and backup. No single implementation is implied.
- [U] Define memory's relationship with separately approved Chat sync and
  independently retained user rules, along with device/account identity and
  failure/recovery UI. Decide which items, if any, may leave the device.
- [U] Evaluate with **synthetic data only**: Vietnamese long conversations;
  contradictory corrections and explicit forgets; source edits/deletions;
  quoted deleted amounts; multiple accounts; unsupported/unavailable models;
  injection in imported text; context overflow; expired tasks; partial writes;
  cancellation racing delete and account switch; notification denial; offline
  conflicts and stale device returns; backup/restore; disabled sync; and
  repeated findings. Measure recall and precision, unsupported assertions,
  stale or leaked content, user burden, latency, energy and no-result cases.
  Avoid sensitive content in shared logs or test artifacts.
- [U-device] Actual execution, locked access, force-quit, thermal/energy cost,
  notifications, synchronization and deletion/restore require an separately
  approved, safe verification plan. Existing project evidence does not prove
  these capabilities. Evaluate maintained dependencies for any future
  retrieval/storage implementation against platform, license, security and
  local-first/privacy constraints; none is selected by this note.
