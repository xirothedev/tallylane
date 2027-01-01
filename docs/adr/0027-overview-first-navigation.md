# Open on a spending Overview and narrow Inbox to pending decisions

Decided on 2026-12-31 by the owner, after a Simulator review found that no screen in the app shell showed a total, a month, or what was still to be paid. This replaces the navigation structure of [ADR 0008](0008-linear-chrome-claude-chat.md); its compact, native, Linear-style chrome stays.

- The first surface is **Overview**: actual spending this month, the remaining estimate, what needs a decision, upcoming expected expenses, and recent transactions. Figures open their sources, and missing data is stated instead of shown as a complete total. A "Today" summary is computed when the app opens; V1 has no timed brief and no AI-written brief.
- The iPhone dock has four labelled destinations, Overview, Transactions, Inbox, and Work, plus Add. Recording a transaction is the first Add action. The Agent and Search live in the top bar, Settings behind an avatar on Overview, and Artifacts inside Work. There is no "More" destination.
- **Inbox** holds only items awaiting the user's review or decision. Accepted Tasks and Automations live in Work. A result that needs no decision stays in the Automation's history, with at most a short mention on Overview.
- The Agent supports the screens rather than being a main destination.
- **Autonomy levels** for V1: reading, calculating, suggesting, and drafting run freely; activating an Automation or changing its scope is approved once; recording a suggested transaction, deleting, and sending data off the device are confirmed every time; moving money never happens. There are no standing rules, and one control pauses all Automations.
- With no data, Overview leads with recording a transaction, then connecting SePay. Sample and developer wording stays out of user-facing screens.
- iPad keeps its sidebar and gains Overview as the first item.

## Considered options

- **Keep the Work-first dock**: rejected because the app's main job, understanding combined spending, had no screen.
- **Make Chat the main destination, as Claude Duet does**: rejected because spending figures should be readable without a conversation. [Duet principles](../design/claude/duet/principles.md)

## Consequences

The navigation and row rules in [design notes](../design/README.md) are superseded where they conflict. Overview and the new dock are prototyped with sample data and reviewed by the owner before the real screens change.
