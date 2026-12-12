# Design

UI/UX design documentation for Tallylane: approved experience decisions, visual references, navigation, screen structure, and prototype criteria.

This page consolidates the design specification formerly kept in the root `DESIGN.md`.

The project owner approved these UX decisions on 2026-12-04. Product behavior follows [PRODUCT.md](../../PRODUCT.md); vocabulary follows [GLOSSARY.md](../../GLOSSARY.md).

## Visual references

| Image supplied by the project owner | What to learn from it |
| --- | --- |
| [Linear — list](references/linear-work-list.png) | Compact lists, status symbols, prominent titles, and a bottom dock |
| [Linear — Inbox](references/linear-inbox.png) | Read/unread states, titles, and secondary information that is easy to scan |
| [Linear — chat](references/linear-chat.png) | A separate Chat view, close/history controls at the top, and a composer at the bottom |
| [Linear — navigation menu](references/linear-navigation-menu.png) | Compact menu, secondary destinations, Settings, and Search |
| [Linear — navigation customization](references/linear-customize-navigation.png) | Reordering destinations and managing visibility |
| [Linear — settings](references/linear-settings.png) | A concise Settings page and dock presentation |

These images are references for layout and interaction feel. Issue content, accounts, brand icons, and measurements in the images are not Tallylane product content. Match Linear's structure exactly: layout, density, hierarchy, and control placement. Build independent components. Retune the existing semantic color tokens toward the clear frames for both appearances; do not claim those values are Linear's official tokens, and do not copy proprietary logos, icons, code, or other assets. If a sampled color fails contrast, the accessible value wins. The owner confirmed this structural match on 2026-12-10; the reason is recorded in [ADR 0008](../adr/0008-linear-chrome-claude-chat.md).

## Navigation

The owner subsequently selected a unified Work list, Inbox for notifications and review, a continuous main Chat conversation, and one conversation per Automation rather than topic threads. Individual transaction review, Automation approval, and evidence access remain required. The session-only prototype presents a unified Work list, routes its sample suggestions through Inbox, and has a main Chat with removable item context. It also has a separate, in-memory sample conversation per Automation, with its own removable item context. Automation Chat has sample questions and deletion in the prototype; full section behavior, persistence and real-run history described below remain incomplete. Its navigation still reflects the older design. Chat and its composition safeguards require Simulator and real-input verification; this prototype does not implement persistent account data or a production workflow.

The prototype's 30-minute boundary shows a bounded extract of earlier user
requests, with an omission notice where needed. It is not an AI-generated
summary and does not classify whether topics are related. The queue, greeting,
resumption, persistence and deletion behavior below remain incomplete. A
debug-only urgent sample can show a notice linked to an existing Inbox item;
viewing that item leaves the queued trigger unresolved. This does not create
real background triggers or demonstrate a running agent.

When the Debug Simulator demo menu is enabled, Chat can display a separate
component from a fixed synthetic Code Mode example. The label says that the
data is a sample, and the example does not claim to call a model. The Mac
Foundation Models experiment is separate from this UI.

The owner supplied Linear screenshots as interaction references for a menu containing configurable destination ordering, secondary pages, Settings, and Search at the bottom. The account-switcher screenshot is not a feature: the **App account** does not change, so the finance context stays stable. Initially the dock contains Work, Inbox, Chat, and Search in that order, with Search opening directly in the fourth position; a separate clear menu entry opens secondary destinations and Settings. The destinations can be reordered; that reordering was not decided again on 2026-12-10. The owner did confirm the placement: the iPhone dock is Work, Inbox, Chat, and Search, and a wide iPad sidebar adds Transactions, sync status, and Settings after those four. A detailed Settings page contains account management and deletion, including a choice to delete Chat history or both history and memory. Do not copy Linear's brand, account content, icons, or proprietary assets.

A sync status and information destination is reachable from the extended dock menu, like the referenced navigation. It shows general sync state only, not the provider name or last-success time, and surfaces actual pending or failed sync status and its resolution when observable, without inventing unverified provider capabilities. Provider selection and authorization remain separate from this status item.

A Transactions page is reachable from the extended dock menu, with the Linear reference used for interaction only. Rejected, duplicate, or failed conflict items are kept in history until the user deletes them; the user enters history to change their status. Deleting one retained item shows only a confirmation dialog with no additional information, and the separate transaction-with-history deletion disclosure still applies. Statuses, transitions, whether an item can become a completed transaction, and whether a transition needs fresh confirmation remain open; do not assume retained items are completed transactions or count them toward totals; treatment after a status change remains open.

