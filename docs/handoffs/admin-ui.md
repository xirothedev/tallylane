# Admin API handoff

Swagger is the integration handoff for the future Admin client. The implementation deliverable is the NestJS API, checked-in OpenAPI, protected Swagger UI, Swagger JSON and YAML, and synthetic examples. There is currently no Admin application. [Current OpenAPI contract](../../packages/contracts/openapi.v1.json) · [API verification](../../apps/api/README.md#local-verification)

Use the OpenAPI artifact for types and contract tests. Use the protected local or staging Swagger UI to exercise allowed calls on synthetic records once Milestone 4 ships. The current contract covers synthetic staff sessions and audited lookup by reference. Additional operations appear in the artifact as each milestone is implemented. [Swagger feature plan](../plans/nestjs-api.md#milestone-4--provider-adapters-and-swagger)

| Swagger area | What the contract covers |
| --- | --- |
| Staff access | Google provider callback, individually granted permissions, revocable staff session, expiry, access-denied errors, and environment-specific URLs |
| Support | Scoped queue and account summary, audited reference lookup, verification or denial, and case states. App account deletion starts from the customer's separate confirmation in the app. |
| Operations | Service readiness, API build, coarse dependency status, incident summaries, freshness, and approved runbook links |
| Diagnostics | Preset aggregate queries, coverage windows, sample volume in batches, suppression, expiry and unavailable results |
| Audit | Domain-scoped access, stable pagination, and minimal actor, action, reason, outcome and time |
| Rollout | Explicit authorization, capability allowlist, revision preconditions, idempotent changes and audited results |

Use each operation's versioned schemas, examples, errors, permission descriptions and retry semantics. Verify all staff actions against server authorization. Support staff use their assigned case scope. Operators work with independent grants. [Support and operations contract plan](../plans/nestjs-api.md#milestone-5--support-execution-and-admin-operations) · [Diagnostics contract plan](../plans/nestjs-api.md#milestone-6--cloudflare-aggregate-diagnostics)
