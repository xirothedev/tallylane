# MVP test evidence and open gates

Date: 2026-12-08. These checks use synthetic inputs and do not authorize real
financial data or a production release. A passing fake, Simulator, or CI smoke
check does not establish equivalent behavior on a managed provider or device.

## Identity emulator harness

The two Apple/Google emulator discovery and signing-key smoke checks in
`Tools/IdentityEmulation` initially failed on macOS arm64, Node 22.23.4, and
`emulate` 0.15.0: the emulator advertised `localhost` while the harness
expected `127.0.0.1`. The harness was corrected to accept the two loopback
spellings, explicitly send requests to IPv4 loopback, and reject redirects.
The rerun passed both tests. This was a local test, not a GitHub Actions run;
it did not test OAuth login, Tallylane, Supabase, provider account linking,
production credentials or recovery. See `Tools/IdentityEmulation/README.md`.

## Interrupted app unit run

A full `TallylaneTests` iPhone Simulator run was interrupted by a server
restart before an outcome was available. The result bundle at
`LocalExports/MVPUnit-882FCCF7-D8C6-4D18-97F3-F41B8DA11EB1.xcresult` lacked
its `Info.plist` and could not be read as a result; it is not a pass. The log
and incomplete result remain untouched. A later run needs its own results and
input manifest. No real device or financial data was involved.

The retry on the iPhone 18 Pro iOS 27.0 Simulator (arm64), Xcode 27.0,
executed 197 app unit tests: 196 passed, one skipped, zero failed. The skipped
`testSyntheticProtectedDirectoryAndSQLiteSidecarsHaveProtectionMetadata`
reported unavailable protection metadata; it is not a Class C or SQLite
sidecar pass. The input manifest SHA-256 before and after was
`8772bc971b223208eac8bda7d73fa0832159c80538ee3c843a5088eac8eac5c5`.
Result: `LocalExports/MVPUnitRetry-5E2BFE1A-0611-4454-91E9-E5AC21AF48F4.xcresult`.
The wrapper shell then exited with an error because `status` is read-only in
zsh; the Xcode log says `TEST SUCCEEDED` and the result bundle independently
reports the counts above. No UI tests or physical-device tests ran in this
unit-test invocation.

After the draft guards, Release-test scoping, and SQLite rollback test were
added, the full Debug app unit selection executed 207 tests: 206 passed and
the same protection-metadata test was skipped. The before/after source input
manifest was unchanged at SHA-256
`1fb21f51e4c96f66efa24b82fd1d0f92e62f4b17ea09efb9b966fd2c560cb261`.
Result: `LocalExports/MVPDebugFinal-EE4D8F60-52DA-4971-8E1E-261421784347.xcresult`.
This later run did not include UI tests or physical-device tests.

## Synthetic manual-entry draft identity

A targeted regression test for an unsaved entry incorrectly supplied with a
different saved draft's identifier failed on iOS Simulator: the acceptance did
not throw, the unrelated draft disappeared, and a completed record was added.
The failing result is
`LocalExports/DraftIdentityRed-8698CCCB-CF31-4708-B46B-0C18F8848A98.xcresult`.
Xcode also timed out collecting simulator diagnostics after reporting those
assertions; the observed assertion failures are distinct from that timeout.
This is the DEBUG-only in-memory prototype, not the production ledger.
After binding the saved-draft identity to the preview, the targeted manual
entry suite passed 21 tests on the same iPhone Simulator, including the new
regression and existing saved-draft completion cases:
`LocalExports/DraftIdentityGreen-0DA684D4-D0EC-4A62-B264-A31B02F92AB8.xcresult`.
The fix applies to ordinary preview acceptance only; duplicate-review paths,
changes to a saved draft after preview, persistence, concurrent writes, and
production data need separate checks. No UI test ran in that checkpoint.

