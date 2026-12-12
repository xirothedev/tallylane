# Route proactive output by urgency, and keep Inbox order and identity stable

Agent-initiated output follows a fixed taxonomy: an urgent matter produces an in-app notice, a
linked **Inbox item**, and a message queued for the **Main chat conversation**; a finding that needs
a decision or review produces only an **Inbox item**; progress produces only a chat message; and an
**Automation run** result stays in its **Automation conversation** and creates an Inbox item only
when it contains a finding. Inbox shows actionable items before unread ones and unread before read
ones, updates a finding in place when its stable identity is unchanged, never merges items that
each need individual confirmation, and treats reading as distinct from resolving. Decided on
2026-12-12 from the mechanism study in
[openbot research](../research/openbot-proactive-and-routines-20261212.md).

## Considered options

- **Mirror every Automation result into Inbox**, as a simple inbox would: rejected because it
  turns routine output into noise and contradicts the Inbox definition as proactive findings.
- **Treat reading or dismissing an Inbox item as resolution**: rejected. PRODUCT already says
  closing an item does not complete a Task or activate an Automation, and openbot's queue is
  cleared only by a real answer or read state.
- **Keep the main-chat queue in memory only**: rejected. Tallylane's queue is part of a persisted
  conversation and must survive a restart.

## Consequences

- A queued trigger group is persisted with its state and rechecked before processing; an item that
  no longer applies is removed, while opening or reading it is not resolution.
- At most one generic, amount-free system notification is sent per analysis batch; a provisional
  cap of three proactive notifications per day requires evaluation. Draft reminders keep their
  separate weekly policy.
- An Inbox item's outcome is its own state (`pending`, `accepted`, `dismissed`, `superseded`,
  `invalidated`), and read state is separate. It does not create Task or Transaction status.
- When source data changes, an item is marked invalidated or stale and kept for review rather than
  silently deleted.
- **Dreaming** may produce anomaly findings and memory candidates, but never approvals, financial
  facts, or overwrites of user-confirmed rules.
