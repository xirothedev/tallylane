# Tallylane product and source boundaries

This document contains design requirements and a verification register, not legal conclusions. There has been no legal counsel review or App Review result. Sources are distinguished in [references](docs/research/references.md); the legal tables and original quotations remain unchanged in research prompt §3–§5 and §10.

## Data and connections

| Approved scope | Requirement |
| --- | --- |
| Transaction data | Entered by the user, shared as screenshots, supplied in files, or deliberately passed through Shortcuts |
| AI analysis | On device with SystemLanguageModel; no switch to PCC or a cloud LLM |
| Banking and money | No bank login/scraping, aggregator integration, payment execution, or custody of money; a documented, permitted, user-initiated payment handoff may be offered |
| iCloud | Opt-in; explain which data syncs through the user's iCloud |
| Public lookup | Only for approved requests/configuration, calling the endpoint directly; do not send transactions beyond the permitted scope |
| Lookup secrets | User-provided if needed; store in Keychain, without embedding shared keys or putting them in logs/CloudKit |
| Telemetry | No service or SDK yet; keep transmission disabled by default. The original research proposes opt-in counters [I], with no implementation decision yet |
| Retained feedback | On device, viewable/editable/deletable; this does not imply consent to send data elsewhere |

Shared screenshots can contain highly sensitive financial information. Ask the user whether to retain the original locally or delete it after review; do not include originals or unredacted derived text in logs, fixtures, tickets, or QA captures. Synthetic data is required for shared development evidence. A deleted image cannot be shown as an available source. Verify the behavior of app-owned temporary files and any operating-system copies before making deletion guarantees.

UserNotifications and notification extensions handle the app's own notifications [V-original]. The path for receiving notifications from other apps is user-configured Shortcuts, with fields and conditions requiring device testing [S]/[U]. Do not use private APIs or Accessory Notifications to read bank notifications.

Do not describe data as “never leaving the device” when users can enable iCloud. The original research notes that iCloud protection depends on the data type and Advanced Data Protection [V]/[I]; verify the actual configuration before using the phrase “end-to-end encrypted.”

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

| Item | Current status | What must be confirmed |
| --- | --- | --- |
| App Store 2.5.1 / 2.5.2 | [V-original] rules, [I] application | Public APIs; data-only automation; actual capabilities |
| App Store 3.2.1(viii), 5.1.1(ix) | [V-original]/[I] | Tracking/education positioning, publishing entity and account |
| Privacy / privacy label | No app or network implementation yet | Actual transmitted data, SDKs, iCloud, lookup, support/export |
| Privacy manifest | [U] in the research | Required-reason APIs and manifest based on the actual SDK |
| AI classification in Vietnam | [U] no legal counsel opinion yet | Applicable law, classification before use and when functionality changes |
| Personal and sensitive financial data | [S]/[U] for some original provisions | Grounds for processing, data deletion, impact assessment, cross-border transfers if any |
| Educational content / advice | Product boundary approved; legal status [U] | Vietnamese wording, refusals, AI labels, sources, and markets |
| Deletion and sync | [I] requirements | Local/iCloud and derived-data deletion; sync must not restore deleted records |
| International release | Not the initial market | US/EU laws and conditions, languages, pricing, and source data |

Legal quotations in the prompt are preserved research evidence, not legal validation by this context-building session. Verification work and owners are listed in [TODO.md](TODO.md).
