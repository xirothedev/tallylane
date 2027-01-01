# Require sign-in and a network connection

Accepted 2027-01-01. The owner decided that Tallylane requires sign-up and sign-in and requires an internet connection, and that offline mode is removed. All data moves to the server and the device keeps only a cache. Offline use may return in two to three years, when supported hardware makes it worthwhile.

The server is hosted on Vercel.

## Decision

- A person signs up or signs in before using the app. The first verified sign-in creates the App account.
- The app requires a network connection. Without one, it says so instead of working offline, and continues when the connection returns.
- There is no local profile that exists without an App account, and no later step that links one.
- The **Server cache** remains a last-known view marked as stale, as in [ADR 0026](0026-server-first-account-data-and-bank-hub.md). It is never a place to work offline.

This extends ADR 0026, which already removed offline use for account and transaction data, to the whole app. It supersedes the local-profile and offline behavior in [ADR 0020](0020-local-personal-work-and-documents.md) where they conflict.

On-device processing stays on the device where supported. Signing in does not authorize sending images, message text, or other data beyond what the person approves.

## Status

Implemented: Google sign-in, the signed-in and online gate, and sign-out. Debug builds on the Simulator skip the gate for automated tests unless launched with `-require-sign-in`.

Implemented on the server, with no copy written to the device:

- Tasks and Projects, as `work` account records.
- Artifacts, as `artifact` account records, and their attached files through `/v1/me/attachments/:id`. A file is at most 3 MB so that its request fits the host's body limit [U].
- The Settings account screen, which reads `/v1/me`.
- Automations the user creates, edits, approves, pauses, or deletes, as `automation` account records: the definition and its approval state. Untouched sample Automations are not stored. Their conversations, runs, and results are not stored either.
- Manually entered transactions and their drafts, including earlier versions of a recorded entry, through `/v1/me/manual-transactions`. The app reads every page, and reports a full account as such. A failed write changes nothing on screen and reloads the server's copy.

An edit appears at once and is sent in order. If the server refuses it, the app reloads the server's copy and says so; an edit not yet sent is lost if the app is terminated first.

The workspace database of an earlier build is copied to the first account that signs in and then deleted. If a file cannot be uploaded, the database is renamed and kept but never read again.

Removed on 2027-01-01 by the owner's decision, because SePay replaces it:

- Shortcut capture of notification text and photos, with its App Intents, setup screen and pending-capture store. This retires [ADR 0005](0005-pending-notification-capture-storage.md). The first launch of a newer build deletes any captures an earlier build left on the device, without uploading them.
- The local SQLite transaction ledger of [ADR 0003](0003-local-ledger-storage.md).

Not stored at all:

- Chat, Inbox, and Memory prototype state, and Automation conversations and runs, which live only for the session.
- The Debug-only synthetic forecast pilot.

Before a release build can sign anyone in:

- A production API does not start without `GOOGLE_CLIENT_ID` and `GOOGLE_IOS_CLIENT_ID`. Staff use the same Google client and are authorized by `ADMIN_EMAILS`. Customer sign-in has no rollout switch and no flag that turns it off, because the app cannot be used without it.
- The app build needs `TALLYLANE_API_BASE_URL`. The TestFlight workflow reads it from the repository variable of the same name.
- The Vercel account must be unblocked.

## Considered options

- **Keep the local profile and link it later**: rejected by the owner.

## Open

- Whether attached files stay in Postgres or move to object storage, and the retention policy. The API enforces per-account quotas (`apps/api/src/account-data/limits.ts`).
- Whether a capture made without a network is queued for upload or refused.
- Sign in with Apple. It needs a paid Apple Developer membership [U].
- App Store review requirements for required sign-in, including account deletion and Sign in with Apple alongside Google [U].
