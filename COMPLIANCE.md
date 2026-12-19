# Tallylane product and source boundaries

> **Owner-requested change under review:** The owner now wants account-wide sync
> by default across Apple/Google sign-in, replacing the earlier opt-in product
> preference, and has reversed the earlier end-to-end-encryption and user-held
> recovery-key requirement in favor of the selected provider's managed
> protection and recovery. The opt-in and encryption entries below record former
> boundaries, not approved legal conclusions for the new proposal. Provider
> permissions, lawful basis, disclosures, data scope, and release gates remain
> unresolved; no new transmission or encryption claim is authorized by this note
> alone. See [PRODUCT.md](PRODUCT.md) and
> [ADR 0004](docs/adr/0004-provider-managed-cloud-protection.md).

The provider-managed decision applies to iCloud and Google Drive. The owner separately selected opt-in, client-encrypted Tallylane-hosted sync for a synthetic-first prototype. Its data boundary and purge requirements require verification before real-data transport. [Hosted sync decision](docs/adr/0016-opt-in-tallylane-hosted-encrypted-sync.md)

This document contains design requirements and a verification register, not legal conclusions. There has been no legal counsel review or App Review result. Sources are distinguished in [references](docs/research/references.md); the legal tables and original quotations remain unchanged in research prompt §3–§5 and §10.

## Data and connections

| Approved scope | Requirement |
| --- | --- |
| Transaction data | Entered by the user, shared as screenshots, supplied in files, or deliberately passed through Shortcuts |
| AI analysis | Prefer on-device SystemLanguageModel. Planned cloud paths are Apple PCC and optional third-party inference through the Tallylane API. Each requires its own provider and data review. |
| Banking and money | No bank login/scraping, aggregator integration, payment execution, or custody of money; a documented, permitted, user-initiated payment handoff may be offered |
| iCloud / Google Drive | Requested: sync by default with one user-selected primary provider. Not an approved transmission scope until provider permissions, privacy review, and security gates are satisfied; verify provider-managed protection and never claim end-to-end encryption without verification |
| Tallylane-hosted sync | Separate opt-in primary destination. Start with synthetic Transactions and Spending accounts. Verify client-side encryption, key recovery, metadata minimization, access isolation, and the 30-calendar-day purge of Tallylane-controlled copies (the hosted storage cleanup step in the deletion worker) before enabling any real-data flow. [Hosted sync decision](docs/adr/0016-opt-in-tallylane-hosted-encrypted-sync.md) |
| Public lookup | Only for approved requests/configuration, calling the endpoint directly; do not send transactions beyond the permitted scope |
| Lookup secrets | User-provided if needed; store in Keychain, without embedding shared keys or putting them in logs/CloudKit |
| Diagnostic telemetry | Opt-in local session counts use fixed event kinds. Remote ingestion remains gated. Future reporting uses aggregate data with no personal identifiers, financial content, or raw logs. [Telemetry decision](docs/adr/0014-aggregate-diagnostic-telemetry.md) |
| Retained feedback | On device, viewable/editable/deletable; this does not imply consent to send data elsewhere |

Shared screenshots can contain highly sensitive financial information. Ask the user whether to retain the original locally or delete it after review; do not include originals or unredacted derived text in logs, fixtures, tickets, or QA captures. Synthetic data is required for shared development evidence. A deleted image cannot be shown as an available source. Verify the behavior of app-owned temporary files and any operating-system copies before making deletion guarantees. An interrupted review may resume from a protected local temporary original; this is a product requirement, not evidence that the file, its protection, or its deletion has been verified.

Choosing an image or file in the Document editor retains a local copy when the user saves the Document. Task links reference the Document instead of duplicating attachments. Document content and attachment bytes stay outside model inputs, diagnostics, and app sync in the personal scope. Local deletion removes content from the active store. System backups, temporary preview files, and file protection need independent verification. [Personal work and document storage](docs/adr/0020-local-personal-work-and-documents.md)