Design iPhone and iPad for their available space, with accessible names for icon-only controls. On a wide iPad, those destinations become a sidebar plus list and detail, not a stretched iPhone dock. Chat uses Claude's chrome in the detail column, not an agent card. Adapt layouts without losing page position, conversation identity, or unfinished input. A completed Chat answer offers copy and Tallylane's generated-content label only. Share, play, feedback, regenerate, a model chip, and a voice button are not shown. Do not infer additional destinations solely from the icons in the Linear references. Search matches visible titles of existing Work, Inbox, and transaction items, with no project groups or type filters. An Inbox row context menu offers only mark read or mark unread. Opening a row still marks it read.

Use a shared page layout for Work and Hộp thư, with consistent title placement, safe-area spacing, and compact, readable rows. Remove unexplained top whitespace. The owner's Linear screenshots are interaction and layout references, not permission to reuse names, logos, avatars, account content, icons, or source code.

On 2026-12-05, the owner approved the shared compact Work and Inbox row direction shown in the prototype. The later unified Work list replaces the three-section layout; retain meaningful status and schedule information. This approval does not close outstanding accessibility, device, or Chat-input verification.

Chat is the main surface for natural-language interaction. Work and Inbox let users inspect, edit, and act without having to chat for every operation.

## Work (Công việc)

Use one compact list rather than separate Automation, Suggested task, and Task sections.

- Open item details and return to the previous list position.
- An Automation shows its name and status, with relevant schedule or run information.
- Suggestions arrive in Inbox and can be accepted or dismissed without requiring a separate Suggested task section.
- A Task shows its completion state; accepting a Task does not implicitly activate an Automation.
- A single actionable Work item, **Bổ sung giao dịch** (Complete transaction), opens Transactions filtered to drafts. It appears while any drafts exist, disappears when none exist, and reappears when later drafts exist. It is not one Task per draft and is a derived item distinct from a Suggested task and from an Automation until clarified; do not invent Task status or historical semantics for it.

Automation details show instructions, data sources, the schedule or condition, approved actions, and run results. When the scope is edited, show the changes before confirmation.

## Inbox

Inbox receives proactive information from the agent; each item has:

1. A title describing a finding or a decision to make.
2. A detailed body, analysis time, and relevant data scope.
3. Citations collapsed by default, expandable to inspect transactions, calculation results, or original documents.
4. Action buttons relevant to the item.

| Content type | Possible actions (Vietnamese UI copy with English explanations) |
| --- | --- |
| Spending finding | Hữu ích / Không hữu ích (Helpful / Not helpful); Xem dữ liệu (View data); Tạo automation (Create automation); Chuyển thành Task (Turn into Task) |
| Automation draft | Duyệt (Approve); Sửa (Edit); Bỏ qua (Dismiss); Xem nguồn (View sources) |
| Automation run result | Xem kết quả (View result); Xem dữ liệu (View data); Tạo Task (Create Task); Đánh giá (Rate) |
| Data requiring confirmation | View and edit the relevant field |
| Suspected duplicate (automatic, ambiguous) | Review in Inbox and decide; do not auto-record or auto-declare unique |
| Suspected duplicate (manual save) | On Save: review and overwrite with history, add separately with warning and link, or cancel/back. If cancelled from a draft, preserve the draft and return to editing with no overwrite and no new transaction. If multiple candidates exist, user explicitly selects one and previews changes before confirming overwrite |

Show only relevant actions. Opening a source must lead to the specific data supporting the observation; a generic URL cannot replace transaction evidence.

Read, rated, and completed have different meanings. Accepting a Task or approving an Automation preserves the link to the original Inbox item. Delivery frequency and coalescing need evaluation to avoid repeated items.

In compact Inbox rows, show a small, symbol-distinguished badge on the leading visual only when the item is linked to an actual Task; Task progress and Inbox read state remain separate and are both accessible. A compact publication-age label is based only on the Inbox publication timestamp, not a Task or transaction date: show just now or today for the current local calendar day and otherwise the number of elapsed local calendar days, including across months and years. Missing or future publication times do not receive an elapsed label. Prototype timestamps and linked Tasks are synthetic and session-only.

On wide iPad layouts, separate the sidebar and main list/detail areas with restrained adaptive surface tones in light and dark appearances while preserving legibility, selected states, and reduced-transparency support.

## Chat

