# Use Tallylane server as source of truth for account data and flag Bank Hub

Accepted 2026-12-30. The owner selected Server account data as the source of truth for account-scoped Work, Inbox, Chat, Automation, Memory, and Artifact records, and wants SePay Bank Hub modeled behind a feature flag until its contract terms, incoming-only per-bank coverage, retention, pricing, and legal/security review are verified.

## Decision

The Tallylane server is the source of truth for account-scoped records and transactions. `AccountRecord` stores the account ID, kind, optimistic revision, JSONB payload, timestamps, and an optional soft-delete tombstone. Every create, update, and delete appends an `AccountDataChange` outbox row with a monotonically increasing `seq`, making the change feed replayable after cache invalidation. Authenticated routes provide:

- `GET/POST /v1/me/account-data` to list or create records, with optional `kind` filtering on list.
- `GET/PUT/DELETE /v1/me/account-data/:kind/:id`; updates require the expected `baseRevision` and return `409` on stale writes, and deletes require `X-Base-Revision` and are soft, idempotent tombstones that remain in the feed.
- `GET /v1/me/account-data/changes` with `cursor`, optional `kind`, and `limit` for incremental replay; an empty page echoes the requested cursor when provided.

Writes serialize per account through a row lock and recheck the current session. Account foreign keys cascade deletion to records and changes. SePay continues to use the server-owned connections, normalized ledger transactions, and evidence seam from [ADR 0025](0025-sepay-user-webhook-ingest.md).

The iOS client fetches and writes these records and transactions through an authenticated API client and always requires network access for account and transaction data. A durable GRDB SQLite **Server cache** stores only last-known connections, transactions, and account records plus feed cursors. A failed refresh marks cached rows stale (persisted in the cache); invalidation clears cached rows and feed cursors so the next refresh replays the server change log. The Server cache is never an offline source of truth. AI processing remains on-device where supported.

Bank Hub is modeled as an incoming-only adapter but remains `unverified` and disabled in the published contract. `BANK_HUB_ENABLED` defaults to `false`; even when the flag is `true`, `GET /v1/me/bank-hub/status` reports `enabled: false` and `contract_terms_coverage_unverified` until recorded evidence updates the adapter and contract. The status route makes no bank or SePay provider calls. Bank Hub stays disabled until contract terms, pricing, per-bank coverage, retention, security, and legal review are verified and recorded.

## Considered options

- **Continue with iCloud/Google Drive or client-encrypted hosted sync ([ADR 0016](0016-opt-in-tallylane-hosted-encrypted-sync.md))**: rejected for account data because the app would need to reconcile the same records across devices alongside server-owned transaction and SePay data without a second sync authority.
- **Keep account data local-only ([ADR 0020](0020-local-personal-work-and-documents.md))**: rejected as the product direction for Server account data surfaces; deliberately kept attachment copies and the synthetic local ledger remain separate.
- **Enable Bank Hub whenever the flag is set**: rejected until contract terms, coverage, retention, and legal review are verified.

## Consequences

- ADR 0016 (optional Tallylane-hosted encrypted sync) is deprecated and superseded for Server account data. No end-to-end encryption claim is made for Server account data.
- Clients must handle unavailable networks with stale indicators and retry states rather than claiming offline operation.
- New account data surfaces must use the shared revision/feed contract, cache invalidation, and account-deletion cascade.
- Bank Hub stays disabled and unverified until the policy adapter is updated with recorded evidence.
- Existing prototype local stores are not the production source of truth and need migration or replacement as those surfaces are wired.

## Paging and limits (2027-01-01)

Lists are paged and each account has record, byte, attachment and typed-transaction limits; see [the API README](../../apps/api/README.md#account-limits-and-paging). A write replaces the record's earlier feed entry instead of adding to its history, so the feed stays as large as the live data and deleted content does not remain in it.
