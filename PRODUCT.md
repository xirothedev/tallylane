# Tallylane product

The project owner confirmed the original decisions on 2026-12-04 and subsequently refined them. This is the current behavior specification; explicitly open details remain undecided. Unverified thresholds and capabilities are recorded in [TODO.md](TODO.md), rather than implicitly treated as facts.

## Users and value

Target users lack suitable financial analysis tools: they do not use MoMo, their banks do not provide useful reports, or their money and spending are spread across multiple accounts, wallets, and cash.

Tallylane helps them record, understand, and track their combined spending. The model analyzes user-provided data, explains findings with sources, and suggests Tasks or Automations. The user decides whether to activate an automation.

## Main surfaces

| Surface | Role |
| --- | --- |
| Work (Công việc) | One unified list of work to be done or active |
| Inbox | Proactive findings, anomalies and requests for review, with details, sources and relevant actions |
| Chat | One conversation for questions, analysis and Automation drafts; the entry point is to be clarified |

Layout details and reference images are in [DESIGN.md](DESIGN.md).

## Core user flow

1. The user provides data manually, by sharing screenshots, through CSV, or through Shortcuts they have configured. Manual entry can start from direct input or a user-shared image. On-device Foundation Models may prefill recognized fields when the capability is available on the device; missing or unrecognized fields remain blank for the user. Apple Private Cloud Compute (PCC) is a planned fallback subject to the security, privacy, disclosure, and platform gates below. No model or image-support claim has been verified on a device.
2. The app identifies the amount and inflow/outflow direction, then checks choices the user has already confirmed. Foundation Models suggests the transaction's financial meaning and category when needed. The owner reviews and explicitly confirms values before they are treated as confirmed.
3. Review is per field. A manual entry may be explicitly saved as a **Transaction draft** even when incomplete; an automatically received incoming event that is missing required fields is saved as a draft automatically. Drafts are excluded from spending, totals, and forecasts until completed, and are distinct from completed transactions.
4. A completed manual transaction (including an image-assisted one) requires a valid nonzero amount, a direction, and a financial meaning; category and note remain optional. For an image-assisted draft, a sign may suggest direction only and never meaning; a zero or unrecognized amount leaves the amount field blank. A typed zero is not cleared during editing but cannot complete a transaction. This does not adopt a new policy for automatically completing transactions or for nonzero imported items not decided by the owner.
5. Utilities calculate reports, actual spending, and forecasts. The model explains validated results and links observations to their supporting sources.
6. When it identifies behavior worth tracking, the agent creates an Inbox item with sources and actions. Users can also initiate requests through chat.
7. The user turns a finding into a Task or approves an Automation draft. The Automation runs within its approved scope, produces results, and links back to source data.

## Financial data rules

- A plus sign means inflow; a minus sign means outflow. This direction alone does not establish income or expense.
- Transfers between the same user's spending accounts do not count as income or expense. When evidence is insufficient, suggest the meaning and wait for confirmation.
- A refund has a distinct financial meaning. Rules for matching a refund to its original expense and handling different periods must be settled before automatic calculation.
- A transaction with a clear amount and expense meaning but no category still contributes to total spending under Chưa phân loại (Uncategorized).
- When a user explicitly accepts a manual-entry preview, the specific suggested values presented in that preview are confirmed. Suggestions are not confirmed merely by being displayed, and accepting a transaction does not approve an Automation.
- A completed manual transaction (including an image-assisted one) requires a valid nonzero amount, a direction, and a financial meaning; category and note remain optional. Unknown or unresolved values remain unconfirmed and prevent completion.
- A manual entry may be explicitly saved as a **Transaction draft** even when incomplete. An automatically received incoming event that is missing required fields is saved as a draft automatically. Drafts are excluded from spending, totals, and forecasts until completed. Completing a draft is atomic across interruption: after reopening, either the draft remains or the completed **Transaction** exists, never a lost entry or a duplicate created by retrying the same confirmation. Two intentionally distinct transactions can nevertheless be identical.
- Transactions whose amount or meaning still needs review appear separately when they are not saved as drafts under an owner-decided flow; totals and forecasts identify the data awaiting confirmation. This does not adopt a new policy for automatically completing transactions or for nonzero imported items not decided by the owner.
- Import source and spending account are different concepts. The same item can arrive through CSV and Shortcuts; duplicate detection must ensure it is counted once.
- Reports show the data period, available sources, and missing coverage. V1 does not commit to accurate real-time balances for each spending account.
- Total each currency separately until exchange rates and conversion rules have been confirmed.

