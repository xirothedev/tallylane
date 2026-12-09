# Synthetic background verification plan

**Status:** an initial session-only diagnostic state machine was added, but this plan does not implement, schedule, or verify background work. The current fixture-backed `PrototypeStore` is session-only; no BackgroundTasks registration, scheduling, or UserNotifications integration was found in the app source. The existing synthetic ledger uses Class C; no production storage policy is established by this plan. See [Apple data-protection evidence](apple-data-protection-20261206.md), [device findings](../DEVICE-FINDINGS.md), and [ADR 0003](../adr/0003-local-ledger-storage.md).

`Tallylane/Prototype/SyntheticBackgroundProbe.swift` is compiled only in DEBUG and is not connected to a system scheduler or app UI. It starts disabled and tracks active/completed synthetic occurrence IDs only inside an actor in memory. Expiry or disabling invalidates active attempts, stale callbacks cannot complete a newer attempt, and a completed occurrence is not accepted twice during the same instance's lifetime. This does not demonstrate durable idempotency, survive process termination, touch a ledger, trigger a notification, or verify iOS background execution. A separate durable design and Apple-platform integration remain necessary.

On 2026-12-06, the six cases in `TallylaneTests/SyntheticBackgroundProbeTests.swift` passed in a Linux ARM64 container with Swift 6.3.2; the shared package ran 19 tests total and the separate localization catalog check ran one test, all passing. The container used the repository's pinned image digest, no network, a read-only root and source mounts, limited temporary storage, two CPUs, 4 GiB memory, and a ten-minute timeout. The selected input manifest was unchanged during the final run (SHA-256 `dad2303933757be0c449e686e08393cddd8d1fcfac0fff064febd124b8bcdeb2`). Logs and manifests are under `LocalExports/background-probe-*`. The first run failed to compile because an app-only Chat test was included in the Linux package; the package now excludes that file from SwiftPM without removing it from the iOS test target. No Apple-platform test was run for these new sources in this checkpoint.

The Linux package also built in Release in the same bounded container setup; inspecting its defined object symbols found no `SyntheticBackgroundProbe` symbol (`LocalExports/background-probe-linux-release-final.txt`). The initial symbol check falsely matched the object file's name and was corrected to exclude object-header lines; both the initial failure and diagnosis were preserved. This is not an iOS Release build or verification of the app bundle.

The owner subsequently approved a **separate diagnostic app** so that its bundle and container do not overwrite the existing Tallylane app. The `Tools/TallylaneDeviceProbe` Xcode project remains incomplete: its handler attempts synthetic work using an existing protected registry, while its UI provides create, open and observation controls but keeps background submission disabled. The system scheduler adapter remains unconnected and notifications are not implemented. Four narrowly approved unlocked physical-device storage tests have run; none exercised scheduling. Its Release build is intentionally rejected. Do not run broader physical-device experiments without the required safety checks and explicit approval. This separate app cannot establish the main app's scheduling behavior.

The separate project's `ProbeCompletionGate` is an unconnected, in-memory
experiment for choosing at most one terminal result when completion and
expiration race. Five tests passed on Linux ARM64 using the pinned Swift 6.3.2
container (`LocalExports/device-probe-gate-linux-final.txt`), including 100
rounds of competing calls. The earlier version held a lock across its commit
closure, which could delay an expiration callback; it has since been replaced by
a gate that locks only its terminal decision. The earlier test does not establish crash recovery,
durable idempotency, or system expiration behavior. An earlier run passed the
tests but the wrapper exited with an error before checking input hashes; the
final run passed and verified that its three compiled input hashes were stable.
An earlier set of four gate tests passed as a macOS Swift package with Apple Swift 6.4
(`LocalExports/device-probe-gate-macos.txt`). An unsigned Debug generic iOS
Simulator build and build-for-testing succeeded with Xcode 27.0; the Release
build was rejected by the intentional `#error`. The generated app plist contains
the separate bundle identifier and expected task identifier and background
mode. These build results are not physical-device evidence. The build input manifest digest was
`256f8b77d30717a9dec69df76fe37230908f3b5a3a2b748b2aed1a6b21614ce2`;
the before and after file hashes matched. The initial build-for-testing exposed
actor-isolation warnings; explicitly declaring the lock-protected gate
nonisolated removed those warnings in the final build.