- Use one continuous main conversation, not separate general and per-item threads. Each Automation has a separate conversation across its draft and runs; do not offer new-conversation or old-thread navigation. Preserve unfinished input, marked-text composition, and the underlying page. When Chat is opened from an item, propose a visible, removable attachment; never silently replace an existing attachment or send an unsent draft. Chat entry and adaptive presentation need prototype review.
- Use the supplied dark Linear screenshots for the app shell and the supplied Claude and Dot screenshots for Chat. Dot informs the continuous timeline, separate agent and user bubbles, timestamp separators, and progress messages; Claude informs composition, formatted content, response actions, and the Ask User Question card. Keep a single visible timeline; section identifiers are internal. The new Linear and Claude image sets are light, so they do not establish their exact dark-mode colors or missing interactions. Use the older dark Linear references for iPhone structure. Specify dark and light together from the visible palette roles; light uses that same structure and does not create a second layout. Do not copy logos or other proprietary assets, and do not break the existing localization structure.
- Typing `@` opens a selector above the composer. Show the current item first when one exists, followed by available content groups. Selecting a group shows recent authorized items and supports searching that group. Show the selected item's readable name and allow removal; internal identifiers are not the user-facing label. Do not claim that unsupported groups or external connectors work.
- An Ask User Question card shows its question position, single- or multiple-choice options with notes, a custom-answer row, navigation, and close. Submitting shows a question-and-answer summary. Closing does not submit; the old card is not reopened. A return greeting can offer to continue unfinished work in a new section. Conversation components and artifacts appear as independent messages with a maximum width and content-driven height.

### Reference mapping for the current prototype

| Tallylane surface or flow | Primary reference | Evidence and scope |
| --- | --- | --- |
| Work list, Inbox, dock and navigation | `docs/design/references/linear-work-list.png`, `linear-inbox.png`, `linear-navigation-menu.png`; `docs/design/linear/issues-03.webp`, `inbox-02.webp` | Existing lists and navigation need visual refinement. The light and dark captures show different versions; use the dark images for appearance, not as proof of unseen interactions. |
| Work and Inbox detail | `docs/design/linear/issue-detail-02.webp` through `issue-detail-06.webp`, `issue-detail-inbox-02.webp` | Adapt layout and property grouping, while retaining actual Tallylane status, source and approval semantics. |
| Manual entry and review | `docs/design/linear/creating-an-issue-02.webp` through `creating-an-issue-08.webp` | Nearest form example only; it does not establish financial entry or confirmation behavior. |
| Main Chat and progress messages | The seven owner-provided Dot screenshots; `docs/design/claude/asking-claude-02.webp` through `asking-claude-06.webp` | Dot informs continuous message bubbles and progress; Claude informs formatted responses and composer. Do not include reference assets or brand marks. |
| Ask User Question | `docs/design/claude/regenerating-a-message-03.webp` through `regenerating-a-message-07.webp` | Screens show card layout and submitted summary; cancellation, multi-select, validation and backend details are owner decisions, not observed reference behavior. |
| Context selection, components and artifacts | The owner-provided Dot screenshots 4 and 7; `docs/design/claude/adding-a-photo-04.webp` | Context groups must correspond to supported Tallylane data. External connectors and photo/tool settings are not established product capabilities. |
| Automation conversation | Nearest Chat references above | No direct Automation-chat reference is available. The owner-defined separate conversation and its no-queue boundary take precedence. |
- The session-only prototype displays item references, not immutable source snapshots. It does not send them to a model or establish production citation, account-isolation, or deletion behavior. If a referenced item is unavailable before send, the prototype blocks sending until the attachment is removed or changed.
- Users can ask about data, request analysis, or create or edit an Automation draft.
- Data answers have Citations that can be opened; calculation results retain their sources and time.
- A draft appears as a review card with instructions, a condition/schedule, data, and actions before approval.
- Ask for the specific missing information while retaining fields that are already clear.
- Suggestion buttons or chips are presentation options for the prototype; attachments and @ syntax are not committed features merely because they appear in the Linear image.

## Copy and states

On 2026-12-05, the owner approved the shown synthetic manual-entry form and preview direction. This approval does not extend to other screens, every layout or accessibility state, production functionality, or protected-storage verification; issue #5 remains open.

Vietnamese with accurate diacritics is the primary UI language; prepare English localization. Format amounts for the locale and show currency codes where confusion is possible. Do not combine different currencies into an unsupported total.

Favor direct choices and progressive disclosure over redundant confirmation controls. An explicit user selection can confirm that field; a default, parsed suggestion, or unrelated selection cannot silently confirm it. Accepting a manual-entry preview confirms the specific suggested values it presents. Suggestions are not confirmed merely by being displayed.

