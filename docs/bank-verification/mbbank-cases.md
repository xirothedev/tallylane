# Capture case list

Eighteen unique-event cases to collect after the first two MB Bank samples, reaching the 20-sample threshold for a parsed claim. Repeat the list per pilot app. When an app does not emit a case, record `not emitted` and replace it with another real variant so the count still reaches 20.

A delivered duplicate is not a new sample. Only unique events count.

## Direction and counterparty

- [x] 1. Inflow from another MB account
- [x] 2. Inflow from another bank
- [x] 3. Outflow to another bank
- [x] 4. QR payment at a merchant (outflow)
- [ ] 5. Card payment at a terminal (outflow)
- [ ] 6. Online card payment (outflow)
- [ ] 7. ATM withdrawal (outflow)
- [ ] 8. Cash deposit (inflow)
- [ ] 9. Salary or aggregated credit (inflow)

## Special financial meanings

- [x] 10. Service fee (outflow, fee kind)
- [ ] 11. Failed transfer: insufficient balance
- [ ] 12. Transfer cancelled by the bank
- [ ] 13. Refund (inflow)
- [ ] 14. Bill payment (electricity, phone top-up)
- [ ] 15. Wallet top-up (outflow)

## Structure variants

- [ ] 16. Notification without a balance field, if the app emits one
- [ ] 17. English-language notification, or a long multi-line description
- [ ] 18. Two different transactions with the same amount in the same minute (both must survive dedupe)

## Behavior checks (not samples)

These verify trigger behavior rather than formats:

- Muted notification or hidden preview: expect no text.
- App locked with Face ID: expect the notification not to be passed.
- Focus mode and notification summary.
- Device locked, and after a reboot.
- Bank app force-quit.

## Notes

Reaching 20 samples does not by itself complete a parsed claim: the app still needs a bank parser and fixture tests that pass on these samples.