On 2026-12-07, the five current gate tests passed on the dedicated iPhone 18
Pro iOS 27.0 Simulator using Xcode 27.0 and an isolated DerivedData directory.
The targeted test session used one Simulator, one build job and disabled
parallel testing. The result bundle is
`LocalExports/DeviceProbeGate-20261207.xcresult`; source-manifest SHA-256 was
`af42c2811295c390ccad9dd72d58fff603aac5d5b0af5ad61a7f2bbf3a35c5e5`, with
matching before/after input hashes. These tests did not submit background
requests, exercise the launch handler, test notifications, or open a protected
store. They do not demonstrate physical-device behavior.

An additional unconnected `ProbeSchedulingPolicy` is disabled by default. It
uses caller-supplied fake operations to check for an existing request before
submission, blocks concurrent attempts, and stops for explicit review after
ambiguous outcomes. Eight policy tests and ten earlier gate/store tests passed
on macOS; on iOS Simulator, the same checkpoint ran 21 tests with 20 passing
and the protection-metadata test skipped. Result bundle:
`LocalExports/DeviceProbePolicyFinal-20261207.xcresult`; input-manifest SHA-256
`261a51e1c3dd4979cc0912753273b3323b777e1c1f5d8e5ca1531b4049e44ae2`,
unchanged across the run. A regression test first exposed that disabling and
re-enabling during a pending check could allow an outdated request; the policy
now invalidates that in-flight check. Red and green macOS logs are preserved as
`LocalExports/device-probe-policy-stale-red.txt` and `...-green.txt`.
The policy is in memory only: it does not register or submit an iOS task, persist
intent, reconcile after termination, or prove that an accepted request ran.

`ProbeCoordinator` now connects the policy and synthetic database only to
supplied fake scheduler closures. Its tests check that no intent is staged when
disabled or when a request is already pending, that an intent exists before the
fake submission runs, and that an ambiguous submission leaves its intent in
place. A newly constructed coordinator represents loss of in-memory state only;
it is not a process-termination test. At this checkpoint 24 macOS tests passed;
the iOS Simulator ran 27 tests, with 26 passed and one protection-metadata test
skipped. Result bundle: `LocalExports/DeviceProbeCoordinator-20261207.xcresult`;
the unchanged Simulator source-manifest digest was
`a7a874e5a2f234e84dbdf7da50e0d72aeb047bb11022fa379eea7e0bf2470267`.
No real scheduling, protected-store integration, notification, or device test
was performed at that checkpoint.

The unconnected `ProbeRunExecutor` separates work from the terminal gate. Fake
tests cover missing intents, errors, duplicate terminal decisions, and expiry
while a synthetic commit is already in progress. Such a commit may still
finish after expiry, so its state must be reconciled rather than assumed rolled
back. The macOS package ran 27 tests successfully. These fakes do not validate
system expiration, process termination, or background execution. The iOS
Simulator ran 39 tests: 36 passed and three positive protection tests were
skipped. The result bundle is
`LocalExports/DeviceProbeExecutor-20261207.xcresult`.

The later unconnected version 3 synthetic schema stores invocation IDs,
occurrence IDs, and timestamps, and reads at most 100 observations at once. It
rejects older schemas rather than migrating or modifying them; observation
storage itself has no automatic deletion or limit. The executor records an
invocation through an injected operation before synthetic completion. At this
checkpoint 38 macOS tests passed; the iOS Simulator ran 51 tests with 48 passed
and three protection-metadata skips. Result:
`LocalExports/DeviceProbeObservations-20261207.xcresult`; unchanged Simulator
input-manifest SHA-256
`1048471383f25c0d9ade09d3ed5e84aebbbb55ba3af41a103387634fc81dfe43`.
No invocation by the operating system was observed, and version 3 had not yet
been run on the physical device at that checkpoint; the later unlocked-device
registry test is recorded below.

The separately built macOS-only `CrashHarness` exercised the actual synthetic
store across process exits. A new test-owned directory and synthetic occurrence
were created; the harness exited immediately before SQLite transaction commit,
then a fresh process reopened the database, found the staged intent and passed
`integrity_check`. Another process committed the result and exited immediately;
a fresh process found the existing result, did not insert it again, and handled
a different occurrence independently. Both expected exit codes and checks passed
(`LocalExports/device-probe-crash-test.txt`). Missing opt-in and a pre-existing
directory were rejected without changing a synthetic sentinel
(`LocalExports/device-probe-crash-negative.txt`). Input-manifest SHA-256 was
`2fe7e7af681ba70b8399e0ac7543842e2af625841af2e22fceb1eea465d5e1d9`,
unchanged across the build. The test uses `_exit` on its own helper process, not
an OS kill of the iPhone app, a device reboot, power loss, or a system backup.
The harness does not touch the iPhone and must never be pointed at real data.

