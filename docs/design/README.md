# Design

UI/UX design documentation for Tallylane: approved experience decisions, visual references, navigation, screen structure, and prototype criteria.

This page consolidates the design specification formerly kept in the root `DESIGN.md`.

The project owner approved these UX decisions on 2026-12-04. Product behavior follows [PRODUCT.md](../../PRODUCT.md); vocabulary follows [GLOSSARY.md](../../GLOSSARY.md).

> **2026-12-25 update:** the owner approved Agent threads, standalone Agent actions, the compact composer, Artifact expansion, and basic connectors/skills/file. See [Agent threads, actions, and Artifacts](agent-threads-and-artifacts.md), [ADR 0023](../adr/0023-agent-threads-and-conversation-components.md), and [ADR 0024](../adr/0024-artifacts-and-basic-connectors.md). The 2026-12-25 Claude Duet reference images and manifest are in [claude/duet](claude/duet/README.md); the earlier Claude iOS references moved to [claude/mobile](claude/mobile/). Where older sections below require one continuous conversation only, the composer to expand for Ask User Question/Automation review, or Documents as the only content kind, the newer decision and design document take precedence.

> **2026-12-30 update:** Server account data, SePay connections, and Bank Hub flag states use [ADR 0026](../adr/0026-server-first-account-data-and-bank-hub.md). Transactions shows server-sourced transaction groups by source with Server cache/error states and a "Có thể trùng" badge opening a possible-duplicate review sheet; Settings links to SePay connections where the one-time webhook URL and API key can be copied; Sync, opened from Settings, shows Server account data refresh/invalidate and Server cache record counts. Network is required and cached views are marked stale; owner UI review and device verification remain pending.

