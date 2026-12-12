# Catch up the latest missed Automation run once

An **Automation** stores a normalized schedule with its own IANA time zone (default
`Asia/Ho_Chi_Minh`), independent of the device time zone. When scheduled occurrences are missed
because no execution opportunity existed, the next opportunity runs the latest occurrence once and
records the earlier ones as missed runs with a count and the period they cover; it never replays a
backlog. The owner may choose to skip instead, per Automation. A due occurrence is revalidated
against the stored definition before it runs, and each run carries an idempotency key over its
Automation, version, and processing window. Decided on 2026-12-12 from the mechanism study in
[openbot research](../research/openbot-proactive-and-routines-20261212.md).

## Considered options

- **Skip recurring occurrences by default**, as the studied openbot host does: rejected because
  Tallylane's ARCHITECTURE already leans to one catch-up for the latest relevant period, and a
  user who reopens the app after days should still get the current analysis rather than waiting
  for the next cycle.
- **Persist a hold window across restarts**, as openbot does: rejected for V1. Tallylane already
  stores the last run and the next due time, and iOS kills the app without notice, so a hold file
  adds state to reconcile without changing the one-catch-up policy.
- **Retry a failed model start on a 5/15/30-minute backoff**: rejected. A run that cannot get an
  approved model path becomes deferred and waits for the next opportunity, so it does not burn
  battery in a retry loop.
- **Use a third-party Swift cron package for the schedule engine**: not for V1. The available
  packages are small cron parsers (for example SwifCron, 38 stars, last updated 2026-11) and none
  supplies IANA-time-zone occurrence resolution with DST gap and fold handling, missed-occurrence
  accounting, or run policy; Foundation's `Calendar` supplies the calendar arithmetic.
  Re-evaluate a parser when custom cron expressions are added, keeping occurrence and policy
  logic here.

## Consequences

- **Missed run** rows are visible in run history; the UI must not imply that they executed.
- DST gaps move to the next valid local time, and a repeated hour runs once, at its first
  occurrence.
- Each Automation has at most one live run, including a deferred one. A due occurrence while it
  is live is recorded as skipped and the trigger advances; a manual request joins the live run.
- A per-Automation limit policy decides whether a due run waits or is recorded as skipped when
  the model usage limit is reached.
- A scheduled run with nothing to report posts no chat message but stays in run history.
- Before inference, a deterministic pre-check may skip a run when its source data has not
  changed, recording the reason.
- Runs are retained with their Automation and deleted with it. The provisional limits (a
  15-minute minimum interval, 20 Automations, 96 runs per day) require evaluation.