The unconnected `ProbeRegistry` subsequently added one synthetic root with an
exclusive marker and one run. It refuses an existing unknown root, unexpected
entries, malformed markers and ambiguous run names. A partially created root is
left in place and not silently repaired or removed. Simulator tests exercised
the negative paths; its positive protection test was skipped. The owner
separately approved one physical-device test of this version 3 registry on an
unlocked phone; that test passed. See `docs/DEVICE-FINDINGS.md` for its exact
scope, source identity, and cleanup qualification. This did not exercise or
authorize scheduling or notification tests.

`ProbeRunInventory` and `ProbeRunLocation.discover` are unconnected recovery
building blocks. They reject ambiguous, unexpected or malformed names rather
than choosing or changing a prior run; the iOS helper also checks existing
metadata before returning a candidate. A canonical name and metadata alone do
not establish that a database is owned by this diagnostic, validate its schema,
or guarantee a race-free open. No actual background handler uses discovery.

The later `ProbeProtectedStore` combines current-file validation with the
synthetic database but is still unconnected to the app. Its iOS Simulator tests
use injected validation failures: they show that a failed pre-check prevents a
write, while a failed post-check may follow a committed intent or result and
therefore must be treated as uncertain. At that checkpoint 29 tests passed and
one protection-metadata test was skipped; result bundle:
`LocalExports/DeviceProbeProtected-20261207.xcresult`, with unchanged input
manifest digest
`72782ec6de0effe22f16865c37cffb5cea12734652d75d9b7993ea7d97a1c922`.
These injected tests do not establish actual SQLite sidecar protection.
The schema guard was subsequently corrected: SQL `LIKE 'sqlite_%'` treated
the underscore as a wildcard and ignored an unrelated `sqliteX` table. A
targeted regression test first reproduced that failure and passed after an
exact-prefix check; the red and green logs are
`LocalExports/device-probe-schema-prefix-red.txt` and `...-green.txt`.
The protected-store reopen path also performs a read-only schema preflight
before opening a writable queue. A local test confirmed that a synthetic,
non-WAL unknown database was rejected with unchanged database-file bytes; this
does not prove that read-only SQLite never creates sidecars or eliminate the
file-replacement race between checks.
The coordinator was then connected to the protected-store interface, still
using a fake validator and fake scheduler. A failure after staging prevented
the fake submission and left the staged intent for review. At this checkpoint
the Simulator ran 31 tests: 30 passed and one protection-metadata test was
skipped. Result bundle: `LocalExports/DeviceProbeComposition-20261207.xcresult`;
the source-manifest digest was
`faaf083172c6373a4ac6b103204fbd0a8ecfda718241b28750c4bbace26c8e6d`,
unchanged across the run. The system adapter and launch handler were not
connected or exercised.

An iOS-only `ProbeSystemScheduler` adapter was subsequently added. A later UI
can call its read-only pending-request query; neither the UI nor the launch
handler calls its submission path. The request path requires an enabled
coordinator and a successful launch registration, checks for the diagnostic
identifier, and uses the iOS 27 completion-handler submission API off the main
queue. It can submit a real background request if called, so it must remain
disconnected until explicit user approval and safe recovery are established.
Checking pending requests followed by submission is not an atomic system
operation; concurrent submitters and process termination remain important
risks. The later source handler now attempts to process an existing synthetic
registry; a later UI displays a disabled submission control and no task has been
submitted. Handler, system expiry, and locked-state execution remain unverified.
The Simulator later ran 34 tests with 32 passing and two positive protection
tests skipped; the adapter's registration-failure guard and bundle metadata
were tested without submitting a request. Result bundle:
`LocalExports/DeviceProbeWAL-20261207.xcresult`.

The handler and its context were built and their components tested with fakes on
the dedicated iOS Simulator: 57 tests passed and four protection-metadata cases
were skipped. Two earlier handler-test attempts were interrupted by tool-server
restarts and are not counted as passes. The completed result is
`LocalExports/DeviceProbeHandlerFinal-20261207.xcresult`; the input-manifest
digest was `5bd20648e9f5546a53b13413a5c50b71e24cf5d244e3c11887e1bb08340c0675`,
unchanged across the completed run. No actual background task invocation,
system expiry, or notification was tested. The iPhone remains on the earlier
diagnostic build, not this handler build.