## Forecasts

**Monthly spending forecast = Actual spending recorded + Remaining spending estimate through the end of the month.**

Illustrative example: 4 million VND already spent plus 6 million VND expected remaining spending gives a monthly forecast of 10 million VND. This illustrates the calculation; it is not a forecast about a user.

Each amount contributes once. A paid recurring item moves into actual spending and no longer contributes to the remaining estimate. When an automation supplies a bill estimate, the forecast calculator matches it against the corresponding recurring item or transaction to avoid double counting.

The initial forecast covers the current calendar month; selecting other months is deferred. The forecast time zone defaults to `Asia/Ho_Chi_Minh` and can be changed by the user; changing the device time zone must not silently change the forecast period. An explicit forecast time-zone change recalculates the current period and informs the user of the recalculation and any changed results.

When a confirmed transaction is explicitly matched to part of an expected expense, count the paid amount as actual spending and the unpaid amount as remaining estimated spending, subject to the forecast period. If the match or amounts cannot be reconciled safely, flag them for review rather than assuming a match. For example, a 1,000,000 VND expected expense with 400,000 VND confirmed paid has 400,000 VND actual and 600,000 VND remaining, when both fall within the forecast's applicable period.

When a confirmed matched payment exceeds the expected amount, count the actual payment subject to the period, set the remaining estimate for that expense to zero, and flag the difference for review without silently changing the original estimate.

An expected expense may be settled by multiple confirmed and explicitly linked payments. Payments from earlier months reduce the remaining amount, while only payments in the current forecast period contribute to that period's actual spending. Do not allocate the same payment in a way that double counts it; ambiguous allocation requires review.

A transaction may pay multiple expenses. Its allocations to individual expenses require explicit confirmation and must not total more than the transaction amount; an unallocated portion affecting the forecast requires review rather than an assumed split.

Estimates may be proposed from spending history by category as well as from substantiated recurring items and bills. Explain the method and assumptions, avoid counting the same spending twice, and do not treat the existence of historical data as proof of a complete forecast. The method and data thresholds still require evaluation.

When a recurring item and a bill may be the same expense but their estimates differ, require the user to select or confirm reconciliation rather than adding both or silently selecting one. Until resolved, show known amounts and what needs review instead of a supposedly complete total. An overdue bill without evidence of payment requires review; do not assume it will definitely be paid in the current month or remove it from tracking.

If a source is changed or deleted, do not present a forecast based on its old state as current. Mark retained results as no longer current, recalculate the current forecast from checked sources where possible, and otherwise show known amounts and missing information. Retention and deletion remain subject to the source-deletion decisions in ADR 0002.

Keep refunds separate for review; do not automatically deduct them from spending or the forecast until matching and period-adjustment rules are decided. This also applies when the expense and refund fall in different months.

The main actual-spending figure remains gross expenses, with refunds displayed separately. A separate net-spending figure may show the adjustment for reconciled refunds once the allocation and period rules are decided; do not silently erase the expense or classify the refund as income.

If linked refunds exceed the original expense, flag the difference for review and do not automatically apply the conflicting adjustment to net spending. Do not silently cap the refund or classify the excess as income. Context-dependent cases, including refunds across months, should be considered with generative-model suggestions and guardrails rather than an automatically hard-coded allocation. Financial arithmetic remains deterministic and model suggestions are not established facts.

