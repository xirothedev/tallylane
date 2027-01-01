# Capture through Shortcuts; no bank connection in V1

> **Superseded by [ADR 0025](0025-sepay-user-webhook-ingest.md)** (2026-12-28): V1 capture direction changed to user-owned SePay webhook ingest through the Tallylane server. The no-credentials/no-scraping constraints remain.

Tallylane receives financial data only from the user: manual entry, files, shared screenshots, and user-configured Shortcuts automations (Notification, Message, and Wallet Transaction triggers). It does not log into banks, scrape bank apps, or embed an aggregator, because V1 stays out of account access and money movement and keeps analysis on device. Apple's FinanceKit is not an alternative in Vietnam: it covers only the US and UK. A possible later expansion to an official provider API keeps only an import-source seam; no provider is supported or promised. The project owner approved this decision on 2026-12-08.

## Considered options

- **Bank login, scraping, or an aggregator in V1**: prohibited by [COMPLIANCE.md](../../COMPLIANCE.md); it would require credential handling and a server-side component outside the on-device boundary, plus legal review.
- **FinanceKit**: unavailable in Vietnam, and requires an Apple entitlement and an organisation account.
- **Official bank API or partnership**: deferred until a documented provider API, a concrete partner, and any required licenses exist.

## Consequences

- Coverage depends on the user's settings (hidden previews, Face ID app lock, Focus, muted notifications), so support is reported per app in levels (captured, parsed, categorized), never as one "N banks" count.
- Per-bank parsers are built only from real redacted samples; an app without a parser still goes to review through the generic parser, never silently dropped.
- The Message trigger is the preferred automatic path for banks that send SMS alerts while Notification trigger background behavior remains unverified.