The later observation UI has explicit synthetic registry create/open actions,
refresh and a disabled background-submission control. It displays a result as
belonging to the occurrence, not to a particular invocation. At that earlier
checkpoint snapshot reads were separate operations, not a consistent
transactional snapshot or permission to discard or schedule work. Reopening
does not clear staged intent, reconcile uncertain submissions, or prove that
an expired invocation could no longer commit. The pending-check/submission race
and safe recovery remain unresolved, so the system scheduler remains
unconnected. The updated iOS Simulator suite executed 63 tests, with 59 passing
and four protection-metadata skips; result bundle
`LocalExports/DeviceProbeSnapshot-7E48292B-7D2F-44DA-9512-9B8ED526CE9F.xcresult`,
input-manifest SHA-256
`32b1b10a108444ee0f59a6c4d88628b5c226ad46af50f50d373a762516114363`,
unchanged across the run. This is not UI interaction, actual scheduling,
physical-device verification, or an iOS process-termination test.
The same iOS source manifest was used for a Release Simulator build, which
failed at the intentional guard as expected:
`LocalExports/DeviceProbeReleaseGuard-494D35E2-E71C-4381-98BA-A7B52D40D506.xcresult`.
The separate macOS package suite passed 42 tests; its input-manifest SHA-256
was `f35b0388db19534add6bf9be2367d3836cbed8b9b86b4ab8277d15faa734dfd6`,
unchanged across the run, with output in
`LocalExports/DeviceProbeSnapshotMac-BF26B120-74EE-4440-AE9F-DC74560433A7.log`.
Strict Swift formatting also passed in the pinned Swift 6.3.2 Linux container;
this lint run does not establish Linux GRDB build or test compatibility.

At the next source checkpoint, the staged occurrence and the 20 latest
invocations with their occurrence results are read in one isolated database
access. A synthetic WAL test committed on a second connection after the first
read and verified that the snapshot still represented the earlier state; a
subsequent snapshot showed the completed result. An injected post-read
protection validation failure caused the whole read to fail closed. The iOS
Simulator suite executed 65 tests: 61 passed and four protection-metadata cases
were skipped. Result:
`LocalExports/DeviceProbeConsistentSnapshot-BA8886CB-3501-4C13-AB4E-69D6DC81E53E.xcresult`;
source-manifest SHA-256
`854a1944706980408989c8c22c1787581cbbf5913554ae4308647b57654b7c9b`,
unchanged across the run. The macOS package also passed 43 tests at an earlier
source checkpoint, including the overlapping-write test; its input-manifest
SHA-256 was `34200a8a553708505d6abd517452a8078721cf2cf1365d191059ab490f5791c9`.
A consistent historical observation does not prove no later commit or pending
system request exists, and does not authorize clearing intent or submission.
No newer source was installed on the iPhone and no actual task was submitted.

A later fake-session test paused completion, reported expiration, observed a
still-staged occurrence, and then allowed a synthetic commit. A fresh snapshot
showed the result without a second terminal report. The iOS Simulator suite at
that checkpoint had 62 passing tests and four protection-metadata skips:
`LocalExports/DeviceProbeLateCommit-9801A4ED-869A-4383-B56F-861EFC633AD1.xcresult`;
unchanged input-manifest SHA-256
`53fc639349e5761f90f09f951e71b6fa98c3d466038b9a7fc9324a46017dbd5d`.
The expiration and task session were fakes, not operating-system expiry.

The UI now offers an explicit read-only query of the diagnostic identifier's
pending-request state, separate from its database snapshot and without calling
submission or cancellation. It shows when the response was received and warns
that the observation may already be stale and does not prove completion or
safe resubmission. On the dedicated iOS Simulator, the initial combined run had
62 passing unit tests and four protection-metadata skips; its UI test first
failed because the warning was outside the visible list viewport, after the
query had returned. That result is retained at
`LocalExports/DeviceProbeReadOnlyReview-E2555753-5E6B-4EB0-B3F1-32BB17EB8A54.xcresult`.
After the test scrolled to the warning, the targeted UI test passed:
`LocalExports/DeviceProbePendingUI-32E7C133-DC92-4A7C-8BAF-BBE67F0DD88D.xcresult`,
input-manifest SHA-256
`d932c372422970ab7317fb007b0f660d4711fa4a431f4e1935fc2af4d81da693`,
unchanged across that run. The test does not establish a safe submission
protocol, system expiry, locked access, or behavior on the physical iPhone.
The iPhone was not updated; no actual request or notification was submitted.