A separate regression test reproduced the same unrelated-draft removal when
choosing “add separately” in synthetic duplicate review:
`LocalExports/DuplicateDraftRed-81E5A600-6B4E-4860-B440-5797BF93A52B.xcresult`.
It observed no rejection, removal of the unrelated draft, and an extra
completed record. Duplicate overwrite and saved-draft changes after preview
remain separately unverified at that checkpoint.

After binding the draft identifier to the duplicate-review state and checking
it before adding separately, 22 synthetic manual-entry tests passed on the
same Simulator, including both unrelated-draft regression cases:
`LocalExports/DuplicateDraftGreen-CF9EC40F-897B-43AA-8844-37D98498F5DF.xcresult`.
This is an in-memory policy check, not an end-to-end persistent ledger test.

The separate duplicate-overwrite regression also failed before its fix: the
unrelated draft disappeared and the existing record gained a new revision
despite the mismatched draft ID
(`LocalExports/OverwriteDraftRed-2CF26C03-DE3F-4A1A-9197-E025DC9940E1.xcresult`).
After binding that ID to the overwrite preview, 23 manual-entry tests passed
on the iPhone Simulator
(`LocalExports/OverwriteDraftGreen-E6BFA172-5C89-4958-B272-20FAD374276C.xcresult`).
This result does not yet establish behavior when the same saved draft changes
after preview, or exercise the UI or production persistence.

An additional ordinary-preview regression test subsequently demonstrated that
updating the same saved draft after a preview did not prevent the old preview
from consuming it (`LocalExports/StaleDraftRed-269A0ECA-41F0-4327-9F5A-DC58B8F8EC61.xcresult`).
A revision-binding fix for this DEBUG-only path was subsequently verified;
the duplicate-review equivalents still need independent tests.
The first verification attempt failed at compilation because the revision
check was placed in the wrong preview branch; no tests executed in that
attempt (`LocalExports/StaleDraftGreen-3200A8AB-0A40-4752-B566-45D377566C73.xcresult`).
After correcting it, 24 synthetic manual-entry tests and nine synthetic model
suggestion-gate tests passed on the iPhone Simulator
(`LocalExports/StaleDraftRetry-27C90D08-B744-4865-82F3-70F1931A790D.xcresult`).
The model tests used scripted clients and did not perform inference.

The equivalent changed-saved-draft test for duplicate “add separately” failed
before a fix (`LocalExports/DuplicateRevisionRed-728594A7-6C55-433A-AAE7-323E28E347EC.xcresult`):
the newer saved draft was removed and an additional record created. After
binding the duplicate-review decision to the saved revision, 25 manual-entry
and nine scripted model-gate tests passed
(`LocalExports/DuplicateRevisionGreen-93B21984-05BC-4BED-B1F2-F6A6C308263F.xcresult`).
No real user data was used; the overwrite decision is a separate path.

The corresponding overwrite regression also failed before its revision guard:
the newer draft disappeared and the existing record was changed
(`LocalExports/OverwriteRevisionRed-41F2B8E7-C3D9-4C3E-B307-32E1FAB5C174.xcresult`).
After the guard, 26 manual-entry tests and nine scripted model-gate tests
passed (`LocalExports/OverwriteRevisionGreen-3575AA98-C487-4141-9BF7-DAFFBE0F09BC.xcresult`).
These are DEBUG-only in-memory experiments; successful checks cannot establish
cross-process or durable concurrency. Later selected UI tests and a full unit
rerun are separate evidence.

The subsequent iPhone Simulator run executed 206 app unit tests (205 passed,
one protection-metadata test skipped) and three selected UI tests (three
passed), with zero failures. The UI tests covered saving/reopening/completing
a draft, adding a possible duplicate separately, and confirming an overwrite.
The source/test input-manifest digest was unchanged before and after:
`b2e5d303a189277e79e5e3d59859296f228418a337cea656d3f1d081a1c3d108`.
Result: `LocalExports/DraftIntegration-B839A96C-745F-4A6F-AD5E-E4F7A5E1E452.xcresult`.
No device, live model, real identity service, persistent draft, or production
data was involved. Matching inputs, expected mode, and concurrency in an actual
persisted ledger still need separately designed tests.

