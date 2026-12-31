# Require sign-in and a network connection

Accepted 2027-01-01. The owner decided that Tallylane requires sign-up and sign-in and requires an internet connection, and that offline mode is removed. Not implemented yet.

## Decision

- A person signs up or signs in before using the app. The first verified sign-in creates the App account.
- The app requires a network connection. Without one, it says so and offers a retry instead of working offline.
- There is no local profile that exists without an App account, and no later step that links one.
- The **Server cache** remains a last-known view marked as stale, as in [ADR 0026](0026-server-first-account-data-and-bank-hub.md). It is never a place to work offline.

This extends ADR 0026, which already removed offline use for account and transaction data, to the whole app. It supersedes the local-profile and offline behavior in [ADR 0020](0020-local-personal-work-and-documents.md) where they conflict.

On-device processing stays on the device where supported. Signing in does not authorize sending images, message text, or other data beyond what the person approves.

## Considered options

- **Keep the local profile and link it later**: rejected by the owner.

## Open

- What happens to Tasks, Artifacts, manual entries, and pending Shortcut captures already stored only on a device.
- Whether a capture made without a network is queued for upload or refused.
- Sign in with Apple. It needs a paid Apple Developer membership [U]; Google sign-in needs an iOS OAuth client that is not configured yet.
- App Store review requirements for required sign-in, including account deletion and Sign in with Apple alongside Google [U].