An unconnected one-shot submission-claim experiment now uses a separate
synthetic SQLite schema. Its first durable claim permanently closes the gate;
reopening, a pending request, a failed query, a failed or ambiguous fake
submission, and coordinator reconstruction do not silently reopen it.
Competing fake coordinators sharing one claim database submitted at most once.
On macOS, two newly launched helper processes raced on the same test-owned
claim database: one recorded the claim and exited with the expected code, the
other was rejected, and a third process reopened the database and verified no
new claim was possible (`LocalExports/device-probe-one-shot-process-test.txt`).
This uses self-exiting macOS helpers, not iOS termination or a scheduler.

An independent iOS claim registry creates a new fixed diagnostic root
exclusively, retains partial creation, rejects unknown existing content, and
validates current Class C and backup-exclusion metadata without modifying
previous diagnostic registries. At that checkpoint it was unconnected to the
app UI, fake coordinator, and system scheduler. The Simulator suite executed 76 tests: 71
passed and five protection-metadata cases were skipped, including the claim
registry's positive path. Result:
`LocalExports/DeviceProbeClaimRegistry-74B31246-F123-4559-8852-6373AA655D3F.xcresult`;
unchanged source-manifest SHA-256
`4e569ca7e62c3db4c75f961c49f7c5342774be518578d575ad40c0fa47944bec`.
These tests do not establish a race-free filesystem boundary, complete sidecar
lifecycle protection, an atomic system check-and-submit, or ownership against
any submitter that bypasses this claim. Scheduling remains disabled.

The owner separately approved updating the diagnostic app and running only the
claim-registry positive-path test on the unlocked daily-use iPhone. The signed
build-for-testing and one selected test passed. It created a synthetic
temporary registry, claimed once, reopened it and rejected a second claim;
test-owned cleanup was attempted but not independently verified. Before and
after lock-state queries reported no passcode required and an unlock since
boot. The signed bundle had the expected identifier, debugging enabled, and no
app group. Result:
`LocalExports/DeviceProbePhysicalClaim-2F14A2A0-740D-4A54-B327-1EF87EAE305D.xcresult`;
unchanged source-manifest SHA-256
`4e569ca7e62c3db4c75f961c49f7c5342774be518578d575ad40c0fa47944bec`.
No background request or notification was submitted. This is not evidence for
locked-device execution, OS expiry, process termination, backup/restore, all
sidecar states, or main-app behavior; the updated diagnostic app remains
installed.

After that physical-device checkpoint, a test-only adapter connected the
protected claim and protected synthetic store to fake scheduling closures. An
injected validation failure after the claim transaction kept the claim,
prevented pending-query and submission calls, and rejected a later retry.
The iOS Simulator suite executed 77 tests: 72 passed and five protection cases
were skipped. Result:
`LocalExports/DeviceProbeProtectedClaimComposition-646A2C0E-6DFC-43F2-85D5-2EF128ABFEDF.xcresult`;
unchanged input-manifest SHA-256
`efad5db0588bdae8a485e738bccaff7b9af69ebe3a087a2c46d45db41eec9ed2`.
This later source was not installed on the iPhone. Injected validation is not
evidence of actual filesystem races, background expiry, or system submission.

The subsequent source adds explicit create/open/refresh controls for the
separate synthetic claim registry. These controls observe the claim; they do
not consume it or submit a request. The UI says that an unused claim does not
establish safe submission and that a consumed claim does not establish that a
request was submitted. An initial Simulator UI run was interrupted by a server
restart after recording one pass and one failure: the pending-state result was
below the visible list viewport. After the test scrolled before checking the
result, both selected UI tests passed. Result:
`LocalExports/DeviceProbeClaimUIRetry-28F79EDF-0D7D-4144-9DFF-1E6E825D63B1.xcresult`;
unchanged input-manifest SHA-256
`42ed57f03359a84d145b3d120ca4ef850ca0e803169d2577524e778f196e7d34`.
At the same source checkpoint the Release Simulator build was rejected at the
intentional diagnostic guard:
`LocalExports/DeviceProbeFinalGuard-39E1E109-12AE-4EA7-A050-0C9C1848471E.xcresult`.
The associated app source has not been installed on the iPhone. The
system-query/submission race, unknown third-party submitters, sidecar lifecycle
and durable handling of uncertain submissions remain gates.

