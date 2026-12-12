# Plan: apply the Automation and proactive research to the codebase

Status: in progress. Slices A, B and the E1-E5 logic are implemented; C, D, E6 and F remain.
The decisions this plan implements are in
[ADR 0010](../adr/0010-automation-schedule-and-missed-runs.md),
[ADR 0011](../adr/0011-proactive-delivery-and-inbox-lifecycle.md), and the
[openbot research](../research/openbot-proactive-and-routines-20261212.md). This plan does not
change product behavior by itself; each slice below is one outcome that can be reviewed alone.

## Goal

Turn the agreed schedule and proactive-delivery rules into tested code, in the order agreed on
2026-12-12: (a) trigger and queue policy, (b) Inbox lifecycle, (c) memory and dreaming. The
schedule engine and run lifecycle come first because the proactive rules depend on run state.

## Ground rules

- No openbot code is copied. Patterns are reimplemented in Swift against Tallylane's own rules.
- Every slice is synthetic-only: no real financial data, no real notifications, no device changes.
- Pure logic goes in a portable Swift package so it runs on Linux ([cross-platform testing](../agents/cross-platform-testing.md))
  and in the iOS simulator. SwiftUI, background execution and notifications are verified on the
  simulator, and device-only facts stay [U] in [DEVICE-FINDINGS](../DEVICE-FINDINGS.md).
- The model never gets action authority: it can draft, explain, and propose; code validates and
  the user confirms.
- A slice is done only with tests and with an honest report of what was not verified.

## Baseline (what exists today)

- `PrototypeStore` is an in-memory fixture store: Work items, Inbox items, one Automation
  conversation per Automation, and a session-only main-chat trigger queue.
- A schedule is free text (`customSchedule` / `scheduleKey`). `approve` and `mockRun` are
  demo behavior; a mock run inserts one Inbox result.
- `ConversationQueue` is a simple FIFO with one active group; it is not persisted and has no
  priority or recheck.
- There is no schedule engine, no run history, no missed-run record, and no automation repository.
- Tests exist for Automation conversations, deletion, and the prototype store.

## Slices

### Slice A - portable schedule engine (first, no UI)

New package `apps/ios/Packages/AutomationScheduling` (pure Foundation, no SwiftUI/UIKit).

| Step | Outcome | Tests |
| --- | --- | --- |
| A1 | `AutomationSchedule` types: `once`, `interval` (anchor), `daily`, `weekly`, `monthly`; normalized storage shape with a field-based calendar spec so weekdays and cron can be added later without migration | Decoding, normalization, invalid input |
| A2 | `nextOccurrence(schedule, timeZone, after:)`; DST gap resolves to the next valid local time and a DST fold resolves to its first occurrence; month-end and leap-year handling | Fixed dates in `Asia/Ho_Chi_Minh`, a DST zone, and a UTC control |
| A3 | `missedOccurrences(...)` with a bounded walk and expanding windows; `collapseMissedOccurrences` returning the latest occurrence plus the next one | Long dormancy, one-occurrence, exactly-due boundary |
| A4 | Minimum interval validation (15 minutes) across 200 generated occurrences | Too-frequent interval and calendar schedules |

Acceptance: the package tests pass on Linux through `Tools/test-linux.sh` and on the simulator;
every test supplies an explicit time zone and clock.

### Slice B - run lifecycle (in-memory, then repository boundary)

| Step | Outcome | Tests |
| --- | --- | --- |
| B1 | Run record: id, definition id and version, trigger id, `scheduledFor`, started/finished, status (`pending`, `running`, `succeeded`, `failed`, `deferred`, `skipped`, `missed`, `cancelled`), error, missed count/until, data freshness, result reference | Encoding and status transitions |
| B2 | Due evaluation with revalidation: act only when the definition is still active and `nextRunAt` matches the read snapshot | Edit and delete between read and process |
| B3 | Idempotency key over (Automation, version, scheduled window or event); at most one live run; a due occurrence during a live run is recorded as skipped and the trigger advances; a manual request joins the live run | Duplicate dispatch, concurrent manual and scheduled |
| B4 | Missed policy: `run-once` (default) keeps the latest occurrence for one catch-up; `skip` advances to the next future one. Earlier occurrences become one missed record per range | Restart after days offline, policy switch |
| B5 | Quiet runs: a scheduled run with nothing to report posts no chat message but stays in history; the no-update marker is internal | No-content, marker, real content |
| B6 | Deterministic pre-check protocol: `.proceed` or `.skip(reason)`; V1 implementation checks whether source data changed since the last successful run | Unchanged data, changed data, missing pre-check |
| B7 | Run history query and limits: 15-minute minimum interval, 20 Automations, 96 runs per day, history retained with the Automation | Limit boundaries |

Acceptance: the lifecycle is a value-type state machine with an injected clock and an injected
repository protocol; no UI is required. `AutomationConversationTests` and `PrototypeStoreTests`
stay green.

### Slice C - persistence (needs storage review)

- Define `AutomationRepository` and a first `InMemoryAutomationRepository`.
- A GRDB implementation follows only after the storage scope, protection class, and schema review
  that [ADR 0003](../adr/0003-local-ledger-storage.md) started for the ledger. Unique constraints
  on the idempotency key and the live-run check are required, with an interruption test.
- Queue persistence depends on conversation storage (ADR 0005); until then the queue interface is
  ready but the state is session-only, and the UI must not claim it survives a restart.

Acceptance: a crash between "run created" and "run dispatched" leaves either no run or one
recoverable run, never a duplicate; the repository contract tests run against both implementations.

### Slice D - execution opportunities

