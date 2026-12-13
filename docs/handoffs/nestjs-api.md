# NestJS API handoff

## Starting point and ownership

`apps/api` serves health, readiness, local synthetic identity, App sessions, a minimal profile, protected account changes, deletion support request intake, and audited staff case lookup. `packages/contracts` exposes runtime schemas, and the API publishes OpenAPI and consumer fixtures. Live provider identity, support verification and execution, telemetry, broader Admin capabilities, and deployment remain later work. The development checkpoint recorded Google configuration at the dashboard. Login and linking await verification. Apple remains subject to team and provider setup. Reconfirm provider status before live tests. [API verification](../../apps/api/README.md) · [Shared contracts](../../packages/contracts/src/index.ts) · [Identity evaluation](../research/managed-identity-acceptance.md)

Own App account identity, verified support requests, audit, service health, and aggregate diagnostics. Require explicit authorization for hosting, provider selection, secrets, cost, and any migration or deployment. Keep Transactions, Spending accounts, raw captures, receipt images, Automation definitions and runs, Agent conversations and Memory outside identity, support, Admin and diagnostics. An iOS release using only the local ledger has no API dependency.

The [API plan](../plans/nestjs-api.md) adds a later, separate boundary for opt-in Tallylane-hosted sync. Its first scope is client-encrypted Transactions and Spending accounts with synthetic data. The account, support, Admin and diagnostics endpoints retain the data boundary above. [Hosted sync decision](../adr/0016-opt-in-tallylane-hosted-encrypted-sync.md)

## Approved remaining delivery

| Milestone | Deliverable |
| --- | --- |
| 4 | Google OAuth sandbox through browser MCP, Apple provider emulation in local and CI, NestJS ecosystem review and full Swagger integration |
| 5 | Staff verification and user-confirmed supported deletion, scoped support and audit, incident and service status, rollout controls |
| 6 | Anonymous diagnostic batches, Worker and D1 free-stage reports, and the Cloudflare Basin warehouse adapter with local verification |
| 7 | Optional client-encrypted Transactions and Spending accounts through R2, with versioning, conflict handling, recovery and purge verification |
| 8 | Full API regression, contracts, migrations, recovery and privacy checks, plus authorized free-stage verification |

Use the [approved API plan](../plans/nestjs-api.md#approved-remaining-milestones) for route targets, dependencies and acceptance tests. Use [Swagger](admin-ui.md) as the Admin handoff. The [landing data](web-landing.md#public-release-data) has an independent public contract. Apple live acceptance waits for Developer Program access. Paid-enabled Cloudflare services wait for user adoption to stabilize and explicit approval. Keep Vercel and Cloudflare deployments within eligible free quotas before that point.

## Diagnostic ingestion brief

- Accept a bounded batch of counts or duration buckets over TLS under a versioned schema. Use a closed list of surfaces, events and result codes. Derive coarse server receipt windows. Apply anonymous abuse control and 24-hour deduplication without retaining device identifiers. Keep the route separate from account authentication.
- Cover startup and upgrade, page opens, navigation errors, transaction draft/review/edit/delete, imports, permission outcomes, calculation errors, model readiness/generation, active Automation runs and rejected actions, notification handling, sync, session flows, network availability, release flags, and resource failures as those paths ship. Extend coverage through reviewed enum values. Prefer fixed outcome codes and timing distributions over raw event traces.
- Exclude stable identifiers, auth tokens, IPs from retained telemetry, precise timestamps, raw paths, stack traces, request bodies, search terms, prompts, counterparties, provider-specific financial account hints, and amounts. Review every proxy, CDN, log sink, vendor integration and debug sampler. Separate identity logs and technical aggregates so staff cannot join them into user-level activity.
- Aggregate early, suppress low-volume cells, limit dimensions and query granularity, and define TTLs for short-lived ingestion state, aggregate metrics, backups and audit separately. Keep D1 aggregates for 30 days and the future warehouse for 90 days, including queryable snapshots, with a separate Admin grant. Test rejected, malformed, duplicate, high-cardinality and sensitive-looking data without logging the payload.
- Demonstrate no transport before opt-in, no queued transmission after opt-out, and no release connection to a staging endpoint. Coordinate legal and privacy wording for the actual collection and retained transport data. [Telemetry decision](../adr/0014-aggregate-diagnostic-telemetry.md)

Done means staging passes API, authorization, contract, recovery and privacy checks with synthetic accounts and events. Record complete local and CI evidence and any approved free-stage provider checks separately. An authorized production launch needs deployment, observed readiness, monitoring and a rehearsed rollback. Confirm then-current store submission requirements for any identity flow. [Apple's App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
