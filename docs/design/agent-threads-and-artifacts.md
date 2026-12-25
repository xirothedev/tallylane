# Agent threads, actions, and Artifacts design

Status: owner decisions from 2026-12-25 design interview. This spec extends [design README](README.md); where the older single-conversation and "composer expands for Ask User Question / Automation review" wording conflicts, this document and [ADR 0023](../adr/0023-agent-threads-and-conversation-components.md) / [ADR 0024](../adr/0024-artifacts-and-basic-connectors.md) take precedence.

References: all 30 Claude Duet desktop/mobile screenshots supplied by the owner are stored in [`docs/design/claude/duet/`](claude/duet/README.md) (artifact screenshots are `26-mobile-artifact-page.png`–`30-mobile-artifact-more-menu.png`). Only layout, component, interaction, and experience patterns are borrowed. Colors, spacing, padding, gaps, typography, icons, and copy remain Tallylane's (`PrototypeTheme` tokens, existing shared row/glass rules, Vietnamese-first with English localization). Light and dark use the same structure.

## Conversation model and surfaces

- **Main chat conversation**: the continuous account-level conversation. It shows user messages and compact **Agent thread** chips for multi-step work (thread icon, truncated title, status such as Working / New replies / Ready for review / Done). It receives a summary back from each thread; full details stay in the thread.
- **Agent thread**: a real child conversation opened from a chip, the "Luồng" list in the Chat header, or a bound Work/Inbox/Artifact item. It has its own message timeline, reply composer, status, plan/todo progress, Agent actions, Ask User Question component, draft, and Artifacts. On wide iPad it opens in the trailing side panel where space allows (same split as the contextual chat panel); on iPhone it opens as a pushed/sheet screen preserving the previous list and draft. If a thread is open beside another thread or the main chat, the header identifies the parent and provides back navigation.
- **Thread header**: title, status, parent/back control, and up to three bound items of each kind (Work items, Inbox items, Artifacts, …) with tappable chips that open the linked item; the same items appear under "Luồng" in Work/Inbox detail and Artifact detail. The bound item is pre-loaded as the thread's **default context attachment**; the user can remove or replace that context under existing confirmation rules without removing the lookup binding. A "Luồng" list for unbound threads opens from the Chat header; no new dock/sidebar destination is added.
- **Automation conversation**: one conversation per Automation for its draft, with Agent actions; **every Automation run** creates one Agent thread linked to that Automation Work item (mandatory, Q12). A run with nothing to report remains in run history per ADR 0010/0011 and does not create an Inbox item or proactive chat message; its thread still exists and is reachable from the Automation's run history/bound thread list.
- **Thread creation and progress**: the main agent estimates complexity; a request needing three or more steps (threshold to be calibrated in research) must create an Agent thread by writing its prompt like dispatching a subagent. The thread assesses its difficulty, creates a todo list, and updates todo/progress in real time through tools. Each step completion updates the todo/process state shown in the thread and its compact chip/status; completion reports a summary to the main agent.

## Agent actions and Ask User Question

- **Agent actions** are standalone assistant-authored **Conversation components**: Automation draft/review cards, context/connector cards, progress/stepper cards, suggestion cards, and similar cards. They render as independent timeline items in both Agent and Automation conversations, not as user messages and not inside the composer.
- **Ask User Question** is a tool-rendered user-side interaction component with its own answer controls; it is not an Agent action and does not replace the composer. Closing/answering semantics stay as decided in PRODUCT.md.
- **Composer**: a compact Liquid Glass pill. Single row while the draft fits; grows only on wrap or line break; leading `+`; trailing keyboard hide when editing and send state (keyboard Send action retained). Active context and Automation mode show as removable chips with `×` inside the field; placeholder changes by context (main chat, thread reply, Automation description, question answer). No voice/waveform button. Marked-text/IME safeguards, draft preservation, and 44pt targets remain.
- **`+` expanded menu**: same structural pattern as the reference: glass popup above the button, icon-left rows, media group then tools. Tallylane items map to real capabilities only: media (`Máy ảnh` if camera capture is implemented, `Ảnh`, `Tệp`), context/tools (`Ngữ cảnh` for Work/Inbox/Artifacts, `Trình kết nối` for basic Google services/MCP links, `Skills` for basic enabled skills), and `Tự động hóa` for Automation intake. Unconfigured/unavailable providers are shown honestly as unavailable, never faked.
- **Welcome**: the main Chat empty/day-greeting surface uses the greeting plus an adapted "Công cụ hôm nay" card with steps driven by real session state (not fake progress) and the three existing suggestion tips as cards. No external-service logo rows unless a real connector capability exists.

## Automation review card

Use the Duet field-card layout with Tallylane tokens and semantics: header question ("Bạn muốn làm gì với bản nháp này?" or equivalent), status, inset field box with Tên / Lịch chạy (or condition) / Hướng dẫn, plus Nguồn dữ liệu + Citations, Hành động được phép, and scope. Secondary `Để sau`; primary approval action with explicit confirmation (keep the two-step confirmation where it preserves safety); `Chỉnh các trường` opens the existing editor; revision request composer stays available. Never use "Lên lịch" to imply scheduling alone; approval covers scope/actions and any content change requires re-approval. Approval remains session-only in the fixture until production persistence/runtime gates are met.

## Artifacts

- Replace the Documents destination/concept with **Artifacts**. Document is one small kind alongside Sheet, Slide, Chart, and image; existing personal Documents data and links must stay usable through a migration/compatibility path.
- **Artifact card** in a message/thread: thumbnail/page preview, title, kind/updated time, and open control; attached to the assistant message or thread and deep-linkable.
- **Artifact detail page** (layout from `docs/design/claude/duet/26-mobile-artifact-page.png`–`30-mobile-artifact-more-menu.png`):
  - top: circular close button; glass capsule with chat/log, share, overflow; tab dropdown chip (`Tab 1`);
  - page: large title, date and owner chips, collapsible summary with chevron, content, floating pencil edit control;
  - tab manager bottom sheet: tabs with selected checkmark and "Thẻ mới…" row;
  - share sheet: private-link copy action, invite field, owner row, visibility selector, export row;
  - overflow menu: open in browser, comments, version history;
  - bottom composer: "Yêu cầu Claude thực hiện thay đổi" with `+` (voice omitted); requests are submitted to the Agent and require explicit confirmation before changing content.
- Sharing, comments, private links, and version history need identity/privacy review before real multi-user behavior; in prototype/synthetic scope show only honest states and do not transmit data. Artifact attachments/files stay behind the same permission model as the existing Document storage until replaced.

## Accessibility and adaptive behavior

Preserve Dynamic Type, VoiceOver labels/traits, Reduce Motion, Reduce Transparency, keyboard/pointer support, and the existing iPad/iPhone layout breakpoints. Keep existing accessibility identifiers where behavior is equivalent so UI tests can be migrated deliberately; new components need identifiers. Add tests for light/dark, both device classes, long Vietnamese text, marked-text composition, and thread/list state restoration.