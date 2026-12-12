# Research: OpenBot routines and attention for Tallylane Automations and proactive delivery

Research date: **2026-12-12**. This is research, not an implementation, an ADR, or a
change to product behavior. The decisions it informs are in [ADR 0010](../adr/0010-automation-schedule-and-missed-runs.md),
[ADR 0011](../adr/0011-proactive-delivery-and-inbox-lifecycle.md), and [PRODUCT.md](../../PRODUCT.md).

**Subject:** [nightly-labs/openbot](https://github.com/nightly-labs/openbot), studied read-only from
the submodule in `references/openbot` at commit `97869c50b82a0ab09e6054fa950c48e2c10ac29d`
(`v0.88.0-21-g97869c50b8`). License: PolyForm Noncommercial 1.0.0. No openbot code was copied
into Tallylane, and none was executed.

**Labels:** [V] is a statement read directly in the pinned openbot source. [I] is a proposed
inference or a Tallylane design option. [H] is an untested hypothesis. [U] is unknown or not
verified. [V-doc] is a statement in accessible first-party documentation, scoped to what its
author says. This session ran no build, test, model inference, or device operation.

OpenBot is a local-first desktop workspace for persistent AI agents. It runs an Electron host on
a computer, and the iPhone app is a client of that host. It has a large surface (agents, channels,
teams, browser control, workflows); this note studies only the two mechanisms that match
Tallylane's Automations and proactive delivery: **routines** and the **attention queue**.

## Decision-relevant answer

- [V] A routine is a saved instruction plus a trigger. Its runs are separate rows, and each run
  enters the agent's mailbox delivery queue before the agent executes it.
- [V] One process-wide timer serves every routine. It sleeps at most 60 seconds, so a long
  suspension never causes a late wake to be trusted, and each due item is revalidated against the
  database before it runs.
- [V] Missed occurrences are never replayed as a backlog. Earlier occurrences are recorded as
  cancelled runs with a count and the range they cover. A policy then decides between one
  catch-up run for the latest occurrence and skipping to the next future occurrence.
- [V] Schedule algebra is a pure shared package: five-field cron, explicit IANA time zone, DST
  gap and fold handling, and a minimum interval.
- [V] Scheduled runs are **quiet**: they post to the conversation only when they have content.
  `[[no-update]]` or the `routine_no_update` tool suppresses the message.
- [V] The "attention queue" is a read-only projection of pending user asks and unread finished
  turns. It is not a proactive-agent module and it stores nothing.
- [I] The parts worth adopting in Tallylane are the schedule algebra, missed-run accounting, due
  revalidation, run idempotency, quiet runs, the deterministic pre-check, and the action-first
  ordering of attention. The always-on host, the desktop timer, and shell check scripts are not
  adoptable on iOS.
- [U] Nothing in openbot establishes iOS background execution. Its mobile app does not run
  routines; the host does.

## Vocabulary mapping

| OpenBot term | Tallylane term | Note |
| --- | --- | --- |
| Routine | **Automation** | An instruction plus a schedule or condition. |
| Routine trigger | Automation schedule or condition | Stored separately from the definition, with `next_run_at`. |
| Routine run | **Automation run** | One execution with its own status, error, and missed range. |
| `run_in: thread` | **Automation conversation** | One stable thread per routine, not one per run. |
| `run_in: chat` | Delivery into the **Main chat conversation** | The proactive path. |
| Missed run | **Missed run** | A recorded occurrence that did not execute. |
| Quiet run / no-update | A run with nothing to report | Kept in run history, absent from chat. |
| Check script | Deterministic pre-check | Code decides whether the model is needed. |
| Attention queue | Inbox, partially | OpenBot's queue holds asks and unread turns, not findings. |

## 1. Routine definition and storage [V]

A routine stores a name, an instruction, an `active` flag, an IANA time zone, a
`limit_policy` (`wait` or `skip`), a `missed_policy` (`skip` or `run-once`), an optional
`run_in` (`chat` or `thread`), an optional `check_script`, and timestamps
(`src/backend/routine-store.ts`). Its trigger is a separate row with `next_run_at` and the
schedule JSON. Runs and triggers are written through an event-sourced dispatch, not a bare update
(`advanceTrigger`, `#recordMissed`).

OpenBot has no draft/awaiting-approval state machine for routines: `active` is a boolean, and a
`once` trigger is completed by setting the routine inactive. Tallylane's proposed
draft/awaitingApproval/active/paused/archived states
([ARCHITECTURE.md](../../ARCHITECTURE.md)) are richer, and this study does not change them.

A run records `kind` (`scheduled` or `manual`), `source` (`test`, `script`, `webhook`),
`scheduledFor`, status (`queued`, `running`, `needs-attention`, `succeeded`, `failed`,
`interrupted`, `cancelled`), error text, `missed_count`, `missed_until`, and its mailbox
`deliveryId` (`packages/contracts/src/team-protocol/routine-recovery-v1.ts`). Runtime error text
is truncated at 100,000 characters in that contract.

## 2. Due detection and the timer [V]

`RoutineTimer` (`src/backend/routine-timer.ts`) is one timer for every routine source:

- It computes the earliest `nextDueAt` across all sources and sleeps until then, capped at
  `MAX_DELAY = 60_000` ms. A wake earlier than the due time simply re-arms.
- It enforces a `MIN_REFIRE_GAP` of 2 seconds, guards against reentrancy, and fires
  uninterruptibly; it re-arms in a finalizer.
- It can be `suspend`ed (for sleep/offline) and `hold`ed (for restart windows), each clearing the
  pending timer.
- A database read failure re-arms after the maximum delay and reports one error until a read
  succeeds again.

`RoutineScheduler.processDue` (`src/backend/agent/routine-scheduler.ts`) re-reads each due routine
and proceeds only if it is still active and its trigger id and `nextRunAt` equal the values in the
due snapshot. A routine edited or deleted between the read and the processing is therefore
dropped, not run with stale configuration. The repository has an e2e script for this
(`scripts/routine-due-revalidation-e2e.ts`).

If a run for the same routine is already live, or a usage limit applies and the policy is
`skip`, the due occurrence is recorded as skipped with a reason and the trigger is advanced.

## 3. Missed runs and restart [V]

OpenBot persists a hold window `{since, until, restart}` in `routine-hold.json`
(`src/main/routine-hold-file.ts`). It is written when the app restarts or sleeps, and it is read
and deleted at the next start. A restart within 30 minutes of the previous window extends that
window instead of starting a new one (`ROUTINE_HOLD_RESTART_LIMIT_MS`).

At startup `skipMissed(now, held)` runs for every active routine (`src/backend/agent-service.ts`):

- An occurrence inside the hold window is left alone, so it stays eligible for one catch-up run
  after the restart. This distinguishes "the app was closed" from "the occurrence is old".
- For a recurring schedule past due, it counts occurrences since the last scheduled run. With
  `missed_policy: "run-once"` it records all but the latest as missed and advances to the latest,
  which then runs. With `"skip"` it records all of them and advances to the next future
  occurrence.
- For a `once` schedule past due, it completes the trigger if a run already exists; otherwise
  `"run-once"` leaves it to fire and `"skip"` records it missed and completes it.

A missed run is a `cancelled` run row with `missed_count` and `missed_until`, so the history
shows how many occurrences and which period were skipped without creating that many rows. When
consecutive skips have the same reason, `#extendSkipped` extends the existing row instead of
adding another.

Counting is bounded. `missedOccurrences` walks at most `MISSED_WALK_LIMIT` occurrences, then
resumes the search inside expanding windows (1 hour, 1 day, 32 days, 400 days, unbounded) so a
routine that was dormant for a year still reports a count and the newest occurrence without
walking every occurrence.

Defaults: recurring schedules default to `missed_policy: "skip"`; `once` schedules default to
`"run-once"`. `limit_policy` defaults to `wait`, and is forced to `wait` for `once`.

## 4. Schedule algebra [V]

`packages/team-client/src/routine-schedule.ts` is shared by the host and both clients, so the
calendar shown and the run fired use the same code. It supports:

- `once` (local date and time, resolved against the time zone, searching up to 3 hours for a
  valid instant when the local time does not exist),
- `interval` with a fixed anchor instant,
- `hourly`, `daily`, `weekdays`, `weekly`, `monthly`,
- `advanced` (days of month or weekdays, months, a time list or an every-N-minutes/hours step),
- `custom` five-field cron.

Details worth keeping:

- `validateStoredRoutineSchedule` rejects an interval under `ROUTINE_MINIMUM_INTERVAL_MINUTES`
  (3 minutes in `packages/contracts/src/ipc-routines.ts`) and rejects a cron expression that
  produces two occurrences closer than that, checked over 200 occurrences.
- Time-zone conversion uses `Intl.DateTimeFormat` with `timeZone`, and `zonedDateTimeCandidates`
  returns zero, one, or two instants for a local time. A DST gap has no candidate, so the search
  moves forward by minute until the next valid local time. A DST fold has two, sorted: searching
  from before the fold returns the first, while a search that starts inside the fold can return
  the second, so openbot may run a repeated local time twice. Tallylane deliberately treats a
  local time as handled once the first occurrence is past ([ADR 0010](../adr/0010-automation-schedule-and-missed-runs.md)).
- When both day-of-month and day-of-week are restricted, a day matches either one, as in standard
  cron. Sunday is accepted as 7 and normalized to 0.
- `collapseMissedOccurrences(schedule, timezone, from, now)` walks from the last occurrence to
  the newest one at or before `now`, and returns that occurrence plus the next one. The caller
  runs the latest occurrence once and advances the trigger, so the intermediate occurrences are
  never dispatched.

## 5. Run creation, delivery and retry [V]

A due routine creates a run synchronously, then dispatches it into the agent mailbox
(`#enqueueRunEffect`):

- The delivery idempotency key is `routine:<triggerId>:<scheduledFor>` for scheduled runs, and
  `routine:manual:<runId>` for manual runs. Re-dispatch cannot create a second delivery.
- The delivery is a FIFO mailbox item with a hold reason while it waits: `active-turn`,
  `provider-start`, `usage-limit`, `sign-in`, or `stopped-turn`, each with a user-visible
  explanation (`QUEUED_RUN_REASONS`).
- `RoutineStartRetry` retries a failed start after 5, 15, then 30 minutes, and can repeat the last
  delay. It stops retrying when the provider resumes.
- If the routine is paused while a run is active, the next occurrence is recorded as
  `paused-by-run` with its scheduled time (`markPausedByRun`).
- Deleting a routine cancels its queued deliveries and interrupts its live runs.
- A run in a thread uses a stable per-routine thread (`routineThread`), so all runs and the user
  share one **Automation conversation**. A run in chat is delivered into the main conversation.

## 6. Quiet runs [V]

`src/backend/agent/routine-quiet-runs.ts` treats every scheduled, webhook, or script run as
quiet. After the turn, if the agent wrote `[[no-update]]` (or a provider's `[silent]` marker),
or called the `routine_no_update` tool, the markers are dropped. A turn with no other content
leaves nothing in the conversation. A run that has content is kept, and a `routine_report_failure`
tool reports a failure. Filler answers such as "no output" are recognized. This is why a routine
that finds nothing does not spam its thread.

## 7. Attention queue and push [V]

The attention queue (`src/backend/agent/attention-queue.ts`, `attention-registry.ts`) is:

- **Pending asks:** provider prompts (questions), approvals, and browser takeovers, kept in
  memory keyed by request, with `saving`, `detached`, and `released` variants. A prompt detaches
  after at most 10 minutes and a detached question can hold a restart for 24 hours. Turn end
  expires prompts and approvals. Boot recovery marks every open question prompt expired.
- **Unread results:** a finished turn on an idle task whose thread is still unread.
- A **read-only projection**: it is rebuilt per request, stores nothing, shows one item per task,
  keeps only the latest reply text (200-character title, 500-character summary, at most 100
  items), and puts waits before unread results, each newest first. A thread with a pending wait
  is not also shown as an unread result.
- **Cleared by real activity:** reading the thread removes the unread item, answering removes the
  wait, and a user message closes detached prompts.

The mobile app receives push through a Notification Service Extension that decrypts a sealed
payload with keys from the App Group (`apps/mobile/plugins/notification-service/NotificationService.swift`).
The registration includes `away: !foreground`
(`apps/mobile/src/features/push-notifications/use-push-notifications.ts`), so the host pushes only
when the person is away. There is no module named "proactive": proactivity is routines plus push
plus this attention list.

## 8. Mobile app and iOS limits [V]

- The phone registers one `BGAppRefreshTask` (`run.openbot.mobile.refresh`) and submits its
  request with `earliestBeginDate = now + minutes`; the JS constant is 15 minutes
  (`apps/mobile/modules/background-refresh/ios/BackgroundRefreshModule.swift`). It has an
  expiration handler and a 10-second wait if JS has not attached a listener.
- The JS work stops itself at 25 seconds. It reconnects to known servers, waits for each
  connection to settle, saves the encrypted workspace cache and widget data, and skips when the
  app is foreground, another refresh runs, or the system aborts it
  (`apps/mobile/src/features/workspace/context/use-background-refresh.ts`).
- [V] The phone does **not** run routines. `src/main/team-api/route-agent-routines.ts` exposes
  list/create/update/delete/test/run-history routes to the host, and the host's `RoutineTimer`
  executes them. The phone edits definitions and reads results.
- [V-doc] `earliestBeginDate` is a lower bound; the system decides when a background task runs.

## 9. What Tallylane adopts

Recorded as decisions in ADR 0010 and ADR 0011. In short:

| Mechanism | Tallylane response |
| --- | --- |
| Pure shared schedule algebra with time zone, DST gap/fold, minimum interval | Adopt. |
| Single timer capped at a short sleep plus due revalidation | Adapt: arm at the next due time while active, and revalidate on every wake. |
| Missed-run records with count and range, no backlog | Adopt. |
| Default missed policy | Change: Tallylane catches up the latest occurrence once by default (`run-once`), with `skip` selectable per Automation. |
| Hold window across restart | Drop in V1: the persistent last-run and next-due values are enough on iOS. |
| Mailbox FIFO, idempotency keys, one live run, deferred start | Adopt in a simplified form. |
| Start retry after 5/15/30 minutes | Reject for model runs: a deferred run waits for the next opportunity. |
| Quiet runs and no-update marker | Adopt as internal behavior. |
| Shell check script | Adapt as a deterministic pre-check in code; no shell on iOS. |
| Attention queue as a projection | Adapt: Tallylane's Inbox is persisted domain data, so only the ordering and read semantics carry over. |
| Always-on host executing routines | Reject: iOS has no such runtime. Execution stays opportunistic. |
| Custom cron UI and webhook triggers | Defer beyond V1. |

## 10. Limits of this study

- [U] OpenBot is a desktop/server product. Its timer, mailbox, and always-on assumptions do not
  transfer to an iPhone, and nothing here verifies iOS background behavior. Tallylane's existing
  Apple documentation evidence in
  [proactive-agent-memory-evidence.md](proactive-agent-memory-evidence.md) remains the platform
  basis.
- [U] The attention queue is not a proactive-finding system and was not studied as one. OpenBot's
  Inbox-like behavior is thin compared with Tallylane's planned Inbox lifecycle.
- [U] OpenBot's memory and workflow mechanisms were outside this study.
- [H] The proposed numbers (a 15-minute minimum interval, 20 Automations, 96 runs per day) are
  starting points that need evaluation with synthetic data and device measurement.
