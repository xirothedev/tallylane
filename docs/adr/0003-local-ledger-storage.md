# Local-only ledger repository foundation

Retired on 2027-01-01 by [ADR 0029](0029-require-sign-in-and-network.md): the local ledger is removed and transactions are kept on the server.

## Decision

Use GRDB.swift 7.12.1, pinned to its exact release, for the first local SQLite ledger repository. GRDB is MIT-licensed and supports the target iOS version. Its synchronous database queue groups the current record and revision writes into one SQLite transaction. The repository is not connected to the UI or real user data.

SwiftData is a viable native alternative and can explicitly disable CloudKit, but its default configuration may discover a CloudKit container and this slice needs explicit database transactions and schema checks. Direct SQLite is local and transactional but requires more custom connection and transaction handling. GRDB supplies those features and a migration facility, without introducing a remote service or an iCloud schema. The dependency's privacy manifest declares no tracking or collected data; this is not a full independent security audit.

## Schema and limits

The initial schema uses SQLite `user_version = 1` and creates current records, before/after revisions, and minimal deletion tombstones in a single write transaction. It rejects unknown schema versions and refuses to adopt an unrelated unversioned database; no automatic destructive migration is configured. A future schema change must add and test an explicit non-destructive migration, including upgrade and rollback/recovery tests. No historic production ledger exists or is migrated by this slice.

The opt-in Debug transaction editor adds schema v4. Editor-only metadata such as notes and incomplete drafts lives beside the ledger's current values and revisions. Explicit completion commits the record and consumes the draft in one transaction. Corrections preserve the transaction identity and pair each ledger revision with the corresponding editor snapshot. Delete-all removes those snapshots with the transaction and its history. A stale draft revision or transaction version aborts the write. A malformed or incompatible database fails closed.

The `-prototype-durable-ledger` launch argument selects this path for synthetic QA. Dedicated Simulator stores exercise SQLite durability without claiming platform data protection. Signed Debug builds use the protected `LedgerStorage` path. Release still rejects ledger access before opening the file.

For synthetic testing only, DEBUG builds migrate the known v1 schema transactionally to v2 for pending-review snapshots and candidate links, then to v3 for manual reviews, individually owned observations and possible-match links. The DEBUG initializer rejects unexpected table definitions, extra tables, views, triggers, custom indexes, and unknown schema versions. Non-DEBUG builds retain v1 behavior and reject v2 and v3 (superseded by the Release guard below, which rejects every URL in non-DEBUG builds); this is not a production migration or a real-data persistence decision. Synthetic v1 and v2 fixtures were migrated and reopened; v3 migration failures injected after each DDL statement and the version change rolled back to v2. Production device behavior and upgrade across a shipping schema remain unverified.

Only current records feed totals. The repository retains history on request, or logically removes its revision rows on request; tombstones preserve only transaction identity for deleted-source status. SQLite deletion does not guarantee forensic erasure from pages, journals, WAL files, backups, or snapshots. Citation status is a repository primitive, not a completed result/citation UI. No duplicate matching, refund accounting, cloud sync, or exchange rates are implemented.

Before handling real financial data, establish and test the app-owned file location and iOS Data Protection class for the database and any SQLite journals/WAL/shared-memory sidecars, error handling without sensitive logs, backup and restore behavior, lock-state access, and deletion across copies. The current repository accepts a caller-provided URL and does not configure file protection or backup exclusion, so it must remain synthetic-only. SQLite is not an additional encryption layer; no secure-erasure guarantee is made. The local design does not enable iCloud synchronization; future opt-in sync requires a separate design.

## Synthetic storage experiment

### Production direction selected; release gates remain open

On 2026-12-08, the owner selected `FileProtectionType.completeUntilFirstUserAuthentication` (Class C) as the production design direction for locally stored financial data. This decision is separate from the earlier synthetic experiment's backup eligibility and does not authorize real data, a new physical-device installation, locked-device testing, migration, or changing existing files. The desired access after the first device unlock does not guarantee execution time, access before first unlock, or prompt background work. Verify protection and access failure behavior for the database, all SQLite sidecars and temporary copies, relevant key lifecycles, safe migration, backup/restore, and the actual production app container before opening the gate. Cloud encryption and recovery need their own design and verification. No decision here changes the prohibition on silently overwriting existing data or backups.

The owner selected normal device-backup eligibility and `FileProtectionType.completeUntilFirstUserAuthentication` (Class C). After the first device unlock following reboot, this class is intended to remain accessible during later locks; the first unlock is of the device, not the first launch of Tallylane. System backup can include iCloud Backup if enabled by the person and is distinct from separately opt-in app iCloud sync. Storage accessibility does not grant iOS background execution or guarantee schedules, Shortcuts delivery, post-reboot work, or operation after force-quit.

