# Tallylane identity and support API

Run the API on the repository's pinned Bun release with a separate local PostgreSQL 17 database for synthetic data. Install the workspace dependencies from the repository root with `bun install --frozen-lockfile`.

From `apps/api`, set `DATABASE_URL` to the disposable database, then apply the checked-in migrations and build the API. The same database URL can be assigned to `TEST_DATABASE_URL` for the HTTP integration suite. The restore test uses a disposable PostgreSQL role with `CREATEDB` to create and remove two temporary databases.

```sh
export DATABASE_URL='postgresql://tallylane_test:tallylane_test@127.0.0.1:5432/tallylane_test?schema=api_integration'
export TEST_DATABASE_URL="$DATABASE_URL"
bun run db:migrate
(
  cd ../..
  bun run build
)
bun run test
```

The suite uses synthetic Apple and Google proof fixtures. To run the compiled service separately, set `API_ENV=development` and provide a local `SYNTHETIC_PROOF_SECRET` of at least 32 characters. Use `bun run start`. The development service binds to loopback. The synthetic secret only enables signed synthetic proofs and is rejected in staging, production, or with a non-loopback database. With no secret configured, service probes remain available.

The API keeps durable opaque session credentials in PostgreSQL as digests of random tokens. It checks session state at each protected request and rotates both tokens on refresh. The client should serialize refresh calls and sign in again if it loses a successful refresh response. The synthetic proof fixture demonstrates challenge binding and token verification. Live OAuth provider configuration is a later integration.

## Transaction review

`PUT /v1/me/transactions/:id/review` records what the owner says a synced transaction was. See
[ADR 0028](../../docs/adr/0028-owner-review-of-synced-transactions.md). Apply its migration with
`bun run db:migrate` before serving this version. Repeating the write that produced the current
revision returns that revision, so a client can retry after a lost response. Any other stale
`baseRevision` returns `409`.

## Seed a dev account

Fill one synthetic account with six months of transactions, a few possible duplicates, and account-data records. Use a disposable local database, apply the migrations to it, and start the API with a longer access token so the Simulator session lasts an hour:

```sh
unset GOOGLE_CLIENT_ID   # synthetic sign-in cannot run beside a provider
export API_ENV=development
export DATABASE_URL='postgresql://<user>:<password>@127.0.0.1:55432/tallylane_dev'
export SYNTHETIC_PROOF_SECRET='<at least 32 characters>'
ACCESS_TTL_SECONDS=3600 bun run dev      # first terminal
bun run seed:dev                         # second terminal, same variables
```

The script only accepts a loopback API, can be run again without duplicating data, and writes the access token to a mode-600 file (`SEED_TOKEN_FILE`, default in the system temporary directory). Launch a Debug build against it:

```sh
SIMCTL_CHILD_TALLYLANE_SERVER_API_BASE_URL=http://127.0.0.1:3000 \
SIMCTL_CHILD_TALLYLANE_SERVER_TEST_ACCESS_TOKEN="$(cat "<token file>")" \
  xcrun simctl launch booted <bundle id>
```

The app loads transactions and sync record counts from the server. Work and Inbox still use built-in sample data.

## Try admin sign-in locally

Real Google sign-in on this machine, without synthetic secrets. Apply the migrations to a disposable local database, then from `apps/api`:

```sh
export DATABASE_URL='postgresql://<user>:<password>@127.0.0.1:55432/tallylane_dev'
bun run db:migrate
ADMIN_EMAILS='<your Gmail or Workspace address>' bun run dev:admin
```

Open `http://localhost:3000/v1/admin/auth/google`. The App's web client in the Tallylane Dev Google Cloud project lists `http://localhost:3000` as an authorized JavaScript origin. The sign-in challenge lasts five minutes; reload the page after that. Do not paste the issued token into issues, logs or commits.

## Client addresses and trusted proxies

Rate limits count requests per client address. By default that is the address of the socket, and `X-Forwarded-For` is ignored. Behind a reverse proxy, every client then shares the proxy's address and its limit. Set `TRUSTED_PROXIES` to the proxy's own addresses, comma-separated:

```sh
TRUSTED_PROXIES='10.0.0.0/8,2001:db8::/32'
```

It accepts IP addresses, CIDR ranges, and the names `loopback`, `linklocal` and `uniquelocal`. The API refuses to start with a hop count, `true`, or a range wider than `/8` (IPv4) or `/16` (IPv6), because a client inside a trusted range can choose the address it is limited by. Counters stay in memory per instance.

Vercel needs no setting. On preview and production deployments the API counts by `x-vercel-forwarded-for`, which [Vercel writes itself](https://vercel.com/docs/headers/request-headers) (checked 2027-01-01). This has been tested locally with that header, not on a deployment. Another proxy in front of Vercel would make its address the counted one.

## Request size

JSON bodies are limited to 16 KB, except account data (1 MB), attachments (4,300 KB), manual transactions (64 KB) and the SePay webhook (64 KB).

## SePay webhook ingest

Set `API_PUBLIC_URL` to the canonical HTTPS origin used in generated webhook URLs; local development may fall back to the request origin. An authenticated App session creates, lists, rotates, and revokes per-connection credentials at `/v1/me/sepay/connections`. Creating or rotating returns the webhook URL and `Apikey` secret once; only SHA-256 digests are stored. SePay posts to `/v1/webhooks/sepay/<token>` with `Authorization: Apikey <secret>`. The API stores canonical ledger transactions with source evidence, applies provider-id and normalized bank-reference idempotency, flags uncertain matches as possible duplicates, and exposes account-scoped cursor pages at `/v1/me/transactions`.

SePay Test Mode is the isolated sandbox for local webhook verification [V-doc]: the `Test mode` sidebar toggle on `my.sepay.vn` requires the company to have Test Mode enabled and an Admin, Super Admin, or Developer role; its bank accounts, webhooks, tokens, and simulated transactions are separate from Live. Creating a webhook with SePay's API Key authentication sends `Authorization: Apikey <secret>`, matching the per-connection guard; HMAC-SHA256 uses separate signature headers. Test Mode accepts HTTP or self-signed endpoints, but the URL must still be public unless the webhook uses SePay CLI forwarding. Public SePay sources (checked 2026-12-31): [Test Mode](https://docs.sepay.vn/test-mode.html), [Test Mode overview](https://developer.sepay.vn/vi/tien-ich-khac/test-mode), [webhook authentication](https://developer.sepay.vn/vi/sepay-webhooks/xac-thuc), and [CLI quick start](https://developer.sepay.vn/vi/agents/cli/bat-dau-nhanh); see [references](../../docs/research/references.md#sepay-and-bank-hub-reference--2026-12-31).

## Account data and flag-only Bank Hub

Authenticated account-scoped Work, Inbox, Chat, Automation, Memory, and Artifact records use optimistic revisions and a replayable change feed: `GET/POST /v1/me/account-data`, `GET /v1/me/account-data/changes?cursor=&kind=&limit=`, and `GET/PUT/DELETE /v1/me/account-data/:kind/:id`. Updates carry `baseRevision`; deletes use `X-Base-Revision`; stale writes return `409`, deletes are idempotent soft tombstones that remain in the feed with an empty payload, which also replaces that record's earlier versions, and account foreign keys cascade. `BANK_HUB_ENABLED` defaults to `false`; authenticated `GET /v1/me/bank-hub/status` reports the incoming-only unverified policy without calling any bank or SePay provider, and stays disabled and unverified in the published contract until recorded contract/coverage evidence updates the adapter and contract. The iOS client requires network access and keeps only a durable GRDB Server cache.

## Automation LLM pilot and evaluation

The cloud model is replaceable and documentation does not assume a provider. Keep the provider, model, endpoint and key in the gitignored `apps/api/.env` (mode 600) or a secret manager. `LLM_PROVIDER` is the adapter id; the code currently accepts only the values listed in `src/llm-configuration.ts`.

The app discloses the endpoint host before each request, under the name in the optional `LLM_PROVIDER_NAME` (the host when unset). A different name or host needs the person's approval again, so set the name whenever `LLM_BASE_URL` points at another company.

```dotenv
API_ENV=test
DATABASE_URL=postgresql://tallylane_test:tallylane_test@127.0.0.1:55432/tallylane_test?schema=api_integration
SYNTHETIC_PROOF_SECRET=<at least 32 characters>
LLM_PROVIDER=<adapter id>
LLM_PROVIDER_NAME=<company name shown to people>
LLM_MODEL=<model id>
LLM_BASE_URL=<https endpoint>
LLM_API_KEY=<private QA key>
```

If your shell exports `GOOGLE_CLIENT_ID`, unset it for the synthetic pilot: `env -u GOOGLE_CLIENT_ID bun run dev`.

The App API accepts this configuration only with `API_ENV=test`, a loopback PostgreSQL database, and synthetic App authentication. The client must use an active App session and explicitly approve the disclosed provider for each call. The API forwards only the approved operation, locale, and selected text. The adapter runs on the AI SDK through `AiModule` and answers with server-sent events: `partial` previews that are not authoritative, one validated `final` reply, or an `error` event. Render previews as plain text and replace them with the final reply. The adapter rejects a reply containing serialized approval directives, email addresses, or external URLs as soon as the pattern is complete. Each attempt has a 15-second first-chunk deadline, the request has a 45-second total deadline, and one retry is allowed before the first chunk. The request keeps a 1,800-token cap. Model replies cannot send ledger changes or approve an Automation.

Run the 80 synthetic English and Vietnamese cases with the adapter used by the App API.

```sh
bun --no-env-file eval/run-automation.ts --dry
bun --env-file=.env eval/run-automation.ts --limit 2
bun --env-file=.env eval/run-automation.ts
```

Use `--tier easy`, `medium`, `hard`, or `very-hard` to focus a run, or `--case friday-groceries-vi-VN` to repeat one fixture. Set `--concurrency` between one and eight to fit the provider quota and concurrent usage. The report lists shape, anchor and bounded safety checks, transport errors, latency, time to first chunk and token use without printing credentials or response text. A passing automatic rubric still requires qualitative review before rollout. The optional HTTP integration smoke runs when `LLM_EVAL_LIVE=1` is supplied with the private settings and a disposable migrated test database. The normal suite uses fake inference and mocked provider responses.

## Local staff and support workflow

The HTTP integration suite seeds individual synthetic staff identities and grants `read_support_case` to selected staff. A standalone local instance uses `SYNTHETIC_STAFF_PROOF_SECRET` with at least 32 characters and a value distinct from `SYNTHETIC_PROOF_SECRET`. Seed only synthetic handles and their explicit grants in the disposable database. The local fixture signs an HS256 proof with the staff issuer `urn:tallylane:synthetic:staff`, audience `tallylane-admin:local`, seeded handle as `sub`, and challenge nonce. Staff sessions last 15 minutes and require fresh sign-in after expiration.

The customer opens a case using a fresh protected proof of the exact secondary binding and declares `originalUnavailable: true`. The authenticated current-request route recovers the reference after an uncertain submission. The reference is used for the synthetic email handoff and staff lookup. Staff provide `handle_deletion_support` as the lookup purpose. Case details are returned only after the read audit commits. Confirmed self-service deletion blocks both customer and staff case access before the account cleanup step removes the case. Local cleanup purges cases after their visibility window and audit events after 30 days. Live staff identity, mailbox, support verification and execution, and production retention follow separate acceptance checks.

Run `bun run openapi` after building to regenerate the [OpenAPI contract](../../packages/contracts/openapi.v1.json) on standard output. The Swift fixture check exercises Foundation decoding without building the iOS app.

```sh
swift test/verify-consumer-contract.swift ../../packages/contracts/fixtures/v1/identity.json
```

CI applies the migrations to a fresh PostgreSQL service, checks schema drift, compares the generated OpenAPI artifact, and runs the HTTP and Swift fixture checks.

## Provider and Swagger configuration

Set `SWAGGER_ACCESS_SECRET` to a distinct high-entropy value to enable `/docs`, including protected JSON and YAML. The documentation uses HTTP Basic with username `swagger`. API operations retain their own authorization schemes. Hosted documentation requires an HTTPS endpoint. Production rejects this interactive mode.

A production API does not start unless `GOOGLE_CLIENT_ID` and `GOOGLE_IOS_CLIENT_ID` are set. Customer sign-in has no rollout switch. Set `GOOGLE_CLIENT_ID` to the App proof audience. The App must obtain an ID token with the issued challenge nonce. The API verifies Google's signing keys, canonical issuer, audience, timestamp and nonce before consuming the challenge. Use synthetic fixtures independently of provider mode. A native client must demonstrate the nonce-bearing flow before enabling its sign-in UI.

Staff sign in with the same Google client as the App, so no client secret or callback is needed. Set `ADMIN_EMAILS` to a comma-separated list of addresses; an unset list disables staff sign-in. Open `/v1/admin/auth/google`, sign in, and use the returned 15-minute token. The API grants every staff permission to a listed, verified Gmail or Google Workspace address, and rejects other addresses. Removing an address stops new sessions; set `disabledAt` on the staff identity to cut off a current one. The production page is `https://tallylane.resonance.io.vn/api/v1/admin/auth/google`. The page's origin must be listed under the client's **Authorized JavaScript origins** in Google Cloud.

Apple provider-shaped testing accepts emulator issuer and keys only in the test environment on loopback. The emulator harness can exchange a synthetic Apple authorization code, register through the built API and exercise revocation against the emulator directly. That test leaves Apple production credentials and deletion-provider cleanup as independent checks. [Emulator harness](../../Tools/IdentityEmulation/README.md)

## Supported deletion acceptance

The local synthetic staff permission `verify_support_case` allows an audited verify or deny command. A verified case remains eligible for at most 24 hours and never outlives its original seven-day expiry. The App prepares a receipt-bearing deletion using the support reference and sends an explicit confirmation with a newly issued `support_deletion_confirm` proof. Preparation and confirmation are scoped to the case and its exact opening binding. Confirmed deletion reuses the existing fence and cleanup worker.

This slice keeps verification restricted to synthetic staff while scoped assignment and live support procedures are pending. See the [milestone 5 plan](../../docs/plans/nestjs-api.md#milestone-5--support-execution-and-admin-operations) for the remaining Admin and deployment work.

## Local verification

Verified with Bun 1.5.0, native Prisma 8.0.1, and disposable PostgreSQL 17.12 on macOS. The workspace build, typecheck, lint, format check, contract initialization and verification, and OpenAPI regeneration passed. The full workspace test run passed 96 tests with 2 optional skips. The compiled API completed an in-flight request with a structured HTTP 503 during SIGTERM shutdown, and Swift 6.4.4 decoded the shared identity fixtures. Live providers, hosted infrastructure, and signed iOS builds are later verification targets.

The protected App account changes milestone passed 39 tests in two consecutive full runs, with the optional redaction model test skipped. Fresh migrations showed no schema drift. A seeded legacy migration preserved attributable sessions and revoked ambiguous ones. The HTTP suite exercised concurrent account changes, deletion receipt recovery, terminal cleanup failure, expired worker lease recovery, and a pre-deletion PostgreSQL restore. The compiled HTTP smoke test exercised linking and deletion. The generated OpenAPI matched the checked-in artifact, and Swift 6.4.2 decoded the lifecycle fixtures.

The 2026-12-30 Server account data and flag-only Bank Hub slice, including review-fix commits `72bbf86`, `f91aea0`, `9de5a23`, and the follow-up ORM serialization-retry fix on top (branch `docs/agent-threads-artifacts-plan`), was verified on macOS 27.3 (26C60), arm64, Xcode 27.3 (27C47), Swift 6.4.4, Bun 1.5.0, and PostgreSQL 19.0 in the disposable `tallylane-postgres-dev` container. The selected inputs mounted by `Tools/test-linux.sh` had 186 path/type/executable-bit/SHA-256 manifest entries with digest `ece71f31cf0c6c62b7b242e1603f17e65f9ccd882b551cb8b9bd7805a3ad7392`; the script ran locally in the pinned container with no cross-machine transfer. Host Swift 6.4.4 differs from the pinned Linux container Swift 6.4.3 (`Tools/ci-images.env`); shared package/catalog checks passed on 6.4.3 while app-only targets were tested with host 6.4.4, so no parity beyond those tested environments is claimed. These checks ran:

- `bun run --cwd packages/contracts build && bun run --cwd apps/api typecheck && bun run --cwd apps/api build && bun run --cwd apps/api lint && (cd apps/api && bun run openapi > ../../packages/contracts/openapi.v1.json)` passed, and OpenAPI regeneration produced no diff.
- `(cd apps/api && DATABASE_URL='postgresql://tallylane_test:tallylane_test@127.0.0.1:55432/tallylane_test?schema=public' bun run db:verify)` reported `storageHash 69c785820df086a9c7cacd40f94d9bbcb6f28d31f52ff9dda931945bb4b6da93` with no schema drift.
- `cd apps/api && TEST_DATABASE_URL='postgresql://tallylane_test:tallylane_test@127.0.0.1:55432/tallylane_test?schema=public' DATABASE_URL='postgresql://tallylane_test:tallylane_test@127.0.0.1:55432/tallylane_test?schema=public' bun --bun vitest run --no-file-parallelism test/account-data.integration.test.ts test/bank-hub.test.ts test/sepay.integration.test.ts src/sepay/sepay.service.test.ts src/sepay/sepay.normalize.test.ts`: 5 files, 29 tests passed (including account-deletion cascade coverage).
- Follow-up regression fix: `bun run --cwd apps/api typecheck && bun run --cwd apps/api lint` passed, as did `(cd apps/api && bun --bun vitest run --no-file-parallelism src/database-errors.test.ts src/sepay/sepay.postgres-store.test.ts src/http/api-error.filter.test.ts)` (3 files, 11 tests). The tests cover wrapped commit serialization/deadlock (`40001`/`40P01`), SePay unique-conflict retry (`23505`), ORM `cause`, `details.rollbackError`, driver `meta.sqlState`, and nested SQLSTATE mapping to HTTP 503. The full API suite with the same environment and `bun --bun vitest run --no-file-parallelism` passed 18 files (1 skipped, 19 total), with 122 tests passed and 2 skipped; `apps/api/vitest.config.ts` extends Vitest's default excludes with `dist/**` so compiled test copies from a prior build are not counted twice. The previously failing identity cleanup-race test now passes across five consecutive file runs: Prisma ORM wraps commit-time serialization failures in `RUNTIME.TRANSACTION_COMMIT_FAILED`, so the shared `sqlState` helper now reads nested SQLSTATE values for both identity and SePay retry loops.
- SePay Test Mode sandbox verification (2026-12-31) [V]: using the browse MCP on `my.sepay.vn` Test Mode only (Live untouched), created sandbox bank account `0000000001` (MBBank, individual) and an API-key webhook pointing to the local API's generated tunnel URL. A simulated incoming 123,000 VND transaction with content `TALLYLANE TEST INGEST 001` was delivered; SePay reported the webhook step successful, the connection `lastWebhookAt` updated, and `GET /v1/me/transactions` returned the normalized transaction (`providerTransactionId` `69381`, reference `SB3DCD75BD04D1`, direction `in`, amount `123000`, currency `VND`). Local guard checks also returned `success: true` for a SePay-shaped payload, treated a repeated provider id as an idempotent duplicate, rejected a wrong API key with 401, and returned the stored transaction in the feed. This is sandbox evidence only; Live/production webhook configuration and contract terms remain unverified.
- `./Tools/ios.sh build && ./Tools/ios.sh test --only-testing TallylaneTests/ServerAccountDataClientTests --only-testing TallylaneTests/ServerCacheTests --only-testing TallylaneTests/ServerAccountDataModelTests --only-testing TallylaneTests/LocalizationTests`: 19 tests passed on the "Tallylane Verify iPhone 20261206" simulator, covering persisted stale marking and clearing, invalidation failure surfacing, tombstone replay guarding, Sepay connection cache-failure ordering, stale-transaction preservation, empty-feed cursor persistence, and older-revision replay. Banner, feedback, and accessibility-size stacking changes were reviewed in source for both iPhone and iPad device families; no iPad simulator run was performed.
- `./Tools/test-linux.sh` in the pinned Linux arm64 Swift 6.4.3 container: 190 shared-package tests, 1 release-filter test, and 2 portable catalog tests (`FixtureCatalogTests`, `LocalizationCatalogTests`) passed. This does not cover the app-only iOS tests.

No Live SePay/bank calls, real-money transfers, production account registration, physical-device runs, Release-build sign-in, or owner UI review were performed; most prototype screens remain unwired to the account-data write API, and Bank Hub stays unverified/disabled. SePay Test Mode sandbox resources were created for the local webhook run described above.

The staff access and deletion support milestone passed 53 tests with the optional redaction model test skipped. A fresh schema and a seeded Milestone 2 upgrade showed no schema drift. The upgrade preserved an App account, its sign-in binding and active session, and its prepared deletion. HTTP tests exercised concurrent case opening, unlinking and cancellation, exact binding checks after relinking, separate staff credentials and permissions, and case access after restore. A PostgreSQL lock test held the audit insert open and verified that self-service confirmation waited for the audit transaction. An injected audit failure returned 503 without case details. The compiled API exercised authorized and unauthorized staff lookups, checked operational log fields, and drained on SIGTERM. The generated OpenAPI matched the published artifact, and Swift 6.4.2 decoded the support fixtures.

## Local deletion recovery drill

The recovery command is compiled with the API. Export confirmed deletion evidence
from the authoritative synthetic database after stopping writes and keep the file
outside the backup being restored. Keep the printed SHA-256 digest with the
protected restore instructions. Use a fresh file path for each export.

```sh
bun dist/deletion/recovery-command.js export /path/to/restricted-deletions.json
```

Point `DATABASE_URL` to the restored database, set `DELETION_RECOVERY_MODE=restore` and `DELETION_RECOVERY_DIGEST`
to the digest from the trusted export, and keep the usual local synthetic
configuration. The API returns 503 for readiness and business routes while that
digest is missing or unreconciled. The restore must boot with this setting before serving
any traffic.

```sh
bun dist/deletion/recovery-command.js reconcile /path/to/restricted-deletions.json
```

After reconciliation, confirm readiness, session revocation, and cleanup state.
Keep the original snapshot and the evidence scoped to the disposable drill.
This runbook covers local synthetic recovery. Production evidence collection,
retention, restore authorization, and live provider cleanup require their own
acceptance checks.

The worker uses the deletion step rows as the durable queue. Nest's transactional
outbox was evaluated as a transport relay with a Prisma transaction adapter.
This milestone's work is local and the same step rows must expose receipt
status, order account data cleanup after prerequisites, and participate in
restore reconciliation. Using the relay here would also require maintaining
and synchronizing a separate message lifecycle with those rows.
[NestJS transactional outbox](https://docs.nestjs.com/reliability/outbox)

## Remaining API staging surfaces

- Operations exposes assigned support cases, case-scoped provider summaries, incident records, server build and dependency status, separate audit grants, and versioned rollout actions. Use Swagger's named staff permissions. Set `API_BUILD` to the deployment identifier and `ROLLOUT_ALLOWED` to the approved capabilities. Capability changes need the current revision and expire after at most 60 minutes. The public capability read defaults to disabled. Hosted ingestion also observes the server gate.
- Configure the diagnostics Worker using its [free-stage handoff](../../Tools/DiagnosticsWorker/README.md). The internal maintenance endpoint uses its own `MAINTENANCE_SERVICE_SECRET`. It performs bounded retention work, including expired sign-in challenges, sessions, links and unconfirmed deletion requests, and shares the local deletion worker when running a synthetic proof fixture. Confirming an account deletion runs its steps at once; the daily Vercel Cron in `vercel.json` calls the same route with GET, retries failed steps and needs `CRON_SECRET` on the project. Deployed deletion and restore-from-backup reconciliation remain unverified.
- The optional hosted-sync prototype uses a loopback S3 fixture only. The client supplies ciphertext capped at 256 KiB per version, an idempotency key and a base revision. A stale edit creates a conflict version. Send the selected ciphertext with `X-Resolve-Conflict` and the current base revision to explicitly resolve a candidate. The feed returns at most 100 changes per page. Tombstones block old versions and offline writes. The prototype uses a 128-upload limit per account. Hosted destination changes, trusted-device enrollment, live R2 and backup retention need further acceptance.

## Vercel and Neon

Clients reach the production API at `https://tallylane.resonance.io.vn/api`. The landing project rewrites `/api/*` to `https://tallylane-api.vercel.app` (`apps/web/vercel.json`), so set `API_PUBLIC_URL` and the TestFlight `TALLYLANE_API_BASE_URL` variable to the proxied address.

The `tallylane-api` project uses Vercel's NestJS preset with `apps/api` as its Root Directory. Files outside the Root Directory are included so Vercel can install Bun workspaces from the root lockfile and build the local `@tallylane/contracts` dependency. The Build Command compiles the API and applies the checked-in Prisma migrations. The native Neon integration injects the pooled `DATABASE_URL` for the application and the unpooled `DATABASE_URL_UNPOOLED` for Prisma CLI.

Vercel Production tracks `main` and uses the `tallylane-api-db` Neon project. Git Preview builds are limited to open pull requests and use the separate `tallylane-api-preview-db` Neon project. The Marketplace connection requests a database branch for each Preview Git branch. Keep Vercel Authentication enabled on Preview and use a Neon database whose source branch contains synthetic data only. Vercel Production maps to API Production and Vercel Preview maps to API staging, where protected Swagger can be enabled. The hosted pool permits up to two PostgreSQL connections per API process.

On 2026-12-13, Vercel installed directly from the workspace lockfile, built NestJS with the Bun runtime and deployed the function in Singapore. Neon Free in Singapore applied all 13 Prisma migrations through the native integration. The Production domain returned HTTP 200 on `/health`, `/ready` and `/v1/capabilities`. All three capabilities were disabled. Unauthenticated Admin service status returned 401 and the Production Swagger document returned 404. The standalone Vercel bundle also served authenticated Swagger UI, CSS, JavaScript, JSON and YAML on loopback.

The API rejects an explicit `API_ENV` value that conflicts with its Production or Preview target. The Git build rule skips revisions without the API's Vercel configuration and previews without a pull request ID. PR #62 verified cancellation before the PR opened, isolated Neon Preview migrations and readiness, and authenticated Swagger parity. [PR #62](https://github.com/xirothedev/tallylane/pull/62)

The API's [Vercel ignore script](scripts/vercel-ignore-build.sh) skips the build when the API, its shared contracts, and the root dependency and build configuration are unchanged. It compares against the last successful deployment on that branch. A pull request's first Preview uses its merge base with `main`. When the build environment omits the pull request ID, the script requires GitHub to report an open pull request for that exact commit. When Git history cannot be compared safely, the build proceeds. Vercel can record a cancelled deployment for a skipped build. [Ignored Build Step](https://vercel.com/kb/guide/how-do-i-use-the-ignored-build-step-field-on-vercel)

[Vercel monorepos](https://vercel.com/docs/monorepos) · [Pull-request-only previews](https://vercel.com/changelog/pull-request-only-preset-now-available-for-preview-builds) · [Vercel-managed Neon integration](https://neon.com/docs/guides/vercel-managed-integration)

### Production rollback rehearsal

On 2026-12-13, Vercel Instant Rollback moved the Production domain from `52228ef` to the previous deployment at `dd92526`. Promoting `52228ef` recovered the original domain mapping in 23 seconds from the start of the rehearsal. The Production dashboard and CLI confirmed the restored deployment. On both versions, `/health`, `/ready`, and `/v1/capabilities` returned 200, with all three capabilities disabled. The unauthenticated Admin service-status endpoint returned 401 and `/docs/openapi.json` returned 404. During the initial preflight the first readiness call returned 503 and a separate capabilities call returned 500. The switching run passed with a successful readiness check before the capabilities call. The rehearsal moved Vercel aliases while the database and migrations stayed in place. [Restored deployment](https://vercel.com/xirothedev/tallylane-api/8AuBuFKGGbGsrCkCAjyYCnaf3JVK) · [Rollback checkpoint](https://vercel.com/xirothedev/tallylane-api/D3Twyc8bXuc6wLGQF6odFxUx2Hms) · [Vercel rollback and promotion](https://vercel.com/docs/instant-rollback)

### Database role acceptance

Three independent logins passed a synthetic PostgreSQL 17 rehearsal on 2026-12-13.

| Role      | Verified privileges and behavior                                                                                                                                                                                                           |
| --------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Runtime   | Uses the API schema and reads or writes its application tables. Reads the deletion recovery marker. PostgreSQL denied DDL, reads of the Prisma migration ledger, writes to the recovery marker, and switching to either privileged role.   |
| Migration | Owns the API schema and its objects, including the migration ledger. Applied the 12 migrations after bootstrap without database-wide `CREATE`. The ledger showed 13 applied migrations and Prisma reported no schema drift.                |
| Recovery  | Can export deletion evidence and reconcile it on a synthetic snapshot with narrowly scoped grants. PostgreSQL denied DDL, reads of staff sessions and the migration ledger, deletion of account rows, and switching to the migration role. |

The first checked-in migration contains `CREATE SCHEMA IF NOT EXISTS public`, which requires database-wide `CREATE` even when `public` already exists. For a fresh database, use the bootstrap owner to apply that migration, record it in Prisma and assign ownership of the API schema objects and migration ledger to the migration role. On the existing Neon Production database, all 13 migrations are already recorded. A separate migration role would need ownership of the existing API schema objects and ledger before it runs future migrations. [PostgreSQL schema privileges](https://www.postgresql.org/docs/17/sql-createschema.html)

The compiled recovery command rejected an invalid digest, accepted the trusted export idempotently, revoked the restored session, fenced the account and its sign-in binding, and queued three cleanup steps. The runtime API returned 503 before reconciliation and 200 afterward. The command is currently restricted to local synthetic databases. The Neon integration supplies pooled and direct URLs through the same native connection. Production acceptance still requires separate authentication for runtime, migration and recovery, with migration and recovery credentials absent from the web function, followed by privilege checks on Neon. [Native integration variables and connection settings](https://neon.com/docs/guides/vercel-managed-integration#environment-variables-set-by-the-integration)

## Retired free staging verification

The Supabase Free sandbox used the dedicated `tallylane_api_staging` schema. Its migration login could create objects inside that schema. The API login had schema usage and read/write access to the 20 application tables. Both logins lacked database-wide CREATE, and the API login could neither create schema objects nor read the migration ledger.

The API supports a provider CA certificate in `DATABASE_CA_PEM`. With a CA override, omit TLS options from `DATABASE_URL` so the explicit TLS settings verify the server certificate and hostname.

The sandbox applied all 13 checked-in migrations. Prisma CLI on the test host rejected the pooler's certificate. Staging used the certificate-verified PostgreSQL driver to apply the migrations in a transaction and record their original checksums in Prisma's ledger. The bootstrap skipped the existing `public` schema declaration. A second run found all 13 entries complete. The compiled Prisma client verified database access with the restricted API login.

The owner then retired the Vercel staging project, Supabase schema and two logins, and Cloudflare staging Worker and D1 database. The [Worker handoff](../../Tools/DiagnosticsWorker/README.md) records the hosted diagnostics smoke check with a compiled loopback API.

## Account limits and paging

Each account may keep 10,000 live records, 100 MB of stored record payloads, 200 MB of attachments and 10,000 typed transactions. A write past a limit returns `403 QUOTA_EXCEEDED`; shrinking and deleting still work. The values are in `src/account-data/limits.ts`.

Record and typed-transaction lists take `cursor` and `limit` (at most 100) and return `next`, ordered by id. The change feed returns `hasMore`. A page also ends at about 3 MB, so follow the cursor instead of counting items. The feed keeps only the latest change of each record.