> **2026-12-31 update:** [ADR 0027](../adr/0027-overview-first-navigation.md) makes Overview the first surface, gives the iPhone dock four labelled destinations plus Add, removes More, and limits Inbox to pending decisions. The real app shell now follows it, and the Navigation, Work, and Inbox sections below describe the result. The owner approved shared sizes and gaps, 60-point rows, and one-line Inbox summaries; see [Layout tokens](#layout-tokens). Owner review of the new shell on a device is pending.

## Visual references

| Image supplied by the project owner | What to learn from it |
| --- | --- |
| [Linear — list](references/linear-work-list.png) | Compact lists, status symbols, prominent titles, and a bottom dock |
| [Linear — Inbox](references/linear-inbox.png) | Read/unread states, titles, and secondary information that is easy to scan |
| [Linear — chat](references/linear-chat.png) | A separate Chat view, close/history controls at the top, and a composer at the bottom |
| [Linear — navigation menu](references/linear-navigation-menu.png) | Compact menu, secondary destinations, Settings, and Search |
| [Linear — navigation customization](references/linear-customize-navigation.png) | Reordering destinations and managing visibility |
| [Linear — settings](references/linear-settings.png) | A concise Settings page and dock presentation |

The references inform layout, density, hierarchy, and control placement. Tallylane uses its own components, content, symbols, and semantic colors in both appearances. Contrast takes priority when choosing colors. The owner confirmed the structural direction on 2026-12-10. [ADR 0008](../adr/0008-linear-chrome-claude-chat.md)

See the [iOS QA index](../qa/README.md) for current Simulator review steps.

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

On iPhone, the dock shows four labelled destinations in this order: Overview, Transactions, Inbox, and Work. A separate Add button sits on the same row, so it never covers content. The app opens on Overview. There is no More menu. Search and Agent are in the top bar of every destination (a Work or Inbox detail shows only the chat button about that item, because two identical buttons were easy to confuse), the profile button at the top of Overview opens Settings, Sync opens from Settings, and Documents is the first row of Work. Tapping the current destination again returns to its first page. Add lists recording a transaction first, then a transaction from a photo, New task, Create document, and New automation; builds without manual entry leave out the first two. Agent overlays the selected page and returns to it on dismissal. The iPad sidebar lists Overview, Transactions, Inbox, Work, Documents, and Agent beside the primary pane, with creation grouped in the sidebar. The **App account** is stable across destinations.

Overview leads with what was spent this month, then what still has to be paid and the expected total. It counts only confirmed expenses, says how many transactions are still unconfirmed, and links that line to the review list. Pending decisions, upcoming expenses, and recent transactions follow. Without data it offers recording a transaction first and connecting SePay second. Built-in samples appear only when no server is configured, under a sample label. [ADR 0028](../adr/0028-owner-review-of-synced-transactions.md)

The dock uses native Liquid Glass and opaque control surfaces on iOS 18. Content scrolls under the dock, and the last row of every page can be scrolled clear of it. The dock labels keep their size at large text sizes, as a system tab bar does; touching and holding an item shows it enlarged. The Add panel opens from the Add button and replaces the dock while it is open. Main and contextual Agent, citations, and draft editors use their corresponding sources on compact screens. Reduce Motion uses standard presentations, and Reduce Transparency uses opaque control surfaces. [Linear's design notes](https://linear.app/now/linear-liquid-glass)

Settings groups account, preferences, and privacy. The account detail lists display name, email, and verified sign-in methods when available. Cached registration fields are device-local and protected. While offline, the account row blurs, displays an offline status, and cannot be opened. Sync shows general Server account data state, last refresh, Server cache record counts, refresh, and cache invalidation; destination selection and authorization remain separate. Notification settings expose iOS authorization, quiet hours, and categories for draft reminders, urgent Inbox items, and Automation failures. The prototype stores the preferences and can suppress its in-app urgent notice. Delivery of scheduled or remote notifications needs producers and runtime verification.

The Transactions page shows dates beneath titles and aligns amounts for scanning. At accessibility text sizes, the amounts stack below the titles and dates. Rejected, duplicate, or failed conflict items are kept in history until the user deletes them; the user enters history to change their status. Deleting one retained item shows only a confirmation dialog with no additional information, and the separate transaction-with-history deletion disclosure still applies. Statuses, transitions, whether an item can become a completed transaction, and whether a transition needs fresh confirmation remain open; do not assume retained items are completed transactions or count them toward totals; treatment after a status change remains open.

Use an adaptive sidebar on iPad. Keep Search directly above Settings in a group pinned to the bottom. Wide Work and Inbox views show their list and selected detail together. Overview, Search, Transactions, Documents, and Settings use the primary pane beside the sidebar. Item Chat uses a side panel where there is enough space. Preserve page position, conversation identity, and unfinished input across layouts. The owner's App Store images are provisional iPad visual references. A completed Agent answer offers copy, lightweight helpful and unhelpful feedback, and Tallylane’s generated-content label.

Search matches Work, Inbox, and sample transaction titles, as well as Project titles and Document titles and bodies. The Debug editor also searches saved transaction and draft notes, categories, accounts, and import sources, plus recorded entry titles and draft amounts. On iPhone, Search opens from the top bar as its own screen with a focused query field at the top, and the dock makes room for the keyboard. Clearing the query restores the ready state, and the back control returns to the prior destination. On iPad, the query sits above results in the main pane. Read-only results open their details in the current stack with the native back gesture. Transaction drafts open the editor. Returning from a detail or Chat restores the query. [Search reference](linear/searching-linear-03.webp)

Inbox offers read and unread state from a row swipe, context menu, or the detail menu. Opening a row marks it read. Dismissed items remain available in a collapsed section with Restore. The item body and citations are read-only.

Show routine action feedback at the control or content it affects. Completing a Task updates its status and offers Reopen. Approving, pausing, or resuming an Automation updates its status. Sample run feedback below the controls names Recent results, the list of runs in the Automation detail. Inbox ratings highlight the selected button and expose the selected state to VoiceOver. Announce meaningful changes to assistive technologies and respect Reduce Motion. Selection changes, completed actions, and confirmed deletions also play a light system haptic; navigation taps stay silent.

Use shared row spacing and alignment across Work, Inbox, Transactions, Search, and Settings. Each row starts with the same bordered icon well. Product icons use Phosphor, with the fill weight for the selected dock destination. System controls such as close, back, and the keyboard keep SF Symbols. Navigable rows hide the faint system chevron and draw a higher-contrast caret. The unread dot sits in the page margin so read and unread titles stay aligned. At standard text sizes, the Inbox publication age sits at the trailing edge of the summary line, so the title keeps the full row width. Amounts align on the trailing edge at standard text sizes. Existing sections use quiet headers. Standard-size titles use one line and tail truncation, except Inbox and Transactions titles may use two lines so the distinguishing month, amount, or finding stays visible. Inbox summaries collapse paragraph breaks and use one line; the title carries the decision and the detail carries the rest. Details show the full title. At accessibility text sizes, rows expand to wrap text and stack trailing information. [Inbox reference](linear/inbox-02.webp) · [Sectioned issues reference](linear/issues-03.webp)

On 2026-12-05, the owner approved the shared compact Work and Inbox row direction shown in the prototype. The later unified Work list replaces the three-section layout; retain meaningful status and schedule information. This approval does not close outstanding accessibility, device, or Chat-input verification.

Chat is the main surface for natural-language interaction. Work and Inbox let users inspect, edit, and act without having to chat for every operation.

The Agent composer has a single attachment control and uses the keyboard’s Send action. Work and Inbox context remains removable and requires confirmation before replacement. A selected image appears in a removable thumbnail. Local OCR can suggest one nonzero VND amount from a recognizable transaction detail or one unambiguous signed amount. An explicit sign or direction label can suggest direction. Meaning and category remain open for review. The Debug ledger accepts an explicitly saved Transaction draft, with a choice to keep a preview only for the conversation session. The app does not copy selected originals to persistent storage or upload them. The source image in Photos is unaffected.

In Debug builds, **Ghi giao dịch từ ảnh** starts with the system photo picker and opens the same manual-entry review as typed transactions. The preview is removable and lives in the entry sheet. The reviewed transaction can be saved through the existing confirmation and duplicate checks and appears in Transactions for the current session. Ambiguous images can be completed manually or saved as incomplete drafts.

### Layout tokens

`Shared/Metrics.swift` holds the sizes and gaps every screen uses. Add a value there only when no existing one fits.

| Token | Points | Use |
| --- | --- | --- |
| `margin` | 16 | Page edges and card padding |
| `groupedInset` | 20 | Row content inside a grouped card, as system rows are inset |
| `gapTight` | 4 | Title to subtitle |
| `gap` | 8 | Related controls |
| `gapRow` | 12 | Icon to text, and text to amount |
| `gapSection` | 20 | Blocks in a detail page |
| `rowMin` + 2 × `rowPadding` | 44 + 2 × 8 = 60 | Height of a one or two line row |
| `tile` / `tileGlyph` | 32 / 18 | Icon well and its symbol; the well grows with text up to 44 |
| `inlineGlyph` / `dockGlyph` | 16 / 22 | Symbol beside text, and symbol in the dock and top bar |
| `radiusTile` / `radiusCard` / `radiusPanel` | 8 / 16 / 24 | Icon well, card, and floating panel; round controls use a circle or capsule |

Lists use one of two styles. `feedListStyle()` is for long lists people scan: Transactions, Inbox, Work, and Search. `groupedListStyle()` is for figures, settings, forms, and details. Scrolling detail pages use `detailPagePadding()`.

The four destinations show a large title beside their actions; a page opened from another page uses the small centered title. Filled buttons use `primaryActionStyle()`, which keeps their text readable on the pale dark-theme accent.

Titles use `.body` in grouped lists and semibold `.subheadline` in feeds. Subtitles use `.footnote` with the secondary text color, which keeps its contrast on every surface. Money in uses a plus sign and money out a minus sign everywhere. Warnings use the `Warning` color, which meets text contrast in both appearances; orange system text does not.

## Work (Công việc)

Use one compact list rather than separate Automation, Suggested task, and Task sections.

- Open item details and return to the previous list position.
- An Automation shows its name and status, with relevant schedule or run information.
- On iPhone, Documents is the first row. The iPad sidebar lists it instead.
- Suggestions arrive in Inbox and can be accepted or dismissed without requiring a separate Suggested task section.
- A Task shows its completion state; accepting a Task does not implicitly activate an Automation.
- A single actionable Work item, **Bổ sung giao dịch** (Complete transaction), opens Transactions filtered to drafts. It appears while any drafts exist, disappears when none exist, and reappears when later drafts exist. It is not one Task per draft and is a derived item distinct from a Suggested task and from an Automation until clarified; do not invent Task status or historical semantics for it.

Automation details show instructions, data sources, the schedule or condition, approved actions, and run results. When the scope is edited, show the changes before confirmation.

Run results appear under **Kết quả gần đây** (Recent results) in the Automation they belong to, not in Inbox.

## Forms and Documents

Use a blue accent derived from the app icon's blue background, with appearance-specific values for light, dark, and increased contrast. The icon retains its mint lanes. Use the native stack transition and back control for full-page details that have a parent page. Keep modal tools and editors in sheets and retain split selection on wide iPad.

Use the shared composer toolbar with an accessible Cancel control on the leading side, an inline title, and the action for the current step on the trailing side. A clean sheet can be dismissed by dragging it down. Dirty forms ask before discarding after either a drag or Cancel. Focused fields can surface relevant tools above the keyboard. The editor toolbar and Work filters use Tallylane's task and transaction vocabulary.

Documents shows personal Documents and Projects, with search. Its Create Document action and the equivalent Task action open a centered popup that keeps the search field and scrollable results above the keyboard. The popup groups My Documents and personal Projects, and the same layout supports linking existing Documents. Users choose a symbol and color in the Project editor. The document editor provides title, body, formatting, preview, links, and system photo and file selection. Keep Task link, unlink, and create-and-link actions together. Use system file previews where available. [Product behavior](../../PRODUCT.md#personal-work-and-documents)

## Inbox

Inbox lists only items waiting for a decision: drafts to approve, findings and suggestions to accept or dismiss, saved transaction drafts, and synced transactions to confirm. A decided item leaves the list. Accepted tasks are in Work, and run results are in their Automation. Each item has:

1. A title describing a finding or a decision to make.
2. A detailed body, analysis time, and relevant data scope.
3. Citations collapsed by default, expandable to inspect transactions, calculation results, or original documents.
4. Action buttons relevant to the item.

| Content type | Possible actions (Vietnamese UI copy with English explanations) |
| --- | --- |
| Spending finding | Hữu ích / Không hữu ích (Helpful / Not helpful); Xem dữ liệu (View data); Tạo automation (Create automation); Chuyển thành Task (Turn into Task) |
| Automation draft | Duyệt (Approve); Sửa (Edit); Bỏ qua (Dismiss); Xem nguồn (View sources) |
| Automation run result (opened from the Automation) | Xem kết quả (View result); Xem dữ liệu (View data); Tạo Task (Create Task); Đánh giá (Rate) |
| Data requiring confirmation | View and edit the relevant field |
| Suspected duplicate (automatic, ambiguous) | Review in Inbox and decide; do not auto-record or auto-declare unique |
| Suspected duplicate (manual save) | On Save: review and overwrite with history, add separately with warning and link, or cancel/back. If cancelled from a draft, preserve the draft and return to editing with no overwrite and no new transaction. If multiple candidates exist, user explicitly selects one and previews changes before confirming overwrite |

Show only relevant actions. Opening a source must lead to the specific data supporting the observation; a generic URL cannot replace transaction evidence.

The detail header shows the kind of Inbox item as text. The list conveys read state visually and through its accessibility value. Contextual actions sit beside the title and move below it at accessibility text sizes. Automation detail groups the status and schedule above the description. Transaction detail emphasizes the amount and groups the date and Spending account beneath it. Markdown headings, paragraphs, emphasis and lists follow the same typography across details and sample Chat answers. [Issue detail reference](linear/issue-detail-03.webp)

Read, rated, and completed have different meanings. Accepting a Task or approving an Automation preserves the link to the original Inbox item. Delivery frequency and coalescing need evaluation to avoid repeated items.

Task progress and Inbox read state remain separate: Work rows show progress, Inbox rows show read state, and both are accessible. A compact publication-age label is based only on the Inbox publication timestamp, not a Task or transaction date: show just now or today for the current local calendar day and otherwise the number of elapsed local calendar days, including across months and years. Missing or future publication times do not receive an elapsed label. Prototype Inbox timestamps are synthetic. Tasks created or accepted from Inbox and their links to the original item persist locally.

On wide iPad layouts, separate the sidebar and main list/detail areas with restrained adaptive surface tones in light and dark appearances while preserving legibility, selected states, and reduced-transparency support.

## Chat

- The Agent composer stays a single row while the draft fits on one line. It grows only when the text wraps or the user inserts a line break, and the attachment and keyboard controls then move to a row under the text. A visible close control dismisses the sheet and keeps the unsent draft.
- Use one continuous main conversation, not separate general and per-item threads. Each Automation has a separate conversation across its draft and runs; do not offer new-conversation or old-thread navigation. Preserve unfinished input, marked-text composition, and the underlying page. When Chat is opened from an item, propose a visible, removable attachment; never silently replace an existing attachment or send an unsent draft. Chat entry and adaptive presentation need prototype review.
- Use the supplied dark Linear screenshots for the app shell and the supplied Claude and Dot screenshots for Chat. Dot informs the continuous timeline, separate agent and user bubbles, timestamp separators, and progress messages; Claude informs composition, formatted content, response actions, and the Ask User Question card. Keep a single visible timeline; section identifiers are internal. The new Linear and Claude image sets are light, so they do not establish their exact dark-mode colors or missing interactions. Use the older dark Linear references for iPhone structure. Specify dark and light together from the visible palette roles; light uses that same structure and does not create a second layout. Do not copy logos or other proprietary assets, and do not break the existing localization structure.
- Typing `@` opens a selector above the composer. Show the current item first when one exists, followed by available content groups. Selecting a group shows recent authorized items and supports searching that group. Show the selected item's readable name and allow removal; internal identifiers are not the user-facing label. Do not claim that unsupported groups or external connectors work.
- The composer expands as one Liquid Glass surface for Ask User Question, Add context, and Automation review. The question tool swaps in a custom-answer input with its own placeholder. It shows the question position, choices with notes, navigation, and close. Submitting adds a question-and-answer summary to the conversation. A return greeting can offer to continue unfinished work in a new section. An Automation clarification stays attached to its reply input. The exit icon keeps unsent text. Keep draft details in the conversation. Ask User Question for Automation review shows Approve, Edit fields, and the revision composer in that order. Edit fields expands the prompt and control below the selected property. Saving opens the same three choices on the same draft. The revision composer sends a text change request to Agent for the current draft. Conversation components and artifacts appear as independent messages with a maximum width and content-driven height.

### Reference mapping for the current prototype

| Tallylane surface or flow | Primary reference | Evidence and scope |
| --- | --- | --- |
| Work list, Inbox, dock and navigation | `docs/design/references/linear-work-list.png`, `linear-inbox.png`, `linear-navigation-menu.png`; `docs/design/linear/issues-03.webp`, `inbox-02.webp` | Existing lists and navigation need visual refinement. The light and dark captures show different versions; use the dark images for appearance, not as proof of unseen interactions. |
| Work and Inbox detail | `docs/design/linear/issue-detail-02.webp` through `issue-detail-06.webp`, `issue-detail-inbox-02.webp` | Adapt layout and property grouping, while retaining actual Tallylane status, source and approval semantics. |
| Manual entry and review | `docs/design/linear/creating-an-issue-02.webp` through `creating-an-issue-08.webp` | Nearest form example only; it does not establish financial entry or confirmation behavior. |
| Main Chat and progress messages | The seven owner-provided Dot screenshots; `docs/design/claude/mobile/asking-claude-02.webp` through `asking-claude-06.webp` | Dot informs continuous message bubbles and progress; Claude informs formatted responses and composer. Do not include reference assets or brand marks. |
| Ask User Question | `docs/design/claude/mobile/regenerating-a-message-03.webp` through `regenerating-a-message-07.webp` | Screens show card layout and submitted summary; cancellation, multi-select, validation and backend details are owner decisions, not observed reference behavior. |
| Context selection, components and artifacts | The owner-provided Dot screenshots 4 and 7; `docs/design/claude/mobile/adding-a-photo-04.webp` | Context groups must correspond to supported Tallylane data. External connectors and photo/tool settings are not established product capabilities. |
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
