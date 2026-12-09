# Tallylane device probe — not ready

This is a separate diagnostic app project, not Tallylane and not a shipping target.
Its bundle identifier and app container are separate from the existing app.
The owner approved using a separate diagnostic app with synthetic data.

**Do not use on a physical device for background or scheduling tests yet.**
The owner separately approved one narrow physical-device test that creates an
empty synthetic file in a test-owned temporary directory and checks its metadata;
that approval does not authorize scheduling or notification tests. This project
is scaffolding: background modes and a diagnostic identifier are configured.
The launch handler now attempts to open an existing synthetic registry and
process a staged synthetic occurrence, but this integration is not yet verified.
The UI provides a read-only pending-request check and a disabled scheduling
control. Nothing has been submitted to the operating system.
The project refuses Release compilation so it cannot be mistaken for a shipping
app. Do not copy its configuration into Tallylane's release target.

`RecordNotificationIntent` is disabled. It accepts no notification payload and always fails, so no app-intent path can record forwarded notification text; no flag or parameter re-enables capture. Real notification capture needs a new, explicit design and the owner's permission for the data involved; the earlier pilot claim is not current authorization. `ProbeNotificationLog` is exercised only by synthetic tests: on iOS its directory is Class C and backup-excluded, it never writes to ProbeStore, and it never syncs. Existing captures from older builds are not modified; the UI can show their count and delete them on request. Append fails closed without changing existing data when the stored log cannot be read.

`ProbeCompletionGate` is a portable, in-memory experiment for arbitrating one
invocation's completion and expiration. The handler now uses it through a task
session, but that integration is not yet verified.
The gate holds a lock only for the terminal decision, not during database work.
It does not cancel an already-running operation, make work durable, or roll
back a database write. A write can finish after expiration; any future handler
must reconcile that uncertain outcome before retrying.

`ProbeStore` is a synthetic SQLite transaction experiment. It accepts a
database queue supplied by its caller and records only synthetic UUIDs and
integers. It does not establish a safe file location, configure protection,
validate sidecars, submit work, or create financial records. It must not be
used with real data. The new handler accesses it only through the experimental
protected adapter; filesystem and sidecar boundaries remain unverified. Its
current tests use disposable, uniquely named test locations.
The experiment's version 3 schema stages at most one occurrence, stores
synthetic invocation observations, reads at most 100 at a time, and writes a
result while clearing the matching intent in the same transaction. Observation
storage itself has no automatic limit or deletion. The schema rejects older test
schemas; it does not migrate or modify previous runs. The new schema has not yet
been tested for background or locked-state behavior on the physical iPhone.

`ProbeRunLocation` is an iOS-only experiment to create a new,
empty synthetic file inside a uniquely named directory. It rejects an existing
run and a symlink root, checks Class C metadata, and excludes the new directory
from backup. Its separate validation method checks currently present known
SQLite sidecars without changing them. A failed creation may leave a new partial
directory; it does not delete or reuse it. It does not open SQLite, verify
future sidecar creation, or establish a race-safe filesystem boundary. Do not
use it for real data. Only isolated test-owned
temporary directories are removed by its tests.
Its unconnected discovery helper accepts only an empty root or one canonical
run directory and otherwise fails closed. A matching name alone does not prove
ownership or a valid SQLite schema; the new handler uses discovery through the
registry, and that system path has not been tested.

`ProbeProtectedStore` combines the location check and synthetic SQLite store.
It validates the known files before and after operations and returns a generic
error on failure. If the second validation fails, the database transaction may
already have committed; the caller must treat that result as unknown. The test
seam uses injected validation, not real protection metadata. This wrapper does
not establish protection of transient sidecars or a race-safe filesystem
boundary. The new handler uses it through the experimental registry; that path
is not yet verified. Reopening performs
a read-only schema preflight before acquiring a writable connection; this does
not eliminate file-replacement races or prove that all SQLite sidecar accesses
are read-only.

`ProbeRegistry` owns one synthetic registry root and one run. Creation is
exclusive; unknown roots and ambiguous contents are rejected. A failed creation
can leave an incomplete root, which is not silently repaired or deleted. The
unlocked-device registry test used only a new test-owned temporary directory;
it did not verify background execution or abrupt process termination.