The owner later approved one narrowly scoped physical-device test of the empty
synthetic file and its metadata while the iPhone is unlocked, plus automatic
development provisioning for the separate diagnostic bundle and test runner.
This approval does not cover background submission, notifications, changing
device settings, lock-state testing, or real data. A read-only installed-app
check found no app with the diagnostic bundle ID before the build attempt.
The first build-for-testing failed because provisioning profiles were absent;
it ran without permission to create them. The separately authorized automatic
provisioning attempt must be reported independently.
The authorized provisioning build-for-testing then succeeded. The signed app's
bundle and task identifiers matched the diagnostic configuration, debugging was
enabled, and the signed entitlements contained no app group. Immediately before
the test, the connected phone still had no app with that bundle ID and source
hashes matched the signed build. The owner confirmed the phone was unlocked and
approved the single metadata test. It passed on the iPhone 12 Pro Max running
iOS 27.3 (24C5037i); details and scope are in `docs/DEVICE-FINDINGS.md`. Only
the empty synthetic file and directory metadata were checked; test-owned
temporary cleanup was attempted but not independently verified. The separate
diagnostic app remains installed. No scheduled request, locked-state access,
SQLite sidecar, system backup, or restore was tested.

The owner separately approved updating the diagnostic app and running one
synthetic SQLite WAL/SHM metadata test on the unlocked iPhone. The test uses a
new temporary directory, stages and completes one synthetic occurrence, checks
the database and live WAL/SHM metadata, reopens the synthetic database, and
attempts to remove its own temporary directory. This approval does not cover
scheduling, notifications, locking the phone, real financial data, or Tallylane
app data. The result must be recorded after execution, including any skipped or
failed checks.
The signed build-for-testing succeeded without additional provisioning changes.
The source inputs matched the Simulator run, where 32 tests passed and the two
positive protection-metadata tests, including the WAL test, were skipped.
Their unchanged input-manifest digest was
`e49f7698ea55e2d4217bbf494e045edb2915a8c9e8c909755682616d1aa79194`.
Two subsequent attempts to confirm that the iPhone was still unlocked were
interrupted by tool-server restarts; the physical WAL test has not been run.
The owner subsequently confirmed the iPhone was unlocked and ready. After
checking that the signed inputs were unchanged and the diagnostic bundle was
still present, the single selected WAL test ran and passed on the iPhone 12 Pro
Max running iOS 27.3 (24C5037i). It observed Class C metadata on the synthetic
database and live WAL/SHM files while unlocked and reopened the synthetic
result. Details, source identity, cleanup qualification, and remaining limits
are recorded in `docs/DEVICE-FINDINGS.md`. No system scheduling or notification
was exercised.

The owner separately approved a later, single physical-device test of the
`ProbeProtectedStore` create, stage, complete and reopen path with a new
synthetic temporary directory. It does not authorize a scheduling experiment,
notifications, lock-state changes, or modifications to Tallylane data. The
test is distinct from the earlier direct WAL experiment; the Simulator could
not run its positive protection path. The one selected physical-device test
passed on the unlocked iPhone 12 Pro Max; details and cleanup limits are in
`docs/DEVICE-FINDINGS.md`. No scheduling or notification was exercised.

## Boundary and safety

