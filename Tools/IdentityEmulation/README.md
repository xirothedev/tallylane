# Synthetic identity emulator checks

The manually dispatched GitHub Actions workflow
`.github/workflows/identity-emulators.yml` installs the pinned
[`vercel-labs/emulate`](https://github.com/vercel-labs/emulate) package and
checks the discovery and signing-key endpoints of its Apple and Google
emulators on loopback. Inputs are synthetic, including the identically named
email and fake client secret. The dependency is Apache-2.0; its transitive
dependency licenses and security require continuing review. The workflow uses
no GitHub secrets or hosted Supabase project credentials.

This is an emulator smoke check only: it does not exercise Tallylane,
Supabase, OAuth sign-in, identity linking, provider production behavior or
account recovery. It cannot satisfy the managed identity acceptance contract.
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
