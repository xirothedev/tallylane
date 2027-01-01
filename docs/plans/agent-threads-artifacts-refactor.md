# Plan: Agent threads, actions, Artifacts, and basic connectors refactor

Status: implemented on `main` through PR #88, PR #89, and PR #95. Decisions taken by the owner on 2026-12-25 after a two-round design interview based on Claude Duet references. All 30 reference screenshots are stored in [`docs/design/claude/duet/`](../design/claude/duet/README.md) with a manifest. This plan is the implementation handoff; read the [pre-research](../research/agent-threads-artifacts-pre-research-2026-12-25.md) and [design spec](../design/agent-threads-and-artifacts.md) first. Remaining verification for a local agent with full resources is in [the remaining-verification handoff](../handoffs/agent-threads-remaining-verification.md). In-app Google OAuth remains [U].

Related decisions: [ADR 0023](../adr/0023-agent-threads-and-conversation-components.md), [ADR 0024](../adr/0024-artifacts-and-basic-connectors.md), updates to [GLOSSARY.md](../../GLOSSARY.md), [PRODUCT.md](../../PRODUCT.md), [design README](../design/README.md), and [Agent threads/Artifacts design](../design/agent-threads-and-artifacts.md).

## Goal

Refactor Tallylane's Agent and Automations experience so that:

1. Multi-step work runs in real child conversations (**Agent threads**) spawned by the main agent, with todo/progress tracking, completion summaries back to the main chat, and full details inside the thread.
2. Agent threads bind to Work/Inbox/Artifact items (up to three items per kind), seed default context, and support bidirectional lookup and deep links from responses.
3. Every Automation run creates one mandatory Agent thread; each Automation keeps one Automation conversation for its draft; Agent actions appear in both Agent and Automation conversations.
4. The composer is a compact pill with a reference-style `+` menu and removable context/mode chips; Ask User Question and Agent actions render as standalone conversation components rather than occupying the composer.
5. Documents become **Artifacts** (Document as one kind beside Sheet, Slide, Chart, image) with the detailed Artifact card/page, tabs, summary, share/export, comments/version-history UI states, and change-request composer.
6. Basic **connectors**, **skills**, and **file** support is added via the Tallylane API server, limited to Google services linking and MCP servers such as Context7.
7. The result is verified with real Apple Foundation Models paths on Simulator where available, existing tests stay green, and every unverified runtime/device claim is reported honestly.

## Scope and non-goals

In scope: iOS app (iPhone + iPad, light/dark, Vietnamese-first + English localization), the Agent/Chat surfaces, Agent threads, Automations, Work/Inbox entry points, Artifact feature (renamed/expanded from Documents), basic connector/skill/file API + iOS client, tests and documentation.

Out of scope / do not copy: Duet Channels, Sessions, "Make", plugin marketplace, voice/waveform product claims, brand assets or service logos, and client-side embedded secrets.

Non-goals for this plan unless separately approved: production multi-user collaboration/sharing backend, production sync, paid cloud provisioning, bank connections, and real financial-data transmission to unapproved external providers. Prototype/sharing UI states must not claim real collaboration or external transmission. Server connector work must pass explicit authorization/scoping and privacy gates before sending real data; use synthetic fixtures and test fakes during verification.

## Ground rules

- Keep Tallylane's semantic color tokens, padding, gaps, typography, icons, and localization; borrow only layout/component/interaction patterns from the references (owner Q6).
- Money/totals/forecasts stay deterministic; models suggest/classify/explain and never gain approval or write authority. Approval/scope rules in PRODUCT.md remain in force.
- Never fake connectors, skills, AI runs, or approvals. Unavailable capabilities show honest states. The existing Chat prototype is fixture-backed; real Agent orchestration must use real Foundation Models where available and fall back honestly.
- Preserve existing safeguards: marked-text/IME composition, unsent draft preservation, context replacement confirmation, 44pt targets, Dynamic Type, VoiceOver, Reduce Motion/Transparency.
- Conserve host resources: use `Tools/ios.sh` with `--jobs 1`, one Xcode build/test at a time, no clean builds unless required. Keep portable logic tests runnable on Linux through `Tools/test-linux.sh` where possible.
- Update `GLOSSARY.md` as terms are refined; keep ADRs and docs/design in sync. Never edit `references/` submodules. Keep `apps/api` secrets in environment only; never commit keys or real personal data.