| Step | Outcome | Verification |
| --- | --- | --- |
| D1 | Foreground tick: arm at the next due time while the app is active, revalidate on wake, suspend on background | Simulator + unit tests of the tick logic |
| D2 | `BGTaskScheduler` refresh/processing registration with expiration handling, behind a protocol and a fake | Device only [U]; simulator does not run background tasks |
| D3 | Shortcuts entry that invokes an approved Automation | Shortcuts setup test [U] |
| D4 | Local notifications for prepared reminders only; no inference at delivery | Permission-denied and prepared-content tests; delivery on device [U] |

Acceptance: no code path promises a background run or a delivery time; every path reports
freshness and failure honestly.

### Slice E - proactive delivery and Inbox lifecycle

| Step | Outcome | Tests |
| --- | --- | --- |
| E1 | Trigger taxonomy A-D and priority in the main-chat queue; urgent shows an in-app notice without interrupting an active section | Routing table, queue while active |
| E2 | Persisted queue item state (`queued`, `processing`, `resolved`) with a recheck before processing; opening or reading is not resolution | Resolved-before-process, read-only open |
| E3 | Inbox identity: stable key (kind, source ids, period), update in place, no merge of individually confirmed items; read state separate from outcome (`pending`, `accepted`, `dismissed`, `superseded`, `invalidated`) | Update, no-merge, invalidation |
| E4 | Inbox ordering: actionable first, then unread, then read, newest first | Ordering fixtures |
| E5 | Notification policy: one generic amount-free notification per analysis batch, provisional three-per-day cap, draft reminders unchanged | Copy and cap tests with a fake center |
| E6 | UI: Inbox shows outcomes and ordering; Automation detail shows the real schedule, next run, and run history including missed runs; the schedule editor replaces free text | UI tests and screenshots |

Acceptance: opening an item changes only read state; an Automation run result reaches Inbox only
when it has a finding; no item that needs individual confirmation is grouped.

### Slice F - memory and dreaming boundaries (deferred)

Documentation of the ADR 0011 boundaries only. Implementation waits for a later issue, as agreed,
and must settle memory retention, deletion, and sync scope first. No auto-extracted memory is
planned here.

## Milestones and dependencies

1. **M1 - Engine:** Slice A. Independent, mergeable first.
2. **M2 - Runtime:** Slice B, depends on A.
3. **M3 - Opportunities:** Slice D, depends on B; device checks can trail.
4. **M4 - Proactive and Inbox:** Slice E, depends on B (and the UI parts on the existing prototype).
5. **M5 - Persistence:** Slice C, depends on B and a storage review; queue persistence also on ADR 0005.
6. **M6 - Memory:** Slice F, deferred.

## Open numbers and risks

- The 15-minute floor, 20 Automation and 96 run/day limits are provisional [H] and need device measurement.
- iOS background opportunities are not guaranteed; BGTask behavior, force-quit, and locked access remain [U].
- Foundation `TimeZone` data can differ between Linux and Apple ICU; the DST tests must run on both.
- Notification permission, Focus, and grouped delivery need device checks.
- Prototype persistence is session-only; do not present queue or run history as durable before Slice C.

## Suggested issues (one outcome each)

1. Add the portable AutomationScheduling package with schedule types and validation.
2. Implement next-occurrence and DST gap/fold resolution with golden tests.
3. Implement bounded missed-occurrence counting and latest-occurrence collapse.
4. Add the Automation run record and due evaluation with revalidation.
5. Add idempotent dispatch, one live run, and skipped/manual-run joining.
6. Add missed-run policy and catch-up records with restart tests.
7. Add quiet runs, the no-update marker, and the deterministic pre-check protocol.
8. Add run history and Automation limits.
9. Add the foreground tick and scene-phase suspension.
10. Add BGTask, Shortcuts, and local-notification adapters with fakes.
11. Add proactive trigger priorities and the recheck-before-process queue.
12. Add Inbox identity, outcomes, and ordering.
13. Add the proactive notification policy with a fake center.
14. Update Inbox and Automation detail UI for schedules, outcomes, and run history.
15. Persist Automation state and runs in the local store after storage review.

## Implementation notes (2026-12-12)

- Slice A lives in the existing portable prototype target
  (`apps/ios/Tallylane/Prototype`, tested by `apps/ios/TallylaneTests`) instead of a new
  package. That target already runs on Linux through `Tools/test-linux.sh` and in the Xcode test
  target, so no build-system edit was needed. The schedule types stay Foundation-only and can be
  extracted later.
- Schedule decoding and normalization use the normalized Codable shape in
  `AutomationScheduleStorage.swift`; persisting it to a store is still Slice C.
- The deterministic pre-check is a protocol in Slice B; the data-version implementation lands with
  the data layer in Slice C.
- Slice B is `AutomationRuntime` with an in-memory store, an injected calendar, an Automation
  lifecycle state, and one live run. Slice E logic so far is `ProactiveTriggerClass`, queue
  priorities with a recheck hook, and Inbox outcome/ordering with update in place.
- Done after the follow-up: A (including the normalized Codable storage shape), B (including the
  data-version pre-check helper, the foreground timer and processing by time), the logic of E1-E5
  (routing classes, queue priority and recheck, Inbox identity/outcome/ordering, notification
  policy) and the dream cadence of F.
- Remaining, with reasons: C persistence (needs the storage and protection review, and the queue
  also needs conversation persistence from ADR 0005); D real BGTask, Shortcuts and notification
  adapters (app-target and device work; the simulator cannot exercise background tasks); E6 UI
  wiring (needs owner review of the screens); F memory sync and its UI controls
  (the lifecycle, pause/forget/conversation-deletion semantics, deterministic consolidation and the
  model review pass are settled in ADR 0012/0013 and implemented; sync itself has no code because
  the sync feature is not implemented).