- Use only synthetic records and identifiers in a new, uniquely named test-owned location. Do not open, copy, replace, modify, or delete existing app data, existing probes, device backups, or other pending notifications. Do not send data to a model, network service, or iCloud explicitly.
- A diagnostic run must be explicitly enabled for testing, disabled by default, and absent or unreachable in release builds. It must not change existing app state or schedule work without an explicit test action. No financial action, transaction creation, or production Automation may be authorized by a diagnostic run.
- Record only synthetic run identifiers, timestamps, device lock observations, state transitions, and sanitized error categories. Never log ledger values, raw errors that could contain paths or SQL, personal notifications, or account data. Keep device-specific artifacts locally, outside version control.
- Notification authorization, if needed, is a separate user decision; do not ask or alter settings before explaining the test action. Use generic synthetic copy. Never change the user's system settings programmatically or cancel notifications not created by this probe.
- Apple documents that reusing a notification request identifier replaces the
  existing request with that identifier. Any future notification experiment
  must use a new synthetic identifier and distinguish an accepted request from
  actual delivery. See
  [UNNotificationRequest.identifier](https://developer.apple.com/documentation/usernotifications/unnotificationrequest/identifier).

## Evidence to distinguish

1. **Submission:** record whether the system accepted a request; this is not evidence that work started.
2. **Execution:** record a handler invocation, actual time, data availability, and completion or expiration. If the operating system never invokes it during the observation window, report *not observed*, not pass or fail. A test-induced invocation, if a documented public testing method is used, is not evidence of natural scheduling.
3. **Locked access:** after first device unlock, verify the lock state around the actual app-side open/read/write of the isolated Class C synthetic ledger. A host-side file copy, a cached in-memory value, or a lock-state transition during the operation is not proof. Verify a known synthetic change after unlock and check integrity. Before-first-unlock remains a separate test and must not require erasing or restoring the daily-use device.
4. **Expiration and retry:** use controlled fakes for deterministic expiration, including races with success, repeated invocation, and failure before/after the durable commit. Assert one terminal completion, cancellation without partial user-visible effects, and recovery from the persisted state. A fake does not prove operating-system expiration behavior.
5. **Idempotency:** use a stable, synthetic occurrence identity and an atomic durable claim/result boundary. Exercise repeated and overlapping attempts, termination or failure around commits, and unrelated occurrences. Assert no duplicate result or action for one occurrence and no suppression of distinct occurrences. Do not invent missed-schedule coalescing, expiry, or time-zone policy; those product decisions remain open in `ARCHITECTURE.md`.
6. **Notification:** with separately granted authorization, schedule one generic synthetic local notification and record requested versus observed delivery. Also test denied authorization through a fake. Delivery does not prove a background task ran, and an unobserved delivery is not by itself proof of application failure.

## Execution prerequisites and unresolved questions

- An isolated, protection-aware durable adapter and its data lifecycle do not
  exist yet. `ProbeStore` is a separate unconnected SQLite transaction
  experiment; it relies on a caller-supplied queue and does not establish a
  safe location, file protection, or sidecar policy. Its tests are being
  verified separately before any integration.
  A Linux ARM64 attempt using the pinned Swift image and locally mirrored
  dependencies did not compile GRDB because the image lacks `sqlite3.h` and
  the SQLite development library; no store test ran in that attempt. This is
  an environment limitation, not a passing test or an iOS result. The earlier
  Linux gate-only tests did not include GRDB. Earlier attempts also failed
  during offline Git/submodule resolution before compilation; no dependency
  was fetched over the network in those container runs.
  On 2026-12-07 the first iOS Simulator run of the SQLite experiment ran nine
  tests: eight passed and `testConcurrentWritersCreateOnlyOneResult` failed
  with the sanitized `unavailable` error. Xcode then timed out collecting
  simulator diagnostics after 600 seconds. Result bundle:
  `LocalExports/DeviceProbeStore-20261207.xcresult`. Concurrent durable
  idempotency is not established. The failure was reproduced in a macOS
  package test; temporary instrumentation in an isolated copy identified
  `SQLITE_BUSY` from independent database connections. In that copy, a bounded
  GRDB busy timeout made the contention test pass. The real test suite now
  also checks that a busy error fails closed and can be retried; its timeout is
  a test fixture, not a background-runtime policy. The store accepts a
  caller-supplied queue and does not configure the timeout or automatically
  retry. No timeout has been approved for a system background task.
  After adding the explicit busy/retry case and test-only bounded wait,
  10/10 tests passed on macOS and 10/10 on the iPhone 18 Pro iOS 27.0
  Simulator. The Simulator result bundle is
  `LocalExports/DeviceProbeStoreFinal-20261207.xcresult`; its source-manifest
  SHA-256 was `bfe2ff264564afd93fb38bfb8a7106de82f0b2cf831f9a3cf7629e5dc36a4dd3`,
  with matching hashes before and after. The test checks reopening, rollback,
  separate connections, and explicit retry after a busy error; it does not
  simulate a killed process or a commit with an uncertain outcome, nor does it
  verify storage protection or system background behavior.
  The later `ProbeRunLocation` experiment only creates a new empty synthetic
  file after checking Class C and backup-exclusion metadata; it is not wired to
  SQLite or the scheduler. On the same Simulator, the suite ran 13 tests:
  12 passed and the positive protection test was skipped because the Simulator
  did not report the required protection metadata. Existing-run and symlink
  root rejection both passed. Result bundle:
  `LocalExports/DeviceProbeLocation-20261207.xcresult`; input-manifest SHA-256
  `3862032cdd207f31fb034581f90bb881ffcf057d2174135041b1687a52d39a7e`,
  unchanged across the run. This is not evidence that Class C, backup
  exclusion, journals, or sidecars work on an actual device. A failed setup
  can leave its newly created directory; no earlier run is deleted or reused.
  The unconnected store now uses a version 2 synthetic schema that permits one
  staged occurrence at a time. Completing a matching occurrence writes its
  synthetic result and clears its intent in the same transaction; a completed
  occurrence cannot be staged again. It refuses the earlier version 1 test
  schema instead of migrating or changing it. Twenty tests passed on macOS;
  the iOS Simulator suite ran 23 tests, with 22 passed and the same metadata
  case skipped. The Simulator result bundle is
  `LocalExports/DeviceProbeIntent-20261207.xcresult`; the unchanged source
  manifest digest was
  `fe09eb2eca939b620fe7937228de2ed769ebabda365419e067046da6fe6d4b82`.
  Reopening a database is not a process-kill test, and neither suite proves a
  protected store or scheduling behavior.
  A later checkpoint added a negative test that verifies version 1 is rejected
  without modification and a location validator that checks only currently
  present sidecars. The iOS Simulator suite ran 24 tests: 23 passed and the
  positive protection test was skipped. Result bundle:
  `LocalExports/DeviceProbeValidation-20261207.xcresult`. This still does not
  establish protection throughout the SQLite sidecar lifecycle.
  The following is a proposed diagnostic design, not an implemented or
  validated guarantee:
  - Use the existing pinned GRDB dependency for a separate SQLite database in
    the diagnostic app's own container, not Tallylane's ledger or an app group.
    Create a uniquely named run directory exclusively; never adopt an unknown
    existing path. Keep prior runs until the owner explicitly requests removal;
    no automatic deletion or modification of earlier runs.
    The already-reviewed project decision is ADR 0003: GRDB 7.12.1 is
    MIT-licensed, has an iOS 13 minimum in its package manifest, and supplies
    SQLite transactions without a network service. The cached checkout matches
    the project's pinned revision `ba709ef3c4976c5bde0eea7e997d6a7e31ac1c8d`;
    that match is not an independent security audit. The diagnostic project
    and its portable test package now declare the same exact dependency.
  - A user action creates a synthetic occurrence ID and persists an intent
    before submitting the diagnostic request. Acceptance, invocation, and
    completion are separate observations. If the process stops between these
    steps, show the ambiguity and check the diagnostic identifier's pending
    request; do not silently resubmit or replace a pending request.
  - Put the occurrence's synthetic result and its unique occurrence ID in one
    SQLite transaction with a uniqueness constraint. Retry reads the persisted
    result; different occurrences remain independent. No financial action or
    notification is part of this transaction, and this constraint does not
    guarantee exactly-once external effects. Fault tests must cover rollback,
    overlapping attempts, reopening after a commit, and uncertain commit
    outcomes without deleting a prior run.
  - Create and verify the intended Class C protection for the directory,
    database, and SQLite sidecars; a missing or unexpected protection attribute
    fails closed rather than changing an existing file. Validate sidecar
    lifecycle separately on a physical device. A simulator that cannot report
    metadata cannot establish this protection. Record only bounded synthetic
    state and generic error categories; avoid logging paths and raw errors.
  - The in-memory completion gate is not a substitute for the database
    transaction. Its current lock protects only the terminal decision and
    cannot cancel a database operation already in progress. Such an operation
    could commit after expiry; recovery must reconcile the durable result and
    must not repeat external effects. Verify the cancellation/commit protocol
    before connecting it to iOS.
    The iOS 27 SDK header for `BGTask.expirationHandler` calls for cancellation,
    cleanup in as short a time as possible, and reporting completion. It also
    warns that missing the expiration deadline may terminate the app. An
    unbounded SQLite operation under the gate's lock is therefore not an
    acceptable implementation of that protocol. The revised gate no longer
    holds a lock across work; a separate fake test demonstrates that expiry
    can win even though an already-started synthetic operation later finishes.
    This behavior requires reconciliation and does not prove actual iOS
    expiration, cancellation, or crash recovery.
- Apple documents that a task request's earliest date does not guarantee a start, and that local notification delivery can occur without the app running. The iOS 27 SDK headers deprecate the synchronous task submission method in favor of the completion/async submission API; verify the final SDK signature and capability setup before implementation. See [background strategies](https://developer.apple.com/documentation/backgroundtasks/choosing-background-strategies-for-your-app), [earliest begin date](https://developer.apple.com/documentation/backgroundtasks/bgtaskrequest/earliestbegindate), [task submission](https://developer.apple.com/documentation/backgroundtasks/bgtaskscheduler/submittaskrequest(_:completionhandler:)), and [local notifications](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app).
- The existing GRDB repository and probe provide synthetic storage evidence, not a scheduler, an approved automation executor, or proof of app execution while locked. Do not modify existing data protection attributes to make a diagnostic pass.
- Use the test-routing and host-resource limits in `docs/agents/cross-platform-testing.md` and `AGENTS.md`. Device testing needs the owner's active participation when lock state or notification authorization must change. No system backup, reset, or restore of the daily-use phone is authorized.
- For each test, record exact source identity, destination, OS and SDK versions, inputs, observed outcomes, skips, and limitations in `docs/DEVICE-FINDINGS.md`. Do not label fakes or simulator output as physical-device evidence.