For context-dependent cases that affect financial figures, such as an unclear cross-month refund or payment allocation, a generative model may propose an approach and explain its evidence; the user confirms before the proposal changes financial figures. Clearly established cases may use deterministic rules based on confirmed data and decisions. The model may organize and explain verified information, but it does not itself confirm a transaction, change a financial allocation, or activate an Automation. Validate source existence and relevance, prevent double counting, and never invent missing data; system instructions do not replace code-enforced checks or required user confirmation. When an approved model path is unavailable, users can still choose a treatment manually and use deterministic calculations. PCC remains subject to its separate gates; no financial data may be sent to PCC before they are satisfied.

Accepting a proposed treatment applies to that case only; a reusable rule requires a separate, explicit user choice and remains viewable, editable, and deletable. Proactive suggestions about similar behavior belong in Inbox as meaningful anomalies for confirmation rather than repeated, frequent prompts. Do not suppress a required individual transaction review merely to reduce repetition; grouping and delivery policies remain to be decided. When the evidence supporting an approved allocation changes, mark the decision for review rather than silently applying it to the new data. Where several treatments remain plausible, show the alternatives and missing evidence rather than forcing the model to pick one.

When an existing Inbox anomaly is still applicable and new data does not materially change it, update that item where appropriate rather than repeatedly creating new items or notifications. A model may help identify meaningful changes, but deduplication must not hide any transaction or decision requiring confirmation.

Each component retains its sources, time, inputs, and assumptions. The history window, minimum data requirements, and forecast interval method remain [H] and require evaluation. When evidence is insufficient, show the missing data and known amounts rather than inventing a complete figure.

## Automations created as needed

An Automation contains instructions, input data, a condition or schedule, and supported actions. The model can propose one during analysis or draft one on request in chat.

Electricity bills, rent, fee checks, and recurring-item reminders are examples of automation content. Do not create fixed features for each bill type. Specialized calculations can run only when the corresponding utility has reliable inputs and sources.

| Situation | Behavior |
| --- | --- |
| The model finds recurring rent | Create a draft, cite the relevant transactions, and send it to Inbox for approval |
| The user requests a reminder before a due date | Ask for missing data; present the schedule and actions before activation |
| A due date or tariff is missing | Keep the draft and ask for details; do not infer financial values |
| The Automation has been approved | Run within the approved scope without requesting approval for each run |
| The data or action scope changes | Present the changes and request confirmation again |
| The request exceeds available utilities | Explain the limit or keep a draft that requires additional capabilities |
| The user pauses it | Stop creating new runs; preserve the history and sources of existing results |

A Task is one-time work to track until completion. V1 does not give Tasks authority to execute actions automatically like an automation.

## Inbox and feedback

The experience is centered on Work and Inbox, avoiding unnecessary separate flows. Work uses one unified list for work to be done or active; underlying Task and Automation permissions remain distinct. Inbox is the sole destination for proactive suggestions, anomalies, and requests for review; an Inbox item can link to Work without requiring every finding to become work. Similar review items may be grouped in Inbox, but each transaction remains individually reviewable and requires its own confirmation. Required approvals and access to supporting evidence remain in force. Chat presentation and contextual attachment remain to be clarified.

An Inbox item has a title, body, collapsed Citations, and a link to the analysis or Automation run that created it. Depending on the content, actions can include rating usefulness, creating an automation, approving a draft, editing, dismissing, or turning it into a Task.

A Task or Automation created from Inbox retains links to the original item and its sources. Marking an Inbox item as read or closing it does not mean that a Task is complete or an Automation is active.

For a **Transaction edit conflict** or ambiguous cross-source input, the **Proactive agent** may assess the evidence and propose helpful context on the **Inbox item**. The user makes the final merge, keep-separate, or confirmation decision; the model cannot write, merge, confirm, or approve autonomously. If the model is unavailable, show an immediately actionable pending item in Inbox or Work from the known facts, and enrich it later when possible. Reuse the single derived Work item for all drafts and create one Inbox item per conflict. For simultaneous conflicts, send at most one generic, amount-free grouped system notification, subject to permissions and OS runtime; prompt execution and delivery are not guaranteed.

Corrections and feedback are stored on device to support later suggestions. Persistent rules can be viewed, edited, and deleted. Editing one transaction does not automatically change all history. Thresholds for suppressing repeated suggestions and the frequency of Inbox delivery need evaluation before beta.