`LedgerStorage` remains a synthetic-only experiment using a `TallylaneLedger` directory beneath an application-support root. It selects Class C and checks the protection and backup eligibility metadata of the directory, database and known SQLite sidecars, returning a generic error without logging underlying paths or SQL. An exclusively created empty directory and database receive the selected attributes before SQLite can write data; unknown existing files and the earlier provisional Class A directory are not modified or silently downgraded. This is not a general-purpose race-safe filesystem boundary; a replacement race and the protection of sidecars created later remain unverified.

The iOS 27 Simulator did not return protection metadata for a newly created synthetic directory, so initialization failed closed and the positive database/sidecar metadata test was skipped. Directory inheritance, data protection before and after the first device unlock, backup/restore, and sidecar behavior on physical hardware are unverified. The arbitrary-URL repository initializer remains for synthetic tests and does not apply these controls. Nothing in the app opens this storage for real data; no production-readiness or physical-erasure guarantee follows from this experiment.

### Release guard for synthetic storage

The two synthetic-storage entry points `applicationSupportRoot()` and
`openSynthetic(in:)` now fail before filesystem access when built without
`DEBUG`. A selected iPhone Simulator Release test verified that both reject
and leave a preexisting synthetic marker unchanged:
`LocalExports/ReleaseStorageFixed-AFE9F92E-B290-4E8A-87EC-2AEFD4BFCDAE.xcresult`,
selected input-manifest SHA-256
`ccae6a2ee4eac0912a9436ba58a963a931562632828a5d1f187e3eda41b1be83`.
The first Release build failed in Xcode's shared SDK module cache; a retry in
an isolated build directory exposed a separate Release test compilation issue,
which was corrected before the passing selected test. Those failed attempts
are not passes. At that checkpoint the guard covered only those two entry
points: `LedgerRepository(url:)` was still available separately and did not
supply protected storage. The guard does not establish safe production
storage, protect arbitrary caller-created files, or verify any device or cloud
behavior. Keep all real-data release gates closed.

The corresponding selected Debug Simulator run passed 14 tests (eight
duplicate-review and six storage checks); the protection-metadata/SQLite
sidecar test was skipped because Simulator did not supply protection metadata.
Result bundle:
`LocalExports/DebugStorageGate-8BE7391C-B936-4361-817F-01254D035E1C.xcresult`;
selected input-manifest SHA-256
`ccae6a2ee4eac0912a9436ba58a963a931562632828a5d1f187e3eda41b1be83`.
The Release and Debug runs used the same selected source manifest. Skipping
the metadata test is not evidence that Class C or SQLite sidecars are
correctly protected on a device.

A further selected Release Simulator run passed three tests: the synthetic
storage rejection and two duplicate-review checks using unverified source
evidence. Its input manifest matches the preceding Release/Debug runs:
`LocalExports/ReleaseEvidencePolicy-5F52F66A-09C4-456D-AD3A-8300FDD0FB2F.xcresult`.
The DEBUG-only stable-identity replay test is intentionally not a Release
capability; the passing checks do not authenticate providers or establish a
production duplicate/replay contract.

### Repository URL Release guard

The URL initializer is now guarded separately: without `DEBUG`, it throws a
generic storage error before invoking the private initializer or opening
SQLite. No test-only build flag bypasses the guard. Debug still permits
arbitrary URLs for isolated synthetic fixtures and does not provide a safe
storage boundary for actual financial data. This intentionally does not add
a production ledger: opening the gate requires a separately designed and
verified protected implementation.

Before the guard, a Release test with synthetic paths demonstrated that a
missing database was created instead of rejected; the test also received a
schema error rather than the required generic storage error for an existing
synthetic database. The failed run is preserved as
`LocalExports/RepositoryReleaseGuardRed-EAF9A57D-987F-44FA-8481-83A6A4CDDB50.xcresult`.

After the guard, full Simulator unit selections ran sequentially with the same
selected input manifest (SHA-256
`1ebf87c4b8b731cb9a04f6a28eb9b89cd4898ed0af34f44b4664d8fe386f912f`):
Debug passed 208 tests and skipped one protection-metadata test; Release
passed 51 and skipped 23. The Release guard test passed for an existing
synthetic database and a missing path without changing the database bytes or
directory contents. The Release test build enabled testability. The skipped
tests depend on synthetic repository fixtures or their fixture setup and were
not executed as Release behavioral tests; the Debug results do not prove
equivalent Release storage behavior. Results:
`LocalExports/RepositoryGuardVerify-78C9154B-D334-43CB-8C81-0EFFDE8964BA-Debug.xcresult`
and `LocalExports/RepositoryGuardVerify-78C9154B-D334-43CB-8C81-0EFFDE8964BA-Release.xcresult`.
This is a fail-closed gate, not proof of a protected production repository,
file-system race resistance, or physical-device behavior.

A subsequent unsigned iOS Simulator Release build with
`ENABLE_TESTABILITY=NO` also succeeded:
`LocalExports/RepositoryGuardReleaseBuild-7C946F8E-C222-4591-94C5-F5D77898D810.xcresult`.
It was a build only, not a runtime test of that build or a device build.