## Release unit coverage

The first full Release Simulator run executed 72 tests: 71 passed, one failed
(`LocalExports/MVPReleaseUnit-3F1BE200-7109-4AB2-89D3-A384C8A3686F.xcresult`).
The failing positive synthetic-storage metadata test assumed Debug storage
could create a directory; Release intentionally rejects the entry point before
touching the filesystem, so its attempt to read that absent directory failed.
The separate Release test for rejection before filesystem mutation passed.
The positive metadata test is now scoped to Debug, where it remains present
and previously skipped on Simulator for unavailable protection metadata. This
does not establish physical-device protection, and a new Release run must be
recorded independently. Input-manifest SHA-256 before and after the failed run:
`403b2f5852c894a7c63002097d9657e446054949770beb0d30a36c3d130f3503`.

After that scope correction, the full Release app unit selection passed all
71 tests with zero skips on the iPhone Simulator. Input-manifest SHA-256 before
and after was `e5d660a1e102c5a5b59157d2348a44fb85f6c68673e3f00d93d117375ccb21fb`;
result: `LocalExports/MVPReleaseRetry-C4A263A6-79F1-46DF-8F8D-82CB52FE096F.xcresult`.
Release was built with `ENABLE_TESTABILITY=YES`; Debug-only experiments were
not part of this run. Some negative protected-open tests can be satisfied by
the Release entry-point guard itself and therefore do not establish that the
Debug filesystem validation paths ran. This is not production storage proof.

The later full Release app unit run, after the synthetic rollback test was
added and formatting of the touched test code adjusted, passed 72/72 with no
skips (`LocalExports/MVPReleaseFinal-3A925C0C-D8AB-40DF-B12F-35C0BABB89E5.xcresult`).
Its before/after source input manifest SHA-256 was
`1fb21f51e4c96f66efa24b82fd1d0f92e62f4b17ea09efb9b966fd2c560cb261`, the
same selected source snapshot as the final Debug unit run. `ENABLE_TESTABILITY`
was enabled, and the same Release/production scope limitations apply.

The existing `testFailedRevisionInsertRollsBackCurrentValue` now rejects its
empty origin before writing, so that case alone does not test rollback after a
revision insert failure. A new test injected a synthetic SQLite trigger that
aborted the revision insert after the current-record update began, then
confirmed the current value, version, history and total were unchanged, both
before and after removing the test trigger and reopening the test database.
The new Debug Simulator test passed; the separate Debug protection metadata
test remained skipped for unavailable metadata:
`LocalExports/LedgerAtomicity-3FABE531-A587-4483-AB1A-F75DBA191B8B.xcresult`.
This fault injection is not crash, power-loss, or physical-device evidence.

## Formatter tooling

The host's Xcode-bundled Swift formatter rejected the repository's existing
`.swift-format` with `missing key orderedImports.shouldGroupImports`. An
untracked temporary configuration adding the current formatter's documented
default allowed diagnostic linting; it does not change the repository's rules
or prove compatibility with the Linux CI formatter. With that temporary
configuration, `LedgerRepositoryTests.swift` passed strict lint after the
scoped test formatting, while other pre-existing synthetic draft files still
reported formatting findings. No project-wide autoformat was performed. The
warning-free repository-wide formatting remains unresolved.

On the same source tree, the CI-pinned Swift 6.3.2 image was also run locally
on Linux ARM64 with the repository's actual configuration and recursive CI
arguments, in a network-disabled, read-only container. It exited 0 but emitted
485 lines of warnings (`LocalExports/MVPFormatLinux-792CD15D-2E52-4888-9E79-124CFF608843.log`).
CI's command does not pass `--strict`, so exit 0 is not a warning-free lint
result. This is neither an x86 CI run nor a baseline attribution of warnings.

