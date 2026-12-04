# Tallylane experience design

The project owner approved these UX decisions on 2026-12-04. Product behavior follows [PRODUCT.md](PRODUCT.md); vocabulary follows [GLOSSARY.md](GLOSSARY.md).

## Visual references

| Image supplied by the project owner | What to learn from it |
| --- | --- |
| [Linear — list](docs/design/references/linear-work-list.png) | Compact lists, status symbols, prominent titles, and a bottom dock |
| [Linear — Inbox](docs/design/references/linear-inbox.png) | Read/unread states, titles, and secondary information that is easy to scan |
| [Linear — chat](docs/design/references/linear-chat.png) | A separate Chat view, close/history controls at the top, and a composer at the bottom |

These images are references for layout and interaction feel. Issue content, accounts, brand icons, and measurements in the images are not Tallylane product content.

## Navigation

The dock sits at the bottom, with a separate Chat button at the far right. Work (Công việc) and Inbox are primary destinations. The order and number of remaining dock items will be decided during prototyping; do not infer features solely from the icons in the Linear images.

Chat is the main surface for natural-language interaction. Work and Inbox let users inspect, edit, and act without having to chat for every operation.

## Work (Công việc)

Initial sections: **Automations**, **Suggested tasks**, **Tasks**.

- Each section shows up to 3 items.
- A **Xem thêm** (See more) button follows the items and opens the section's full list. When there are 3 items, the button is the fourth row.
- The section page supports opening item details and returning to the previous position.
- An Automation shows its name and status, with relevant schedule or run information.
- A Suggested task can be accepted as a Task or dismissed.
- A Task shows its completion state; accepting a Task does not implicitly activate an Automation.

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

Show only relevant actions. Opening a source must lead to the specific data supporting the observation; a generic URL cannot replace transaction evidence.

Read, rated, and completed have different meanings. Accepting a Task or approving an Automation preserves the link to the original Inbox item. Delivery frequency and coalescing need evaluation to avoid repeated items.

## Chat

- The rightmost dock button opens Chat, with controls to close it and view history as shown in the reference image.
- Users can ask about data, request analysis, or create or edit an Automation draft.
- Data answers have Citations that can be opened; calculation results retain their sources and time.
- A draft appears as a review card with instructions, a condition/schedule, data, and actions before approval.
- Ask for the specific missing information while retaining fields that are already clear.
- Suggestion buttons or chips are presentation options for the prototype; attachments and @ syntax are not committed features merely because they appear in the Linear image.

## Copy and states

Vietnamese with accurate diacritics is the primary UI language; prepare English localization. Format amounts for the locale and show currency codes where confusion is possible. Do not combine different currencies into an unsupported total.

| Case | What to show |
| --- | --- |
| Unclear category, clear amount and meaning | Chưa phân loại (Uncategorized); still included in total spending |
| Uncertain amount or meaning | Cần xem lại (Needs review); open the specific field to correct |
| Insufficient forecast data | Missing data and known amounts |
| AI unavailable or failed | A brief status, with retry or direct editing controls |
| Delayed analysis | Actual execution time and the time of the data analyzed |
| Notification permission denied | Content remains readable in Inbox and the due list |

AI-generated content is clearly labeled; labeling rules and content boundaries are in [COMPLIANCE.md](COMPLIANCE.md). Results must state when taxes or tariffs have not been verified.

## Prototype criteria

Use readable contrast and text, support large text sizes, and provide accessibility labels for icons. Color, icons, and motion support state; information remains understandable without relying on color or with reduced motion. The dark images are the current visual reference; tokens, exact colors, and light/dark mode policy will be settled in the prototype.
