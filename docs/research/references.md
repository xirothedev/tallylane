# References and verification scope

Compiled on **2026-12-04**. Sources were opened during context setup; no application code or device tests have been run. [V-doc] below is [V] scoped to documentation review, not SDK/build verification or confirmation of actual behavior.

In working documentation, [V-original] scopes [V] to a claim inherited from the original research. It does not mean that this session independently reverified the claim. The original prompt and its evidence labels remain unchanged.

For the owner's 2026-12-08 authorization to evaluate synthetic daily-use
feeds and Foundation Models, see [synthetic daily-use evidence](synthetic-daily-use-case-evidence.md).
It records source/license limits and does not authorize real financial input.

For the owner's follow-up question about an iPhone 12 Pro Max, see
[iPhone 12 Pro Max PCC eligibility](iphone12-pcc-eligibility.md). The
documented hardware eligibility conclusion does not represent a PCC call or
an on-device availability check.

## PCC policy update — 2026-12-05

The owner prefers on-device Foundation Models first and intends to use Apple Private Cloud Compute (PCC) as a cloud path when needed, subject to outstanding security, privacy, disclosure, entitlement, and platform review. A third-party cloud LLM is a V1.1 direction, not an approved provider. See [PRODUCT.md](../../PRODUCT.md) and [COMPLIANCE.md](../../COMPLIANCE.md) for the current boundaries; older on-device-only decisions below are historical. [I/owner decision]

