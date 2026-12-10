# Persist Chat conversations locally with explicit deletion and reference tombstones

**Status: proposed, 2026-12-10.** This records a design direction for an owner decision. It is not implemented, does not authorize real financial data, and does not decide synchronization.

## Context

Chat content is currently session-only. Only the latest daily-greeting timestamp persists, in the app's own UserDefaults domain. [PRODUCT.md](../../PRODUCT.md) requires one continuous main conversation and one conversation per Automation, with a main-history deletion that preserves Automation conversations. Deleting an Automation must delete its conversation while keeping minimal reference metadata for old links. The owner also wants account data to sync by default, but provider authorization, identity, conflict handling, and storage architecture remain unverified.

Chat text can contain financial details and instructions. [COMPLIANCE.md](../../COMPLIANCE.md) requires minimizing stored content, avoiding sensitive logs, and using synthetic evidence for shared development. [ADR 0002](0002-transaction-revisions.md) covers deletion and tombstones for transactions, and [ADR 0003](0003-local-ledger-storage.md) selects GRDB/SQLite with iOS Data Protection Class C and normal device-backup eligibility for the local ledger direction.

## Proposed decision

- Keep conversation storage separate from the financial ledger. Use an app-owned GRDB/SQLite database under Application Support with the Class C direction from ADR 0003, an explicit schema version, and non-destructive migrations.
- Store messages, sections, question state, Automation conversation identity, and minimal Automation tombstones (ID, display name, deletion time, unavailable state). Do not store hidden model reasoning, provider credentials, or copied attachment contents.
- Deleting main Chat history deletes only main-conversation rows and derived section state. Deleting an Automation deletes its conversation rows and writes one tombstone. The tombstone never contains conversation text or financial inputs.
- Keep the greeting marker in this store, or migrate it there with a tested fallback. A restored backup may reintroduce older markers and messages; restore must preview changes instead of silently overwriting.
- Defer sync. Do not merge two devices' conversations until identity, authorization, conflict policy, and deletion propagation are designed and tested. A delete must not be resurrected by a later sync or restore.

## Alternatives

- **UserDefaults for conversation content:** rejected. It has no transactional deletion or query model and is unsuitable for sensitive multi-record history.
- **SwiftData:** viable, but ADR 0003 already chose GRDB for explicit transactions, schema checks, and migrations.
- **One file per conversation:** simpler to inspect, but atomic deletion, tombstones, and cross-record queries become custom logic.

## Open decisions

- Whether conversation content is backup-eligible, or only the greeting marker is.
- The sync provider, account-linking model, and conflict policy.
- Retention of derived summaries and memory, and whether tombstones are user-visible.
- Whether an Automation tombstone can ever be purged.

## Verification required before real data

Confirm file protection for the database and every SQLite sidecar, backup and restore behavior, deletion across copies, migration and rollback, locked-device behavior, and two-device conflict cases on supported hardware. These gates are open; the current greeting marker's backup and restore behavior is unverified.