A completed manual transaction (including an image-assisted one) requires a valid nonzero amount, a direction, and a financial meaning; category and note remain optional. Unknown or unresolved values remain unconfirmed and prevent completion. For an image-assisted draft, a sign may suggest direction only and never meaning; a zero or unrecognized amount leaves the amount field blank. A typed zero is not cleared during editing but cannot complete a transaction.

A manual entry may be explicitly saved as a **Transaction draft** even when incomplete. Drafts are excluded from spending, totals, and forecasts until completed. Expose review state to assistive technologies and distinguish genuinely unresolved values without adding redundant status labels to concrete values in the manual form or preview. Use concise text where meaning would otherwise be ambiguous, and do not rely on color alone. Reduce steps without hiding financial uncertainty or removing required approvals.

In manual entry and review, present date and time as one labeled item with the value inline when space allows; adapt at larger text sizes without clipping. Avoid decorative wrappers that do not clarify grouping or affordance.

Mark required fields with a red asterisk and an accessible required-state label. Do not mark optional fields as required; Ghi chú (Note) remains optional and need not display an optional label.

| Case | What to show |
| --- | --- |
| Unclear category, clear amount and meaning | Chưa phân loại (Uncategorized); still included in total spending |
| Uncertain amount or meaning | Cần xem lại (Needs review); open the specific field to correct. The record may be saved as a **Transaction draft** when the owner chooses that draft path; drafts are excluded from spending, totals, and forecasts until completed |
| Insufficient forecast data | Missing data and known amounts |
| AI unavailable or failed | A brief status, with retry or direct editing controls |
| Delayed analysis | Actual execution time and the time of the data analyzed |
| Notification permission denied | Content remains readable in Inbox and the due list |

AI-generated content is clearly labeled; labeling rules and content boundaries are in [COMPLIANCE.md](../../COMPLIANCE.md). Results must state when taxes or tariffs have not been verified.

## Draft reminders

At draft creation, create its actionable Inbox item immediately. Each draft has one Inbox reminder entry that is updated on subsequent reminders, with an action that directly opens the draft. The default reminder interval is weekly; the user can change or disable it. The first external notification is sent after a week if the draft is still incomplete, subject to system permission and runtime/notification limits. External reminders use system notifications only, with no in-app banner. Copy is generic and privacy-safe, with no amount or source; tapping opens the relevant content. Respect system notification permission. If permission is denied, Work and Inbox continue to show draft-completion information; do not claim guaranteed scheduling, notification delivery, or background execution.

When several drafts are due, at most one external notification opens the draft-filtered list, while Inbox retains and updates an actionable entry per draft. Grouping external notices beyond this rule and draft-reminder missed-run policy remain undecided.

## Draft reminders

At draft creation, create its actionable Inbox item immediately. Each draft has one Inbox reminder entry that is updated on subsequent reminders, with an action that directly opens the draft. The default reminder interval is weekly; the user can change or disable it. The first external notification is sent after a week if the draft is still incomplete, subject to system permission and runtime/notification limits. External reminders use system notifications only, with no in-app banner. Copy is generic and privacy-safe, with no amount or source; tapping opens the relevant content. Respect system notification permission. If permission is denied, Work and Inbox continue to show draft-completion information; do not claim guaranteed scheduling, notification delivery, or background execution.

When several drafts are due, at most one external notification opens the draft-filtered list, while Inbox retains and updates an actionable entry per draft. Grouping external notices beyond this rule and missed-run policy remain undecided.

## Prototype criteria

Use readable contrast and text, support large text sizes, and provide accessibility labels for icons. Color, icons, and motion support state; information remains understandable without relying on color or with reduced motion. The dark owner screenshots are the iPhone structure reference. Both appearances use the existing semantic tokens, retuned toward Linear's visible palette roles, not an inversion of one theme and not unverified official token values. Use Liquid Glass selectively where suitable, with legibility and reduced transparency respected.

Prototype interactions use synthetic fixtures styled as a realistic app, without a persistent prototype banner. Explain the prototype's simulated AI, storage, scheduling, and approval behavior at the review handoff so it cannot be mistaken for production functionality. Show the iPhone and iPad flows and screenshots to the owner for UI/UX approval before treating the design as final. Include portrait, landscape, resizable iPad windows, keyboard/pointer, Dynamic Type, VoiceOver, and contrast in QA as applicable.