| Primary source | Evidence and limits |
| --- | --- |
| [Apple Security: Private Cloud Compute](https://security.apple.com/blog/private-cloud-compute/) | [V-doc] Apple describes its PCC security design, including processing requests without retaining personal data; this is an Apple claim, not an independent audit or a conclusion about every third-party app integration. |
| [Apple Intelligence and privacy](https://www.apple.com/legal/privacy/data/en/intelligence-engine/) | [V-doc] Apple describes PCC processing and limited request metadata. The applicability of specific statements to third-party Foundation Models requests requires further review [U]. |
| [Adding server-side intelligence with PCC](https://developer.apple.com/documentation/foundationmodels/adding-server-side-intelligence-with-private-cloud-compute) | [V-doc] Apple documents a separate PCC model path; entitlement and availability, integration, language, and actual device behavior remain to be verified [U-device]. |

These sources do not establish that terms-only disclosure is sufficient or approve financial-data transmission to PCC. The owner proposed that approach conditionally; the release and legal/privacy gates remain open.

## Additional platform and design review — 2026-12-04

| Source | Scope and limitation |
| --- | --- |
| [Foundation Models image prompting](https://developer.apple.com/documentation/foundationmodels/analyzing-images-with-multimodal-prompting) | [V-doc] Describes image attachments; local iOS 27 SDK declarations were inspected [V-SDK]. Availability and quality on a device remain [U-device]. |
| [SwiftUI Glass](https://developer.apple.com/documentation/swiftui/glass/regular) | [V-doc] Regular Liquid Glass is available from iOS 26; accessibility and app rendering remain to be tested. |
| [App Shortcuts](https://developer.apple.com/documentation/appintents/app-shortcuts) and [ShortcutsLink](https://developer.apple.com/documentation/appintents/shortcutslink) | [V-doc] App-provided shortcuts and navigation to their page; neither proves automatic Personal Automation installation. |
| [Sharing shortcuts](https://support.apple.com/guide/shortcuts/share-shortcuts-apdf01f8c054/ios), [Personal Automation](https://support.apple.com/guide/shortcuts/intro-to-automation-shortcuts-apd690170742/ios), [message triggers](https://support.apple.com/guide/shortcuts/communication-triggers-apdd711f9dff/ios/26), and [Wallet transaction trigger](https://support.apple.com/guide/shortcuts/transaction-trigger-apd65c67538a/ios/26) | [V-doc] Separate user setup and trigger-specific conditions. iOS 27 notification fields, provider behavior, locked-device execution, and end-to-end reliability remain [U-device]. |
| [Linear design principles](https://linear.app/now/how-we-redesigned-the-linear-ui), [design refresh](https://linear.app/now/behind-the-latest-design-refresh), and [mobile redesign](https://linear.app/changelog/2025-10-16-mobile-app-redesign) | [V-doc] Hierarchy, theme approaches, visual refresh, and mobile design. Exact mobile colors and components are not established. |
| [Linear Mobile App Store](https://apps.apple.com/us/app/linear-mobile/id1645587184) | [V-doc] iPhone/iPad listing and static iPad marketing images show wide sidebar and a Chat panel. They do not establish actual runtime, portrait, multitasking, or accessibility behavior. |
| [Linear brand](https://linear.app/brand) and [terms](https://linear.app/terms) | [V-doc] Brand assets are restricted; do not copy proprietary assets or assume a reusable UI kit is licensed. |
| [ZaloPay merchant AppToApp](https://docs.zalopay.vn/docs/specs/order-create/) | [V-doc] A merchant integration with provider-issued credentials, not proof of an arbitrary-recipient payment handoff for Tallylane. All named provider capabilities remain [U] until verified for this product. |

Research workers reported Firecrawl CLI search failures (HTTP 400 and, for cloud search, HTTP 402); some primary sources were retrieved through Context7 or directly. No iPhone/iPad behavior or app build was tested.

## Order of precedence

1. [PRODUCT.md](../../PRODUCT.md) records behavior decided by the project owner.
2. [ARCHITECTURE.md](../../ARCHITECTURE.md), [docs/design/README.md](../../docs/design/README.md), and [COMPLIANCE.md](../../COMPLIANCE.md) explain the design within that scope.
3. The [original prompt](ios-finance-habit-app-scaffold-prompt.md) preserves the facts, evidence labels, and research sources. Its HabitFinance/HF* proposals, fixed bill features, old forecast formula, and 6–8 week schedule do not automatically override current decisions.

The original prompt was copied byte for byte from the file supplied by the project owner; its links, citations, and [V]/[S]/[I]/[H]/[U] labels are records from the original research. The context setup session did not reopen all 67 sources or independently verify every legal and tariff claim.

## Apple: model and tools

| Primary source read [V-doc] | Use in the design |
| --- | --- |
| [Expanding generation with tool calling](https://developer.apple.com/documentation/foundationmodels/expanding-generation-with-tool-calling) | The model calls application tools with structured arguments; tools may be called concurrently |
| [Adding intelligent app features](https://developer.apple.com/documentation/foundationmodels/adding-intelligent-app-features-with-generative-models) | Instructions, sessions, and relevant data for each task |
| [Detecting available Foundation Models](https://developer.apple.com/documentation/foundationmodels/detecting-available-apple-foundation-models) | Check availability and distinguish a model that is not yet available from an unsupported device |
| [Supporting languages and locales](https://developer.apple.com/documentation/foundationmodels/supporting-languages-and-locales-with-foundation-models) | Check the locale; language support depends on the actual model/OS |
| [SystemLanguageModel](https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel) | Explicitly select the model on the device when the framework also offers a cloud option |

Retrieved through Context7 and cross-checked against Apple documentation. Guided generation guarantees structure; it does not replace validation of data correctness or sources [I].

## Apple: background execution and reminders

| Primary source read [V-doc] | Scope of the conclusion |
| --- | --- |
| [Streaming response](https://developer.apple.com/documentation/foundationmodels/languagemodelsession/streamresponse(to:options:)) | Apple recommends non-streaming respond calls in the background to reduce rateLimited errors; this does not grant the app additional runtime |
| [Extending background execution](https://developer.apple.com/documentation/uikit/extending-your-app-s-background-execution-time) | Background runtime is limited; the app may be suspended |
| [earliestBeginDate](https://developer.apple.com/documentation/backgroundtasks/bgtaskrequest/earliestbegindate) | Starting at the requested time is not guaranteed |
| [Choosing background strategies](https://developer.apple.com/documentation/backgroundtasks/choosing-background-strategies-for-your-app) | BGAppRefresh is for brief updates, with timing chosen by the system |
| [BGProcessingTask](https://developer.apple.com/documentation/backgroundtasks/bgprocessingtask) | Deferred processing that may be interrupted |
| [Long-running tasks on iOS/iPadOS](https://developer.apple.com/documentation/backgroundtasks/performing-long-running-tasks-on-ios-and-ipados) | Continued processing continues work initiated by the user and may be canceled |
| [App Intent supportedModes](https://developer.apple.com/documentation/appintents/appintent/supportedmodes) | Provides a way to invoke actions in the background; it is not a scheduler |
| [LongRunningIntent](https://developer.apple.com/documentation/appintents/longrunningintent) | iOS 27 documentation describes long tasks; symbols, permissions, and runtime still require SDK/device testing |
| [Scheduling a local notification](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app) | The system delivers prepared content; this does not mean running a new model inference |
| [Notification permission](https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications) | Permissions and system presentation affect the reminder experience |
| [Shortcuts automations — iOS 27](https://support.apple.com/guide/shortcuts/add-automations-apdfbdbd7123/10.0/ios/27) | Time of Day and automatic execution/locked device settings; there is no SLA for inference completion |

Context7 was used, followed by cross-checking primary DocC JSON because the index did not provide a separate iOS 27 version for every question. Documentation supports the ability to run Foundation Models in the background; performance, rate limits, and locked device behavior remain [U-device].

## MoMo: interaction reference

| Official source read [V-doc] | Behavior described by MoMo |
| --- | --- |
| [“Quản lý chi tiêu” and FAQ](https://www.momo.vn/quan-ly-chi-tieu) | Automatic categorization of payments through MoMo; selecting/creating categories; entering transactions from outside the app; categorization using personal history and messages |
| [App comparison article, 2026-10-14](https://www.momo.vn/tai-chinh/blog/app-quan-ly-chi-tieu-5166) | Describes AI recognition becoming more accurate with use; data from outside the app is entered manually |
| [Linking multiple cards/accounts](https://www.momo.vn/hoi-dap/mot-tai-khoan-momo-co-the-lien-ket-voi-bao-nhieu-tai-khoan-the-ngan-hang) | Link counts published by MoMo; this does not demonstrate access to complete bank transaction histories |
| [“Trung Tâm Tài Chính”](https://www.momo.vn/tai-chinh) | Aggregates assets/liabilities from sources in use or linked in MoMo; partner data may be delayed |

The app has not been tested. There is insufficient evidence about how a single correction creates future rules, learning time, retroactive changes, internal transfers, refunds, or AI accuracy. Tallylane draws on the ideas of reducing manual recording, correcting categories, and viewing reports; it does not integrate with MoMo or present MoMo's internal mechanisms as established facts.

## OpenCode v2: Automations reference

The review started with the [V2 documentation](https://opencode.ai/docs/) and [llms.txt](https://opencode.ai/docs/llms.txt); V1 was not used. At the time of review, there was no dedicated Automations page; public information was in the [API reference](https://opencode.ai/docs/api/) and [OpenAPI JSON](https://opencode.ai/docs/openapi.json).

Public documentation [V-doc] describes definitions with name/trigger/action, at/every/cron/event triggers, active/paused/done states, and information about the most recent run. Pause/resume is available; the experimental API may change. The design draws on separating definitions from results, providing enough context in prompts, and exposing control states.

The review also cross-checked a local checkout at commit **9ddbc8017ad318c6dce07483e80b0eb1df2c5eee**, dated 2026-11-25; the files read had no local changes. This is snapshot evidence [V-source], not proof of the latest release:

- `packages/core/src/automation.ts`: session links, dispatch metadata, and handling missed schedules. For prompts, fired means work has been dispatched, not that AI has completed it.
- `packages/core/src/automation/sql.ts`: definitions and the most recent result; no API for a complete history of every run was found.
- `packages/core/src/automation/code.ts` and `automation/shell.ts`: permissions/capabilities depend on the executor; shell/code permissions must not be transferred wholesale to the iOS app.
- `packages/app/src/shell/titlebar/inbox-model.ts`: the GUI Inbox aggregates root sessions, not automation proposals.
- `packages/app/src/shell/notifications/notification.tsx`: notifications depend on settings and sessions; each automation does not automatically create an Inbox card.

Tallylane's draft → Inbox → approval flow, Citation, Tasks, and log for each run are approved product choices [I], not default OpenCode behavior. The policy for coalescing missed runs on iOS must be specified separately.

## Tallylane working name

The project owner chose Tallylane after the naming round on 2026-12-04. Preliminary checks of [Apple Vietnam](https://itunes.apple.com/search?term=Tallylane&country=vn&entity=software&limit=30) and [Apple US](https://itunes.apple.com/search?term=Tallylane&country=us&entity=software&limit=30) found no financial app with an exact name match in the returned result sets.

The [TallyLane — Vehicle Counter](https://github.com/premgx78/TallyLane) project exists outside finance. Domain names, trademarks, bundle IDs, names reserved in App Store Connect, and other storefronts remain [U]. The working name does not establish trademark clearance.

## SePay and Bank Hub reference — 2026-12-31

Public vendor documentation reviewed for [ADR 0025](../adr/0025-sepay-user-webhook-ingest.md) and [ADR 0026](../adr/0026-server-first-account-data-and-bank-hub.md). These are official-source documentation claims [V-doc]; they do not verify contract terms, retention, pricing, security, legal review, or Bank Hub partner coverage.

| Official source [V-doc] | Scope and limits |
| --- | --- |
| [SePay Test Mode](https://docs.sepay.vn/test-mode.html), [Test Mode overview](https://developer.sepay.vn/vi/tien-ich-khac/test-mode), and [webhook authentication](https://developer.sepay.vn/vi/sepay-webhooks/xac-thuc) | Test Mode is isolated from Live and requires company enablement plus an Admin, Super Admin, or Developer role. API Key authentication sends `Authorization: Apikey <key>`; HMAC-SHA256 uses `X-SePay-Signature` and `X-SePay-Timestamp` over the timestamp and raw body. The API Key scheme matches Tallylane's per-connection guard. |
| [SePay CLI quick start](https://developer.sepay.vn/vi/agents/cli/bat-dau-nhanh) | Optional local receive path: log in, initialize a sandbox, and forward a Test Mode webhook to localhost without a public tunnel. |
| [Bank Hub overview](https://developer.sepay.vn/vi/bankhub/tong-quan) and [SePay Bank Hub](https://sepay.vn/sepay-bank-hub.html) | Public bank and capability list; some banks are incoming-only via VA and others include outgoing/balance sync. The list changes; partner terms, pricing, and coverage require separate verification [U]. |
| [Pricing](https://sepay.vn/bang-gia.html) and [privacy policy](https://sepay.vn/privacy.html) | Public plan prices and privacy wording. The reviewed privacy page does not state a retention period; contract terms and retention remain [U]. |

Test Mode was exercised in a sandbox only on 2026-12-31 [V]: a sandbox MBBank account and API-key webhook were created, and a simulated incoming transaction was delivered to the local API and appeared in `/v1/me/transactions`. Live SePay, real bank transfers, contract terms, retention, and Bank Hub partner verification remain outside this evidence.