## Local Linux portable checks

`Tools/test-linux.sh` ran locally in the cached Swift 6.3.2 Linux ARM64 image:
38 portable package tests and one source-catalog test passed, with no failures
reported. The before/after input manifest SHA-256 was
`dac2828841880f3f270a31cffa952a712b2dc18840a25055d1bc1d270f9e41a6`;
log: `LocalExports/MVPLinuxPortable-3730B9B9-90FB-4CED-80AF-702CFE4F8B33.log`.
App-only tests excluded by conditional compilation or package membership,
iOS integration, physical-device behavior and Linux x86 CI were not covered.

## Synthetic corruption and deletion snapshot checks

On the iPhone Simulator, four selected Debug tests passed: the two existing
synthetic recovery checks and two new checks. One changes a single synthetic
record's encoded value to invalid bytes and verifies that totals fail rather
than return a partial amount, including after reopening the repository. The
other snapshots a database *after* a deletion and verifies its tombstone is
present and blocks recreation with that ID; the source remains unchanged.
Result: `LocalExports/RecoveryBoundaries-49B9B9FE-903C-4E5A-A1AA-8EC0C2E66D81.xcresult`.
The before/after selected input-manifest SHA-256 was
`aa502c03fe8122aebebd2f5098a4ff61e00b557b77c9392cfae298cba4da9de9`.

These tests do not implement or verify restore conflict handling. In
particular, a snapshot made before deletion does not contain a later
tombstone; these results do not show that restoring it would avoid resurrecting
a record. The simulator tests use synthetic arbitrary-path databases, not the
protected storage boundary, encrypted backup, physical-device protection,
or cloud recovery.

Subsequently, full app unit selections on the same Simulator and selected
source snapshot ran sequentially: Debug executed 209 tests (208 passed and
the protection-metadata test skipped), while Release passed 73 tests without
skips. Release used `ENABLE_TESTABILITY=YES`; the synthetic backup tests are
DEBUG-only. The before/after selected input-manifest SHA-256 was unchanged at
`aa502c03fe8122aebebd2f5098a4ff61e00b557b77c9392cfae298cba4da9de9`.
Results: `LocalExports/RecoveryFull-BBF70BE8-52A3-4D2C-A004-DCCABFEAF28C-Debug.xcresult`
and `LocalExports/RecoveryFull-BBF70BE8-52A3-4D2C-A004-DCCABFEAF28C-Release.xcresult`.
Neither run included UI tests or physical-device tests.

## Linux offload availability

The machine registry reported `homelab` online, but the shell tool refused
execution because its worker did not support output-file; an SSH hostname
fallback could not resolve `homelab`. No source, secrets, or fixtures were
transferred. Linux execution remains unverified at this checkpoint; this
finding does not establish a failure in the app or in Linux test code.

## Production blockers

The subsequent repository URL Release guard and its Simulator regression
results are documented in `docs/adr/0003-local-ledger-storage.md`. It blocks
the synthetic URL initializer in non-DEBUG builds, rather than establishing a
protected production repository.

Real financial storage, encrypted cloud sync, recovery and account-linking
enforcement remain unverified. `LedgerRepository(url:)` now has its own
non-DEBUG rejection before opening SQLite; its verification is separate from
the earlier synthetic-storage guard. Its DEBUG arbitrary-path
implementation remains unprotected and synthetic-only. Google is enabled in a
development sandbox; this is not evidence that
automatic identity linking obeys the original-provider approval policy.
Apple provider credentials remain unconfigured. Class C, sidecars and locked
states require the evidence and separate permissions described in the storage
ADR and device findings. Foundation Models benchmarks and suggestion gates
are experimental and do not confer authority on model output. Background
execution, actual notification delivery, compliance and App Store readiness
remain separate release gates.
