# Local pending-capture storage for forwarded notifications

Retired on 2027-01-01 by [ADR 0029](0029-require-sign-in-and-network.md): Shortcut capture is removed in favor of SePay, and stored captures are deleted.

Forwarded bank notifications contain real financial text, and ADR 0003 requires a decided file location, Data Protection class, backup behavior, and deletion path before the app handles real data. The probe is not a shipping surface and was deliberately set to fail closed on capture (commit fae3482), so the capture path moves into Tallylane itself.

## Decision

Store forwarded captures in the Tallylane app, as JSON Lines in an app-owned directory under Application Support (`PendingCaptures/captures.jsonl`), one capture per line:

- **Protection:** `FileProtectionType.completeUntilFirstUserAuthentication` (Class C). The Shortcuts automation can run while the phone is locked after the first unlock, so a stricter class would make capture fail; the same reasoning as the ledger choice in ADR 0003.
- **Backup:** excluded. A pending capture is transient, sensitive, and can be captured again; restoring stale raw text is undesirable.
- **Sync:** none. Nothing is written to iCloud or sent anywhere.
- **Decoding:** strict. A malformed line fails the read instead of being skipped, so a damaged log is visible rather than silently losing rows.
- **Deletion:** a delete-all operation exists in the store, and the review screen must delete each capture once it is reviewed.
- **Retention:** raw text stays on the device. Only redacted fixtures enter the repository; originals are deleted after redaction.

## Considered options

- **Keep capture in the probe:** rejected. The probe is a diagnostic app that refuses Release builds and already fails closed; its storage policy is synthetic data.
- **iCloud sync of raw captures:** rejected for V1. It conflicts with the opt-in and data-minimisation boundaries, and adds no value before review exists.
- **No storage, parse only:** rejected. Without stored evidence the owner cannot review, redact, or build fixtures.

## Consequences

The pending store is not the ledger: a capture becomes a transaction only after review and confirmation. iOS Data Protection does not guarantee forensic erasure from backups or snapshots, and the store adds no encryption beyond the platform. The review and deletion UI is tracked separately.

The owner approved this direction on 2026-12-10.

The iOS Settings review now supports inspecting and removing individual captures, and can remove the log after confirmation even when decoding fails. The app and intent coordinate changes to the local log. Release refuses incoming Shortcuts input until the signed-device capture and recovery checks pass. The later draft-creation path must retain raw evidence until a ledger commit can be retried safely. [Production readiness](../plans/production-readiness.md)
