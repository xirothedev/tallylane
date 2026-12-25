# Synthetic identity emulator checks

The manually dispatched GitHub Actions workflow
`.github/workflows/identity-emulators.yml` installs the pinned
[`vercel-labs/emulate`](https://github.com/vercel-labs/emulate) package and
checks the discovery and signing-key endpoints of its Apple and Google
emulators on loopback. Inputs are synthetic, including the identically named
email and fake client secret. The dependency is Apache-2.0 and the pinned
transitive packages are MIT or ISC; the review below records the advisory and
runtime checks and their limits. The workflow uses no GitHub secrets or hosted
Supabase project credentials.

This is an emulator smoke check only: it does not exercise Tallylane,
Supabase, OAuth sign-in, identity linking, provider production behavior or
account recovery. It cannot satisfy the managed identity acceptance contract. The web CI job also runs the optional compiled API integration below.
Do not configure the hosted development project or production Apple/Google
credentials to use these endpoints. Never supply actual users or secrets to
the emulator.

The workflow is manual so adding this configuration does not run it. On
2026-12-08, the two smoke checks ran locally on macOS arm64 with Node 22.23.4
and `emulate` 0.15.0. The initial run failed both checks because the emulator
advertised `localhost` while the harness required `127.0.0.1`. The harness
then accepted either loopback spelling, explicitly sent requests to IPv4
loopback with redirects disabled, and the rerun passed both checks. Neither
run exercised GitHub Actions or Supabase. Any later integration test needs
its own verification and evidence. The workflow uses a GitHub-hosted runner,
not the existing self-hosted Linux runner. Dependency installation needs
registry access; emulator requests are restricted by this check to loopback.

## Dependency and runtime review (2026-12-09)

Checked on macOS arm64 with Node 22.23.4 and npm 10.9.9 (the toolchain
the workflow used on 2026-12-09; it now runs Bun), installing only into a fresh
temporary directory with a fresh `HOME` and an ignored-scripts install.
Commands: ignored-scripts install, the full dependency tree, the audit JSON,
the test suite, an instrumented test run wrapping `fetch`, `http(s).request`
and `net.connect`, `git ls-remote` for the action tags, and a script comparing
every workflow's `uses:` entries with `actions.lock`.

- Licenses: `emulate` 0.15.0 is Apache-2.0; `commander` 14.0.3 is MIT;
  `picocolors` 1.1.1 and `yaml` 2.9.1 are ISC. Each package ships its LICENSE
  file, and `emulate` also ships `THIRD_PARTY_NOTICES.md` for Hono (MIT).
- Integrity: every `sha512` in the lockfile matches the public npm
  registry metadata for the pinned version. The registry lists a SLSA
  provenance attestation for `emulate` 0.15.0; it was not independently
  verified. The registry returned no attestation metadata for the three
  transitive packages.
- Advisories: The dependency audit reported zero known vulnerabilities for the four
  packages. This is a scan of registry advisory data, not an independent
  source security audit.
- Runtime network: the instrumented run showed only loopback connections to
  the emulator's own `127.0.0.1` port. The emulator binds loopback by default
  and the test passes `hostname: '127.0.0.1'`; the Apple/Google service
  sources contain no outbound request code, and the synthetic seed configures
  no webhooks or upstreams. The workflow declares no
  `secrets` or `env` entries and only `contents: read`, and the fixtures
  contain no real credentials. The install reaches the npm registry and
  `setup-node` may download Node; the smoke test itself does not.
- Actions: the pinned `actions/checkout` SHA equals tag v4.2.2 and the
  `actions/setup-node` SHA equals tag v4.4.0 (`git ls-remote`); `actions.lock`
  matches every workflow's references, and its owner/repository IDs match the
  public GitHub API. Both are immutable SHA pins. The checkout pin is older
  than the v7.0.1 used elsewhere, but a newer version alone is not evidence of
  a vulnerability.

Limits: this does not audit the emulator's full source or bundled services, does
not detect unknown or unreported vulnerabilities, and did not run the workflow
on GitHub Actions or Linux. The network instrumentation sees JavaScript-level
calls, not a kernel-enforced boundary. No real provider identities, credentials
or financial data were used.

## Bun migration (2026-12-09)

The package manager and test runner are Bun: `bun.lock` replaces
`package-lock.json` (migrated from it, so the `sha512` integrities are
unchanged), `identity-emulators.test.mjs` imports from `bun:test`, and the
workflow uses `oven-sh/setup-bun` with `bun install --frozen-lockfile
--ignore-scripts` and `bun test`. The dependency set is unchanged (`emulate`
0.15.0 with the same transitive versions), so the license, advisory and
runtime review above still applies to it. Locally verified on macOS arm64 with
Bun 1.4.6: `bun test` passed both emulator checks (2 tests, 20 expectations).
The workflow was not re-run on GitHub Actions.

## Compiled API integration

Build the workspace and apply the API migrations to disposable PostgreSQL. Run
`bun test` from this directory with `TEST_DATABASE_URL` pointing at that database.
The Apple test obtains an authorization code and signed ID token from the
loopback emulator, registers through the compiled API, reads the App profile,
rejects replay, and revokes the provider fixture refresh token. Revocation here
exercises the emulator endpoint directly. Live Apple and the API's account
deletion provider cleanup have separate acceptance checks.