The fixture Chat stores its latest greeting timestamp in its own UserDefaults
domain, without storing Chat text or financial data there. The privacy manifest
declares `NSPrivacyAccessedAPICategoryUserDefaults` with reason `CA92.1` for
this app-owned use, per [Apple's required-reason API guidance](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype).
Backup, restore, and migration of that marker remain
unverified; this is not approval for real financial-data storage or sync.

The owner's 2026-12-08 choice of Class C as the local financial-data protection direction is not a privacy or security approval for production. Verify the actual database, sidecars, temporary files, key lifecycle, backup behavior, and lock-state failure handling before accepting real financial data. This choice does not decide app-managed cloud encryption, recovery, or provider permissions, and does not justify claims of physical deletion or guaranteed background access. The owner does not want a separate in-app explanation of the protection-class tradeoff; applicable disclosures and system permission requirements remain in force.

### Apple PCC and future cloud models

PCC is server-side processing, not an on-device model. The owner intends to use it when more capability is needed or the on-device model is unavailable. The proposed automatic enablement with disclosure in terms and no in-app notice is conditional on sufficient protection and is not a final consent or release decision. Before transmitting financial data to PCC, verify Apple documentation applicable to third-party app requests, entitlement and device availability, data categories and minimization, retention and access, privacy labels and App Review requirements, and applicable legal and disclosure obligations. Obtain appropriate review where needed; do not treat Apple's general security claims as legal approval.

Apple describes PCC's security architecture and states that personal data is processed for the request and not retained ([Apple Security](https://security.apple.com/blog/private-cloud-compute/)); Apple also describes limited request metadata in its [privacy information](https://www.apple.com/legal/privacy/data/en/intelligence-engine/). These are Apple statements, not independent verification of this application's integration. Specific applicability to Foundation Models requests from third-party apps, training and retention details, and required disclosures remain [U]. No real financial data is authorized for PCC until these gates are resolved.

The owner selected the Tallylane API as the route for optional third-party inference when a device cannot run an approved local model. Before real-data use, review both Tallylane's handling and the model provider's processing terms, retention, data location and deletion. Apple requires disclosure and explicit permission before personal data is shared with a third-party AI provider. Where data crosses borders, assess the actual flow under applicable Vietnamese privacy requirements. Provider selection, approved fields and consent behavior remain open. [Cloud routing decision](docs/adr/0022-route-optional-cloud-ai-through-tallylane.md) · [App Review Guidelines §5.1.2(i)](https://developer.apple.com/app-store/review/guidelines/#data-use-and-sharing) · [Vietnam Decree 356/2025/NĐ-CP](https://datafiles.chinhphu.vn/cpp/files/vbpq/2026/01/356-nd.signed.pdf)

UserNotifications and notification extensions handle the app's own notifications [V-original]. The path for receiving notifications from other apps is user-configured Shortcuts, with fields and conditions requiring device testing [S]/[U]. Do not use private APIs or Accessory Notifications to read bank notifications.

Do not describe data as “never leaving the device” when users can enable iCloud or when an approved PCC path is in use. Sync passes data through provider infrastructure, and provider-managed protection differs from the owner's earlier end-to-end-encryption requirement. The original research notes that iCloud protection depends on the data type and Advanced Data Protection [V]/[I]; verify the actual configuration and never claim end-to-end encryption or provider access properties without verification.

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
| Privacy policy, Support URL and privacy label | [V-source] Internal privacy notice in the app and on the landing site. [U] Public policy, publisher, support contact, and App Store Connect declarations | Public live URLs and in-app links, actual transmitted data, SDKs, iCloud, lookup, support/export |
| Privacy manifest | [V-source] App-owned UserDefaults reason is declared. [U] Final signed artifact and App Store Connect validation | Required-reason APIs, included SDK manifests/signatures, and merged archive privacy report |
| AI classification in Vietnam | [U] no legal counsel opinion yet | Applicable law, classification before use and when functionality changes |
| Personal and sensitive financial data | [S]/[U] for some original provisions | Grounds for processing, data deletion, impact assessment, cross-border transfers if any |
| Educational content / advice | Product boundary approved; legal status [U] | Vietnamese wording, refusals, AI labels, sources, and markets |
| Deletion and sync | [I] requirements | Local/iCloud and derived-data deletion; sync must not restore deleted records |
| International release | Not the initial market | US/EU laws and conditions, languages, pricing, and source data |

Legal quotations in the prompt are preserved research evidence, not legal validation by this context-building session. Verification work and owners are listed in [TODO.md](TODO.md).
