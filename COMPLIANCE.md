# Tallylane product and source boundaries

> **Direction update (2026-12-30, [ADR 0026](docs/adr/0026-server-first-account-data-and-bank-hub.md)):** Account-scoped Work, Inbox, Chat, Automation, Memory, and Artifact records are **Server account data**; the app requires network access and keeps only a **Server cache** with a persisted stale marker and user invalidation. Earlier iCloud/Google Drive and client-encrypted hosted-sync directions (including [ADR 0016](docs/adr/0016-opt-in-tallylane-hosted-encrypted-sync.md)) are deprecated for account data. No end-to-end-encryption or provider-managed protection claim is made for Server account data. Server-side retention, deletion cascade, cross-border/data-residency, and legal gates require review before real user data.

The earlier provider-managed and hosted-encrypted sync decisions below are retained as historical boundaries, not approved legal conclusions for the Server account data direction. Provider permissions, lawful basis, disclosures, data scope, and release gates remain unresolved.

This document contains design requirements and a verification register, not legal conclusions. There has been no legal counsel review or App Review result. Sources are distinguished in [references](docs/research/references.md); the legal tables and original quotations remain unchanged in research prompt §3–§5 and §10.

## Data and connections

Tallylane does not log into banks, does not ask for or store bank passwords/OTP/session credentials, does not scrape bank apps, does not read SMS directly, and does not embed an aggregator SDK. Real bank/wallet samples for parser development must have sensitive data removed and must not be committed; synthetic fixtures live in the repository.

The primary ingest path is a user-owned SePay webhook: the user links their own bank in their own SePay account and configures SePay to send transaction webhooks to a Tallylane server endpoint. Tallylane server verifies webhook authenticity, applies idempotency, stores normalized transaction evidence, and exposes it to the authenticated client. SePay account API tokens, bank credentials, and stored webhook secrets are server-side only; only SHA-256 digests are stored. Creating or rotating a connection returns the per-connection webhook URL and API key once so the user can copy them into their own SePay configuration; the iOS app does not write the URL or key to the Server cache, keeps the key in memory only while shown, and never stores SePay account credentials or bank passwords. [ADR 0025](docs/adr/0025-sepay-user-webhook-ingest.md)

Manual entry, imported files, and shared screenshots remain supported user-provided inputs. Shortcut capture was removed on 2027-01-01. Manually entered transactions and drafts, including notes and earlier versions, are stored on the Tallylane server until the user deletes them; deleting one erases its history. Captures an earlier build kept on the device are deleted without being uploaded. The app does not read the message store, email store, or notifications directly, and it does not scan the device without user setup. [V, Apple]

The app requires network access to fetch account and transaction data from Tallylane services. AI processing remains on-device where the platform supports it; optional cloud AI routes through Tallylane-owned services with explicit disclosure/consent and minimum necessary data. No bank credentials are sent to SePay by Tallylane; SePay access is configured by the user in SePay.

Tasks, Projects, Artifacts, and the files a user attaches to them are uploaded to and stored on the Tallylane server. Attached files can contain sensitive financial material; the database stores them without application-level encryption, and account deletion must remove them. The privacy disclosure has to say this before real user data is processed.

Account-scoped Work, Inbox, Chat, Automation, Memory, and Artifact records are stored on the Tallylane server with optimistic revisions, a change feed, and soft-delete tombstones; account deletion cascades to records and changes. The iOS client requires network access and keeps a durable GRDB **Server cache** whose rows are marked stale when a refresh fails and that can be invalidated by the user. No offline mode, hidden offline queue, or end-to-end encryption claim applies. Production storage, retention, deletion/backup behavior, data residency, and cache protection require review and device tests before real data. [ADR 0026](docs/adr/0026-server-first-account-data-and-bank-hub.md)

SePay Bank Hub (partner flow) is modeled behind a default-off feature flag as an incoming-only adapter and remains unverified and disabled. It requires contract terms, pricing, per-bank coverage verification, retention, security/legal review, user consent, and a separate decision before support. The authenticated status route makes no bank or SePay provider calls. No bank is documented as verified for incoming-only coverage yet; bank-by-bank "incoming only" limits must be recorded and shown clearly before any bank is enabled. [I/H] [ADR 0026](docs/adr/0026-server-first-account-data-and-bank-hub.md)

Apple FinanceKit is not an alternative for Vietnam: Apple states that FinanceKit is currently available only in the US and UK, covers Apple Card, Savings, and linked US/UK bank accounts, and requires a FinanceKit entitlement and a business organization account [V, Apple][I]

### PCC and local protection caveats

Apple PCC is a separate optional path; no real financial data is authorized for PCC until privacy, disclosure, App Review, and platform gates are resolved. The selected local-protection direction (Class C) does not authorize real-data storage until device, SQLite sidecar, first-unlock, backup/restore, migration, and key-management gates are independently met.

## AI-generated content and figures

- AI observations and drafts have clear labels, sources that can be opened, and feedback/edit controls.
- Utilities calculate and validate amounts, totals, bills, and forecasts; do not use a figure inferred solely by the model.
- A Citation must point to the actual data or document supporting the information. Without sources, do not present it as an established finding.
- Do not recommend buying/selling/holding assets, select insurance products or loans, provide credit ratings, or give personalized tax advice.
- When general knowledge Q&A is introduced later, check each source's license; without a source, use a fixed response that evidence is insufficient. Questions within the advice boundary receive a deterministic refusal.