## Draft completion reminders

There is a single actionable Work item, **Bổ sung giao dịch** (Complete transaction), that opens Transactions filtered to drafts. It appears while any drafts exist, disappears when none exist, and reappears when later drafts exist. It is not one Task per draft. It is a derived work item distinct from a Suggested task and from an Automation until clarified; do not invent Task status or historical semantics for it.

At draft creation, create its actionable Inbox item immediately. Each draft has one Inbox reminder entry that is updated on subsequent reminders, with an action that directly opens the draft. For the two candidate drafts in a **Transaction edit conflict**, the single Inbox conflict item is their reminder entry: the weekly reminder updates that same item, and no separate per-draft reminder items are created for those candidates; each candidate remains separately reviewable and the single derived Work item remains. The default reminder interval is weekly; the user can change or disable it. The first external notification is sent after a week if the draft is still incomplete, subject to system permission and runtime/notification limits. Reminders are external system notifications only, with no in-app banner. Notification copy is generic and privacy-safe, with no amount or source; tapping opens the relevant content. The app respects system notification permission. If permission is denied, Work and Inbox continue to show draft-completion information; do not claim guaranteed scheduling, notification delivery, or background execution.

When several drafts are due, at most one external notification opens the draft-filtered list, while Inbox retains and updates an actionable entry per draft. Grouping external notices beyond this rule and draft-reminder missed-run policy remain undecided.

## One conversation

Use one continuous Chat conversation per account rather than separate general and item-specific threads. Do not offer actions to create a new conversation or return to an old thread. The owner wants Apple and Google sign-in methods linkable to one existing account, with iCloud and Google Drive as potential storage destinations; authentication, provider authorization, identity, backup versus sync, remaining conflict-handling details, and account changes require further decisions and verification. The owner now wants unified account data to sync by default, superseding the earlier separate Chat-sync opt-in direction; this is a requested design, not authorization to bypass provider permissions, privacy review, or safety gates. Closing Chat retains the underlying page and unfinished input, and must not send it automatically. When opening Chat from an item, propose a visible, removable item attachment before sending; do not silently replace an existing attachment or discard an unsent draft. Defer any transition that would disturb marked-text composition. Store the conversation locally and allow the user to delete it; deleting Chat must not delete transactions, Work items, or confirmed decisions. Persistence and deletion require their own safety verification.

For each response, assemble relevant, authorized context rather than assuming the entire conversation fits in the model. The owner wants comprehensive memory of user behavior, habits, and instructions derived from Work, Inbox, relevant interactions within the app, and Chat. Do not record passwords, authentication codes, or activity in other apps as behavioral memory. Users can view, edit, delete, or disable remembering, and model inferences remain distinguishable from confirmed information. Retain useful memories until edited or deleted, but do not retain detailed raw interaction logs indefinitely; raw-data retention and provenance still require review. Memory is not a substitute for transaction records or authorization. The precise collection scope, consent, minimization, retention, provenance, and sync policies remain to be decided and reviewed; do not claim complete recall.

In Settings, offer a clear choice between deleting conversation history and deleting history together with memory. When deleting only the conversation, retained memory can still be used in future responses; disclose this before confirmation. When deleting both, remove associated derived context and prevent stale caches or sync from restoring it, subject to the separately decided treatment of backups and independently sourced data. Neither choice deletes transactions, Work, or confirmed decisions. Account management and deletion are accessed from Settings; behavior during concurrent inference requires verification.

Users may begin with a local profile without signing in and later choose to link its data to an account. Connecting to an account with existing data requires preview and conflict handling; it must not silently overwrite either dataset. Offline use remains available subject to verified local protection and account isolation.

On 2026-12-08, the owner selected iOS Data Protection Class C (`completeUntilFirstUserAuthentication`) as the production design direction for locally stored financial data. The selection reflects the intended opportunity for access after the first device unlock, including while subsequently locked; it does not guarantee background execution or immediate updates. This is a design choice, not authorization to process real financial data, install a new device build, test a locked device, change existing files, or treat backups or encryption as verified. Verify the database, SQLite sidecars, temporary copies, key lifecycle, access failures, backup/restore, and migration safety before production use. Do not add a separate in-app explanation of this protection-class tradeoff; required permissions, privacy disclosures, and accurate failure states still apply.

