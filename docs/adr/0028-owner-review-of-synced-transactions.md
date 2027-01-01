# Record the owner's review of synced transactions

A SePay webhook states only an amount and a direction. Direction does not establish an expense (an
outflow can be a transfer between the owner's own accounts), and only confirmed expenses count as
spending. Without a way to confirm, synced rows could never reach Overview.

## Decision

- The owner states what a synced transaction was: **expense**, **income**, **own-account transfer**,
  **refund** or, for a row flagged as a possible duplicate, **duplicate**. Money out can be an
  expense or a transfer; money in can be income, a transfer or a refund. The server enforces this.
- Nothing is inferred or preselected. One row is confirmed from its menu or detail. Several outgoing
  rows that are not flagged can be selected and confirmed together as expenses or transfers; there
  is no "select all". Money in and flagged rows are confirmed one at a time.
- A decision applies to that transaction only and can be changed or withdrawn. It creates no rule.
- The server keeps each decision as a new numbered `TransactionReview`; the transaction feed
  returns the latest one. A write states the revision it replaces and gets `409` when stale
  (`PUT /v1/me/transactions/:id/review`).
- Overview counts confirmed expenses only, states how many outgoing rows are unconfirmed, and shows
  no month total while anything that would change it is unknown.

## Considered options

- **Treat every outflow as an expense**: rejected; it counts own-account transfers as spending.
- **Model suggestions**: deferred until the on-device path is verified. A suggestion would still
  need the same explicit confirmation.
- **Reusable rules** ("always an expense"): deferred; product rules require a separate, explicit,
  editable choice.
- **An account-data record per decision**: rejected; it could not guarantee one current decision per
  transaction or check the decision against the transaction.

## Open

- Refund matching and period adjustment are still undecided; a refund is only labelled.
- Upcoming expected expenses have no server source, so a real month total cannot be shown yet.
- A typed entry and a synced row for the same payment are only flagged, not reconciled.