## Baseline summary

See the [pre-research](../research/agent-threads-artifacts-pre-research-2026-12-25.md) for details. Key starting points:

- Chat UI: `apps/ios/Tallylane/Presentation/Chat/ChatPlaceholderView*.swift`, `AskQuestionCard.swift`, `ChatComposerTextView.swift`, `ChatMentionPicker.swift`; components currently live in composer extensions or message enum cases.
- Store/model: `PrototypeStore` + extensions, `PrototypeModels.swift`, `UnifiedChatSession.swift`, `ConversationSections.swift`, `AskQuestionFlow.swift`, `AutomationRuntime.swift`. Chat/automation state is session-only; personal work uses GRDB (`PersonalWorkStore`, `PersonalWorkDatabase`).
- Automations: `Domain/AutomationIntake.swift` (Foundation Models), `CloudAutomation.swift`, `AutomationCloudIntake.swift`; server precedent `apps/api/src/automation/cloud-automation.controller.ts` and `packages/contracts/src/cloud-automation.ts`.
- Personal Documents: `Presentation/Documents/*`, `Prototype/PersonalWork.swift`, `Prototype/PersonalWorkStore.swift`, `Domain/PersonalWorkDatabase.swift`.
- Shell: `AppShell*.swift`, `Shared/CompactDock*.swift`, `Shared/PrototypeComponents.swift`, `Shared/ComposerChrome.swift`.
- Tests: `apps/ios/TallylaneTests`, `apps/ios/TallylaneUITests`; accessibility identifiers exist for current composer/question/draft flows and must be preserved or migrated deliberately.
- Existing research: `docs/research/on-device-ai-harness-design-20261205.md`, `macos-foundation-model-testing.md`, `foundation-models-app-optimization-20261210.md`, `docs/DEVICE-FINDINGS.md`.

## Target model (to be refined in code/tests)

### Agent thread

- A real child `Chat conversation` with: stable ID, parent conversation ID, title/prompt text, status (for example running/working, waiting for user, ready for review, completed, failed/cancelled), messages, its own draft, context attachment/default context, bound item IDs, todo/plan steps, components, Artifacts, and timestamps.
- Created only by the main agent (or Automation run) when complexity needs multi-step work; starting threshold **≥ 3 steps** (to be measured/calibrated). Main chat shows a compact thread chip plus user message/summary as appropriate; completion sends a concise summary to the parent. Full details only in the thread.
- Thread lifecycle: difficulty assessment → todo creation → per-step tool updates → completion/failure summary. Each step update persists in the thread and updates visible progress real time. Cancellation/failure states must be honest.
- Automation runs: every run creates one Agent thread bound to the Automation Work item (mandatory, including quiet runs stored in run history; quiet-run thread creates no Inbox item/proactive chat message per ADR 0010/0011).

### Bindings, context, deep links

- A thread can bind up to **3 items per kind** (Work items, Inbox items, Artifacts, and future bindable kinds). One item can have many threads.
- Binding gives two-way lookup: Work/Inbox/Artifact detail lists bound threads under "Luồng"; thread header shows tappable bound-item chips opening the item. The bound item supplies the thread's default context attachment; users can remove/replace context (existing confirmation rules) without silently removing the lookup binding.
- Responses can deep-link to any Tallylane component: Artifacts, Inbox items, Work/Tasks, other sources, or external web pages. Define a typed deep-link representation, validation/resolution, rendering, and navigation handling; invalid/deleted targets show an unavailable state rather than a dead link.

### Conversation components