The proactive agent may revisit authorized context, consolidate memory, reconcile possible contradictions, and identify anomalies for Inbox. The desired 'dreaming' cadence is daily when the device is idle, but execution remains opportunistic when the app is active or the operating system grants it; daily or continuous execution is not guaranteed. Do not silently overwrite a user-confirmed rule with a model inference; retain uncertainty and ask in Inbox only when a decision is needed. Findings need sources, should avoid repetition, and do not themselves confirm transactions or approve Automations. Exact triggers, interruption handling, controls, and device behavior require design and evaluation. Model-generated summaries or memories are not authority to approve actions or establish financial facts. Research is recorded in `docs/research/single-conversation-context-evidence.md` and `docs/research/proactive-agent-memory-evidence.md`; it does not establish the behavior of this app.

Only relevant, authorized item data may be passed to a future model; the prototype does not run a model. The final Chat entry point and adaptive iPhone/iPad presentation require clarification for the single-conversation design.

## Screenshots, duplicate review, and revisions

The user may share a financial screenshot into Tallylane for transaction extraction, payment-information review, or explanation. Prefer on-device analysis where model and image capabilities are available; a PCC path is subject to the gates below, and manual entry remains available. A screenshot can contain multiple proposed transactions: show each one for individual selection, editing, and confirmation. AI output never silently records a transaction or authorizes a payment.

After completing review, ask the user to choose whether to keep the original image locally or delete it; canceling removes temporary app-owned image data. If the image is deleted, preserve only minimal provenance and confirmed data, and say the original can no longer be opened. Do not claim deletion of system-managed copies without verification.

A screenshot review interrupted by the OS can be resumed. Retain its protected local temporary original until the owner completes review or explicitly cancels or deletes it, subject to technical verification and resource limits. If the owner deletes the original while drafts remain, keep those drafts and saved fields with minimal provenance and accurately indicate that the original is unavailable. Do not claim physical deletion of system copies or automatically sync originals.

When an automatically received incoming event may duplicate an existing transaction and the evidence is ambiguous, send it to Inbox for the user to decide, as an existing ambiguous-duplicate review case. For a manual suspected duplicate, when the user presses Save show a dialog with choices to review and overwrite with history, add separately with a warning and link, or cancel/back. If the user cancels that dialog from a draft, preserve the draft and return to editing with no overwrite and no new transaction. If multiple candidates exist, the user explicitly selects one candidate and previews changes before confirming overwrite. Overwrite previews changes, updates the existing transaction, and retains revision history and source links. Adding separately warns about possible double counting and links the similar entries for review. Preserve the ADR 0002 rule that an independent incoming event awaiting duplicate review remains available for separate review when a candidate is deleted; do not automatically record or declare it unique.

Every transaction has an edit history with change time, before/after field values, and change origin. Revisions are not additional spending. When a transaction is deleted, allow deletion of its history; results that cite it indicate that the source is no longer available. Before deleting a transaction and its history, disclose that any independent pending automatic duplicate-review input remains and may contain similar content, and allow the user to open and remove that pending input separately. Do not imply physical erasure or automatic deletion of that independent pending input. If a source changes, mark prior results as based on an older source version rather than implying they have been recalculated.

## Shortcuts and financial-app handoff

The core milestone includes supported App Shortcuts for receiving data, invoking approved Tallylane Automations, and quick entry, subject to device verification. Provide a setup page with title, explanation, and applicable financial apps. Offer reviewed shortcut templates where feasible: the user previews and adds a template and configures any Personal Automation and permissions in Apple's Shortcuts app. Do not claim that Tallylane installs or can inspect all user-created shortcuts.

Provide an explicit connection test with synthetic input. A successful test records an observed invocation and its time; it does not guarantee that an independent trigger will work in the future. Notification, SMS, Wallet, and share-sheet behavior, fields, and supported applications remain device-dependent and unverified.

