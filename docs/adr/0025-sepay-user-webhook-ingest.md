# Replace V1 capture with user-owned SePay webhook ingest

Replace the V1 "Shortcuts capture only" decision with a user-owned SePay
ingest flow. A Tallylane server endpoint receives transaction webhooks that the
user configures in their own SePay account, normalizes them, and exposes them to
the authenticated Tallylane client. The iOS app does not hold SePay API tokens,
webhook secrets, bank credentials, or OTPs.

This allows users to provide transactions through SePay (self-serve account they
control) instead of relying on notification Shortcuts, which are narrow and
fragile across banks. Bank Hub is recorded as a later partner variant; it needs
contract, pricing, bank-by-bank coverage, and legal review before support.

The server is the ingest boundary: it verifies webhook authenticity, applies
idempotency by SePay transaction id, stores normalized source evidence, and
forwards account/transaction data to the client over authenticated Tallylane
API calls. The app always needs network to fetch account and transaction data;
on-device AI processing remains available when the platform supports it.

## Considered options

- **Keep Shortcuts-only V1 (ADR 0007)**: no aggregator dependency, but coverage
  is narrow, device/permission dependent, and unsupported for most banks.
- **Direct bank login/scraping or embedded aggregator SDK**: rejected. It
  requires credentials or opaque third-party code and expands compliance risk.
- **User-owned SePay webhook/API through Tallylane server**: selected. User
  controls their SePay account and bank link; Tallylane receives only
  transaction data the user configured for delivery. Secrets stay server-side.

## Consequences

- SePay webhook secrets and any SePay API tokens are server-only configuration.
- Dedup uses normalized bank code and bank reference first; amount/time/content
  matches are review-only and never auto-merged.
- Offline mode is not a product goal for this direction; network is required for
  account/transaction fetch. Local AI remains on-device where available.
- Apps/web remains a landing page and must not receive or process financial data.
- Bank Hub coverage, "incoming only" banks, SePay data retention, and SePay
  terms for third-party delivery must be verified before release claims.
- Account-scoped Work/Inbox/Chat/Automation/Memory/Artifact data follows
  [ADR 0026](0026-server-first-account-data-and-bank-hub.md): **Server
  account data** as source of truth, network-required client with **Server
  cache** only, and Bank Hub modeled behind a default-off unverified feature
  flag without provider calls.