- `Agent action`: standalone assistant-authored component in Agent threads, main chat, and Automation conversations (Automation draft/review field-card, context/connector card, progress/stepper, suggestion card, etc.). Not embedded in a user message or composer.
- `Ask User Question`: user-side tool interaction component with its own answer input/choices; not a user message or Agent action.
- The timeline renderer should support message bubbles and standalone components as separate item types, with accessibility identifiers and actions.

### Composer

- Compact Liquid Glass pill; single row grows on wrap/line break; leading `+` opens glass popup grouped like the reference (media group: `Máy ảnh` if camera implemented, `Ảnh`, `Tệp`; tools: `Ngữ cảnh`, `Trình kết nối`, `Skills`; plus `Tự động hóa`). Active context/Automation mode appear as removable chips inside the field. Keep keyboard Send, keyboard-hide control while focused, marked-text safeguards. No voice/waveform button.
- Placeholder context: main chat, thread reply, automation intake, Ask User Question custom input.

### Artifacts and connectors

- Rename Documents to **Artifacts** across navigation/copy/model/API/UI; Document is one kind alongside Sheet, Slide, Chart, image. Existing local Documents persist/migrate to Artifact records; links/tasks keep working.
- Artifact detail page per [design spec](../design/agent-threads-and-artifacts.md#artifacts): top controls, tabs sheet, title/date/owner chips, collapsible summary, body, floating edit, share/export sheet, overflow (open in browser, comments, version history), bottom change-request composer. Comments/sharing/private links/version history require identity/privacy gates; do not implement real external sharing without approval.
- Basic connectors/skills/file: Tallylane API server routes + shared contracts + iOS client. Scope only Google services linking and MCP servers such as Context7, with explicit user authorization and honest unavailable states. Files attach through a basic picker with existing size/permission rules. Server owns link/authorization/token handling; no client secrets. Follow `COMPLIANCE.md` privacy/security gates and add disclosures/permissions before real external data.

## Staged execution

Each stage must leave the build green, add/update tests, and report verified vs unverified scope. Stages may be parallelized only where they do not touch overlapping files and never run two Xcode builds concurrently.

### Stage 0 — Documentation baseline and research setup (partly done 2026-12-25)

- Done in this session: ADR 0023, ADR 0024, GLOSSARY updates, design spec + README pointer, pre-research note, this plan, PRODUCT edits, temp handoff.
- Next agent: read the handoff and `docs/design/claude/duet/README.md`, verify open ambiguities, and use the reference screenshots stored in `docs/design/claude/duet/`; do not copy Duet brand assets/service logos into product.

### Stage 1 — Thread/action/binding domain model and store (portable first)

Status: implemented in the portable prototype store. Session-only; no UI yet.

Outcomes:
- Add value types for `AgentThread`, `AgentThreadStatus`, thread todo/step, `ConversationComponent`/`AgentAction`, `ThreadBinding`, `DeepLink`, and thread summaries. Keep pure logic Foundation-only/testable on Linux where possible.
- Split `PrototypeMessage` content so standalone components are independent timeline items, not message cases; keep compatibility/adapters while migrating fixtures/tests.
- Give each thread its own session/draft/context (extend/replace `UnifiedChatSession` usage accordingly); main chat and Automation conversations retain their own sessions.
- Add `PrototypeStore` APIs: create/update/list threads, bind/unbind items (max 3/kind), default context seeding, completion summary delivery, thread list queries (`Luồng`), deep-link resolution, and bindings lookup from Work/Inbox/Artifacts.
- Preserve existing store tests and automation behaviors; add unit tests for limits, default context vs binding separation, deletion/unavailable references, and timeline ordering.

Acceptance: portable/unit tests pass; no UI changes required yet; every new state transition deterministic and covered.

### Stage 2 — Agent orchestration, complexity classification, todo progress, and AFM integration

Status: portable classifier, scripted orchestrator, and Automation run threads implemented. On macOS 27.3 (Apple M5), `Tools/TallylaneAFMEvaluation/run.sh` now records real on-device inference with synthetic prompts: provenance `onDeviceSystemLanguageModel`, 21 requested calls, 20 predictions, 1 guardrail (`transfer`), 0 failures, and 0 malformed. On the iOS 27.3 iPhone Simulator, availability reports true for `vi_VN` and `en_US` and the test recorded non-empty intake draft and summary lengths, but its log still emitted `Simulator is not supported`; that Simulator result is not treated as physical-device proof. Live main-chat send calls `AgentFoundationModels.classify` with deterministic fallback, and thread replies try on-device summary then fall back to the scripted summary. The 2026-12-31 physical pass also ran two supplementary model paths outside the iOS app: a host Qwen2.5 1.5B Q4_K_M benchmark on the frozen V2 synthetic manifest (16 predictions, 9/16 exact, 12/16 acceptable, 0 malformed/errors, latency median 7158.1 ms, peak RSS 2159.98 MiB) and the existing cloud adapter through the API harness (80 synthetic cases, 77/80 passed, 0 errors, 0 unsafe claims). Those are host/API harness results, not app-integrated inference. A later 2026-12-31 pass measured Foundation Models `deviceNotEligible` on the iPhone 12 Pro Max, so Apple on-device inference cannot run on that phone. A cloud-model draft was later returned from the iPhone app using the provider-consent build in PR #102. In-app Qwen still has no inference path.

Chosen complexity rule: a step is a numbered item, sequential/comma clause, or distinct operation (gather, compare, calculate, Artifact, confirm, summarize, automate). The deterministic count is the maximum of those signals. Spawn an Agent thread when that count is at least 3. A model proposal may raise the count by at most one, and only when the deterministic count is already at least 2.

Outcomes:
- Define an injectable `AgentOrchestrator`/thread runner boundary with a real `FoundationModels` implementation (guarded by availability/locale and iOS version) plus deterministic/scripted fallback for tests.
- Implement complexity evaluation for incoming main-chat requests: research/define step counting and signals; enforce the ≥3-step threshold for Agent thread creation (model proposes, deterministic validation decides; calibrate with synthetic Vietnamese/English cases and record the chosen rule).
- Main-agent thread creation follows subagent semantics: generate the thread prompt, create thread, assess difficulty, create todo list, run steps with tool calls that update todo/progress in real time, emit an honest completion/failure summary to the parent, and keep full details inside the thread.
- Wire Automation runs so each run creates a mandatory Agent thread bound to the Automation Work item; quiet runs still create a thread in run history without creating chat/Inbox messages unless findings exist.
- Add tool schemas and validation for todo/progress updates, summary delivery, and thread completion; guard against model action authority and unsupported claims.
- Verify real Apple Foundation Models on Simulator for the implemented paths where available; record locale/SDK/availability and fallback evidence honestly in `DEVICE-FINDINGS`/QA notes (do not claim simulator AFM if unavailable).

Acceptance: unit tests for threshold boundary/fallback, thread creation/completion summaries, todo tool updates, automation run threads; a real AFM smoke path with synthetic data and a documented result.

### Stage 3 — Composer, conversation components, welcome, and thread UI

Status: iPhone and iPad 27.2 Simulator UI for welcome, compact composer, question/review cards, and thread chip → reply → summary passed. The iPad thread panel composer is identified as `chat.thread.composer`. Light and dark screenshots of Work, Agent, and Artifacts passed on iPhone and iPad on 2026-12-29. On the fresh iOS 27.3 iPhone Simulator, VoiceOver focus and spoken output were captured: a temporary VoiceOver double-tap UI test passed, filtered audio was transcribed with Vietnamese phrases from Work, Agent, and Artifact controls, and VoiceOver was turned off afterwards. On the physical iPhone `XiroTheDev` (iOS 27.3.1), a temporary VoiceOver sweep passed and screenshots showed the focus ring moving through Work controls and the dock `+` actions menu; a notification banner interrupted some swipes. A later signed UI test read Vietnamese utterance text on that phone. Physical spoken VoiceOver audio remains [U].

Outcomes:
- Rebuild the composer as compact pill + `+` popup matching reference layout with Tallylane tokens; removable context/Automation chips; contextual placeholder; preserve marked-text guards, draft retention, keyboard send, keyboard-hide control. Remove always-visible cloud/cancel clutter; put Cloud AI choice in the Automation chip/menu as appropriate.
- Render `Agent action` components independently in main chat, Agent threads, and Automation conversations; move `AutomationReviewQuestion` to the field-card review layout (Tên / Lịch chạy / Hướng dẫn + Nguồn/Citations + Hành động + scope, `Để sau`, explicit approval confirmation, `Chỉnh các trường`, revision composer); keep session-only approval messaging.
- Render Ask User Question as a user-side component with its own answer controls; move mention/context picker, photo/file previews, and Automation intake question out of occupying the composer.
- Build Main chat thread chips (icon, truncated title, status: working/new replies/ready/done), thread panel on wide iPad/sheet or pushed screen on iPhone, thread header with bound item chips and back/parent navigation, "Luồng" list in Chat header, reply composer, todo/progress display, summary flow, and deletion/unavailable states.
- Build welcome/empty state card ("Công cụ hôm nay" stepper bound to real session state + 3 suggestion cards) with Tallylane tokens; no fake connector rows.
- Update/add UI tests and accessibility identifiers; keep iPhone/iPad, light/dark, long Vietnamese text, Dynamic Type, VoiceOver, Reduce Motion/Transparency behavior.

Acceptance: UI tests cover compact composer, action rendering, Ask User Question flow, automation review card, thread chip → thread detail → reply → summary, binding navigation, welcome card; screenshots on iPhone/iPad light/dark.

### Stage 4 — Work, Inbox, and Automation thread integration

Status: Work, Inbox, and document detail list bound threads; Automation run threads open from Work detail; the thread header opens the bound Work item. The Automation run thread path passed on the iPad 27.2 Simulator on 2026-12-25.

Outcomes:
- Work detail, Inbox detail, and Artifact detail show bound threads; thread header opens bound Work/Inbox/Artifact items; deep links in responses resolve to those destinations.
- Automation conversation shows draft plus run thread chips/actions; run history links to each run's Agent thread; binding max 3 per kind enforced in UI and store; default context preloaded with replacement/removal confirmation.
- Preserve Automation approval/scope and Inbox lifecycle rules (read vs outcome; quiet runs; no duplicate Inbox items).
- Tests for navigation both ways, unavailable/deleted bound item states, and automation run-thread behavior.

### Stage 5 — Artifacts rename, expansion, and detailed page

Status: iPhone and iPad 27.2 Simulator UI renames Documents to Artifacts, keeps legacy Document snapshots readable, and shows the Artifact page with tabs, summary, kind preview, share/export, and honest local comments/history/browser states. A confirmed change request opens a bound Agent thread. Light and dark Artifact screenshots passed on 2026-12-29; the Artifact-page and accessibility UI tests passed on the fresh iOS 27.3 iPhone Simulator on 2026-12-31, and VoiceOver spoke Artifact library controls. On the physical iPhone `XiroTheDev` (iOS 27.3.1), the Artifact-page UI test passed on retry (tabs, local-only share/browser states, confirmed change request opening the bound thread); the first attempt failed to find `artifact.menu.browser` with no code/test change. Sharing, comments, private links, and version history remain gated.

Outcomes:
- Rename Documents → Artifacts across iOS copy/localization/navigation/models; update `PersonalWork`/GRDB schema with a non-destructive migration or compatibility layer; keep Tasks/Projects/links/search working; tests for migration/backup behavior.
- Add Artifact kinds (Document, Sheet, Slide, Chart, image/model) with basic creation/editing/preview appropriate to each kind; Artifact card component in messages/threads (thumbnail, title, updated time, open).
- Build Artifact detail page per design spec: top controls, tab chip + tab bottom sheet, title/date/owner chips, collapsible summary, content, floating edit action, share/export sheet, overflow menu (open in browser, comments, version history), bottom change-request composer routed to Agent with explicit confirmation before edits.
- Sharing/comments/private links/version history: implement only safe local/prototype behavior unless identity/privacy review approves more; do not send data externally or claim collaboration.
- Tests for migration, kinds, tabs, viewer/editor states, cards, deep links, accessibility.

### Stage 6 — Basic connectors/skills/file via Tallylane API server

Status: Shared connector contracts, NestJS list/link/revoke/skills routes, and an iOS settings plus `+` menu path are in place. The default authorizer remains `UnavailableConnectorAuthorizer` when unconfigured. A configured real authorizer now supports Google PKCE browser OAuth (`drive.readonly`, `calendar.readonly`), Context7 validation, encrypted AES-256-GCM token storage, refresh, revoke, and secret-free errors. Real Google Drive OAuth link, token refresh, restart persistence, revoke, Context7 revoke/re-link, and corrupt-store fail-closed behavior were verified against local PostgreSQL and a temporary API using secrets from the approved secret store. `CONNECTOR_LINK_STORE` and the token store stay local files; there is no PostgreSQL connector table. The iOS client browser OAuth start is unit-tested, but end-to-end OAuth from inside the Simulator app remains [U]. The system file picker and seeded local file attach passed on the fresh iOS 27.3 iPhone Simulator on 2026-12-31 and on the physical iPhone `XiroTheDev` on 2026-12-31 using a synthetic `tallylane-attach.txt` selected from the `Tallylane` folder in the Files picker.

Outcomes:
- API/contracts: add a small connector-link domain (Google services, MCP servers such as Context7) with shared schemas in `packages/contracts`, NestJS routes/controllers/services/guards, migrations if persisted, token/link storage boundaries, scope allowlists, revocation, redaction/log limits, and mock/fake-provider tests. No secrets in repo; follow `docs/handoffs/nestjs-api.md` and `COMPLIANCE.md`.
- iOS: settings/connector link UI + link status/unavailable/error states, server authentication/session reuse, connector cards as Agent actions, `+` menu entries (`Tệp`, `Trình kết nối`, `Skills`; camera only if implemented), file picker/attachment path with existing size/protection rules, and honest disclosure/authorization before any data leaves the device.
- Skills: define minimal skill linkage/selection backed by MCP/connector metadata; do not invent a marketplace or fake skills.
- Tests: contract/API tests, iOS client tests with stubbed transport, UI tests for menu/connector cards/errors; privacy/security checklist in QA notes. Do not deploy or use real third-party credentials as part of this plan unless explicitly authorized.

### Stage 7 — Real AFM QA, regression, accessibility, and evidence

Status: The 2026-12-29 Simulator pass covered iPhone and iPad light/dark screenshots, the Artifact page on wide iPad, synthetic manual-entry UI, file attach, accessibility audits, and the wide iPad prototype layout. On 2026-12-30/31 the local macOS 27.3 M5 host passed the real Foundation Models harness with synthetic prompts, and the fresh iOS 27.3 Simulator passed the full unit suite (517 XCTest + 16 Swift Testing = 533 total, 532 passed, 1 skipped), selected current-source UI/accessibility suites (10/10), seeded file attach, and spoken VoiceOver audio capture with Vietnamese transcript. Real connector provider verification and the full API suite passed with local PostgreSQL. On 2026-12-31 the physical iPhone `XiroTheDev` (iOS 27.3.1) passed synthetic document attach, the Artifact-page UI test on retry, and a VoiceOver focus sweep across Work controls and the dock `+` menu (spoken audio not captured). A later 2026-12-31 pass measured Foundation Models `deviceNotEligible` on that iPhone 12 Pro Max, recorded Simulator and physical VoiceOver utterance text, and added a share-sheet wait to `ArtifactPageUITests`. That test then passed on the first physical attempt. A cloud-model draft was returned from the iPhone app using the provider-consent build in PR #102. Supplementary host Qwen and cloud model API harness results were recorded for synthetic model paths. In-app Google OAuth remains [U]; sharing, sync, financial transmission, durable Agent storage, and Vercel remain out of scope. See [DEVICE-FINDINGS](../DEVICE-FINDINGS.md).

Outcomes:
- Run real Apple Foundation Models paths on Simulator for thread orchestration/complexity/todo tool flow and automation draft intake where availability permits; record SDK/simulator/locale, actual outcomes, and any [U] gaps.
- Run unit tests, UI tests, accessibility audits, light/dark screenshots iPhone/iPad, `swift format lint`, `swiftlint`, `actionlint`, `shellcheck` as applicable; no two Xcode builds at once; no clean builds.
- Verify no regressions in existing Work/Inbox/Transactions/Documents→Artifacts flows; update docs/glossary/design/ADR/QA evidence.
- Report honestly: what was built, what was tested on Simulator vs device-only, what remains unverified (sharing backend, persistence/sync, external connectors deployment, device background behavior).

## Dependencies and ordering

1 → 2 → 3 → 4 are the core path; Stage 5 and Stage 6 can proceed in parallel with Stages 2–4 once Stage 1 contracts are stable, but coordinate shared model files and keep one Xcode build at a time. Stage 7 runs alongside/finalizes every stage, not only at the end. Do not claim an external capability works until its API + iOS path is tested with synthetic data.

## Risks and open items to settle

- **Complexity measurement**: define step counting/classification and evaluate the ≥3-step threshold against synthetic prompts; handle model unavailable fallback deterministically.
- **AFM in Simulator**: availability may depend on host/SDK/locale; check before claiming real model testing. Use the approved Mac harness only as supporting evidence.
- **Automation quiet runs**: every run creates a thread (Q12), but ADR 0010/0011 quiet-run/no-Inbox rules must remain; define where quiet run threads appear (run history/bound thread list, not proactive chat).
- **Sharing/comments/private links**: Artifact screenshots show rich collaboration UI; Tallylane's local-first/identity/privacy gates (issue #65, COMPLIANCE.md) are not yet resolved. Implement honest local/prototype states unless reviewed.
- **Persistence/sync**: Agent threads/components/bindings are session-only initially unless storage gates are met; ADR 0005 schema must evolve later; do not claim durability.
- **Connectors/MCP**: Google OAuth/MCP flows, server secret storage, revocation, scopes, disclosures, and API deployment need explicit approval; keep basic and fake-testable.
- **Documents→Artifacts migration**: existing GRDB personal work data and local backup behavior need tests; preserve links and search.
- **Thread lifecycle/deletion**: define what happens when bound Work/Inbox/Artifact items are deleted or unavailable; retain honest tombstones/unavailable references per existing ADR 0002/0005 rules.

## Suggested issues (one outcome each)

1. Add portable Agent thread/component/binding/deep-link models and store APIs with tests.
2. Split standalone conversation components from message content in the timeline model.
3. Build complexity classifier and ≥3-step thread-spawn rule with synthetic evaluation/fallback.
4. Implement Agent thread runner: prompt, difficulty, todo tools, realtime progress, summary delivery.
5. Implement real Foundation Models thread path + availability/fallback diagnostics.
6. Create mandatory Agent thread per Automation run linked to Automation Work item.
7. Rebuild compact composer pill with `+` menu, chips, and safeguarded text input.
8. Move Automation review into field-card Agent action with explicit approval and revision.
9. Render Ask User Question as standalone user-side component.
10. Build Main chat thread chips, thread panel/sheet, header bindings, default context, and Luồng list.
11. Build welcome card (real-state stepper + suggestion cards) using Tallylane tokens.
12. Show bound threads in Work/Inbox/Artifact detail and enable deep-link navigation both ways.
13. Rename Documents→Artifacts with local data migration and navigation/copy updates.
14. Add Artifact kinds, cards, detail page, tabs/summary/share/export/menu/change-request UI.
15. Add Tallylane API connector-link routes/contracts/migrations with fake providers and tests.
16. Add iOS connector/skill/file menu, connector cards, link status/error states, and disclosure/authorization.
17. Add UI/accessibility/light-dark/iPhone-iPad tests and screenshots for all new surfaces.
18. Run real AFM simulator QA, fix regressions, and record evidence/known gaps.