Automatic capture may use the user-configured Shortcuts Notification, Message, and Wallet Transaction triggers. Report support per financial app in three separate levels: captured (the notification or message text arrived), parsed (amount, time, and flow direction established), and categorized (a Category assigned automatically). Only parsed or categorized counts as official support. A published count names the level, the apps included, and the conditions that can prevent capture, such as hidden previews, an app lock, muted notifications, or Focus. For banks that send SMS alerts, prefer the Message trigger when the user wants automatic execution without a prompt.

For a publicly documented and permitted integration, the user may initiate a payment handoff to a financial app after seeing the information to be transferred. Pass complete information only where the verified integration supports it; the user reviews and authorizes any payment in the receiving app. Never infer a provider endpoint, recipient, amount, or entitlement. MBBank, Techcombank, MoMo, Timo, ZaloPay, ShopeePay, and Viettel Money are research priorities, not a support promise.

Official financial institution APIs and any licenses or approvals are a possible later expansion, not authorization for direct V1 bank integration.

## AI operation and availability

On-device Foundation Models is the preferred AI path and receives short instructions, relevant data, and tools with explicit inputs. The model suggests, classifies, and explains; Swift utilities validate data, calculate money, and execute authorized actions.

The owner wants broad, useful suggestion coverage from Foundation Models, improved against synthetic evaluation and Apple/Kiro Foundation Models guidance. Where several interpretations are plausible, show multiple interpretations with reasons so the owner can select. Never treat generated confidence as a proven calibrated probability, and give the model no action authority. Chat and citation behavior for stale sources remains undecided pending a separate synthetic Kiro experiment that reports counts and failure modes; do not invent data or choose a policy in advance.

The owner intends to use Apple PCC when additional capability is needed or the on-device model is unavailable, subject to actual support and completion of the security, privacy, disclosure, and platform review in [COMPLIANCE.md](COMPLIANCE.md). PCC is cloud processing, not on-device execution. The owner proposes enabling PCC automatically and disclosing it in terms without an in-app notice only if that review establishes sufficient protection; this proposal is not a final consent or release decision. Until those gates are resolved, do not transmit financial data to PCC. A third-party cloud LLM is a V1.1 direction for devices below iOS 27 or without available Apple model paths, not a selected provider or a promise of compatibility.

The app checks model and language availability before use. When no approved model path is available, data entry, corrections, viewing figures, and configured deterministic actions remain accessible through ordinary controls. Features that require fresh AI analysis report that results cannot yet be generated and allow a retry.

Analysis runs while the app is open, when new data arrives, or when iOS grants background runtime. Missed runs are handled at the next valid opportunity under coalescing and duplicate-prevention policies. Inbox items record the analysis time and the data used.

The system can deliver prepared reminders on schedule; a new AI run requires valid runtime. Users can configure Shortcuts to invoke approved automations. There is no commitment that the agent runs continuously or always completes analysis on time.

## V1 scope and later work

The first app milestone targets iPhone and iPad on iOS/iPadOS 27, with an independently adapted iPad layout. A Mac app is planned later. The first functional slice uses a fixture-backed recurring-spending proposal, approval, manual run, and cited Inbox result; manual entry, screenshot sharing, and Shortcuts setup are included in the core milestone. V1 also prioritizes field review, reports, forecasts, and the Automation lifecycle.

After core features, pursue account-wide synchronization by default as requested by the owner, replacing the earlier opt-in sync and separate Chat-sync choices. This is a product intent subject to explicit provider authorization, applicable privacy review, conflict handling, and safety verification; it is not implemented. Changes should become eligible for sync when the system permits, without promising immediate delivery. The app remains usable locally and reports pending or failed sync when observable. The scope for original source images and user controls remains unresolved.

