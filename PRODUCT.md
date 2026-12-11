# Tallylane product

The project owner confirmed the decisions below on 2026-12-04. This is the current behavior specification. Unverified thresholds and capabilities are recorded in [TODO.md](TODO.md), rather than implicitly treated as facts.

## Users and value

Target users lack suitable financial analysis tools: they do not use MoMo, their banks do not provide useful reports, or their money and spending are spread across multiple accounts, wallets, and cash.

Tallylane helps them record, understand, and track their combined spending. The model analyzes user-provided data, explains findings with sources, and suggests Tasks or Automations. The user decides whether to activate an automation.

## Three main surfaces

| Surface | Role |
| --- | --- |
| Work (Công việc) | Sections for Automations, Suggested tasks, and Tasks; up to 3 items per section, with a Xem thêm (See more) button opening the full list |
| Inbox | Proactive information from the agent: title, details, collapsed sources, and relevant actions |
| Chat | Ask about data, request analysis, or create or edit an automation draft; the main Chat opens from the rightmost iPhone dock button |

Layout details and reference images are in [DESIGN.md](DESIGN.md).

## Core user flow

1. The user provides data manually, by sharing screenshots, through CSV, or through Shortcuts they have configured. Manual entry can start from direct input or a user-shared image. On-device Foundation Models may prefill recognized fields when the capability is available on the device; missing or unrecognized fields remain blank for the user. No verified model or image-support claim is made here, and there is no cloud fallback.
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
- A manual entry may be explicitly saved as a **Transaction draft** even when incomplete. An automatically received incoming event that is missing required fields is saved as a draft automatically. Drafts are excluded from spending, totals, and forecasts until completed.
- Transactions whose amount or meaning still needs review appear separately when they are not saved as drafts under an owner-decided flow; totals and forecasts identify the data awaiting confirmation. This does not adopt a new policy for automatically completing transactions or for nonzero imported items not decided by the owner.
- Import source and spending account are different concepts. The same item can arrive through CSV and Shortcuts; duplicate detection must ensure it is counted once.
- Reports show the data period, available sources, and missing coverage. V1 does not commit to accurate real-time balances for each spending account.
- Total each currency separately until exchange rates and conversion rules have been confirmed.

## Forecasts

**Monthly spending forecast = Actual spending recorded + Remaining spending estimate through the end of the month.**

Illustrative example: 4 million VND already spent plus 6 million VND expected remaining spending gives a monthly forecast of 10 million VND. This illustrates the calculation; it is not a forecast about a user.

Each amount contributes once. A paid recurring item moves into actual spending and no longer contributes to the remaining estimate. When an automation supplies a bill estimate, the forecast calculator matches it against the corresponding recurring item or transaction to avoid double counting.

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

An Inbox item has a title, body, collapsed Citations, and a link to the analysis or Automation run that created it. Depending on the content, actions can include rating usefulness, creating an automation, approving a draft, editing, dismissing, or turning it into a Task.

A Task or Automation created from Inbox retains links to the original item and its sources. Marking an Inbox item as read or closing it does not mean that a Task is complete or an Automation is active.

Corrections and feedback are stored on device to support later suggestions. Persistent rules can be viewed, edited, and deleted. Editing one transaction does not automatically change all history. Thresholds for suppressing repeated suggestions and the frequency of Inbox delivery need evaluation before beta.

## Draft completion reminders

There is a single actionable Work item, **Bổ sung giao dịch** (Complete transaction), that opens Transactions filtered to drafts. It appears while any drafts exist, disappears when none exist, and reappears when later drafts exist. It is not one Task per draft. It is a derived work item distinct from a Suggested task and from an Automation until clarified; do not invent Task status or historical semantics for it.

At draft creation, create its actionable Inbox item immediately. Each draft has one Inbox reminder entry that is updated on subsequent reminders, with an action that directly opens the draft. The default reminder interval is weekly; the user can change or disable it. The first external notification is sent after a week if the draft is still incomplete, subject to system permission and runtime/notification limits. Reminders are external system notifications only, with no in-app banner. Notification copy is generic and privacy-safe, with no amount or source; tapping opens the relevant content. The app respects system notification permission. If permission is denied, Work and Inbox continue to show draft-completion information; do not claim guaranteed scheduling, notification delivery, or background execution.

When several drafts are due, at most one external notification opens the draft-filtered list, while Inbox retains and updates an actionable entry per draft. Grouping external notices beyond this rule and missed-run policy remain undecided.

## General and contextual conversations

The main Chat opens a general conversation. A separate Chat action in an item's detail opens a contextual conversation associated with that item. Keep the general conversation and each item's conversation separate; closing and reopening Chat retains the current underlying page, conversation, and unfinished input within the current session. Persistent storage and synchronization remain separate milestones.

On iPhone, both entry points open a large sheet from the bottom with an explicit close control and swipe-down dismissal. On iPad, main Chat occupies the primary content area while retaining the app sidebar; contextual Chat can appear alongside the selected page in a trailing panel when space permits. In narrow layouts it adapts without losing context or draft. Only relevant, authorized item data may be passed to a future model; the prototype does not run a model.

## Screenshots, duplicate review, and revisions

The user may share a financial screenshot into Tallylane for transaction extraction, payment-information review, or explanation. Analyze on device where model and image capabilities are available; otherwise provide manual entry. A screenshot can contain multiple proposed transactions: show each one for individual selection, editing, and confirmation. AI output never silently records a transaction or authorizes a payment.

After completing review, ask the user to choose whether to keep the original image locally or delete it; canceling removes temporary app-owned image data. If the image is deleted, preserve only minimal provenance and confirmed data, and say the original can no longer be opened. Do not claim deletion of system-managed copies without verification.