`ProbeSchedulingPolicy` is another unconnected in-memory experiment. It starts
disabled, queries a supplied fake before submitting, blocks concurrent attempts,
and requires manual review after a pending request or uncertain outcome. It
does not call BackgroundTasks or persist intent. Disabling after submission has
started cannot retract a system request. Do not use it as evidence that a
request was submitted, that an app ran, or that recovery after termination is
safe.

`ProbeCoordinator` connects the synthetic store and policy only to supplied
fake scheduler operations. It stages the occurrence before invoking submission
and retains an intent if submission is uncertain. It is not connected to the
app UI or to BackgroundTasks. A new coordinator is only an in-memory reset, not
a process-termination test. Although it accepts the protected-store adapter,
application-level storage integration and reconciliation with actual pending
system requests remain outstanding. The UI can create or open the synthetic
registry and inspect observations, but submission is deliberately disabled.
Displayed database fields come from one isolated read; the snapshot can still
become stale immediately and does not establish the system's pending state or
authorize clearing intent, retrying, or scheduling.

`ProbeSubmissionLedger` and `ProbeOneShotCoordinator` are separate synthetic
experiments using a permanent one-shot claim and supplied fake scheduler
operations. `ProbeClaimRegistry` provides a separate, exclusively created
synthetic location for the claim ledger. The UI can explicitly create or open
this separate store and read its claim status, but it cannot consume the claim
or submit a request. None is connected to the app's submission path. The
experiments do not prevent a submitter that bypasses the
claim, make the system query and submission atomic, validate all sidecar
lifecycles, or authorize physical-device scheduling.

`ProbeSystemScheduler` is an iOS adapter that can query and submit the
diagnostic identifier through a coordinator. The UI uses only the read-only
pending query; its submission path remains unconnected to the UI and launch
handler. Calling that path can submit a real system request; do not connect or
call it without an explicit test action, a safe recovery protocol, and the
owner's approval for an actual scheduling experiment. Registration success,
process termination, expiry, and race behavior still need verification.

`ProbeRunExecutor` is a synthetic execution experiment tested using supplied
fake operations. Its terminal gate can report expiration without waiting for a
database operation, but it cannot undo a write already underway. A future
integration must reconcile persisted results after expiration and must not use
this behavior to authorize a financial or external action.

`ProbeTaskSession` is a cancellation and completion experiment. It
starts at most one worker and arbitrates one terminal callback without waiting
for in-progress work in its expiration path. Cancellation is cooperative;
already-started synthetic work may finish after expiration. The new iOS handler
uses it, but actual system invocation and expiry are not yet verified.

The Swift package's separate `CrashHarness` is a macOS-only synthetic test
helper, not part of the iOS app. It requires explicit opt-in and an exclusively
created `LocalExports/DeviceProbeCrash-<UUID>` directory. Its self-exit tests
cover SQLite rollback before commit and idempotency after commit across fresh
processes, not iOS process termination, power loss, or device backup. It retains
its test directories and must never be used with real data.

The planned implementation must follow
[`docs/research/synthetic-background-verification-plan.md`](../../docs/research/synthetic-background-verification-plan.md).
In particular, never replace or cancel an existing request, never access the
existing Tallylane app container or real financial data, and do not interpret a
successful submission as an actual background invocation. A result from this
separate app does not establish scheduling or storage behavior in Tallylane.

An unsigned Debug iOS Simulator build and build-for-testing have succeeded;
the latest Simulator unit suite had at least 62 passing tests and four protection-metadata
skips because the Simulator did not report that metadata. The portable macOS
package ran 56 tests with no failures, including the capture log's fail-closed
append. No actual scheduling or protected-SQLite behavior was exercised. The built bundle
contains the separate bundle and background-task identifiers. The Release iOS
Simulator build failed at the intentional guard. One explicitly approved
physical-device test of an empty synthetic file's metadata passed. A second
explicitly approved device test passed for a synthetic SQLite database and its
live WAL/SHM protection metadata while unlocked. The separate diagnostic app
remains installed. Approved device tests also passed the protected-store and
version 3 registry create, stage, complete and reopen paths while unlocked. No notification permission or actual
background test was requested. Protected SQLite integration and opt-in behavior
still require verification before any broader physical-device experiment.
