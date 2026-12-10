# Treat notification duplicates as certain only with confirming evidence

**Status: accepted, 2026-12-10.** This records the matching rule the capture
pipeline already documents in [PRODUCT.md](../../PRODUCT.md) and
[ARCHITECTURE.md](../../ARCHITECTURE.md). It does not authorize real-data
capture and does not prove a notification's identity.

## Context

One payment can arrive as several notifications: from the bank app, from an SMS
alert, or from a wallet. The exact comparison in
`NotificationInput.Draft.isDuplicate(of:)` compares amount, direction, account
hint, balance, and printed time. A second, time-window comparison covers messages
whose text differs, such as a late SMS notice.

Amount, direction, and a short time window alone cannot tell one payment from
two identical purchases. [PRODUCT.md](../../PRODUCT.md) requires ambiguous
duplicates to receive review, and [docs/duplicate-review.md](../../docs/duplicate-review.md)
states that no amount, timestamp, or content similarity is proof of identity.

## Decision

- A windowed match is `.same` (automatic duplicate) only when both messages
  carry an equal balance and their amounts agree within the fee slack and the
  three-minute window. Equal balances after the same payment confirm one event.
- Without a shared balance the result is `.possible`: the item goes to Inbox for
  a person to decide. It is never dropped.
- Known account hints or balances that differ are `.distinct`.
- Opposite-direction legs of equal amount from different sources within 60
  seconds are own-transfer candidates and go to Inbox.
- No rule merges or deletes a transaction automatically.

## Consequences

- More Inbox items may appear when bank messages omit a balance. This is
  preferred to silently losing a real second transaction.
- The heuristic is not a provider identity contract. It must not be described as
  proof that two captures are the same payment.
- `NotificationSightingTests` and `NotificationIngestTests` lock the rule.