When an automatically received incoming event may duplicate an existing transaction and the evidence is ambiguous, send it to Inbox for the user to decide, as an existing ambiguous-duplicate review case. For a manual suspected duplicate, when the user presses Save show a dialog with choices to review and overwrite with history, add separately with a warning and link, or cancel/back. If the user cancels that dialog from a draft, preserve the draft and return to editing with no overwrite and no new transaction. If multiple candidates exist, the user explicitly selects one candidate and previews changes before confirming overwrite. Overwrite previews changes, updates the existing transaction, and retains revision history and source links. Adding separately warns about possible double counting and links the similar entries for review. Preserve the ADR 0002 rule that an independent incoming event awaiting duplicate review remains available for separate review when a candidate is deleted; do not automatically record or declare it unique.

Every transaction has an edit history with change time, before/after field values, and change origin. Revisions are not additional spending. When a transaction is deleted, allow deletion of its history; results that cite it indicate that the source is no longer available. Before deleting a transaction and its history, disclose that any independent pending automatic duplicate-review input remains and may contain similar content, and allow the user to open and remove that pending input separately. Do not imply physical erasure or automatic deletion of that independent pending input. If a source changes, mark prior results as based on an older source version rather than implying they have been recalculated.

## Shortcuts and financial-app handoff

The core milestone includes supported App Shortcuts for receiving data, invoking approved Tallylane Automations, and quick entry, subject to device verification. Provide a setup page with title, explanation, and applicable financial apps. Offer reviewed shortcut templates where feasible: the user previews and adds a template and configures any Personal Automation and permissions in Apple's Shortcuts app. Do not claim that Tallylane installs or can inspect all user-created shortcuts.

Provide an explicit connection test with synthetic input. A successful test records an observed invocation and its time; it does not guarantee that an independent trigger will work in the future. Notification, SMS, Wallet, and share-sheet behavior, fields, and supported applications remain device-dependent and unverified.

For a publicly documented and permitted integration, the user may initiate a payment handoff to a financial app after seeing the information to be transferred. Pass complete information only where the verified integration supports it; the user reviews and authorizes any payment in the receiving app. Never infer a provider endpoint, recipient, amount, or entitlement. MBBank, Techcombank, MoMo, Timo, ZaloPay, ShopeePay, and Viettel Money are research priorities, not a support promise.

Official financial institution APIs and any licenses or approvals are a possible later expansion, not authorization for direct V1 bank integration.

## AI operation and availability

On-device Foundation Models receives short instructions, relevant data, and tools with explicit inputs. The model suggests, classifies, and explains; Swift utilities validate data, calculate money, and execute authorized actions.

The app checks model and language availability before use. When the model is unavailable, data entry, corrections, viewing figures, and configured deterministic actions remain accessible through ordinary controls. Features that require fresh AI analysis report that results cannot yet be generated and allow a retry.

Analysis runs while the app is open, when new data arrives, or when iOS grants background runtime. Missed runs are handled at the next valid opportunity under coalescing and duplicate-prevention policies. Inbox items record the analysis time and the data used.

The system can deliver prepared reminders on schedule; a new AI run requires valid runtime. Users can configure Shortcuts to invoke approved automations. There is no commitment that the agent runs continuously or always completes analysis on time.

## V1 scope and later work

The first app milestone targets iPhone and iPad on iOS/iPadOS 27, with an independently adapted iPad layout. A Mac app is planned later. The first functional slice uses a fixture-backed recurring-spending proposal, approval, manual run, and cited Inbox result; manual entry, screenshot sharing, and Shortcuts setup are included in the core milestone. V1 also prioritizes field review, reports, forecasts, and the Automation lifecycle.

After core features, add opt-in iCloud sync. When enabled, changes should become eligible for sync promptly when the system permits; no immediate delivery is promised. The app remains usable locally and reports pending or failed sync when observable. Chat history is stored locally, can be deleted, and has a separate optional sync choice.

Bill estimates enter the utility set once their sources and formulas are verified, then are used as needed in automations. General knowledge Q&A with citations, subscriptions, receipt capture beyond shared screenshots, report export, and public lookup remain on the roadmap for evaluation after the core flow. Prices and thresholds in the original research are [H], not commercial commitments.

V1 does not connect directly to banks, execute payments, hold money, run cloud LLMs, read notifications through private APIs, download executable code, or recommend investment, insurance, or credit products. Verified payment handoff is distinct from executing a payment. Detailed boundaries are in [COMPLIANCE.md](COMPLIANCE.md).

## Acceptance criteria for the future app scaffold

- Reimporting the same item through multiple sources does not count spending twice; ambiguous cases receive review.
- Transferring 500.000đ from a bank to a wallet, then making a 120.000đ purchase, gives total spending of 120.000đ after the transaction meanings are confirmed.
- An expense with a clear amount and meaning but no category remains visible under Chưa phân loại (Uncategorized).
- Actual spending and the remaining estimate add up correctly to the forecast; recurring items or bills are not counted twice.
- Whether the model identifies an opportunity or receives a chat request, it creates a draft with sources; execution requires user approval.
- Each Work section shows up to 3 items and a way to open the full section.
- Inbox provides sources that can be opened and actions that lead to the correct Task, draft, or result.
- Existing data and deterministic functions remain usable when the model fails or is unavailable.
- Rerunning an automation or catching up on a missed schedule does not create duplicate transactions, Tasks, or Inbox items for the same result.
- The app remains usable when notification permission is denied or iCloud is disabled; data is not sent to cloud LLMs.