The wording examples in original prompt §4.4 are drafts [I] requiring review before release:

| Purpose | Vietnamese | English |
| --- | --- | --- |
| Answer label | Trả lời do AI tạo | AI-generated answer |
| Suggestion label | Gợi ý của AI | AI suggestion |
| Missing source | Mình chưa tìm thấy nguồn phù hợp trong kho kiến thức của ứng dụng nên không trả lời để tránh sai. | I couldn't find a suitable source in the app's knowledge base, so I won't answer, to avoid being wrong. |
| Advice refusal | Mình không thể trả lời câu hỏi này vì nó cần tư vấn từ người có giấy phép (ví dụ công ty chứng khoán hoặc đại lý bảo hiểm được cấp phép). Mình có thể giải thích nguyên tắc chung hoặc xem số liệu chi tiêu của bạn. | I can't answer this because it needs advice from a licensed professional (e.g. a licensed securities company or insurance agent). I can explain general principles or look at your own spending numbers. |

Draft disclaimer from the original source [I], for educational AI answers:

> **Thông tin chung mang tính giáo dục, không phải tư vấn đầu tư, bảo hiểm, thuế hay pháp lý.** Câu trả lời do AI tạo và có thể sai. Mỗi con số đều ghi nguồn và ngày cập nhật. Với quyết định cụ thể, hãy hỏi người có giấy phép.

> General educational information, not investment, insurance, tax or legal advice. Answers are AI-generated and may be wrong. Every figure shows its source and date. For specific decisions, ask a licensed professional.

## Automations and permissions

A model finding creates only a draft. The user approves the data, schedule/condition, and actions before activation. Scope changes require renewed approval; tools and the executor check actual permissions rather than merely following prompt wording.

An Automation is configuration data for supported utilities; it does not download or execute remote scripts, shells, or plugins. Drawing ideas from OpenCode v2 does not authorize the app to execute arbitrary code.

Notifications, Calendar/Reminders, and iCloud permissions are optional. Users who deny permission can still view data and Inbox in the app. Show execution time/data time clearly, because iOS background execution does not guarantee fresh analysis will finish on time [V-doc]/[I].

Draft-completion reminders create an actionable Inbox item immediately at draft creation; the first external notification is sent after a week if the draft is still incomplete, subject to system permission and runtime/notification limits. External notifications use generic, privacy-safe copy containing no amount or source. Tapping opens the relevant content. When several drafts are due, at most one external notification opens the draft-filtered list while Inbox retains and updates an actionable entry per draft. No guarantee of scheduling, notification delivery, or background execution is claimed.

## Tariffs and licenses

- EVN QĐ 2892/QĐ-BCT in the research: structure [V-original], tier prices [S], VAT and period allocation [U]. Use it for utility development only after checking official sources; the original vectors calculate from the research table and are not official bills.
- Sawaco: notice [V-original], tier prices [S]; do not label unchecked prices as official.
- Vietcombank XML: worked during the research test [V-original], terms and stability [U]; not yet an integration approved for release.
- OECD materials, government works, and legal texts have different usage conditions; check each document, license, date, translation, and attribution before inclusion in a knowledge pack.
- MoneyHelper has commercial/derivative restrictions according to the research [V-original]; SBV licensing is unverified [U]. Keep external links until reuse is permitted.

Estimating a bill type is a utility capability for Automations; it does not replace verification of tariffs, effective dates, taxes, and rounding rules.

## Pre-release worksheet

The [App Store review plan](docs/plans/app-store-review.md) maps these
boundaries to actual release behavior and acceptance evidence. The
[Apple source evidence](docs/research/apple-app-review-sources.md) records
the current primary rules and cross-checks the supplementary checklist.

| Item | Current status | What must be confirmed |
| --- | --- | --- |
| App Store 2.5.1 / 2.5.2 / 2.5.19 | [V-doc] rules, [I] application | Public APIs, data-only automation, full disclosure, and removal of unsupported release paths |
| App Store 3.2.1(viii), 5.1.1(ix) | [V-original]/[I] | Tracking/education positioning, publishing entity and account |
| Privacy policy, Support URL and privacy label | [V-source] Internal privacy notice in the app and on the landing site. [U] Public policy, publisher, support contact, and App Store Connect declarations | Public live URLs and in-app links, Server account data, transaction data, Server cache, SDKs, lookup, support/export |
| Privacy manifest | [V-source] App-owned UserDefaults reason is declared. [U] Final signed artifact and App Store Connect validation | Required-reason APIs, included SDK manifests/signatures, and merged archive privacy report |
| AI classification in Vietnam | [U] no legal counsel opinion yet | Applicable law, classification before use and when functionality changes |
| Personal and sensitive financial data | [S]/[U] for some original provisions | Grounds for processing, data deletion, impact assessment, cross-border transfers if any |
| Educational content / advice | Product boundary approved; legal status [U] | Vietnamese wording, refusals, AI labels, sources, and markets |
| Deletion and sync | [I] requirements | Server account data deletion cascade, Server cache invalidation and derived-data deletion; cache refresh must not restore deleted records; earlier hosted encrypted sync is deprecated |
| International release | Not the initial market | US/EU laws and conditions, languages, pricing, and source data |

Legal quotations in the prompt are preserved research evidence, not legal validation by this context-building session. Verification work and owners are listed in [TODO.md](TODO.md).