The owner subsequently requested linked Apple and Google sign-in for one existing account and proposed iCloud for an Apple sign-in and Google Drive for a Google sign-in. This expands the earlier iCloud-only direction. An identity already associated with another app account cannot be linked until it has been unlinked there or that account has been deleted; never automatically merge accounts or delete data. A proposed new sign-in method must be verified and remain pending until the original account confirms it. The owner requires the provider originally used to create the app account to authorize removal of other linked providers. If that original provider becomes inaccessible but another method was previously linked, the user may request account deletion via a prefilled support email after reauthenticating with the linked method; support must verify the request and obtain valid confirmation. An email address alone is not sufficient proof. The support address and detailed verification process remain to be established; preparing the email must not send it automatically. Never delete an account merely because its owner did not respond to a request. The details require security, privacy, and legal review before implementation.

The owner now requests synchronization by default, superseding the earlier opt-in sync decision. If storage permission is not granted or is unavailable, keep local use available, clearly report that data is not synced, and allow permission to be granted later; do not upload before authorization or silently switch providers. A separate backup for recovery is opt-in, and is not a substitute for sync. If an older backup contains transactions deleted since the backup, warn and provide a preview; do not silently restore deleted data. Reintroducing old content requires an explicit user decision. If both providers are linked, the user selects one primary storage destination rather than changing it silently according to the last sign-in method. A later destination change requires its own checked, confirmed flow. Provider capabilities, storage authorization, restore semantics, and account-linking architecture remain unverified or undecided; signing in alone does not grant storage access.

The owner previously required app-level end-to-end encryption of financial data, Chat, and memory before cloud upload, with custom recovery through a trusted device or a user-held recovery key. The owner has since reversed that requirement: use the selected provider's managed protection and recovery (iCloud or Google Drive), with one user-selected primary provider and no custom key-management UI. Sync passes data through provider infrastructure, and provider-managed protection differs from the earlier end-to-end-encryption requirement; never claim end-to-end encryption or provider access properties without verification, and never upload silently without provider permissions. Local and offline usability, actual provider authorization, data isolation, privacy and security review, and normal permission and privacy disclosures remain required. A sync status and information destination is reachable from the extended dock menu like the referenced navigation, showing general sync state only rather than the provider name or last-success time, and surfacing actual pending or failed status and its resolution when observable without inventing unverified provider capabilities. Provider selection and authorization remain separate from this status item. The earlier requirement, including its concern about support access to plaintext and lost-key unrecoverability, remains historical context rather than current policy. The owner permits evaluating managed identity or a minimal account-linking service without selecting or provisioning one; financial content must not be sent to such a service merely for identity management. External setup, costs, permissions, and deployment require separate approval.

The owner subsequently chose to prioritize evaluating Supabase managed services
and Firebase Cloud Messaging for notifications, using appropriate free tiers to
reduce early-stage cost. These are evaluation preferences, not permission to
provision projects, change settings, upload credentials, send notifications or
use real financial data. Provider identity linking must meet the original-method
approval and no-silent-merge requirements; free-tier limits, service pauses,
backup availability, encryption, notification privacy and actual costs require
verification. See `docs/research/free-tier-service-assessment.md`.

When the user confirms account deletion, request deletion of app-managed backups from the connected provider and report any pending or failed deletion. System backups, offline devices, and external copies require separate handling; do not promise their physical erasure. Exact deletion sequencing, provider behavior, and recovery consequences need review and tests.

Do not sync retained original source images by default. Image-derived sync is limited to confirmed fields or fields the user deliberately saved as a draft, with the minimal required provenance; do not automatically sync the full raw OCR text. Such derived data may still be sensitive. Ordinary device backup remains distinct from app sync. For competing offline edits to the same **Transaction**, create one Inbox review item with two candidate **Transaction draft** versions; the user can review each candidate separately, and the single derived Work item remains. While unresolved, exclude both candidates and the prior current value from totals and forecasts, and label the output as explicitly incomplete. The owner may choose one candidate or both; choosing both and confirming creates two independent **Transaction** records. The owner expressly chose no additional warning for this conflict-resolution choice, including when both candidates are chosen; the separate manual Add Separately flow for a possible duplicate keeps its double-counting warning and link. Preserve revision history and provenance. A delete-versus-edit conflict follows the deletion priority below, not this candidate review.

