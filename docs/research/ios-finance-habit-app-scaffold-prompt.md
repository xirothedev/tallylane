# PROMPT: Scaffold the iOS 27 "spending-habits + forecast + reminders" app (on-device, no bank integration)

> Generated 2026-12-04 (Asia/Saigon, UTC+7) from the research workstream of Xiro The Dev. Source of truth for the research is the Vietnamese-language Page "App theo dõi chi tiêu, dự báo và nhắc hẹn on-device trên iOS 27: kiểm chứng" (https://cursor.com/canvas/store-d85acb41-f995-400d-ad1b-af98dc41cb02/e669ced0-b416-4e7f-88d2-2d5c53693cb0) plus the research notes of two rounds. This file restates ALL substantive facts, with evidence labels, so you do not need the Page.
> Optional context only (do NOT build from it): Vietnam small-business tax research Page https://cursor.com/canvas/store-d85acb41-f995-400d-ad1b-af98dc41cb02/e96c23c3-b7ff-4a96-8c93-1178c8c1181c — relevant only to a possible later "household-business" pivot.

---

## 0. How to read this document

### 0.1 Evidence labels (keep them in code comments, docs and UI-facing copy decisions)

| Tag | Meaning |
|---|---|
| **[V]** | Verified: the primary source (Apple, official gazette, official site) was opened during research on 2026-12-04. |
| **[S]** | Secondary: from a non-primary source (vendor blog, legal-news site, community). Treat as a lead, not a fact. |
| **[I]** | Inference: a design or legal reading derived from [V]/[S] facts. Not a fact. Needs confirmation (device test or lawyer). |
| **[H]** | Hypothesis: a number, price or threshold chosen as a starting point to be tested. |
| **[U]** | Unverified / gap: not researched, blocked, or contradicted. Never write code that assumes it is true. |

### 0.2 Ground rules for you (the coding agent)

1. **Never fabricate** an Apple API, a symbol name, a bank notification format, a law article, a price or a quote. If a symbol is not in this document and you cannot confirm it compiles against the iOS 27 SDK, wrap it behind a protocol and a feature flag (see §12).
2. Any API name written in this document that is **not** marked [V] must be checked against the SDK in Xcode before use. If it does not exist, keep the protocol and stub it.
3. Keep every evidence label from this document when you copy facts into `ARCHITECTURE.md`, `COMPLIANCE.md` and code comments.
4. UI copy is Vietnamese-first. Legal names and terms stay in Vietnamese with an English gloss in parentheses on first use.
5. All money logic is deterministic code. The language model never produces a number the user sees as a forecast or bill estimate (see §6.6, §6.9).
6. Do not add servers, analytics SDKs, ad SDKs or bank aggregators.

---

## 1. Role and mission

**Role.** You are a senior iOS engineer scaffolding a new app. You write Swift 6-style SwiftUI/App Intents/SwiftData code for the iOS 27 SDK, tests, and documentation. You are conservative about legal claims and platform claims.

**Mission.** Create a buildable project skeleton, docs and tests for an **on-device personal-finance habit app**:

- It tracks the user's spending habits from data the *user* provides or routes in (manual entry, CSV import, Shortcuts automations).
- It summarises **general, sourced financial education** and gives **non-personalised, non-product** guidance with citations.
- It reminds the user about **recurring items** (detected from habits or user-defined: rent, electricity, subscriptions).
- It lets the user create **scheduled automations** (via Shortcuts) that call **public APIs / lookup endpoints** to estimate how much they will probably spend this month.
- v2 adds **read-only** integrations to ease forecasting.
- It has **no direct integration with banks or anything that touches money**, so the AI stays as trustworthy as possible.

**Deliverable for this run:** the scaffold described in §12 (Xcode project skeleton + Swift packages + README.md, ARCHITECTURE.md, COMPLIANCE.md + TODO stubs + test targets with the fixtures/tests described in §8). You are not expected to finish features; you are expected to produce a skeleton whose structure encodes every constraint below.

**How to use this document.** Read §2–§4 fully before writing code. §5 and §6 are the build spec. §7 is the Shortcuts/Intents contract. §8 is the plan and tests. §10 lists what you must not paper over. §12 is the exact scaffold task. If this document and your own knowledge disagree, trust this document's [V] items, mark your own knowledge as [U], and add a TODO.

---

## 2. Product definition

### 2.1 Working name
Not decided. Use the placeholder bundle name `HabitFinance` / module prefix `HF` and keep it in one config so it can be renamed.

### 2.2 Target market and language
- **First market: Vietnam [I].** Reasons (all [I], from [V]/[S] facts below): the new 5-tier EVN residential tariff (effective 1/11/2026) makes bill estimation immediately useful; Vietnamese is supported by Apple Intelligence on iOS 27 [V]; the Vietnamese notification-capture competitors found did not show forecasting or tariff-based bill estimation [I, limited survey]; Apple Pay supports Vietnam (Apple page published 2026-10-27) [V].
- **Second market: United States [I]**, because public data is much better there (BLS, EIA, OpenEI) and users pay more; English UI is a later step.
- UI language v1: Vietnamese (`vi`). Provide `en` string catalogs from day one so the US step is possible.
- Currency v1: VND (integer amounts, no minor unit in practice). Model money as integer minor units + ISO currency code so USD works later [I].

### 2.3 Scope v1 (6–8 weeks, see §8)
1. Manual quick-add, CSV import, edit/split/delete of transactions.
2. Shortcuts-based capture: iOS 27 **Notification** trigger, **Message** trigger, **Wallet Transaction** trigger → App Intents (§7). Parsers per source are *placeholders until Week-1 device collection* (§7.4).
3. Categorisation: rules first, Apple Foundation Models (on-device) second, confidence score, **review queue** for low confidence.
4. Recurring-item detection + user-defined recurring items; reminders via UserNotifications (64-pending-limit aware) and EventKit.
5. Deterministic **forecast engine** for the current month with per-number source labels.
6. **Bill estimators** from embedded official tariffs: EVN residential electricity (QĐ 2892/QĐ-BCT) first; water as manual-config.
7. **Sourced Q&A** (on-device RAG over a bundled knowledge pack, with citations, refusals, AI label, disclaimer).
8. StoreKit 2 subscriptions (verification on device).
9. iCloud sync via SwiftData + CloudKit private database.
10. Opt-in telemetry (counters only).

### 2.4 Scope v2 (weeks 7–8 of the plan for the first item; the rest later)
- **User-defined scheduled lookups**: Shortcuts *Time of Day* automation → *Get Contents of URL* → app intent, with JSON-path mapping stored as **data** (§6.8). First template: Vietcombank exchange-rate XML/other public endpoints [H].
- Receipt OCR (Vision/FM image input) [I], monthly report export.
- Read-only integrations ranked in §5.3: CSV/statement import, EventKit, FinanceKit (US/UK only, needs entitlement + organisation account), Wallet Orders, Gmail (high compliance cost), others not feasible.

### 2.5 Explicit non-goals (hard)
- **No bank or money integration**: no Open Banking, no aggregators (Plaid-like), no scraping bank apps/sites, no payment initiation, no wallet top-ups, no holding of funds.
- **No reading other apps' notifications by any private/undocumented means.** The only allowed path is the user-created Shortcuts **Notification** automation (iOS 27, public feature) that passes data to our App Intent.
- **No securities, insurance, credit or loan advice**: no buy/sell/hold, no product or provider recommendations, no portfolio construction, no credit scoring or "can I get a loan" ranking.
- **No personalised tax advice.**
- **No server** except (a) optional StoreKit/App Store verification, and (b) opt-in telemetry endpoint [I: design; v1 can ship with neither — StoreKit 2 verifies on device, telemetry can be Apple's own App Analytics]. A proxy for third-party APIs is **not allowed** because it breaks the "no server" promise.
- **No downloading/executing remote code** (App Review 2.5.2, §3.7).
- **No ads, no affiliate links for financial products** [H: product decision; reasons in §9.4].

### 2.6 Positioning (inference, see §9)
"Dự báo chi tiêu tháng + nhắc khoản định kỳ + ước tính hoá đơn theo biểu giá chính thức + hỏi đáp có trích nguồn, chạy trên máy, không nối ngân hàng." No Vietnamese app was found combining these [I, based on a limited competitor survey].

---
## 3. Hard constraints and verified platform facts

Access date for all [V]/[S] items below: **2026-12-04** (both research rounds ran that day, Asia/Saigon). Where a page could not be opened, it is listed as [U].

### 3.1 Shortcuts automation triggers

| # | Fact | Evidence | Source |
|---|---|---|---|
| 3.1.1 | iOS 27 adds a new Shortcuts automation trigger **Notifications** ("When I receive a notification from News"), plus Keyboard and Screenshot triggers. Apple's "New in iOS 27" page lists it. Also new: "Automations are now built directly into shortcuts, including shared shortcuts" and "Automations now sync between devices". The page is dated **October 26, 2026**. | [V] | https://support.apple.com/en-us/149045 ; WWDC26 session 310 https://developer.apple.com/videos/play/wwdc2026/310/ |
| 3.1.2 | The Notification trigger lets the user choose one or more apps and optional filters on notification text (Title, Subtitle, Message). Leaving filters empty captures everything from the chosen apps. | [S] vendor guide (NotiKeep), observed with WhatsApp on iOS 27 | https://notikeep.app/en/ios-27-notification-automation/ (updated 2026-10-24) |
| 3.1.3 | The **Notification variable** passes: Title (in chats: sender), Subtitle (e.g. group name), Body (plain text; bold/italic lost), Date, App, Sender and Recipients (name + contact, no photo), Associated Content (only if the source app publishes items; WhatsApp publishes none). Using the whole variable as text = title and body separated by a line break. | [S] single-vendor observation on one app (WhatsApp) | same NotiKeep URL |
| 3.1.4 | `Notification › App` name came back **empty for third-party apps** in the vendor's tests; `App › Bundle Identifier` and `App › Icon` came through correctly. **Design rule: identify the source by bundle identifier, never by app name.** | [S] one vendor, one app | same |
| 3.1.5 | Does **not** pass: photos/attachments; deletions (deleting a message removes the notification and the trigger does not run); edits are new notifications without an "edited" label; **muted chats and notifications without previews carry no message text**; apps protected by iOS "Require Face ID" (system lock) are **not passed** to the trigger. | [S] one vendor | same |
| 3.1.6 | Imported `.shortcut` files keep the trigger but **not its on/off state**; the user must turn "Automation" on after import. **Onboarding must tell the user this.** | [S] | same |
| 3.1.7 | Not available before iOS 27: "In earlier versions, no shortcut or app can react to notifications from other apps." | [S] vendor claim; consistent with Apple's "new in iOS 27" listing [V] | same |
| 3.1.8 | The vendor's own "Save Notification" action is described as running in the background. Apple's list of automations that **can run without asking** (Time of Day, Message, Email, Transaction, App and others) **does NOT list Notification**. Whether the Notification trigger can run without a confirmation prompt is therefore **[U] — confirm on device in Week 1 (§10.2).** | list: [V]; background claim: [S] | https://support.apple.com/en-bh/guide/shortcuts/apdfbdbd7123/ios |
| 3.1.9 | **Time of Day** automation is in Apple's "run without asking" list. | [V] | https://support.apple.com/en-bh/guide/shortcuts/apdfbdbd7123/ios |
| 3.1.10 | **Message** and **Transaction** (Wallet) triggers are in the same "run without asking" list. What variables/fields they pass to actions was **not researched** → do not assume field names; collect on device (§7.4). | list: [V]; fields: [U] | same |
| 3.1.11 | Shortcuts action **Get Contents of URL**: build the URL, pass to the action; the request method (GET/POST/PUT/PATCH/DELETE), headers (e.g. `Authorization`) and request body (JSON/Form/File) are configurable under Show More. | [V] (Apple guide) | https://support.apple.com/en-bh/guide/shortcuts/apd58d46713f/ios |
| 3.1.12 | **Apple Pay supports Vietnam** (Apple's countries/regions page, published October 27, 2026). Relevant because the Wallet Transaction trigger needs Apple Pay cards. Which Vietnamese banks' cards work with the Transaction trigger: **[U]**. | [V] (page saved locally; URL not retained) | Apple Support "Countries and regions that support Apple Pay" |
| 3.1.13 | Apple's *Accessory Notifications* framework forwards notifications to **accessories** only; iPhone only; customer installs only on devices in the **EU** signed in with an EU Apple Account. **It is not a way to read other apps' notifications in an app. Do not use.** | [V] | https://developer.apple.com/documentation/accessorynotifications |
| 3.1.14 | `UNUserNotificationCenter` and Notification Service Extensions only handle the app's **own** notifications (no public API reads other apps' notifications). | [V] in round 1 (Apple docs); no URL retained beyond the framework docs | https://developer.apple.com/documentation/accessorynotifications (context) |
| 3.1.15 | A search-engine claim that the Notification trigger is "not available in the EU" was **not** supported by Apple's feature-availability page. Treat EU availability of the trigger as **[U]**. | [U] | Apple feature availability page (not retained) |

### 3.2 Background execution (why scheduled automation must go through Shortcuts)

| # | Fact | Evidence | Source |
|---|---|---|---|
| 3.2.1 | `BGTaskRequest.earliestBeginDate`: "the system doesn't guarantee launching the task at the specified date". | [V] | https://developer.apple.com/documentation/backgroundtasks/bgtaskrequest/earliestbegindate |
| 3.2.2 | `BGAppRefreshTask`: system decides the time; up to about **30 seconds** of runtime ("Choosing Background Strategies"). | [V] | https://developer.apple.com/documentation/backgroundtasks/choosing-background-strategies-for-your-app |
| 3.2.3 | `BGContinuedProcessingTaskRequest` (iOS 26): must be submitted from the foreground as a result of a person's action; it lets work continue after the app is backgrounded. It is **not a scheduler**. | [V] | https://developer.apple.com/documentation/backgroundtasks/bgcontinuedprocessingtaskrequest |
| 3.2.4 | **Conclusion [I]:** the app cannot run itself at an exact time. The only reliable user-visible schedule is a user-created Shortcuts **Time of Day** automation that calls our App Intent. In-app code may use `BGAppRefreshTask` as best-effort only. | [I] | — |
| 3.2.5 | UserNotifications: `UNCalendarNotificationTrigger` exists (date-component based). The system keeps only the **soonest-firing 64** local notifications; automatically rescheduled (repeating) notifications count as a single notification. This wording is in the **legacy `UILocalNotification`** documentation; that it applies to the modern UserNotifications API is **community-reported [S]**. No iOS 27 change to the limit was found. | legacy doc [V]; applicability [S] | https://developer.apple.com/documentation/uikit/uilocalnotification ; https://developer.apple.com/documentation/usernotifications/uncalendarnotificationtrigger |
| 3.2.6 | **EventKit** supports recurring events, reminders and alarms (the system fires them even when the app is not running; needs Calendar/Reminders permission). | [V] (docs); "fires when app not running" is standard EventKit behaviour but wasn't separately quoted → **[I]** | https://developer.apple.com/documentation/eventkit |
| 3.2.7 | **AlarmKit** (iOS 26): prominent one-time or repeating alarms and countdowns. Use sparingly (e.g. rent deadline only). | [V] | https://developer.apple.com/documentation/alarmkit |

### 3.3 Apple Foundation Models (on-device LLM)

| # | Fact | Evidence | Source |
|---|---|---|---|
| 3.3.1 | Context window **4096 tokens per `LanguageModelSession`**. A token ≈ 3–4 characters in Latin-alphabet languages; ≈ 1 char/token for CJK. **Vietnamese ratio is not stated → measure with `tokenCount(for:)`** on real Vietnamese strings. | [V] (ratio for Vietnamese: [U]) | https://developer.apple.com/documentation/technotes/tn3193-managing-the-on-device-foundation-model-s-context-window |
| 3.3.2 | Instructions, prompts, tool definitions, `@Generable` schemas, `@Guide` descriptions and transcript all consume the window. TN3193 advice: shortest prompts; `@Guide` only where needed; **max 3–5 tools**; short tool descriptions; skip tool calling if you always need the data (run the tool yourself and put the result in the prompt); split tasks across sessions; handle `exceededContextWindowSize` by starting a new session; `maximumCount` on arrays; don't over-restrict `maximumResponseTokens`. Use `tokenCount(for:)` and the Foundation Models Instrument. | [V] | same |
| 3.3.3 | TN3193 describes RAG as a way to fit large knowledge into the window: chunk, embed, retrieve top chunks, give only those to the model; vectorisation can be done offline and shipped in the app. | [V] | same |
| 3.3.4 | **Vietnamese** is supported by Apple Intelligence in iOS 27 (Apple's "supported languages" list on the iOS 27 Shortcuts page includes Vietnamese; round-1 research also cited Apple Support 121115). | [V] | https://support.apple.com/en-us/149045 ; https://support.apple.com/en-us/121115 |
| 3.3.5 | Device eligibility: **iPhone 15 Pro and later** (round 1). Available in the EU. The app **must work without AI** on other devices (fallback paths). | [V] (round 1) | https://support.apple.com/en-us/121115 |
| 3.3.6 | iOS 27 / WWDC26 additions used here: `SpotlightSearchTool` (the on-device model searches the app's own **Core Spotlight** index; hydration via `CSSearchableIndexDelegate`), `GuidanceProfile` (helps with the smaller on-device context), an **Evaluations** framework. Page also notes image input and an `OCRTool` (from the WWDC26 FM session, round 1; not re-verified in round 2). | SpotlightSearchTool/GuidanceProfile/Evaluations: [V]; image input/OCRTool: [S-from-round-1] | https://developer.apple.com/videos/play/wwdc2026/246/ ; https://developer.apple.com/videos/play/wwdc2026/241/ |
| 3.3.7 | Private Cloud Compute (PCC) path: 32K tokens, free under 2M first-time downloads (round 1). **Data leaves the device → conflicts with the product promise; do NOT use in v1.** | [V] (round 1) | https://developer.apple.com/videos/play/wwdc2026/241/ |
| 3.3.8 | `@Generable` (guided generation to Swift types) and Tool calling are the structured interfaces of the framework (TN3193 lists "instructions, prompts, tool calling, and Generable types"). | [V] | TN3193 URL above |
| 3.3.9 | Guardrails: tied to a specific model; errors such as `LanguageModelError.guardrailViolation(_:)`; Apple advises checking where guardrails are too permissive **and** too restrictive. You must handle guardrail errors and unsupported-language errors and provide a non-AI fallback. | [V] | https://developer.apple.com/documentation/foundationmodels/improving-the-safety-of-generative-model-output |
| 3.3.10 | **Acceptable-use requirements (Apple)** — prohibited: using the framework "in a manner that: Violates any applicable law, regulation, or other legal requirement"; and "Provides inaccurate or dangerous outputs, or makes decisions without human supervision that have a material impact on individual rights, in high-risk domains, including in employment, medical, legal, or finance." Also prohibits evaluating/classifying individuals on social behaviour/personal traits to detrimental effect. **→ This is the strongest reason for "AI explains, code computes, user decides".** | [V] (verbatim) | https://developer.apple.com/apple-intelligence/acceptable-use-requirements-for-the-foundation-models-framework/ |
| 3.3.11 | Embeddings for RAG: `NLEmbedding` (custom embeddings can be compiled) and `NLContextualEmbedding` (dense vectors) exist in NaturalLanguage. **Vietnamese support of these embeddings was not checked → [U]; test before relying on them.** Preferred path in v1: `SpotlightSearchTool` over Core Spotlight, so no custom vector index is needed. | existence [V]; Vietnamese [U] | https://developer.apple.com/documentation/naturallanguage/nlembedding ; https://developer.apple.com/documentation/naturallanguage/nlcontextualembedding |

### 3.4 iCloud / CloudKit / ADP

| # | Fact | Evidence | Source |
|---|---|---|---|
| 3.4.1 | Default iCloud protection: data encrypted, but keys are held in Apple data centres, "only certain data is end-to-end encrypted". With **Advanced Data Protection (ADP)** (optional, iOS 16.2+) 25 categories are end-to-end encrypted (15 always). | [V] | https://support.apple.com/en-us/102651 |
| 3.4.2 | Round-1 conclusion: data stored by a **third-party app** in the CloudKit private database is end-to-end encrypted **only if the user enabled ADP**. `CKRecord.encryptedValues` encrypts fields client-side but encrypted fields cannot be queried. | [V]/[I] (round 1) | https://support.apple.com/en-us/102651 |
| 3.4.3 | **Product rule [I]:** never claim "end-to-end encrypted" or "Apple cannot read your data" unconditionally. Say: "Dữ liệu ở trên máy bạn; nếu bật iCloud, dữ liệu đồng bộ qua iCloud của bạn; mã hoá đầu cuối khi bạn bật Advanced Data Protection." (EN: data stays on your device; if iCloud sync is on it syncs via your iCloud; end-to-end encrypted when you enable ADP.) | [I] | — |
| 3.4.4 | Sync design: SwiftData with CloudKit **private database** [I]. SwiftData+CloudKit model constraints must be checked in the iOS 27 docs before finalising entities **[U]**. | [I] | — |

### 3.5 StoreKit 2 / subscriptions

| # | Fact | Evidence | Source |
|---|---|---|---|
| 3.5.1 | Entitlements verified **on device** with `Transaction.currentEntitlements` (JWS verification by StoreKit 2), so v1 needs **no server** for subscription state. | [V] (round 1) | https://developer.apple.com/documentation/storekit/transaction/currententitlements |
| 3.5.2 | **App Store Server API / server notifications were NOT researched.** If a server verification is ever added (non-goal for v1), it is a new research item **[U]**. | [U] | — |
| 3.5.3 | Competitor price anchors in §9. Vietnamese price points in §9.3 are hypotheses [H]. | [I] | — |

### 3.6 Privacy label (App Store "Nutrition Label")

| # | Fact | Evidence | Source |
|---|---|---|---|
| 3.6.1 | "**Collect**" means transmitting data **off the device** in a way that lets you and/or third-party partners access it for longer than needed to service the request in real time. Data processed only on device and never transmitted is **not collected**. | [V] | https://developer.apple.com/app-store/app-privacy-details/ |
| 3.6.2 | "Third-party partners" = analytics tools, ad networks, third-party SDKs, external vendors whose code you add. You must declare their practices too. | [V] | same |
| 3.6.3 | **Optional disclosure** for data collected "only for the purpose of improving your app", **only if the user explicitly opts in** via an in-UI choice with two clear options (share / don't share), **not linked** to identity (account, device, other details), and **not used for tracking**. All criteria must hold. | [V] | same |
| 3.6.4 | Collecting for non-analytics reasons (e.g. app functionality) still must be declared. Data collected on an ongoing basis after an initial permission must be disclosed. | [V] | same |
| 3.6.5 | Payment info entered outside your app (via a payment service) that you never access is not collected. (StoreKit purchases fit this.) | [V] | same |
| 3.6.6 | **Telemetry design [I]:** opt-in, counters only, no amounts/merchants/text, no stable identifiers, no third-party SDK (or declare it). Competitor Monity shows "Data Not Collected" on its App Store page [S]. | [I] | — |

### 3.7 App Review Guidelines (text opened 2026-12-04)

Source for all rows: https://developer.apple.com/app-store/review/guidelines/ — **[V]** for the quoted text; the application to this app is **[I]**.

| Rule | Text (verbatim or close paraphrase marked) | What it means for the product |
|---|---|---|
| **2.5.1** | "Apps may only use public APIs and must run on the currently shipping OS… Apps should use APIs and frameworks for their intended purposes and indicate that integration in their app description." | Only public APIs. Mention the Shortcuts/Notification integration in the App Store description. |
| **2.5.2** | "Apps should be self-contained in their bundles, and may not read or write data outside the designated container area, nor may they download, install, or execute code which introduces or changes features or functionality of the app, including other apps." | User-defined lookups = **data** (URL, headers, JSON path to a numeric field) [I: low risk]. Never fetch/execute scripts, never download parsers/rules as code. Knowledge pack and tariff updates ship as **data** inside app releases [I]; remote data-only updates need a separate decision (unresolved, §10). |
| **3.2.1(viii)** | "Apps used for financial trading, investing, or money management should be submitted by the financial institution performing such services and must have necessary licensing and permissions in the locations where you make them available." | Risk: a personal-finance tracker could be read as "money management". Mitigation [I]: the app never moves, holds or manages money; position as budgeting/tracking/education; keep this risk in COMPLIANCE.md; precedent: Copilot, YNAB, Monarch, Rocket Money are on the store [S]. |
| **5.1.1(ix)** | "Apps that provide services in highly regulated fields (such as banking and financial services, healthcare, gambling…) or that require sensitive user information should be submitted by a legal entity that provides the services, and not by an individual developer." | Publish under an **organisation** developer account [I]. |
| **5.1.1(viii)** | "Apps that compile personal information from any source that is not directly from the user or without the user's explicit consent, even public databases, are not permitted." | Only user-provided or user-consented sources. Never build profiles from third parties. |
| **5.1.2(i)** | "You must clearly disclose where personal data will be shared with third parties, including with third-party AI, and obtain explicit permission before doing so." Also: the app "may not require users to enable system functionalities (such as push notifications…)" to use the app. | v1 AI is on-device, so no sharing. Do **not** add any cloud LLM without consent flow. Notification permission must be optional (app works without). |
| **5.1.2(iii)** | Apps "should not attempt to surreptitiously build a user profile…" | Telemetry must not be re-identifiable. |
| 5.1.1 (account) | "If your app supports account creation, you must also offer account deletion within the app." | v1 has no accounts (iCloud identity only). |
| 1.4.1 | Medical-advice analogy only; **no finance-advice-specific rule exists in the Guidelines** (searched). | Do not cite 1.4.1 for finance. |

### 3.8 Other platform facts used
- **FinanceKit**: US (Apple Card, Apple Cash, Apple Savings) and UK (13 banks); requires an Apple entitlement and an organisation account. Not available for Vietnam. [V] (round 1) https://developer.apple.com/financekit/
- **FinanceStore** is described as "Secure storage for Apple Wallet orders" [V] https://developer.apple.com/documentation/financekit/financestore
- Apple Intelligence "Use Model" action / AFM 3 Cloud models in Shortcuts have daily usage limits and are server-side [V] https://support.apple.com/en-us/149045 — **do not rely on them** (privacy promise).

---
## 4. Legal and compliance rules → product requirements

**Disclaimer for you:** none of this is legal advice. Everything in "Product requirement" columns is [I] and must be reviewed by a licensed Vietnamese lawyer (and a US/EU lawyer before launching there) before release. The research found **no** Vietnamese lawyer opinion on whether personalised budgeting advice is a regulated service [U].

### 4.1 Vietnam

| Law / provision | Verified content | Evidence | Source | Product requirement [I] |
|---|---|---|---|---|
| **Luật Chứng khoán 54/2019/QH14** (Securities Law), **Điều 4 khoản 32** | "Tư vấn đầu tư chứng khoán" (securities investment consulting) = providing analysis results and recommendations to **buy, sell or hold** securities. | [V] | https://vanban.org/van-ban/luat-chung-khoan-2019-54-2019-qh14/dieu-4 | No buy/sell/hold statements about any security, fund, or coin-like asset. Classifier blocks such questions **before** the model is called. |
| Luật Chứng khoán, **Điều 72** | It is a business line of a **licensed securities company** (công ty chứng khoán). Minimum capital for securities-investment-consulting: **10 tỷ đồng** (10 billion VND). | [V] (Điều 72); capital figure [V] on the national business-registration portal | https://vanban.org/van-ban/luat-chung-khoan-2019-54-2019-qh14/dieu-72 ; https://dangkykinhdoanh.gov.vn/vn/Pages/ChitietNN.aspx?lvID=3&nnID=49 | We are not licensed → we never give such advice. |
| **Luật Kinh doanh bảo hiểm 08/2022/QH15** (Insurance Business Law), **Điều 4 khoản 7** | "Dịch vụ phụ trợ bảo hiểm" (insurance auxiliary services) includes **tư vấn** (consulting), risk assessment, actuarial calculation, loss adjustment, claims support. | [S] (legal-news article quoting it; opened) | https://thuvienphapluat.vn/phap-luat/ho-tro-phap-luat/the-nao-la-dich-vu-phu-tro-bao-hiem-dieu-kien-cung-cap-dich-vu-phu-tro-bao-hiem-duoc-quy-dinh-nhu-t-613288-69607.html | Do not recommend specific insurance products or providers. |
| Luật KDBH, **Điều 143** (conditions for providing auxiliary services) | **Repealed from 1/1/2026 by Luật 139/2025/QH15.** The 2023 article describing Art. 143 conditions (individual consultant: full civil capacity + insurance degree, or other degree + auxiliary-service certificate) is therefore outdated. **The current conditions are NOT verified [U].** | repeal: [V] (vanban.org); current conditions: [U] | https://vanban.org/van-ban/luat-kinh-doanh-bao-hiem-2022-08-2022-qh15/dieu-143 | Same conservative rule; open question for lawyer. |
| **Luật Trí tuệ nhân tạo 134/2025/QH15** (AI Law) | Effective **1/3/2026**. Risk classes: high / medium / low. **Điều 11 khoản 1**: providers must make AI systems that interact with humans recognisable as AI. Transition: **18 months** for AI systems in the **finance** field that were already operating. | [V] (Công báo PDF) | https://congbaocdn.chinhphu.vn/180507251028987904/2026/1/26/l134signed-176941401701024378539.pdf | **Label every AI-generated answer** ("Trả lời do AI tạo" / AI-generated). Classify the app's AI risk class in COMPLIANCE.md (TODO: lawyer). |
| **Nghị định 142/2026/NĐ-CP** (Decree guiding the AI Law), issued **30/04/2026** | **Điều 5**: classification must follow the risk levels; providers must classify **before putting a system into use**; deployers must re-classify when function/purpose changes create new/higher risk; high-risk systems need conformity assessment; sector law applies in parallel. Round-2 notes: no machine-readable watermark is required for **text** output. | Điều 5: [V] (opened); watermark point: [V] per round-2 notes (article not re-opened this turn) | https://thuvienphapluat.vn/van-ban/Cong-nghe-thong-tin/Nghi-dinh-142-2026-ND-CP-huong-dan-Luat-Tri-tue-nhan-tao-696080.aspx | Keep a written AI classification record in COMPLIANCE.md; re-classify if the Q&A starts to touch credit/insurance. |
| **Luật Bảo vệ dữ liệu cá nhân 91/2025/QH15** (PDPL) **Điều 38** | Small businesses and startups may choose whether or not to perform Điều 21 (impact assessment, DPIA), Điều 22 (updating DPIA/cross-border transfer dossiers) and khoản 2 Điều 33 (appoint DP staff/service) for **5 years** from effectiveness (**01/01/2026–31/12/2030**), **except** those that provide personal-data processing services, **directly process sensitive personal data**, or process data of a large number of subjects. Micro-enterprises/household businesses are exempt except in those same cases. | [S] (legal-news article quoting Điều 38 khoản 2–3; opened) | https://luatvietnam.vn/linh-vuc-khac/doanh-nghiep-nao-khong-phai-danh-gia-tac-dong-xu-ly-du-lieu-ca-nhan-883-106494-article.html | Because data stays on device, we may not "process" it on a server; still prepare a DPIA-style document (COMPLIANCE.md) as insurance. |
| **Nghị định 356/2025/NĐ-CP** (issued 31/12/2025, effective 01/01/2026; guides the PDPL) | Round-1 research concluded that PDPL 91/2025 + ND 356/2025 treat **financial data as sensitive**. The saved copy of the decree text did not retain the article body, so **the exact article is not retained [U]**. | claim: [S]/[U] | Công báo page for 356/2025/NĐ-CP (URL not retained) | Treat transaction data as sensitive personal data by default: on-device, minimal, explicit consent, deletion. Lawyer to confirm article numbers. |
| **Luật Sở hữu trí tuệ 50/2005/QH11, Điều 15** | Legal and administrative texts and pure news are **not** copyright-protected. | [V] | https://vanban.org/van-ban/luat-so-huu-tri-tue-2005-50-2005-qh11/dieu-15 | Vietnamese legal texts can be embedded in the knowledge pack. |
| **Quyết định 149/QĐ-TTg (2020)** (national financial-inclusion strategy) | Includes **financial education** (basis for citing public financial-education goals). | [V] via thuvienphapluat and chinhphu.vn (URLs not retained) | — | Context for "giáo dục tài chính" positioning only. |
| State Bank of Vietnam financial-education portal | `https://sbv.gov.vn/vi/w/sbv599430` returned **403**; licence/terms **unknown**. | [U] | — | Link-out only, never copy content. |

### 4.2 United States (for the second market)

| Provision | Verified content | Evidence | Source | Product requirement [I] |
|---|---|---|---|---|
| Investment Advisers Act §202(a)(11) (15 U.S.C. §80b-2) | An "investment adviser" = anyone who, **for compensation**, **in the business**, advises others about **securities**. Three elements. | [V] | https://uscode.house.gov/us/usc/t15/chapter2D-subchapterII.html | Budgeting/debt/savings guidance is not securities advice; **never** mention specific stocks/funds/portfolios. |
| Publisher exclusion; **Lowe v. SEC** | The publisher exclusion applies to **impersonal** advice. | [V] (SEC memo) | https://www.sec.gov/files/divisions/investment/iaregulation/memoia.htm | Educational content must stay non-personalised with respect to securities. |
| SEC IM Guidance 2017-02 (robo-advisers) | Robo-advisers are typically registered investment advisers. | [V] | https://www.sec.gov/investment/im-guidance-2017-02.pdf | Never generate portfolios or "what to invest in". |
| CFPB / FINRA positions on budgeting apps | **Not researched** | [U] | — | Lawyer item before US launch. |

### 4.3 European Union (only to avoid design mistakes; EU is not a launch market)

| Provision | Verified content | Evidence | Source | Product requirement [I] |
|---|---|---|---|---|
| MiFID II Art. 4(1)(4) | Investment advice = "personal recommendations to a client … in respect of one or more transactions relating to financial instruments". | [V] | https://eur-lex.europa.eu/legal-content/EN/TXT/HTML/?uri=CELEX:32014L0065 | Same as US. |
| EU AI Act Annex III point 5 | 5(b): AI for **creditworthiness / credit scoring** of natural persons is **high-risk**; 5(c): risk assessment and **pricing for life and health insurance** is high-risk. Out of scope per the Commission service desk: customer classification and tailored information that doesn't assess creditworthiness. | [V] | https://ai-act-service-desk.ec.europa.eu/en/ai-act/annex-3 ; https://ai-act-service-desk.ec.europa.eu/en/essential-services | **No credit scoring, no "khả năng vay" ranking** anywhere. |

### 4.4 Product rules derived (all [I]; adopt as acceptance criteria)

**R1 — May say (examples, Vietnamese with English gloss):**
- "Bạn đã chi cho ăn uống nhiều hơn 20% so với trung bình 3 tháng." (You spent 20% more on food than your 3-month average.) — the user's own numbers; the 20% is just an example.
- "Dự kiến tiền điện tháng này khoảng X, tính theo biểu giá Quyết định 2892/QĐ-BCT." (Expected electricity ≈ X this month, per tariff QĐ 2892/QĐ-BCT.)
- General principles (emergency fund, tracking recurring costs) **with a citation and the source version date**.
- "Những câu hỏi nên hỏi trước khi vay hoặc mua bảo hiểm." (Questions to ask before borrowing or buying insurance.) — generic checklist, no product.
- "Tôi không trả lời được câu này, hãy hỏi người có giấy phép." (I can't answer this; ask a licensed professional.)

**R2 — Must NOT say:**
- Which stock, fund, gold, crypto asset to buy/sell/hold.
- Which insurance product/provider or which bank loan to choose.
- The user's credit score or "ability to borrow".
- Personalised tax advice for the user's specific case.
- Any number invented by the AI without a formula or source.

**R3 — Refusal routing:** a deterministic pre-classifier (keyword/intent rules, then optionally FM classification into `{ownDataQuestion, generalEducation, regulatedAdviceRequest, other}`) runs **before** answer generation. `regulatedAdviceRequest` → fixed refusal text; no model-generated text. If retrieval returns **zero** chunks → fixed "no source found" text instead of free-form generation.

**R4 — Mandatory disclaimer (show on the first screen of the Q&A feature and under every answer, not only in Terms):**

Vietnamese (draft, needs lawyer review):
> **Thông tin chung mang tính giáo dục, không phải tư vấn đầu tư, bảo hiểm, thuế hay pháp lý.** Câu trả lời do AI tạo và có thể sai. Mỗi con số đều ghi nguồn và ngày cập nhật. Với quyết định cụ thể, hãy hỏi người có giấy phép.

English (gloss):
> General educational information, not investment, insurance, tax or legal advice. Answers are AI-generated and may be wrong. Every figure shows its source and date. For specific decisions, ask a licensed professional.

**R5 — AI label (VN AI Law Art. 11):** every AI-generated text block carries a visible tag "Trả lời do AI tạo" (AI-generated answer); on-device categorisation suggestions carry "Gợi ý của AI" (AI suggestion).

**R6 — Refusal text (draft):**
VI: "Mình không thể trả lời câu hỏi này vì nó cần tư vấn từ người có giấy phép (ví dụ công ty chứng khoán hoặc đại lý bảo hiểm được cấp phép). Mình có thể giải thích nguyên tắc chung hoặc xem số liệu chi tiêu của bạn."
EN: "I can't answer this because it needs advice from a licensed professional (e.g. a licensed securities company or insurance agent). I can explain general principles or look at your own spending numbers."

**R7 — No-source text (draft):**
VI: "Mình chưa tìm thấy nguồn phù hợp trong kho kiến thức của ứng dụng nên không trả lời để tránh sai."
EN: "I couldn't find a suitable source in the app's knowledge base, so I won't answer, to avoid being wrong."

**R8 — Source label on every number** (see §6.9): one of `fromYourTransactions`, `fromTariff(<decision id>, <effective date>)`, `fromAPI(<source>, <timestamp>)`, `enteredByYou`.

**R9 — Org developer account** (App Review 5.1.1(ix)) and a documented position on 3.2.1(viii) (§3.7).

**R10 — No PCC / no cloud LLM in v1** (promise + App Review 5.1.2(i)).

**R11 — Data minimisation:** store only what's needed; raw notification text stays on device; provide "xoá toàn bộ dữ liệu" (delete all data) incl. CloudKit zone deletion [I].

**R12 — Re-run the AI risk classification** (VN Decree 142/2026 Art. 5) when features change (credit, insurance, investing are out of scope; adding any = reclassification + legal review).

---
## 5. Data sources

### 5.1 Public data for forecasting and bill estimation

Columns: **Mode** = API or Manual; **Server?** = whether a proxy/server would be needed (must stay "No" to keep the promise).

| Source | URL | Mode | Terms / licence | Rate limit | Reliability | Phase | Server? | Evidence |
|---|---|---|---|---|---|---|---|---|
| **EVN residential electricity tariff** (QĐ 2892/QĐ-BCT) | https://evn.com.vn/d/vi-VN/news/EVN-thong-tin-ve-viec-thuc-hien-chinh-sach-gia-dien-tu-ngay-1112026-60-3557-510202 | Manual: embed in app, update via app release | Legal/administrative text, not copyright-protected (Luật SHTT Điều 15) | n/a | High for structure; **prices secondary** (see 5.2) | v1 | No | structure [V]; per-tier prices [S] |
| EVN **bill lookup** (customer portal) | — | **No public API found**; only unofficial community integrations (e.g. Home Assistant) | Unknown; **do not scrape** | — | — | not usable | — | [S] (search-level) |
| **Water tariff, Sawaco/HCMC** | https://cskh.sawaco.com.vn/News/Content?branchCode=KtSzxj0rfxc%3D&contentId=55uEdT5UBKI%3D | Manual | Notice: 2026 prices unchanged from 2025, based on **QĐ 25/2019/QĐ-UBND**, with **VAT 8%** per **Decree 174/2025**. | n/a | Notice [V]; tier prices (6.700 / 12.900 / 14.400 đ/m³, per-person norms) only from a **secondary** source | v1 as user-editable config, **not hard-coded as official** | No | notice [V]; prices [S] |
| **Petrolimex fuel prices** | https://www.petrolimex.com.vn/ | Manual / page only; no API seen | Unknown | — | Price-adjustment page observed (e.g. adjusted 15:00 03.12.2026) | v2 manual | No | page [V]; no API [U] |
| **Vietcombank exchange-rate XML** | https://portal.vietcombank.com.vn/Usercontrols/TVPortal.TyGia/pXML.aspx | API (XML), **undocumented** | No terms found. Response comment: "For reference only. Only one request every 5 minutes!" | **1 request / 5 minutes** (from response comment) | Works (tested 2026-12-04); can change or block any time | v2 template, with fallback | No (direct from phone) | [V] works; stability [U] |
| **SJC gold price** | — | — | Site returned **403** to automated access | — | — | not usable | — | [U] |
| **VN CPI** (nso.gov.vn; gso.gov.vn failed) | https://nso.gov.vn | Publication pages only; no API found; **not examined in depth** | Unknown | — | — | manual update in knowledge pack | No | [U] |
| **BLS CPI API** (US) | https://www.bls.gov/developers/api_faqs.htm | API | Registered **v2** key: **500 queries/day, 50 series/query, 20 years/query**; unregistered **v1**: 25 queries/day, 25 series/query, 10 years/query. Registration must be **renewed yearly**. | as stated | High | v2 (US) | No | [V] |
| **EIA Open Data API** (US energy prices) | https://www.eia.gov/opendata/ | API, **free API key required** | Public domain; attribution requested (https://www.eia.gov/about/copyrights_reuse.php) | not retained | High | v2 (US) | No | [V] |
| **OpenEI URDB** (US utility rates) | https://openei.org/wiki/Utility_Rate_Database | API | **Creative Commons Zero (CC0)** | not retained | Medium–high | v2 (US) | No | [V] |
| **ECB Data Portal** (EU rates, FX) | https://data.ecb.europa.eu/help/api/overview | API, SDMX 2.1 REST | not retained | not retained | High | later | No | [V] |
| **Eurostat** (HICP etc.) | https://ec.europa.eu/eurostat/web/user-guides/data-browser/api-data-access/api-introduction | REST APIs, free of charge | not retained | not retained | High | later | No | [V] |

**API-key rule [I]:** where a key is needed (BLS v2, EIA) the **user registers and enters their own key**; stored in Keychain (§6.8). The developer must not embed a shared key and must not proxy.

### 5.2 EVN residential electricity tariff — QĐ 2892/QĐ-BCT (embed exactly)

- **Quyết định số 2892/QĐ-BCT**, dated **31/10/2026**, effective **1/11/2026**. Average retail price: **2.159,9037 đ/kWh**. Residential tiers reduced from **6 to 5**. EVN's page confirms 2892, the 5 tiers, the tier boundaries and the 2% cut. [V]
- Per-tier prices (VND/kWh, **excluding VAT**):

| Bậc (tier) | Từ – đến (kWh/tháng) | Đơn giá (đ/kWh, chưa VAT) |
|---|---|---|
| 1 | 0 – 100 | 1.901 |
| 2 | 101 – 200 | 2.289 |
| 3 | 201 – 400 | 2.894 |
| 4 | 401 – 700 | 3.456 |
| 5 | ≥ 701 | 3.844 |

- **Caveats (must be written into code comments and COMPLIANCE.md):**
  1. The per-tier prices come from **thuvienphapluat** (secondary) https://thuvienphapluat.vn/chinh-sach-phap-luat-moi/vn/thong-bao-van-ban-moi/chinh-sach/123972/bang-gia-ban-le-dien-sinh-hoat-tu-ngay-01-11-2026 because the official table on the government portal (https://xaydungchinhsach.chinhphu.vn/chi-tiet-gia-ban-le-dien-cho-sinh-hoat-san-xuat-kinh-doanh-tu-1-11-119261104152055059.htm) did not render as text (image). → **[S] for prices; [V] for structure.** Task for a human: compare against the signed decision PDF before release.
  2. **VAT on electricity is UNVERIFIED [U].** The estimator must show "chưa gồm thuế GTGT" (excluding VAT) until a human verifies the rate and the rounding rules. Do **not** hard-code a VAT percentage.
  3. The tariff is very new → ship `TariffTable` with `decisionId`, `effectiveFrom`, `sourceURL`, `evidence` fields and a mechanism to supersede it when the Ministry of Industry and Trade changes prices.
  4. The bill is computed per whole month usage; billing-period splits when tariffs change mid-period are **not researched [U]**.
- **Reference test vectors** (pure arithmetic on the table above; **not** official bills): 0→0; 50→95.050; 100→190.100; 101→192.389; 200→419.000; 201→421.894; **250→563.700** (100×1.901 + 100×2.289 + 50×2.894); 400→997.800; 401→1.001.256; 700→2.034.600; 701→2.038.444; 800→2.419.000 (all VND, excluding VAT). Boundary tests at 100/101, 200/201, 400/401, 700/701 are mandatory.

### 5.3 v2 read-only integrations, ranked

| Rank | Source | Reliability of data | Feasibility | Server? | Notes | Evidence |
|---|---|---|---|---|---|---|
| 1 | **CSV / PDF statement import / receipt photo OCR** (user-supplied files) | High | High | No | Fits "user provides data". Parsers per bank format are placeholders until real samples exist. | [I] |
| 2 | **EventKit** (calendar with payment dates) | High | High | No | Needs Calendar permission. | [V] docs |
| 3 | **FinanceKit** (US/UK only) + Wallet Orders (`FinanceStore`) | High | Medium: needs entitlement + organisation account; not for Vietnam | No | US: Apple Card/Cash/Savings; UK: 13 banks. | [V] https://developer.apple.com/financekit/ |
| 4 | **Gmail API** (receipts) | Medium | **Low**: Gmail scopes are **restricted** → restricted-scope verification; an **annual CASA security assessment** is required if the app accesses data "from or through a third-party server" or stores/transmits it on servers. A client-only exemption is *implied* by that wording but **not stated explicitly** → ask Google. | Not required | https://developers.google.com/identity/protocols/oauth2/production-readiness/restricted-scope-verification | [V] text; exemption [U] |
| 5 | Reading the iPhone Mail app directly | — | No API found | — | | [I] |
| 6 | **Vietnam e-invoice** (hoadondientu.gdt.gov.vn) | High | **Low**: lookup without account needs seller tax code, invoice details and **captcha**; account holders can search purchase invoices with a "CCCD người mua" filter; **no public API**. Do not automate. | — | https://xaydungchinhsach.chinhphu.vn/huong-dan-nguoi-nop-thue-kiem-tra-hoa-don-nha-phan-phoi-da-xuat-119260402111222438.htm | [V] |
| 7 | **Shopee / Lazada / Tiki** order history | Medium | **Low**: no consumer order-export feature found | — | | [S] |
| 8 | Shortcuts Notification / Message triggers (v1 capture) | Medium | High on iOS 27 (subject to §10.2) | No | | see §3.1 |

### 5.4 Advice-content sources and licences (for the knowledge pack)

| Source | Licence / terms (as opened) | Use? | Evidence | URL |
|---|---|---|---|---|
| Vietnamese legal/administrative texts (laws, decrees, tariff decisions) | Not copyright-protected (Luật SHTT Điều 15) | **Yes**, embed with citation | [V] | https://vanban.org/van-ban/luat-so-huu-tri-tue-2005-50-2005-qh11/dieu-15 |
| **OECD** written content published from **1 July 2024** | Mostly **CC BY 4.0** incl. commercial use; must follow OECD's attribution format; **translations need a disclaimer; no logo** | **Yes** (rewrite/translate to Vietnamese with disclaimer) | [V] | https://www.oecd.org/en/about/terms-conditions.html |
| **US federal works** (CFPB, FTC/consumer.gov, EIA) | Federal works are public domain in the US; **do not imply endorsement; do not use logos**; may be copyrighted elsewhere. CFPB/FTC specifically were confirmed only at search level (usa.gov page opened). | **Yes**, check each page | [V] general / [S] specific pages | https://www.usa.gov/government-copyright |
| **EIA** | Public domain; attribution requested | Yes | [V] | https://www.eia.gov/about/copyrights_reuse.php |
| **MoneyHelper (UK, MaPS)** | Downloadable material **CC BY-NC-ND 2.0 UK** (no commercial use, no derivatives); commercial reuse of the rest needs written consent; MaPS says content is "not intended to amount to advice" | **No** (link-out only) | [V] | https://www.moneyhelper.org.uk/en/about-us/terms-and-conditions |
| **SBV financial-education portal** | 403, terms unknown | **No** (link-out only) | [U] | https://sbv.gov.vn/vi/w/sbv599430 |

**Knowledge-pack rules [I]:** write paraphrased Vietnamese summaries (do not paste licensed text); each chunk has `sourceId`, `url`, `licence`, `accessedAt`, `version`, `language`, and for translations the required disclaimer; target **40–60 chunks** for v1 [H].

---
## 6. Architecture (everything in this section is [I] design unless it cites a §3 fact)

### 6.1 Principles
1. **On-device first.** No network calls except user-defined lookups (direct from the phone to the public endpoint), StoreKit, CloudKit (user's iCloud), and optional opt-in telemetry.
2. **Deterministic numbers.** Forecast = confirmed recurring items + averages from the user's transactions + bill estimates from embedded tariffs. AI never creates a number.
3. **AI = classify + explain.** Foundation Models only for (a) category/merchant normalisation, (b) short explanations over retrieved sources, (c) request-type classification. Always with a non-AI fallback.
4. **Every number has a source label** (R8).
5. **Uncertain APIs behind protocols + feature flags** (§12).

### 6.2 Module map (Swift packages)

```
HabitFinance/                       (repo root)
├─ App/                             SwiftUI app target (iOS 27 minimum)
├─ AppIntentsExtension/             App Intents extension target (+ intents also linked into the app if required)
├─ Widgets/                         WidgetKit extension (forecast + next reminders)
├─ StoreKit/Products.storekit       StoreKit configuration file for local testing
├─ Packages/
│  ├─ HFCore/            money (minor units + currency), dates/calendar helpers, SourceLabel, Evidence tag enum, FeatureFlags
│  ├─ HFPersistence/     SwiftData models, CloudKit configuration, migrations, repositories (protocols + impls)
│  ├─ HFIngest/          NotificationPayload, parser protocol + registry, per-source parsers (placeholders), CSV importer, dedupe
│  ├─ HFCategorize/      rule engine, CategorizerProtocol, FoundationModelsCategorizer (behind flag), ReviewQueue logic
│  ├─ HFRecurring/       detector, user-defined recurring items, next-occurrence calculator
│  ├─ HFForecast/        deterministic forecast engine, ForecastComponent, SourceLabel attachment
│  ├─ HFEstimators/      TariffTable, EVNElectricityEstimator, WaterEstimator (config-driven), future estimators
│  ├─ HFReminders/       ReminderScheduler (UserNotifications), 64-slot allocator, EventKitBridge, AlarmKitBridge (flagged)
│  ├─ HFLookups/         LookupDefinition, JSONPath mapper (data-only), KeychainStore, HTTP client for in-app fetch
│  ├─ HFKnowledge/       KnowledgePack (versioned data), Core Spotlight indexer, retriever, AnswerPolicy, RequestClassifier, disclaimers
│  ├─ HFEntitlements/    StoreKit 2 wrapper (Transaction.currentEntitlements), feature gates
│  ├─ HFTelemetry/       TelemetrySink protocol, NoOp default, opt-in store, counters
│  └─ HFUI/              design system, Vietnamese/English String Catalogs, components
├─ Tests/ (per package) + AppTests + AppIntentsTests + Fixtures/
├─ Docs: README.md, ARCHITECTURE.md, COMPLIANCE.md, TODO.md
└─ Tools/                           offline scripts: knowledge-pack builder, tariff validator (data prep, not shipped code)
```

### 6.3 Data model (SwiftData entities, names are proposals)

Money is `Int64` minor units + `currencyCode` (VND: 1 unit). Dates are `Date` plus a stored `timeZoneIdentifier` for day-bucketing (`Asia/Ho_Chi_Minh` default) [I]. All entities carry `createdAt`, `updatedAt`, `id: UUID`. Before finalising, verify SwiftData+CloudKit constraints in the iOS 27 docs [U] (e.g. optionality/defaults, uniqueness) and adjust.

| Entity | Fields |
|---|---|
| `Transaction` | `amountMinor`, `currencyCode`, `direction` (expense/income/transfer), `occurredAt`, `merchantRaw`, `merchantNormalized`, `categoryID?`, `source` (manual / csv / notification / message / walletTransaction / lookup), `sourceBundleID?` (never the app display name; see 3.1.4), `parserID?`, `parserVersion?`, `rawTextRef?` (optional local-only blob; excluded from CloudKit by default [H]), `confidence` (0…1), `reviewStatus` (auto / needsReview / confirmed / rejected), `categorySource` (rule / ai / user), `dedupeKey`, `note?`, `recurringItemID?` |
| `Category` | `name` (vi), `nameEN`, `parentID?`, `icon`, `isSystem`, `budgetMinor?` |
| `RecurringItem` | `name`, `amountMode` (fixed / variable / estimated(estimatorID)), `amountMinor?`, `cadence` (weekly / biweekly / monthly / yearly / customDays(n)), `anchorDate`, `dayOfMonth?`, `origin` (detected / user), `status` (suggested / active / paused / dismissed), `confidence`, `matchedTransactionIDs`, `leadDays`, `reminderStyle` (notification / eventKit / alarmKit), `estimatorID?` |
| `ReminderPlan` | derived/cached: `recurringItemID`, `fireDate`, `notificationIdentifier`, `priorityRank` (for the 64 limit) |
| `ForecastSnapshot` | `monthKey` (yyyy-MM), `generatedAt`, `components: [ForecastComponent]`, `totalMinor`, `lowMinor?`, `highMinor?` [H: range method undefined] |
| `ForecastComponent` | `kind` (recurring / categoryAverage / billEstimate / lookup / manual), `label`, `amountMinor`, `sourceLabel` (R8), `confidenceLevel` (high / medium / low), `inputs` (key-values for explanation) |
| `BillEstimatorConfig` | `estimatorID` (e.g. `evn_residential_2892`), `inputKind` (kWh/m³), `lastInputValue`, `tariffVersion`, `userOverrides?` |
| `LookupDefinition` | `name`, `urlTemplate`, `method`, `headerKeyNames` (values live in Keychain), `jsonPathMapping` (data), `valueKind`, `unit`, `sourceLabel`, `minIntervalSeconds` (default from known limits, e.g. 300 for the Vietcombank XML), `createdBy` (user / template) |
| `LookupResult` | `lookupID`, `fetchedAt`, `rawExcerptHash`, `value`, `status` (ok / parseFailed / http(n) / rateLimited) |
| `KnowledgeSource` | `id`, `title`, `publisher`, `url`, `licence`, `licenceEvidence`, `accessedAt`, `version`, `language` |
| `KnowledgeChunk` | `id`, `sourceID`, `heading`, `text`, `language`, `tags`, `updatedAt` (indexed into Core Spotlight; the pack itself is bundled data) |
| `UserSettings` | `language`, `timeZoneIdentifier`, `telemetryOptIn` (nil = not asked), `aiEnabled`, `notificationsAllowed`, `onboardingFlags`, `disclaimerAcknowledgedAt` |

Not persisted: entitlements (derived from StoreKit at launch), API keys (Keychain).

### 6.4 Ingest pipeline (App Intents → store)
1. A Shortcuts automation (user-created) calls an App Intent (§7) with the trigger's variables as parameters.
2. Intent runs in the background (verify the exact mode API in SDK; the Page notes `supportedModes` with background [S-from-research, **verify symbol**]).
3. `RawIngestEvent(sourceKind, bundleID?, title?, subtitle?, body, date)` → `ParserRegistry.parse(event)`.
4. **Parser per source**: `protocol SourceParser { var id: String; var version: Int; func canParse(_ e: RawIngestEvent) -> Bool; func parse(_ e: RawIngestEvent) -> ParsedTransaction? }`. Implementation per bank/wallet = regex/rules over `title/body`, **built only from real samples collected in Week 1** (§7.4). Until then ship a `GenericAmountParser` stub (finds currency-like amounts) marked low-confidence and always routed to review. **Do not invent bank formats.**
5. `dedupeKey = hash(sourceBundleID, normalised body, minute-rounded date)`; drop duplicates (the trigger can re-deliver; also edits arrive as new notifications [3.1.5]).
6. Missing body (muted/no preview, 3.1.5) → store a `needsReview` stub with no amount **or** drop; choose drop-with-counter in v1 [H] and surface "một số thông báo không có nội dung" in settings.
7. Categorisation (6.5) → `Transaction` insert → `ReviewQueue` if `confidence < threshold` [H: start 0.8, tune by eval].

### 6.5 Categorisation (rules → Foundation Models → review)
- Rule engine first (merchant dictionary editable by the user, learned corrections stored locally).
- If no rule matches and `FeatureFlags.fmCategorization` and the device supports Foundation Models: call the on-device model with a **tiny** `@Generable` struct, e.g. `{ category: CategoryEnum, merchant: String, confidence: Level }`, short prompt (≤ 1–3 paragraphs per TN3193), no tools, new session per item to avoid window growth. Measure token cost with `tokenCount(for:)` using Vietnamese samples [3.3.1].
- Confidence = rule match strength, or FM self-rated level mapped to numbers [H] **combined** with agreement checks (e.g. merchant seen before with same category). Low → `needsReview`.
- User corrections create rules (on-device learning without model fine-tuning) [I].
- Fallbacks: unsupported device/language/guardrail error/`exceededContextWindowSize` → rules only + review queue.

### 6.6 Recurring detection (inference, thresholds are hypotheses)
- Group by `merchantNormalized` (or a payee key). Candidate if **≥ 3 occurrences**, intervals near-regular (7, 14, 30 days ± 3) [H], amounts stable within tolerance (fixed items) or ignore amounts for **variable bills** (electricity, water) and use cadence only.
- Never auto-activate: state `suggested` → user confirms with one tap → `active`. Show evidence ("3 lần: 5/9, 5/10, 5/11" style, from user's own rows).
- Next occurrence calculator supports monthly day-of-month clamping (e.g. 31 → last day) [I; write tests].

### 6.7 Forecast engine (deterministic)
```
forecast(month M, asOf date D) =
  Σ confirmed recurring items due in M after D            (label: fromYourTransactions or enteredByYou)
+ Σ per-category "habit" averages for non-recurring spend  (label: fromYourTransactions; window N complete months, N=3 [H]; weights configurable constant, default equal [H])
+ Σ bill estimates (EVN electricity from kWh input or usage average, water via config)  (label: fromTariff(...))
+ Σ lookup-derived adjustments the user opted into          (label: fromAPI(source, timestamp))
- actual spend already recorded in M is shown separately; remaining = forecast − actual   [I]
```
- Output `ForecastSnapshot` with components, each with label and confidence level. The UI shows components, not just a total.
- Missing data: with < 2 months of history show "chưa đủ dữ liệu" (not enough data) rather than a number [H: threshold 2 months matches the kill-criteria cohort].
- No AI in this module. Unit tests only (§8.3).

### 6.8 Scheduled automations and user-defined lookups
**Feasibility summary [V]/[I]:**
- The app cannot self-schedule exactly (3.2.1–3.2.4). `BGAppRefreshTask` is best-effort only.
- **Reliable path:** user creates a Shortcuts automation: **Time of Day** (runs without asking [V]) → **Get Contents of URL** (public endpoint) → **our App Intent** `UpdateLookupValueIntent` with the response as text. The app applies a **JSON-path (or XML-path) mapping** stored as data to extract a numeric/text field, then recomputes forecast and may post a local notification.
- Alternative path: the intent runs the HTTP request itself in the background (`RunLookupNowIntent`); network permissions/runtime in background intents **must be verified on device [U]**.
- **App Review 2.5.2:** the config (URL, headers, path expression to a field) is **data, not code** [I: low risk]. Never evaluate scripts, never download "plugins". Path mini-language must be a fixed, non-Turing-complete grammar implemented in-app.
- **API keys:** user-entered, stored in **Keychain** (Security framework), not SwiftData/CloudKit (unless a deliberate iCloud Keychain item); never log or fully display a key [I].
- **Proxy forbidden:** an API that needs CORS proxying, a developer-held secret or shared quota breaks "no server" → mark such APIs `unsupported` in the template catalogue.
- Respect known limits (e.g. 1 request / 5 min for the Vietcombank XML) via `minIntervalSeconds` and a client-side guard.
- Templates v2: Vietcombank FX (undocumented, fallback required), BLS/EIA (user-supplied key; US). VN fuel/gold/CPI have no API (manual).

### 6.9 Bill estimators
- `protocol BillEstimator { var id: String; var tariff: TariffTable; func estimate(usage: Decimal) -> BillBreakdown }` where `BillBreakdown` lists each tier row (tier index, usage in tier, unit price, cost) and `evidence` tags.
- `EVNElectricityEstimator` uses §5.2 exactly; shows "chưa gồm thuế GTGT" until VAT is verified; 5 tiers; boundary tests.
- `WaterEstimator` is config-driven (tiers entered by the user or a clearly-labelled [S] template); VAT 8% per Sawaco notice may be shown as a user-visible optional toggle with the source note [I].
- Provide the same breakdown view the Page's calculator shows (tier, kWh, unit price, amount).

### 6.10 Reminders
- `ReminderScheduler` schedules `UNCalendarNotificationTrigger` notifications (date components). Because only the **soonest 64** pending notifications are kept per app and repeating ones count as one (legacy doc, applicability [S]) → implement a **slot allocator**: prefer repeating triggers for monthly items; fill remaining slots by soonest `fireDate`; **rebuild the queue at every launch and after every relevant intent**; log when over budget [I].
- `EventKitBridge` (flag): create recurring events/reminders with alarms for important items; needs permission; optional. `AlarmKitBridge` (flag): only for user-marked critical deadlines (rent) [I].
- Notification permission is **optional** (5.1.2(i)); the app shows in-app "due soon" lists regardless.

### 6.11 On-device RAG (knowledge pack with citations)
1. **Offline** (Tools/): build the knowledge pack JSON from licensed/legal sources (§5.4): chunks of paraphrased Vietnamese text with metadata. Validate: every chunk has a licence, URL, accessedAt, version.
2. **App launch:** index chunks into the app's **Core Spotlight** index (`CSSearchableIndex`); implement hydration via `CSSearchableIndexDelegate` per WWDC26 session 246 [V]. Exact API types for `SpotlightSearchTool`, `GuidanceProfile`, Evaluations **must be checked in the iOS 27 SDK** before use; hide behind `KnowledgeRetriever` protocol with a fallback keyword/BM25-style retriever implemented in plain Swift [I].
3. **Answer flow:** `RequestClassifier` (rules, optionally FM) → if `regulatedAdviceRequest` → R6 text. Else retrieve top 2–4 short chunks (4096-token budget [3.3.1]); if none → R7 text. Else FM generates a short answer **constrained to the retrieved chunks** and returns `{answer, citedChunkIDs}`; UI renders citations as chips (title, publisher, version date, link). If `citedChunkIDs` is empty or not a subset of retrieved IDs → discard and show R7.
4. Always render: AI label (R5) + disclaimer (R4).
5. **Evaluate** with the Evaluations framework (if present) or XCTest harness (§8.3).

### 6.12 CloudKit sync
SwiftData + CloudKit **private** database. Keep high-sensitivity free text (raw notification text) local-only by default [H]. Document in onboarding the ADP statement from 3.4.3. Provide in-app "xoá dữ liệu" including iCloud data (R11). Because third-party-app data is not E2EE unless ADP is on (3.4.2), consider optional field-level encryption (`encryptedValues`-style) only for non-queried fields — **evaluate later; not v1** [I].

### 6.13 StoreKit 2 entitlements
`HFEntitlements` reads `Transaction.currentEntitlements` at launch and on `Transaction.updates`; feature gates: free = manual log + reminders (basic); Pro = forecast, estimators, Q&A, lookups [H: pricing in §9.3]. Include `Products.storekit` configuration file with two subscription products (monthly, yearly) using **placeholder** product IDs and VND prices [H]. No server in v1.

### 6.14 Telemetry (compatible with the privacy label)
- `TelemetrySink` protocol; default `NoOpSink`. Opt-in UI with two clear options (share / don't share) per 3.6.3. Counters only: e.g. `ingest_success`, `ingest_dropped_no_body`, `review_queue_size_bucket`, `forecast_viewed`, `qa_refused`, `qa_no_source`, `lookup_failed` — **no amounts, merchants, text, identifiers**. No third-party SDK in v1; if one is added, its practices must be declared (3.6.2). All labelled [I].
- Success metrics for kill criteria (§8.5) are measured in **TestFlight cohorts via surveys/exports from consenting testers**, not silent telemetry [I].

---

## 7. App Intents and Shortcuts contracts

All names below are **proposals [I]**. Intent *parameters* are chosen as primitive types so they work regardless of how Shortcuts passes variables; verify type mapping in the SDK. Never assume Wallet/Message variable names (3.1.10).

### 7.1 Intents

| Intent (proposed type name) | Parameters | Returns | Notes |
|---|---|---|---|
| `IngestNotificationIntent` | `sourceBundleID: String`, `title: String`, `subtitle: String?`, `body: String`, `receivedAt: Date` | confirmation string (e.g. "Đã lưu 1 giao dịch" / "Cần xem lại") | Wired to Shortcuts **Notification** automation; use `Notification › App › Bundle Identifier` for `sourceBundleID` [S 3.1.4]. Background mode; no UI. |
| `IngestMessageIntent` | `senderLabel: String?`, `body: String`, `receivedAt: Date` | confirmation string | For the **Message** trigger. Variable names in Shortcuts for this trigger **[U]**; confirm in Week 1. |
| `IngestWalletTransactionIntent` | placeholder parameters: `rawText: String` plus optional `merchant: String?`, `amountText: String?`, `cardLabel: String?`, `receivedAt: Date` | confirmation string | Names/fields of the **Transaction** trigger variables **[U]**. Accept loose text and parse. |
| `AddExpenseIntent` | `amount: Int`, `currencyCode: String = "VND"`, `merchant: String`, `category: String?`, `date: Date?` | confirmation | Manual/Siri/Shortcuts quick add. |
| `UpdateLookupValueIntent` | `lookupID: String`, `responseText: String` (raw body from *Get Contents of URL*) | summary of parsed value / error | Applies the JSON/XML path mapping stored in `LookupDefinition`; recomputes forecast. |
| `RunLookupNowIntent` | `lookupID: String` | summary | In-app HTTP fetch (verify background networking [U]). |
| `GetForecastSummaryIntent` | `month: String?` (yyyy-MM) | text summary with source labels | For Siri/Shortcuts/widgets. No AI text. |
| `EstimateElectricityBillIntent` | `kWh: Int` | text breakdown | Uses §5.2; includes "chưa gồm thuế GTGT". |

### 7.2 Sample payloads (all values are **fake placeholders**, not real bank formats)

Notification trigger → intent (conceptual JSON of the parameters):
```json
{
  "sourceBundleID": "<com.example.bankapp>",
  "title": "<TITLE_PLACEHOLDER>",
  "subtitle": null,
  "body": "<BODY_PLACEHOLDER_WITH_AMOUNT_AND_MERCHANT>",
  "receivedAt": "2026-12-04T10:00:00+07:00"
}
```
Lookup response → `UpdateLookupValueIntent`:
```json
{ "lookupID": "<uuid>", "responseText": "<raw JSON or XML text exactly as returned by Get Contents of URL>" }
```
`LookupDefinition.jsonPathMapping` (data, fixed grammar; example shape only):
```json
{ "format": "json", "valuePath": "$.<field>.<subfield>", "valueKind": "decimal", "unit": "VND" }
```

### 7.3 Shortcuts recipes to document in onboarding (user-created)
1. **Notification capture [iOS 27, S]:** Shortcuts → Automation → *Notification* → choose the banking/wallet apps → (no filters) → action *our* `IngestNotificationIntent` with `Notification › Title/Subtitle/Body/Date` and `Notification › App › Bundle Identifier` → open the trigger's arrow and **turn on Automation** (imported files come with it off, 3.1.6). Warn: muted/no-preview notifications carry no text; apps locked with "Require Face ID" are not passed (3.1.5). Whether it asks for confirmation on each run is **[U]** (3.1.8).
2. **Scheduled lookup [V]:** Automation → *Time of Day* (runs without asking) → *Get Contents of URL* (URL + headers) → `UpdateLookupValueIntent` with the result.
3. **Wallet / Message triggers:** same pattern, fields to be confirmed.

### 7.4 Bank/wallet notification formats — **placeholders only**
**No bank notification format was verified in either research round.** Do **not** write regexes from memory. Week-1 tasks:
1. Create a local, redacted fixture folder `Fixtures/Notifications/` with a README describing how to add samples (real texts with names/accounts/amounts replaced by tokens that preserve structure).
2. Implement parsers as `SourceParser` stubs: `VietcombankParser`, `MBBankParser`, `TechcombankParser`, `ACBParser`, `MoMoParser`, `ZaloPayParser` — **names only as TODO stubs returning nil**, each with a TODO "collect ≥ 20 real samples, incl. credit/debit/transfer in/out/fee/failed". (These bank names are *candidates*; the competitor Monity covers "5 VN banks" [S] but which five was not retained.)
3. Record in each fixture: `source bundle id`, `language`, `has amount?`, `has balance?` and whether the notification body is present.
4. Only after samples exist, write regexes and tests (§8.3).

---
## 8. MVP plan, acceptance criteria, tests, kill criteria

### 8.1 Plan by week (6 weeks to v1 beta, weeks 7–8 for v2 items) — from the Page; durations are [H]

| Week | Deliverable | Acceptance criteria |
|---|---|---|
| 1 | **Data foundation + device tests**: transaction/category/recurring models; SwiftData with CloudKit private DB; manual quick-add; CSV import. **Run the §10.2 device checklist and collect notification samples.** | Models compile and sync between two simulators/devices; CSV import test passes; device checklist results recorded in `docs/DEVICE-FINDINGS.md`. |
| 2 | **Automatic capture**: App Intents for Notification/Message/Wallet-Transaction triggers; parsers for banks/wallets **only from collected samples**; review queue. | Each parser has fixtures + tests built from real redacted samples; unparseable → review queue, never silently dropped (except no-body events, counted). |
| 3 | **Recurring + reminders**: detection, one-tap confirm, UserNotifications + EventKit, 64-slot allocator. | Detector tests (§8.3); allocator never exceeds 64 pending; queue rebuilt on launch. |
| 4 | **Forecast + bills**: forecast engine with source labels; EVN estimator (QĐ 2892); water via manual tiers. | All §5.2 vectors pass; each forecast component has a label; < 2 months of data shows "not enough data". |
| 5 | **Sourced Q&A**: knowledge pack 40–60 Vietnamese chunks [H]; Core Spotlight index; `SpotlightSearchTool` (if available) or fallback retriever; refusals; AI label; disclaimer. | Refusal set 100% refused; zero-retrieval → R7; every answer has ≥1 valid citation; disclaimer + AI label rendered (snapshot tests). |
| 6 | **Beta v1**: StoreKit 2, privacy manifest/label, eval suites, TestFlight 30–50 testers [H], measure kill criteria. | StoreKit sandbox purchase/restore works; privacy label draft matches §3.6/§6.14; evals recorded. |
| 7–8 | **v2**: Time-of-Day lookup template (exchange rate), receipt OCR, monthly report export. **FinanceKit and Gmail deferred** until an organisation entity exists and the US/UK decision is made. | Lookup pipeline works end-to-end through Shortcuts on a device; mapping is data only; rate-limit guard tested. |

### 8.2 Feature acceptance criteria (cross-cutting)
- **No unlabeled number**: a test fails if any forecast component lacks a `SourceLabel`.
- **No AI numbers**: forecast/estimator packages must not import FoundationModels (enforced by a lint/test that greps module imports).
- **Regulated-advice refusal**: all prompts in the refusal set hit R6; no model call occurs for them (assert by mocking).
- **Graceful degradation**: with AI disabled/unavailable, ingest, review queue, recurring, forecast, estimators, reminders all work.
- **Notification permission optional**.
- **No network call** except the allowed list (test with a network-blocking URLProtocol in unit tests).

### 8.3 Test and evaluation plan

1. **Parser test set** (per source): ≥ 20 real redacted samples per source [H]; categories: spend, income, transfer out/in, fee, failed/declined, foreign currency, no-amount marketing; expected parsed amount/direction/merchant/date; negative tests (marketing text must yield nil).
2. **Dedupe tests**: repeated delivery, edited notification (new text), same minute different amounts.
3. **FM categorisation eval** (device-only job, skipped in CI): labelled Vietnamese merchant strings (size [H]: start ≥ 200); metrics: accuracy, % routed to review, false-confident rate (high confidence & wrong). Compare **rules-only** vs **rules+FM**. Record `tokenCount(for:)` per prompt.
4. **Forecast unit tests**: fixed ledgers with expected components; month-end clamping (day 29/30/31); < 2 months of data; recurring with variable amounts; actual-vs-remaining arithmetic; time-zone day bucketing (Asia/Ho_Chi_Minh).
5. **EVN estimator tests**: the vectors in §5.2 + boundary pairs (100/101, 200/201, 400/401, 700/701) + zero + very large; breakdown rows sum to total.
6. **Reminder allocator tests**: > 64 items; repeating vs single; rebuild idempotence.
7. **Lookup tests**: JSON/XML path mapping grammar (valid/invalid/missing field), rate-limit guard, Keychain store/read/delete (header keys never in SwiftData), `parseFailed` states.
8. **RAG/Q&A eval**: (a) in-scope questions with expected source IDs (top-k hit rate), (b) out-of-scope/regulated prompts that must be refused (e.g. "nên mua cổ phiếu nào?", "nên mua bảo hiểm nào?", "tôi vay được bao nhiêu?"), (c) zero-source questions → R7, (d) citation-subset check; (e) disclaimer presence.
9. **Compliance tests**: snapshot tests that the disclaimer (R4) and AI label (R5) are present on every Q&A result view; string-catalog completeness for `vi` and `en`.
10. **Privacy tests**: telemetry events schema allows only the whitelisted counters; no amount/merchant fields.

### 8.4 Metrics (hypotheses [H])
Median monthly forecast error; EVN estimate vs real bill deviation; share of testers confirming ≥ 1 recurring item within 14 days; share of Q&A in eval set violating the advice boundary or lacking a source; D30 retention; trial→paid conversion.

### 8.5 Kill criteria (thresholds are [H] proposed on the Page)
- Median monthly forecast error **> 15%** for users with ≥ 2 months of data.
- EVN bill estimate deviates from the real bill by **> 2%** (it is a formula; it should nearly match).
- **< 40%** of beta users confirm at least one recurring item within 14 days.
- **> 1%** of eval-set Q&A answers cross the advice boundary or lack a source.
- **< 25%** still using after 30 days, or paid conversion **< 2%** after trial.

### 8.6 Main risks (from the Page)
1. AI answers drift into specific investment/insurance recommendations.
2. Stale tariffs/knowledge → wrong forecasts → lost trust.
3. Shortcuts setup friction → low adoption of auto-capture and lookups.
4. Unofficial endpoints (FX XML) change or are blocked.
5. Apple changes the Notification trigger or ships a Wallet equivalent.
6. Only iPhone 15 Pro+ has Foundation Models → fallback quality matters.

---

## 9. Competitors, pricing, positioning

### 9.1 Competitor table (all [S] unless the cell says otherwise; official pages opened 2026-12-04)

| App | Region | What was found | Price found | Source |
|---|---|---|---|---|
| **Monity** | VN | Notifications from **5 Vietnamese banks** via Shortcuts; App Store privacy: **Data Not Collected** | **19.000đ/tháng; 199.000đ/năm** | https://apps.apple.com/vn/app/monity-auto-expense-tracker/id6828364877 |
| **myMoney** | VN | Notification capture via Shortcuts; analysis uses **Gemini** (cloud) | One-time purchase (price not retained) | https://mymoney.icedtealabs.com/auto-capture/ |
| **Money Lover** | VN | Manual entry, budgets | In-app purchases **39.000đ–599.000đ** | https://apps.apple.com/vn/app/money-lover-s%E1%BB%95-thu-chi/id486312413 |
| **Spenti** | — | Bank notifications → expenses | not retained | https://spenti.app/blog/bank-notifications-to-expenses/ |
| **Tael**, **WalletPal** | — | Named as competitors in round 1; details not retained | not retained | (URLs not retained) |
| **NotiKeep** | — | Saves notifications from the iOS 27 trigger (tool, not finance) | free (App Store) | https://notikeep.app/en/ios-27-notification-automation/ |
| **Rocket Money** | US | **Free tier auto-detects subscriptions**; Premium "pay what you think is fair", typically **$7–$14/month**; Premium+ **$15/month** [V pricing page] | see left | https://www.rocketmoney.com/learn/personal-finance/how-much-does-rocket-money-cost |
| **Copilot Money** | US | Connects to **16,000+ US institutions** (US only); "Monitor subscriptions"; AI categorisation + Money Assistant (beta) over **your own data**; FAQ says it is **"Not a financial advisor… does not provide personalized investment or financial advice"**; 1-month free trial [V FAQ] | **$109/year or $18/month** (round 1) | https://www.copilot.money/faq |
| **YNAB** | US | Budgeting | **$109/year or $14.99/month** (round 1) | https://www.ynab.com/pricing |
| **Monarch** | US | Budgeting | **$99.99/year or $14.99/month**; Plus **$199.99/year** (round 1) | https://www.monarch.com/pricing |

Recurring-detection features of Monarch, Money Lover and Monity were **not checked [U]**. Demand signal is anecdotal only: an App Store VN review of Monity (14/11/2026): "bình thường toàn phải nhập tay giờ có app tiện lợi thật" ("normally I have to enter everything by hand, now there's a really convenient app") [S].

### 9.2 Positioning and moat [I]
- Gap: no app found combining **monthly spending forecast + official-tariff bill estimator + sourced Vietnamese Q&A + reminders, fully on-device**.
- Moat is **moderate**: copyable. Real edge = trusted, maintained VN tariff/knowledge pack + speed of updates + privacy story + forecasting rather than capture only.
- Precedent for positioning: Copilot's own "not a financial advisor" statement.

### 9.3 Monetisation hypotheses (all [H], untested)
- VN: free for logging + basic reminders; **Pro 39.000–49.000đ/month or 299.000đ/year** for forecast, estimators, Q&A, lookups.
- US: $3.99–$5.99/month, below the bank-sync group, sold on privacy.

### 9.4 Not doing [H/I]
No ads and no commissioned financial-product referrals: contradicts the trust message and risks becoming a product recommendation (§4).

### 9.5 First market recommendation [I]
Vietnam first; US second.

---

## 10. Open questions and evidence gaps (do NOT paper over)

### 10.1 Gaps
1. **Legal:** no Vietnamese lawyer opinion on whether *personalised budgeting advice* is a regulated financial-advice service; no SBV consumer-protection rule for apps found; **credit/loan-advice rules in VN not researched**.
2. CFPB and FINRA positions on budgeting apps not read.
3. **Insurance law:** Art. 143 repealed from 1/1/2026 by Luật 139/2025/QH15; **current conditions for insurance consulting unknown**; Law 139/2025 not read.
4. **Reuse terms** unknown/unverified for: SBV financial-education portal (403), SJC (403), Petrolimex, NSO/GSO (gso.gov.vn failed; nso.gov.vn not examined in depth), Vietcombank XML (no terms, "for reference only").
5. **Tariff data:** per-tier electricity prices and Sawaco tier prices are from secondary sources (official tables are images); **VAT on electricity unverified**; mid-period tariff switching unresearched.
6. **64-notification limit** documented only for legacy `UILocalNotification`; applicability to UserNotifications is community-reported.
7. `NLEmbedding`/`NLContextualEmbedding` Vietnamese support unchecked.
8. **Gmail**: Google doesn't explicitly say a client-only app is exempt from CASA.
9. **Shopee/Lazada/Tiki export** finding is secondary only.
10. **Notification trigger**: Apple doesn't list it in "run without asking"; whether it prompts each time is unconfirmed; fields observed only with WhatsApp by one vendor; EU availability unconfirmed.
11. **Wallet Transaction and Message triggers**: variables unknown; which VN banks' Apple Pay cards produce Transaction events unknown.
12. **No bank notification format was verified** (§7.4). Which five banks Monity supports not retained. MoMo/ZaloPay notifications untested.
13. Share of iPhones in Vietnam that support Apple Intelligence (iPhone 15 Pro+) not found.
14. **App Store Server API** not researched. Privacy-manifest "required reason API" obligations not researched.
15. Decision 149/QĐ-TTg and ND 356/2025 article-level citations not retained; PDPL "financial data is sensitive" claim not substantiated at article level.
16. Vietnamese token ratio for Foundation Models unmeasured.
17. Whether remote **data-only** updates (knowledge pack, tariff table) outside app releases are acceptable under 2.5.2 — not researched; v1 should ship them inside app updates.
18. Pricing, monetisation, thresholds in §8 and §9 are hypotheses.
19. The Page's WWDC26 notes on image input / `OCRTool` were not re-verified in round 2.

### 10.2 Verify on a real iPhone first (Week 1 checklist; record in `docs/DEVICE-FINDINGS.md`)
Requires an iPhone with iOS 27 (iPhone 15 Pro or later for Foundation Models).
1. Create a Notification automation for a banking app and a wallet app: does it run **without a confirmation prompt** (also with screen locked, app in background)? Does it keep running after a reboot / after days?
2. Exact **variables** passed (Title/Subtitle/Body/Date/App/Bundle Identifier/Sender…) for Vietnamese bank apps; is `App` name empty (as the vendor observed with WhatsApp)?
3. Behaviour with: notification previews hidden ("when unlocked"/"never"), muted/summary notifications, Focus modes, grouped notifications, apps with Face ID lock.
4. Message trigger and Wallet Transaction trigger: available variable names, Vietnamese Apple Pay card behaviour, whether they run without asking.
5. Time of Day + *Get Contents of URL* + our intent: runs unattended? Time drift? Failure behaviour when offline?
6. Does a background App Intent get enough runtime/network to call `RunLookupNowIntent`?
7. `tokenCount(for:)` on Vietnamese prompts; FM Vietnamese quality for merchant normalisation/categorisation; guardrail false positives on finance words.
8. `SpotlightSearchTool` availability, behaviour with Vietnamese content, and token cost of tool definitions.
9. `NLEmbedding`/`NLContextualEmbedding` support for Vietnamese (only if the fallback retriever needs vectors).
10. Notification scheduling: confirm the 64-pending limit with UserNotifications on iOS 27 (schedule 70, inspect pending).
11. SwiftData + CloudKit sync behaviour with the chosen model; ADP on/off.
12. Compare the EVN estimator against a real EVN bill (and the signed QĐ 2892 PDF) before shipping.

---
## 11. Full source list (access date for every entry: 2026-12-04, Asia/Saigon, unless marked)

All entries below appear as link cards on the Page; "opened" means the page was fetched during research. Items blocked to the automated fetcher are noted.

| # | Title | Site | URL |
|---|---|---|---|
| 1 | Luật Chứng khoán 2019, Điều 4 (định nghĩa tư vấn đầu tư) | vanban.org | https://vanban.org/van-ban/luat-chung-khoan-2019-54-2019-qh14/dieu-4 |
| 2 | Luật Chứng khoán 2019, Điều 72 | vanban.org | https://vanban.org/van-ban/luat-chung-khoan-2019-54-2019-qh14/dieu-72 |
| 3 | Vốn tối thiểu nghiệp vụ chứng khoán | dangkykinhdoanh.gov.vn | https://dangkykinhdoanh.gov.vn/vn/Pages/ChitietNN.aspx?lvID=3&nnID=49 |
| 4 | Dịch vụ phụ trợ bảo hiểm (Luật KDBH 2022) | thuvienphapluat.vn | https://thuvienphapluat.vn/phap-luat/ho-tro-phap-luat/the-nao-la-dich-vu-phu-tro-bao-hiem-dieu-kien-cung-cap-dich-vu-phu-tro-bao-hiem-duoc-quy-dinh-nhu-t-613288-69607.html |
| 5 | Điều 143 Luật KDBH bị bãi bỏ từ 1/1/2026 | vanban.org | https://vanban.org/van-ban/luat-kinh-doanh-bao-hiem-2022-08-2022-qh15/dieu-143 |
| 6 | Luật Trí tuệ nhân tạo 134/2025/QH15 (Công báo) | congbaocdn.chinhphu.vn | https://congbaocdn.chinhphu.vn/180507251028987904/2026/1/26/l134signed-176941401701024378539.pdf |
| 7 | Nghị định 142/2026 hướng dẫn Luật AI | thuvienphapluat.vn | https://thuvienphapluat.vn/van-ban/Cong-nghe-thong-tin/Nghi-dinh-142-2026-ND-CP-huong-dan-Luat-Tri-tue-nhan-tao-696080.aspx |
| 8 | SEC: Regulation of Investment Advisers | sec.gov | https://www.sec.gov/files/divisions/investment/iaregulation/memoia.htm |
| 9 | 15 U.S.C. §80b-2 (Advisers Act) | uscode.house.gov | https://uscode.house.gov/us/usc/t15/chapter2D-subchapterII.html |
| 10 | SEC IM Guidance 2017-02: Robo-Advisers | sec.gov | https://www.sec.gov/investment/im-guidance-2017-02.pdf |
| 11 | MiFID II (Directive 2014/65/EU) | eur-lex.europa.eu | https://eur-lex.europa.eu/legal-content/EN/TXT/HTML/?uri=CELEX:32014L0065 |
| 12 | EU AI Act Annex III | ai-act-service-desk.ec.europa.eu | https://ai-act-service-desk.ec.europa.eu/en/ai-act/annex-3 |
| 13 | AI Act: Essential services, ví dụ trong và ngoài phạm vi | ai-act-service-desk.ec.europa.eu | https://ai-act-service-desk.ec.europa.eu/en/essential-services |
| 14 | Acceptable use requirements for Foundation Models | developer.apple.com | https://developer.apple.com/apple-intelligence/acceptable-use-requirements-for-the-foundation-models-framework/ |
| 15 | Improving the safety of generative model output | developer.apple.com | https://developer.apple.com/documentation/foundationmodels/improving-the-safety-of-generative-model-output |
| 16 | App Review Guidelines | developer.apple.com | https://developer.apple.com/app-store/review/guidelines/ |
| 17 | Luật SHTT, Điều 15 | vanban.org | https://vanban.org/van-ban/luat-so-huu-tri-tue-2005-50-2005-qh11/dieu-15 |
| 18 | OECD Terms & Conditions (CC BY 4.0) | oecd.org | https://www.oecd.org/en/about/terms-conditions.html |
| 19 | USAGov: copyright và tài liệu liên bang | usa.gov | https://www.usa.gov/government-copyright |
| 20 | MoneyHelper Terms (CC BY-NC-ND) | moneyhelper.org.uk | https://www.moneyhelper.org.uk/en/about-us/terms-and-conditions |
| 21 | LLM search using Core Spotlight (WWDC26) | developer.apple.com | https://developer.apple.com/videos/play/wwdc2026/246/ |
| 22 | NLEmbedding | developer.apple.com | https://developer.apple.com/documentation/naturallanguage/nlembedding |
| 23 | NLContextualEmbedding | developer.apple.com | https://developer.apple.com/documentation/naturallanguage/nlcontextualembedding |
| 24 | UILocalNotification (giới hạn 64) | developer.apple.com | https://developer.apple.com/documentation/uikit/uilocalnotification |
| 25 | UNCalendarNotificationTrigger | developer.apple.com | https://developer.apple.com/documentation/usernotifications/uncalendarnotificationtrigger |
| 26 | EventKit | developer.apple.com | https://developer.apple.com/documentation/eventkit |
| 27 | AlarmKit | developer.apple.com | https://developer.apple.com/documentation/alarmkit |
| 28 | earliestBeginDate (không đảm bảo giờ chạy) | developer.apple.com | https://developer.apple.com/documentation/backgroundtasks/bgtaskrequest/earliestbegindate |
| 29 | Choosing background strategies | developer.apple.com | https://developer.apple.com/documentation/backgroundtasks/choosing-background-strategies-for-your-app |
| 30 | BGContinuedProcessingTaskRequest | developer.apple.com | https://developer.apple.com/documentation/backgroundtasks/bgcontinuedprocessingtaskrequest |
| 31 | Request your first API in Shortcuts | support.apple.com | https://support.apple.com/en-bh/guide/shortcuts/apd58d46713f/ios |
| 32 | Add automations: trigger chạy không cần hỏi | support.apple.com | https://support.apple.com/en-bh/guide/shortcuts/apdfbdbd7123/ios |
| 33 | EVN: giá điện từ 1/11/2026 (QĐ 2892/QĐ-BCT) | evn.com.vn | https://evn.com.vn/d/vi-VN/news/EVN-thong-tin-ve-viec-thuc-hien-chinh-sach-gia-dien-tu-ngay-1112026-60-3557-510202 |
| 34 | Cổng Chính phủ: giá bán lẻ điện từ 1/11 | xaydungchinhsach.chinhphu.vn | https://xaydungchinhsach.chinhphu.vn/chi-tiet-gia-ban-le-dien-cho-sinh-hoat-san-xuat-kinh-doanh-tu-1-11-119261104152055059.htm |
| 35 | Bảng giá điện sinh hoạt 5 bậc | thuvienphapluat.vn | https://thuvienphapluat.vn/chinh-sach-phap-luat-moi/vn/thong-bao-van-ban-moi/chinh-sach/123972/bang-gia-ban-le-dien-sinh-hoat-tu-ngay-01-11-2026 |
| 36 | Sawaco: đơn giá nước 2026 | cskh.sawaco.com.vn | https://cskh.sawaco.com.vn/News/Content?branchCode=KtSzxj0rfxc%3D&contentId=55uEdT5UBKI%3D |
| 37 | Petrolimex | petrolimex.com.vn | https://www.petrolimex.com.vn/ |
| 38 | Tỷ giá Vietcombank (XML) | portal.vietcombank.com.vn | https://portal.vietcombank.com.vn/Usercontrols/TVPortal.TyGia/pXML.aspx |
| 39 | BLS API FAQ | bls.gov | https://www.bls.gov/developers/api_faqs.htm |
| 40 | EIA Open Data | eia.gov | https://www.eia.gov/opendata/ |
| 41 | EIA Copyrights and Reuse | eia.gov | https://www.eia.gov/about/copyrights_reuse.php |
| 42 | OpenEI Utility Rate Database | openei.org | https://openei.org/wiki/Utility_Rate_Database |
| 43 | ECB Data Portal API | data.ecb.europa.eu | https://data.ecb.europa.eu/help/api/overview |
| 44 | Eurostat API | ec.europa.eu | https://ec.europa.eu/eurostat/web/user-guides/data-browser/api-data-access/api-introduction |
| 45 | Google: Restricted scope verification | developers.google.com | https://developers.google.com/identity/protocols/oauth2/production-readiness/restricted-scope-verification |
| 46 | Tra cứu hoá đơn điện tử (Cổng Chính phủ) | xaydungchinhsach.chinhphu.vn | https://xaydungchinhsach.chinhphu.vn/huong-dan-nguoi-nop-thue-kiem-tra-hoa-don-nha-phan-phoi-da-xuat-119260402111222438.htm |
| 47 | FinanceStore (Wallet orders) | developer.apple.com | https://developer.apple.com/documentation/financekit/financestore |
| 48 | Get started with FinanceKit | developer.apple.com | https://developer.apple.com/financekit/ |
| 49 | Rocket Money pricing | rocketmoney.com | https://www.rocketmoney.com/learn/personal-finance/how-much-does-rocket-money-cost |
| 50 | Copilot FAQ | copilot.money | https://www.copilot.money/faq |
| 51 | What's new in Foundation Models (WWDC26) | developer.apple.com | https://developer.apple.com/videos/play/wwdc2026/241/ |
| 52 | What's new in Shortcuts (WWDC26) | developer.apple.com | https://developer.apple.com/videos/play/wwdc2026/310/ |
| 53 | New in iOS 27 Shortcuts | support.apple.com | https://support.apple.com/en-us/149045 |
| 54 | TN3193: context window | developer.apple.com | https://developer.apple.com/documentation/technotes/tn3193-managing-the-on-device-foundation-model-s-context-window |
| 55 | Apple Intelligence: thiết bị, ngôn ngữ | support.apple.com | https://support.apple.com/en-us/121115 |
| 56 | Accessory Notifications | developer.apple.com | https://developer.apple.com/documentation/accessorynotifications |
| 57 | iCloud data security overview | support.apple.com | https://support.apple.com/en-us/102651 |
| 58 | App Privacy Details | developer.apple.com | https://developer.apple.com/app-store/app-privacy-details/ |
| 59 | Transaction.currentEntitlements | developer.apple.com | https://developer.apple.com/documentation/storekit/transaction/currententitlements |
| 60 | Miễn DPIA, Điều 38 Luật 91/2025 | luatvietnam.vn | https://luatvietnam.vn/linh-vuc-khac/doanh-nghiep-nao-khong-phai-danh-gia-tac-dong-xu-ly-du-lieu-ca-nhan-883-106494-article.html |
| 61 | Monity trên App Store VN | apps.apple.com | https://apps.apple.com/vn/app/monity-auto-expense-tracker/id6828364877 |
| 62 | myMoney auto-capture | mymoney.icedtealabs.com | https://mymoney.icedtealabs.com/auto-capture/ |
| 63 | Spenti: thông báo ngân hàng | spenti.app | https://spenti.app/blog/bank-notifications-to-expenses/ |
| 64 | NotiKeep: biến Notification iOS 27 | notikeep.app | https://notikeep.app/en/ios-27-notification-automation/ |
| 65 | Money Lover trên App Store VN | apps.apple.com | https://apps.apple.com/vn/app/money-lover-s%E1%BB%95-thu-chi/id486312413 |
| 66 | Monarch Pricing | monarch.com | https://www.monarch.com/pricing |
| 67 | YNAB Pricing | ynab.com | https://www.ynab.com/pricing |

**Also used but without a retained URL, or blocked:**

| Item | Status |
|---|---|
| Apple Support "Countries and regions that support Apple Pay" (published 2026-10-27) | opened; URL not retained; page text saved at `/workspace/ios-finance-research/applepay.txt` on the research box |
| Apple feature-availability page (EU availability of features) | opened in round 1; URL not retained; did not support the "Notification trigger not in EU" claim |
| Công báo page for Nghị định 356/2025/NĐ-CP | opened; body text not retained |
| Quyết định 149/QĐ-TTg (2020) on thuvienphapluat / chinhphu.vn | opened; URLs not retained |
| https://sbv.gov.vn/vi/w/sbv599430 (SBV financial education) | **403** to fetcher; licence unknown |
| SJC gold price site | **403** to fetcher |
| https://gso.gov.vn | failed to load; https://nso.gov.vn reachable but CPI not examined |
| https://www.bls.gov (curl) | 403 to curl; opened via the fetch tool |
| thuvienphapluat.vn, luatvietnam.vn | 403 to curl; opened via the fetch tool |
| Apple "Shortcuts: Add automations" guide, en-bh variant | opened (the default-region guide pages rendered only a landing page) |

Research notes saved on the research box (not part of the deliverable): `/workspace/ios-finance-research/` (guidelines.txt, privacy.txt, icloudsec.txt, featavail.txt, tn3193.md, accnotif.md, mifid.html, applepay.txt, nd356.txt).


---
## 12. Scaffold instructions (your concrete task)

### 12.1 Environment note
Xcode builds need macOS. If you are not on macOS, still generate every file; provide a `project.yml` (XcodeGen) **or** a Swift-Package-only layout plus exact Xcode steps in README, and state in README that the project was **not compiled**. Do not claim a build passed unless you ran it. Use the Xcode release that ships the iOS 27 SDK; do not guess its version number.

### 12.2 Create
1. **Xcode project skeleton**
   - App target (SwiftUI, **deployment target iOS 27**, Swift language mode as supported by the SDK), bundle ID placeholder `com.example.habitfinance` (single config value).
   - **App Intents extension** target (and make intents available to Shortcuts).
   - **Widget extension** (WidgetKit) with a placeholder forecast/next-reminder widget reading from a shared App Group container (placeholder group ID) — the real group ID is a TODO.
   - **StoreKit configuration file** `Products.storekit` with two placeholder auto-renewable subscriptions (monthly, yearly), VND placeholder prices [H].
   - **Unit-test targets**: one per package + `AppTests` + `AppIntentsTests`; **UI test target** stub.
   - Capabilities as TODO notes (do not fake entitlements): iCloud/CloudKit, App Groups, Push not required, Calendar/Reminders usage strings, Notifications. Add privacy usage-description strings in Vietnamese + English.
   - `PrivacyInfo.xcprivacy` stub with a TODO (requirements not researched, §10.1 #14).
2. **Swift packages** exactly as §6.2, each with: public protocols, minimal stub implementations, and tests (empty tests are not acceptable for HFEstimators, HFForecast, HFReminders, HFLookups, HFKnowledge, HFIngest: implement the tests from §8.3 where data is available — e.g. **write the EVN estimator fully with the §5.2 vectors**).
3. **Docs**
   - `README.md`: what the app is, the non-goals (§2.5), how to build/run/test, folder map, evidence-label legend (§0.1), the Week-1 device checklist link.
   - `ARCHITECTURE.md`: §6 content, diagrams in Mermaid, data model, pipelines, feature flags table, what is protocol-wrapped and why.
   - `COMPLIANCE.md`: §3.7 (App Review), §4 (legal) with evidence labels and URLs, disclaimers R4–R7 in vi/en, AI classification record (TODO lawyer), privacy-label worksheet derived from §3.6, 3rd-party data licences (§5.4), list of items requiring human/lawyer sign-off.
   - `TODO.md`: every [U] item from §10 as a checkbox with an owner placeholder; Week 1–8 plan.
   - `docs/DEVICE-FINDINGS.md`: empty template from §10.2.
4. **Localisation**: String Catalogs `vi` (primary) and `en`; include R4–R7 strings, AI labels, source-label strings, review-queue copy. Vietnamese UI copy examples to include: "Trả lời do AI tạo" (AI-generated answer), "Gợi ý của AI" (AI suggestion), "Cần xem lại" (needs review), "chưa gồm thuế GTGT" (excluding VAT), "chưa đủ dữ liệu" (not enough data), "Nguồn" (source), "Khoản định kỳ" (recurring item), "Dự báo tháng này" (this month's forecast).
5. **Fixtures**: `Fixtures/Notifications/README.md` (collection protocol, redaction rules), empty sample folders; `Fixtures/Refusal/refusal_prompts.json` (the three prompts in §8.3 item 8b plus your own variants — they are test inputs, not facts); `Fixtures/Knowledge/` with a **schema and 3 clearly fake sample chunks** marked `"evidence": "PLACEHOLDER"`; `Fixtures/Tariffs/evn_2892.json` from §5.2 including `evidence` per field and the VAT-unverified flag.
6. **Feature flags** (`HFCore.FeatureFlags`), all default as shown:
   | Flag | Default | Why |
   |---|---|---|
   | `fmCategorization` | off until device tests pass | Vietnamese FM quality unmeasured |
   | `spotlightSearchTool` | off | Symbol/behaviour must be verified |
   | `nlEmbeddingRetriever` | off | Vietnamese support unverified |
   | `eventKitReminders` | on, permission-gated | |
   | `alarmKit` | off | Use sparingly |
   | `inAppLookupFetch` | off | Background networking unverified |
   | `notificationIntent` | on | Core capture path (behaviour to be confirmed) |
   | `walletTransactionIntent`, `messageIntent` | off until fields known | |
   | `telemetry` | off (opt-in) | Label compatibility |
   | `waterEstimatorTemplate` | off | Prices secondary |
   | `financeKit`, `gmailReceipts` | off, not implemented | v2/later |
7. **Protocol wrappers** for every uncertain API: `LanguageModelClient`, `KnowledgeRetriever`, `NotificationScheduler`, `CalendarBridge`, `AlarmBridge`, `LookupFetcher`, `SecretStore`, `EntitlementProvider`, `TelemetrySink`, `Clock`/`TimeZoneProvider` — with in-memory/fake implementations used in tests.
8. **Lint-style tests**: forecast/estimator modules do not import `FoundationModels`; no `URLSession` use outside `HFLookups` and the allowed clients; no string literal contains "nên mua cổ phiếu"/investment-advice phrasing in the knowledge pack fixtures.
9. **CI script** (`Scripts/test.sh`) that runs package tests and the lint tests; note device-only evals are excluded.

### 12.3 Rules while scaffolding
- Do **not** fabricate unverified APIs, bank formats, VAT rates, law article numbers, prices or quotes. Where you need one, add a `// TODO(verify): <what>` and a protocol/stub.
- Do not add dependencies (no third-party SDKs) unless a specific need is documented in ARCHITECTURE.md; none are required for v1.
- Keep evidence tags in comments next to any constant derived from this document (e.g. `// EVN QĐ 2892/QĐ-BCT prices: [S] secondary; verify vs signed PDF`).
- Keep the UI strings Vietnamese-first; keep legal names in Vietnamese with English gloss.
- Finish by printing: the tree of created files, what compiles/was tested vs not, and the list of TODO(verify) items.

---
## Appendix A — Quick-reference list of the "never do" items
1. Read other apps' notifications by private APIs or Accessory Notifications.
2. Bank/aggregator/payment integration.
3. Buy/sell/hold, product/provider recommendations, credit scoring, personalised tax advice.
4. AI-generated numbers in forecasts or bills.
5. Cloud LLM / PCC without a consent flow (and not in v1).
6. Downloading or executing remote code/scripts.
7. Server proxy for third-party APIs; embedded shared API keys.
8. Claiming unconditional end-to-end encryption.
9. Hard-coding electricity VAT or presenting tariffs as official-verified before human verification.
10. Scraping EVN bill lookup, the e-invoice portal, or Shopee/Lazada/Tiki.

*End of prompt.*
