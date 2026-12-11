# Tallylane experience design

The project owner approved these UX decisions on 2026-12-04. Product behavior follows [PRODUCT.md](PRODUCT.md); vocabulary follows [GLOSSARY.md](GLOSSARY.md).

## Visual references

| Image supplied by the project owner | What to learn from it |
| --- | --- |
| [Linear — list](docs/design/references/linear-work-list.png) | Compact lists, status symbols, prominent titles, and a bottom dock |
| [Linear — Inbox](docs/design/references/linear-inbox.png) | Read/unread states, titles, and secondary information that is easy to scan |
| [Linear — chat](docs/design/references/linear-chat.png) | A separate Chat view, close/history controls at the top, and a composer at the bottom |

These images are references for layout and interaction feel. Issue content, accounts, brand icons, and measurements in the images are not Tallylane product content. Build independent components and semantic color tokens inspired by Linear's palette; do not copy proprietary logos, icons, code, or other assets. Exact mobile token values remain unverified.

## Navigation

On iPhone, the initial dock contains icon-only Work (Công việc), Inbox (Hộp thư), and a separate Chat button at the far right. Supply accessible names for every icon. Do not infer additional destinations solely from the icons in the Linear images.

On iPad, design for available space rather than enlarging the phone UI: use a sidebar in wide layouts and a Work/Hộp thư content area with list and detail context. The main Chat occupies the primary content area with the sidebar retained; a separate contextual Chat action can open a trailing panel alongside the selected item. Adapt both experiences at narrow widths and preserve page, conversation, and unfinished input when closing. The owner clarified these two modes after requesting a full-screen iPad Chat. Reference observations are documented in [references](docs/research/references.md); actual device behavior and exact breakpoints remain unverified.

Use a shared page layout for Work and Hộp thư, with consistent title placement, safe-area spacing, and compact, readable rows. Remove unexplained top whitespace. The owner's Linear screenshots are interaction and layout references, not permission to reuse names, logos, avatars, account content, icons, or source code.

On 2026-12-05, the owner approved the shared compact Work and Inbox row direction shown in the prototype. Retain Work's three sections, status and schedule information, and section previews; this approval does not close outstanding accessibility, device, or Chat-input verification.

Chat is the main surface for natural-language interaction. Work and Inbox let users inspect, edit, and act without having to chat for every operation.

## Work (Công việc)

Initial sections: **Automations**, **Suggested tasks**, **Tasks**.

- Each section shows up to 3 items.
- Render compact rows inspired by the supplied Linear Inbox image rather than oversized cards, while retaining the three distinct sections and meaningful status information.
- Give the three existing sections subtly distinct surfaces against the page background in both appearances, without turning them into heavy cards.
- A **Xem thêm** (See more) button follows the items and opens the section's full list. When there are 3 items, the button is the fourth row.
- The section page supports opening item details and returning to the previous position.
- An Automation shows its name and status, with relevant schedule or run information.
- A Suggested task can be accepted as a Task or dismissed.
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

- The rightmost iPhone dock button opens main Chat as a large sheet rising from the bottom, with controls to close it and view history. Support swipe-down dismissal and retain the underlying page, conversation, and unfinished input for the session.
- On iPad, main Chat uses the primary content area with sidebar; item-specific Chat is a trailing panel where space permits. General and per-item conversations and input drafts remain separate.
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

AI-generated content is clearly labeled; labeling rules and content boundaries are in [COMPLIANCE.md](COMPLIANCE.md). Results must state when taxes or tariffs have not been verified.

## Draft reminders

At draft creation, create its actionable Inbox item immediately. Each draft has one Inbox reminder entry that is updated on subsequent reminders, with an action that directly opens the draft. The default reminder interval is weekly; the user can change or disable it. The first external notification is sent after a week if the draft is still incomplete, subject to system permission and runtime/notification limits. External reminders use system notifications only, with no in-app banner. Copy is generic and privacy-safe, with no amount or source; tapping opens the relevant content. Respect system notification permission. If permission is denied, Work and Inbox continue to show draft-completion information; do not claim guaranteed scheduling, notification delivery, or background execution.

When several drafts are due, at most one external notification opens the draft-filtered list, while Inbox retains and updates an actionable entry per draft. Grouping external notices beyond this rule and missed-run policy remain undecided.

## Prototype criteria

Use readable contrast and text, support large text sizes, and provide accessibility labels for icons. Color, icons, and motion support state; information remains understandable without relying on color or with reduced motion. The dark images are the primary visual reference. Support dark and light appearances, using semantic tokens inspired by Linear rather than unverified exact values. Use Liquid Glass selectively where suitable, with legibility and reduced transparency respected.

Prototype interactions use synthetic fixtures styled as a realistic app, without a persistent prototype banner. Explain the prototype's simulated AI, storage, scheduling, and approval behavior at the review handoff so it cannot be mistaken for production functionality. Show the iPhone and iPad flows and screenshots to the owner for UI/UX approval before treating the design as final. Include portrait, landscape, resizable iPad windows, keyboard/pointer, Dynamic Type, VoiceOver, and contrast in QA as applicable.