When the user selects one candidate, rejected, duplicate, or failed items are retained on the Transactions page, reachable from the extended dock menu, and appear only in history; the Linear reference informs interaction only. Keep them until the user chooses to delete them. Explicit account or data deletion remains governed by its own approved rules, and no hidden copy is promised. The user must enter history to change a retained item's status. Which statuses and transitions exist, whether an item can become a completed transaction, and whether a particular transition requires fresh confirmation remain open and must not be inferred. Deleting one retained item shows a confirmation dialog only, with no additional information. This dialog rule does not replace the separate disclosure required when deleting a transaction and its history while an independent incoming duplicate-review input remains. Do not assert that retained items are completed transactions or count toward totals; while a conflict remains unresolved, its drafts and the prior value are excluded and figures are labeled incomplete. The delete-all and independent incoming pending-input distinction in ADR 0002 remains in force, so no hidden copy is implied after delete-all, and no physical deletion from backups or devices is promised.

When a transaction and its history are deleted on one device and an offline edit to that transaction arrives from another, prioritize the deletion rather than automatically restoring the transaction, and clearly report the conflict without retaining the edited content as a hidden recovery copy. The conflicting offline edit may be lost. Do not claim physical erasure from backups or devices that have not synced. The independent pending-input exception in ADR 0002 still applies; deletion propagation and conflict handling require design and verification before sync is enabled. Non-conflicting edits to different fields may be merged only when independence can be verified and history and required financial confirmations are preserved; otherwise retain the versions for review, subject to the deletion rules.

Each automatically executing Automation has one designated device and does not automatically fail over when it is unavailable. Changing the designated device and reconciling uncertain executions require further design and testing; this policy alone does not guarantee exactly-once execution or scheduled delivery.

Do not transfer automatic execution to another device until the old device's authority to run has been confirmed stopped. If this cannot be confirmed, pause the transfer and tell the user; recovery when the old device is permanently unavailable needs a separate design. For missed daily runs, perform at most one catch-up for the latest relevant period when the OS grants an opportunity, mark earlier missed periods, and do not send a backlog of notifications, within the approved scope. If a manual request arrives while the same automation or run is in progress, join the active run rather than starting an identical simultaneous run; an explicit later rerun remains available. When an earlier execution or action has an uncertain outcome, require review rather than automatically retrying.

Bill estimates enter the utility set once their sources and formulas are verified, then are used as needed in automations. General knowledge Q&A with citations, subscriptions, receipt capture beyond shared screenshots, report export, and public lookup remain on the roadmap for evaluation after the core flow. Prices and thresholds in the original research are [H], not commercial commitments.

V1 does not connect directly to banks, execute payments, hold money, use third-party cloud LLMs, read notifications through private APIs, download executable code, or recommend investment, insurance, or credit products. Apple PCC is a separately gated planned cloud path, not a third-party LLM. Verified payment handoff is distinct from executing a payment. Detailed boundaries are in [COMPLIANCE.md](COMPLIANCE.md).

## Acceptance criteria for the future app scaffold

- Reimporting the same item through multiple sources does not count spending twice; ambiguous cases receive review.
- Transferring 500.000đ from a bank to a wallet, then making a 120.000đ purchase, gives total spending of 120.000đ after the transaction meanings are confirmed.
- An expense with a clear amount and meaning but no category remains visible under Chưa phân loại (Uncategorized).
- Actual spending and the remaining estimate add up correctly to the forecast; recurring items or bills are not counted twice.
- Whether the model identifies an opportunity or receives a chat request, it creates a draft with sources; execution requires user approval.
- Work presents a unified list with meaningful statuses and access to item details.
- Inbox provides sources that can be opened and actions that lead to the correct Task, draft, or result.
- Existing data and deterministic functions remain usable when the model fails or is unavailable.
- Rerunning an automation or catching up on a missed schedule does not create duplicate transactions, Tasks, or Inbox items for the same result.
- The app remains usable when notification permission is denied or iCloud is disabled; data is not sent to unapproved cloud model paths, and PCC is not enabled before its review gates are satisfied.
