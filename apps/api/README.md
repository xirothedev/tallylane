# Local synthetic identity API

Run the API on the repository's pinned Bun release with a separate local PostgreSQL 17 database for synthetic data. Install the workspace dependencies from the repository root with `bun install --frozen-lockfile`.

From `apps/api`, set `DATABASE_URL` to the disposable database, then generate and apply the checked-in migration and build the API. The same database URL can be assigned to `TEST_DATABASE_URL` for the HTTP integration suite. The restore test uses a disposable PostgreSQL role with `CREATEDB` to create and remove two temporary databases.

```sh
export DATABASE_URL='postgresql://tallylane_test:tallylane_test@127.0.0.1:5432/tallylane_test?schema=api_integration'
export TEST_DATABASE_URL="$DATABASE_URL"
bunx --bun prisma migrate deploy
(
  cd ../..
  bun run build
)
bun run test
```

The suite uses synthetic Apple and Google proof fixtures. To run the compiled service separately, set `API_ENV=development` and provide a local `SYNTHETIC_PROOF_SECRET` of at least 32 characters. Use `bun run start`. The development service binds to loopback. The synthetic secret only enables signed synthetic proofs and is rejected in staging, production, or with a non-loopback database. With no secret configured, service probes remain available.

The API keeps durable opaque session credentials in PostgreSQL as digests of random tokens. It checks session state at each protected request and rotates both tokens on refresh. The client should serialize refresh calls and sign in again if it loses a successful refresh response. The synthetic proof fixture demonstrates challenge binding and token verification. Live OAuth provider configuration is a later integration.

Run `bun run openapi` after building to regenerate the [OpenAPI contract](../../packages/contracts/openapi.v1.json) on standard output. The Swift fixture check exercises Foundation decoding without building the iOS app.

```sh
swift test/verify-consumer-contract.swift ../../packages/contracts/fixtures/v1/identity.json
```

CI applies the migrations to a fresh PostgreSQL service, checks schema drift, compares the generated OpenAPI artifact, and runs the HTTP and Swift fixture checks.

## Local verification

Verified with Bun 1.4.5, Prisma 7.10.1, and disposable PostgreSQL 17.12 on macOS. The workspace build, typecheck, lint, format check, migration deployment and drift check, and OpenAPI regeneration passed. The full workspace test run passed 32 tests and skipped the optional redaction model test. The compiled API completed an in-flight request with a structured HTTP 503 during SIGTERM shutdown, and Swift 6.4.2 decoded the shared identity fixtures. Live providers, hosted infrastructure, and signed iOS builds are later verification targets.


## Local deletion recovery drill

The recovery command is compiled with the API. Export confirmed deletion evidence
from the authoritative synthetic database after stopping writes and keep the file
outside the backup being restored. Keep the printed SHA-256 digest with the
protected restore instructions. Use a fresh file path for each export.

```sh
bun dist/deletion/recovery-command.js export /path/to/restricted-deletions.json
```

Point `DATABASE_URL` to the restored database, set `DELETION_RECOVERY_DIGEST`
to the digest from the trusted export, and keep the usual local synthetic
configuration. The API returns 503 for readiness and business routes while that
digest is unreconciled. The restore must boot with this setting before serving
any traffic.

```sh
bun dist/deletion/recovery-command.js reconcile /path/to/restricted-deletions.json
```

After reconciliation, confirm readiness, session revocation, and cleanup state.
Keep the original snapshot and the evidence scoped to the disposable drill.
This runbook covers local synthetic recovery. Production evidence collection,
retention, restore authorization, and live provider cleanup require their own
acceptance checks.
