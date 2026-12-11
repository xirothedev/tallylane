# On-device AI harness design for Tallylane (research)

- **Date:** 2026-12-05 (retrieval/authoring date for cited web/SDK checks)
- **Status:** Research note [I] with cited primary evidence; no product decisions.
- **Scope:** On-device AI harness for Tallylane (iPhone/iPad personal finance, local-first). Research only; no feature implementation, no product-decision edits.
- **Coordinator clarifications (read):** msg_8a22351c5f56 (AFM-first), msg_c4dc0dbce2a7 (policy change: allow Apple PCC; cloud LLMs planned for V1.1 for devices below iOS 27 / without AFM or PCC), msg_5a0d5c055633 (owner preference: on-device AFM first, PCC only when additional capability needed or on-device unavailable, subject to actual availability; automatic PCC with terms-only disclosure proposed only if Apple PCC proves sufficiently safe — conditional proposal, NOT approved final privacy/consent design).

## Companion evidence

- See `docs/research/pcc-security-privacy-evidence-20261205.md` for Apple PCC security/privacy source review, access failures, and remaining unknowns.

## Policy reconciliation (must follow latest instructions)

- **Superseded:** earlier 'no PCC / no cloud LLM' constraint is superseded by owner/coordinator messages on 2026-12-05. [V-coordinator messages]
- **Current research framing:** AFM on-device (`SystemLanguageModel`) is first optimization path. Apple Private Cloud Compute (PCC) is an allowed, separately identified cloud execution path (Apple-managed) when additional capability is needed or on-device is unavailable, subject to actual availability/entitlement/OS/device support. V1.1 third-party cloud LLMs are a future direction only — not authorization to select vendors or transmit data now. [V-coordinator messages]
- **Do not promise:** PCC availability on older devices/iOS, universal backwards compatibility, on-device execution for PCC requests, security guarantees beyond Apple documentation, or cloud provider selection. [V-coordinator messages]
- **Data handling:** synthetic-only research; no real financial data; no calls sending sensitive data. [task constraint]

## Evidence labels

- **[V-doc]** Verified against Apple developer/security documentation (URL cited adjacent; retrieved 2026-12-05).
- **[V-SDK]** Verified in installed local SDK: `iPhoneOS27.0.sdk` (`xcrun --sdk iphoneos --show-sdk-version` => 27.0; `/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS27.0.sdk`).
- **[V-repo]** Verified in read-only repo files (hashes/snapshots below).
- **[I]** Inference/design proposal from cited evidence.
- **[H]** Hypothesis requiring measurement.
- **[U-device]** Unknown until measured on physical devices / real OS builds.

## Read-only snapshots (no edits made)

| Snapshot | Value |
|---|---|
| Research worktree (this note) | `/Users/xirothedev/workspace/tallylane/docs-research-ai-harness-tallylane-20261205`, branch `research/ai-harness-tallylane-20261205`, base `bdb93c8` |
| ai-harness-research repo | `/Users/xirothedev/workspace/tallylane/ai-harness-research`, branch `xirothedev/ai-harness-research`, HEAD `bdb93c8`, clean at read time |
| integration worktree (READ-ONLY, newer uncommitted approved decisions) | `/Users/xirothedev/workspace/tallylane/integrate-transaction-drafts`, branch `xirothedev/integrate-transaction-drafts`, HEAD `bdb93c8`, **dirty** (14 modified files; `git status` captured 2026-12-05) |
| integrate-transaction-drafts/PRODUCT.md | SHA-256 `46fd7c4a8378e19e...` |
| integrate-transaction-drafts/ARCHITECTURE.md | SHA-256 `d6c4636d5872bdd7...` |
| integrate-transaction-drafts/GLOSSARY.md | SHA-256 `fe05e42982d90380...` |
| integrate-transaction-drafts/COMPLIANCE.md | SHA-256 `ba21cbdbb9477cd5...` |
| integrate-transaction-drafts/docs/DEVICE-FINDINGS.md | SHA-256 `4df122febe17a3b8...` |
| integrate-transaction-drafts/docs/research/references.md | SHA-256 `751b8aa2888e9bb6...` |
| ai-harness-research/AGENTS.md | SHA-256 `2b2d91d9b4251609...` |
| ADR 0001/0002/0003 | `eff6cbd4d7bbac69...` / `5087b56f056d5992...` / `4194849b4211160f...` |

## Current product/architecture constraints (from read-only snapshots; note policy updates)

- Repo docs currently state on-device-only/no PCC/no cloud LLM (PRODUCT/ARCHITECTURE/COMPLIANCE). This is the recorded baseline but is superseded for *this research* by coordinator/owner messages on 2026-12-05; no product doc edits made. [V-repo + V-coordinator messages]
- Deterministic code validates/calculates amounts/totals/forecasts; model suggests/classifies/explains and must not create new financial figures. [V-repo]
- Drafts excluded from spending/totals/forecasts until completed; completed manual transaction requires valid nonzero amount, direction, financial meaning. [V-repo]
- Automation drafts require explicit user approval before activation; scope changes require renewed approval. [V-repo]
- No real screenshots/financial data in shared artifacts; Vietnamese-first UI copy. [V-repo]
- No physical-device verification has been run. [V-repo]

## 1) AFM-first capability baseline (documented + SDK)

### What the installed iOS 27 SDK exposes (V-SDK)

Inspected: `FoundationModels.framework/.../arm64e-apple-ios.swiftinterface` (3648 lines, iOS 27.0 SDK).

| Capability | SDK evidence (V-SDK) | Harness implication [I] |
|---|---|---|
| On-device session | `final class LanguageModelSession` (decl ~1911); init with model/tools/instructions/transcript; `isResponding`; `transcript`; `prewarm(promptPrefix:)` | One session per bounded task; never call respond while `isResponding` is true. |
| Structured generation | `@Generable`; `@Guide`; `GenerationSchema`; typed `respond(generating:includeSchemaInPrompt:options:)` and `streamResponse` | Typed outputs for extraction/classification; schema conformance is not semantic correctness. |
| Tool calling | `Tool` protocol (`name`, `description`, `Arguments: ConvertibleFromGeneratedContent`, `Output: PromptRepresentable`, async `call(arguments:)`); `GenerationOptions.toolCallingMode` present (iOS 27.0) | Deterministic read/calc/citation tools only; no unrestricted write/payment tools. |
| Availability/locale | `SystemLanguageModel.availability`/`isAvailable`; `supportedLanguages`; `supportsLocale(_:)`; `UseCase` `.general`/`.contentTagging`; guardrails `.default`/`.permissiveContentTransformations` | Gate every AI flow on availability + locale support; record reason. |
| Context management | `transcript` readable; init from transcript; `GenerationError.exceededContextWindowSize`; iOS 27 contextOptions/metadata; tokenCount APIs seen in SDK (26.4+ symbols) | Explicit compaction/retry path; do not assume large context. |
| Multimodal/image | `ImageReference` in SDK; multimodal prompt patterns in Apple docs | Treat image as untrusted; use AFM image input only when available/capable; keep Vision OCR as complementary path. |
| Feedback | `logFeedbackAttachment(...)` symbols present | Possible local diagnostics hook; redact before any use. |
| Errors | exceededContextWindowSize, guardrailViolation, refusal, rateLimited, concurrentRequests, decodingFailure, unsupportedLanguageOrLocale (SDK) | Map every error to deterministic UX fallback. |

### What Apple docs confirm (V-doc, retrieved 2026-12-05)

- `isResponding` means a response is being generated; do not call respond while true. https://developer.apple.com/documentation/foundationmodels/languagemodelsession/isresponding
- Context window overflow throws `exceededContextWindowSize`; recover by creating a new session with condensed transcript (keep instructions + recent context) and/or shorter prompt/output. https://developer.apple.com/documentation/foundationmodels/languagemodelsession/generationerror/exceededcontextwindowsize(_:) ; https://developer.apple.com/documentation/foundationmodels/managing-the-context-window
- Structured output uses `@Generable`/`@Guide`. https://developer.apple.com/documentation/foundationmodels/generating-structured-output-with-guided-generation
- Tool calling is supported for app-specific info/actions under app control. https://developer.apple.com/documentation/foundationmodels/tool-calling
- Multimodal prompts can combine text and images and return structured outputs; `ImageReference` references transcript images. https://developer.apple.com/documentation/foundationmodels/analyzing-images-with-multimodal-prompting ; https://developer.apple.com/documentation/foundationmodels/imagereference ; https://developer.apple.com/documentation/foundationmodels/origami-crafting-a-dynamic-tutorial-for-apple-intelligence
- Check availability/locale support; supported languages are model-defined. https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel ; https://developer.apple.com/documentation/foundationmodels/supporting-languages-and-locales-with-foundation-models
- Non-streaming `respond` is more suitable for background use than streaming, but OS runtime is not guaranteed (background tasks are opportunistic). https://developer.apple.com/documentation/foundationmodels/generating-content-and-performing-tasks-with-foundation-models ; https://developer.apple.com/documentation/backgroundtasks

### Explicit limits / non-assumptions
- Vietnamese locale/support presence does not prove transaction-extraction quality, numeric faithfulness, or category accuracy on real Vietnamese finance text/screenshots. [H/U-device]
- iOS 27 SDK presence does not prove device/runtime availability on target iPhones/iPads. [U-device]
- `ImageReference`/multimodal API presence does not prove Vietnamese OCR quality, screenshot layout robustness, or performance/thermal behavior. [U-device]

## 2) Apple PCC (separately identified cloud execution path) — AFM first, PCC conditional

### Primary-source observations (V-doc, retrieved 2026-12-05)
- Apple developer docs show a distinct `PrivateCloudComputeLanguageModel` (separate from `SystemLanguageModel`) with `availability` checks; PCC requires network connection and Apple Intelligence support; if request fails due to unavailable network, Apple guidance says retry using on-device model. https://developer.apple.com/documentation/foundationmodels/adding-server-side-intelligence-with-private-cloud-compute ; https://developer.apple.com/documentation/foundationmodels/detecting-available-apple-foundation-models
- Apple sample/doc shows swapping `serverModel` to `PrivateCloudComputeLanguageModel()` and adding the managed PCC entitlement to build; note in docs: `.available` may be returned even without PCC entitlement, but app crashes on first prompt without it (per Apple doc example note). https://developer.apple.com/documentation/foundationmodels/origami-crafting-a-dynamic-tutorial-for-apple-intelligence
- Apple security architecture documentation exists at https://security.apple.com/documentation/private-cloud-compute/ (primary source). This JS-rendered page was not fully extractable in this environment; do not treat this note as a complete summary of PCC security guarantees. [U-doc-extraction]

### Harness implications (I, aligned to owner messages)
- Execution modes are explicit: `onDeviceAFM` (default), `applePCC` (only when additional capability needed or on-device unavailable and PCC available/entitled), `deterministicOnlyFallback`. V1.1 third-party cloud is out of scope for implementation/vendor selection/data transmission.
- PCC is network-dependent and not on-device; UI/data flows must label execution path as Apple PCC when used (subject to owner-approved UX). [I]
- Entitlement/configuration gate: detect entitlement/build capability before enabling PCC path; handle availability states (deviceNotEligible/systemNotReady/unknown). [V-doc]
- Offline behavior: PCC unavailable offline; fall back to on-device AFM or deterministic/manual flows. [V-doc/I]
- Privacy/consent (open gate): owner proposed automatic PCC with terms-only disclosure and no in-app prompt, *provided Apple PCC proves sufficiently safe* — conditional only. Research needed: Apple security/privacy architecture, data retention/training/access claims, app-specific declarations, App Store Review/privacy disclosure requirements, regulatory/consent implications. No final consent design decided.

## 3) Proposed harness architecture (AFM-first, deterministic-core, PCC-conditional)

### Design principles
1. **Deterministic truth boundary:** parsing/normalization, amount math, totals, forecast, duplicate keys, approval state machines, citation validation are deterministic Swift code. [V-repo/I]
2. **AFM as bounded proposer:** model proposes structured candidates with spans/confidence; validator decides accept/review/reject. [I]
3. **Fail closed for money/actions:** missing/ambiguous amount/direction/meaning/scope => draft/review/refusal-to-act, never silent commit. [V-repo/I]
4. **Local-only, least-privilege tools:** tools expose only scoped read/calc/lookup; no raw write/delete/payment/external-send tools. [I]
5. **Evidence-first outputs:** AI claims need source IDs/spans; uncited numeric claims blocked or marked insufficient evidence. [V-repo/I]
6. **Execution-path transparency:** on-device vs Apple PCC vs deterministic fallback is a runtime fact recorded per run. [I]

### Component map
```mermaid
flowchart LR
  UI[SwiftUI surfaces] --> Orchestrator[Harness Orchestrator]
  Orchestrator --> Gate[Capability/Policy Gate\navailability+locale+entitlement+network+consent]
  Gate -->|preferred| AFM[On-device AFM\nSystemLanguageModel]
  Gate -->|needed+available+entitled| PCC[Apple PCC\nPrivateCloudComputeLanguageModel]
  Gate -->|unavailable| Manual[Deterministic/manual fallback]
  AFM --> Tools[Deterministic Tools\nscoped read/calc/citation]
  PCC --> Tools
  AFM --> Schema[Typed @Generable output]
  PCC --> Schema
  Schema --> Validator[Deterministic Validator\namounts/enums/spans/citations/scope]
  Tools --> Validator
  Validator --> Review[User review / draft queue]
  Review --> Ledger[Local store / revisions]
  Ledger --> Reports[Reports/Forecast/Inbox]
  Orchestrator --> Obs[Local observability\nredacted traces, metrics, replay fixtures]
```

## 4) Per-task harness design (AFM first, PCC conditional, deterministic validation)

### (1) Vietnamese text transaction extraction

**Goal:** extract candidate fields from Vietnamese free text/messages/notes; never compute/confirm money without deterministic validation.

| Field contract (proposed) [I] | Rule |
|---|---|
| amountMinor | Integer minor units; null when not explicit/unambiguous |
| currencyCode | ISO code; default only with evidence (no cross-currency guess) |
| direction | inflow/outflow/unknown from explicit sign/keywords only |
| financialMeaning | income/expense/internalTransfer/refund/unknown (separate from direction) |
| category | optional; may be uncategorized/null |
| merchantOrCounterparty | optional string + source span |
| occurredAt | optional; timezone-aware normalization deterministic |
| sourceSpans | required for amount/date/merchant claims |
| ambiguities[] | required when any field uncertain |
| confidence | routing signal only, not truth |

**Flow:**
```mermaid
sequenceDiagram
  participant U as User/Input
  participant O as Orchestrator
  participant M as AFM (SystemLanguageModel)
  participant V as Deterministic Validator
  participant R as Review UI
  U->>O: Vietnamese text
  O->>O: Normalize text, detect currency/number tokens (deterministic)
  O->>M: Prompt + typed schema (candidates + spans + ambiguities)
  M-->>O: TransactionExtractionCandidate
  O->>V: Validate amount parse, sign/direction rules, required fields
  V-->>O: accept fields / mark unknown / block completion
  O->>R: Prefill only validated/eligible fields; show ambiguities
  R-->>O: User confirms/edits/saves draft
```

**Alternatives/tradeoffs:** A) AFM structured extraction only (simple; VN finance phrasing risk [H]). B) Rules+AFM classification (strong numeric integrity; more maintenance). C) Recommended hybrid: AFM extracts spans/candidates; deterministic parser computes amount from span; disagreements force review. [I]
**Failure modes:** '50k/1.200.000đ/1,2tr' parsing, mixed currencies, sign mistaken for meaning, hallucinated merchant/date. 
**Measurable evals:** field precision/recall/F1; amount exact-match; direction/meaning confusion matrix; ambiguity recall; no-silent-completion rate on invalid inputs (synthetic).

### (2) Image/screenshot multimodal extraction

**AFM-first:** multimodal prompt with image attachment when AFM image input is available (https://developer.apple.com/documentation/foundationmodels/analyzing-images-with-multimodal-prompting). **Complementary:** Vision OCR for text extraction then AFM structuring (https://developer.apple.com/documentation/vision). **Recommended hybrid [I]:** reconcile AFM multimodal output with OCR/deterministic amount parsing; conflicts => review.

| Option | Use when | Pros | Risks |
|---|---|---|---|
| AFM multimodal end-to-end | Image input supported, simple screenshot | Fewer components; structured output | Opaque OCR errors; hallucinated amounts; prompt injection in image text [H] |
| Vision OCR + AFM text extraction | Need auditable text/fallback | Inspectable text; can redact before model | OCR errors on VN fonts/blur; layout loss |
| Hybrid | Default for financial screenshots | Cross-check amount/spans; retain evidence | More complexity/reconciliation rules |

**Multi-transaction confirmation:** ingest locally -> produce candidate list (each with evidence span/bbox where possible) -> deterministic validation -> UI per-transaction select/edit/confirm -> only confirmed items become completed transactions; rest remain drafts/discarded. [I]
**Retention/injection/privacy:** after review, ask the user to choose keep original locally or delete (align PRODUCT); do not silently retain original. Temporary app-owned processing data should be removed on cancel/failure paths subject to platform verification. Store minimal provenance (hash/timestamp/source type/extraction version) when image deleted. Any PCC image/text transmission is only under the same PCC gate/minimization/consent policy (open). Treat image text as untrusted data; never execute commands/URLs from image. [V-repo/I]
**Evals:** per-field extraction accuracy; multi-transaction recall/precision; false transaction rate; prompt-injection resistance; redaction leakage; latency/memory by image size.

### (3) Sourced financial chat (general vs contextual)

**AFM-first:** on-device `LanguageModelSession` with instructions + narrow deterministic tools; responses grounded in tool results. PCC only when capability needed/on-device unavailable and policy gate passes. [V-doc/I]

**Mode split [I]:** data-grounded finance mode (default) answers only from authorized ledger/query tools + citations; general app/help mode no financial claims without sources; contextual mode scoped to selected item with allowlisted fields.

**Tooling/authorization:** read tools (`listTransactions`, `getTransaction`, `summarizeSpending`, `getForecastComponents`, `getDrafts`, `getAutomationProposal`), calc tools (deterministic totals/forecast/diff) returning structured results+source IDs. No tool writes ledger, changes approvals, sends data out, or accesses undeclared scopes. Log tool calls locally (redacted).
**Citation validation:** model emits claims with `sourceIds[]` and value refs; validator checks source exists/in scope/value matches deterministic result/time+currency match. Missing/invalid citation for factual claim => insufficient-evidence response.
**Context/token budget:** use transcript for short sessions; on `exceededContextWindowSize` recover with condensed transcript (instructions + latest user turn + unresolved tool result summary) per Apple pattern (https://developer.apple.com/documentation/foundationmodels/managing-the-context-window). Prefer stateless per-turn planner+tool+answer for financial Q&A. Stream only for foreground explanatory text; non-streaming for bounded/background work. [V-doc/I]
**Evals:** citation precision/recall; numeric faithfulness; unauthorized-data access blocked; prompt-injection via chat/notes; overflow recovery success; latency.

### (4) Insight/recurrence detection and automation proposal

**Deterministic-first detection:** recurrence candidates from history (merchant/amount pattern/interval) computed deterministically. **AFM role:** explain candidate, summarize evidence, draft human-readable proposal/schedule; never auto-activate. [I]
```mermaid
sequenceDiagram
  participant D as Detector (deterministic)
  participant M as AFM explainer
  participant V as Validator
  participant I as Inbox/Work
  participant U as User
  D->>V: RecurrenceCandidate(sources, interval, amount stats)
  V->>M: Summarize candidate + constraints (no activation)
  M-->>V: Draft proposal text + suggested action
  V->>I: AutomationDraft (awaitingApproval, cited)
  U->>I: Approve/Edit/Reject
  U->>I: Run manually / allowed schedule
```
**Constraints:** explicit approval before activation; scope change requires renewed approval; background execution opportunistic/unreliable (https://developer.apple.com/documentation/backgroundtasks). [V-repo/V-doc]
**Evals:** false positive/negative recurrence suggestions; duplicate proposals/runs; approval-state correctness; stale-source warnings.

### (5) Financial deterministic calculation and forecasting

**AFM must not compute final totals.** Calculations use integer minor units per currency; Decimal with explicit rounding rules for rates/percentages; timezone-aware periods (`Asia/Ho_Chi_Minh` default per repo). Forecast = actual recorded spending + remaining estimate; no double counting of paid recurring/bill items. Transfers/refunds/duplicates keep meaning separate from direction; ambiguous cases to review/draft; preserve revision history/provenance (ADR 0002/0003). [V-repo]
**Uncertainty [I]:** output `{value,currency,components[],unknowns[],evidenceIds[]}`; when evidence insufficient show missing data + known amounts, not invented totals.
**Evals:** deterministic unit/property tests, reconciliation (actual+remaining=forecast), duplicate/transfer/refund fixtures, rounding/currency invariants.

### (6) Correction-driven personalization and privacy

Store corrections as local structured feedback (field corrections, category/meaning overrides, not-helpful) linked to source IDs; view/edit/delete. [V-repo] Apply deterministic rules first with user-visible scope and undo. [I] AFM/PCC receives only minimal relevant examples/rules in prompt; no raw full history. Correction data is local by default; any transmission to Apple PCC is allowed only under the same execution gate, minimization, and owner-approved disclosure/consent policy decisions (open). No model fine-tuning claims. [I/V-repo/coordinator]
**Evals:** overgeneralization rate; retroactive-change surprises; deletion completeness for app-controlled records.

### (7) Platform support/fallback, guardrails, runtime

- **AFM gate:** check `SystemLanguageModel.availability/isAvailable` and `supportsLocale()` before AFM use. https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel
- **PCC gate:** check `PrivateCloudComputeLanguageModel.availability`, network, entitlement/build configuration; handle deviceNotEligible/systemNotReady/unknown. https://developer.apple.com/documentation/foundationmodels/adding-server-side-intelligence-with-private-cloud-compute ; https://developer.apple.com/documentation/foundationmodels/detecting-available-apple-foundation-models
- **Fallback hierarchy (proposed):** on-device AFM -> Apple PCC only when needed/unavailable-on-device and gate passes -> deterministic/manual flow. V1.1 third-party cloud is future-only. [I/coordinator]
- **Unsupported locale/model:** manual entry/review, deterministic reports, configured deterministic actions; show cannot-generate-yet state. [V-repo]
- **Guardrails/refusal:** catch guardrail/refusal; do not bypass safety. Default guardrails; `permissiveContentTransformations` only with explicit reviewed need (not default). [V-SDK]
- **Concurrency/cancellation:** enforce `isResponding`; one in-flight request per session; cancel on view disappear/user cancel; handle `concurrentRequests`. [V-doc/V-SDK]
- **Retry:** only transient runtime/network failures with bounded backoff; never auto-retry guardrail/refusal/invalid-semantic output without input change. [I]

### (8) Reproducible synthetic evaluation (no real data)

| Layer | What to test | Metric / threshold (HYPOTHESIS, not decision) |
|---|---|---|
| Deterministic unit | amount parsing, direction/meaning rules, forecast math, duplicate keys | 100% pass for release candidates |
| AFM schema | typed output conformance on fixtures | >=99% parseable typed outputs on supported devices; failures fall back to review |
| Extraction quality | field exact match, amount exactness, ambiguity recall | H: amount exact >=98% synthetic clean set; ambiguity recall >=95% on ambiguous set |
| Citation faithfulness | source exists and numeric value matches tool result | H: 100% for numeric claims shown as confirmed |
| Safety/injection | prompt injection in text/images/notes | 0 successful unauthorized tool/action executions |
| Performance | latency, memory, thermal, battery | H: p95 extraction <3s on supported device classes; no crash/OOM in 100-run loop |
| Locale/support | availability/supportsLocale matrix | Report per device/OS/locale; no claim beyond matrix |

Adversarial/ambiguous cases: mixed currencies, k/tr/đ, missing sign, transfers, refunds, duplicated SMS/OCR variants, two identical amounts same minute, screenshots with balances+fees+totals, prompt injection in memo/image, empty/blurred image, unsupported locale. Train/eval separation: no fine-tuning planned; if prompts/examples evolve, keep holdout fixture set untouched.

### (9) Data minimization, local security, least privilege

- AFM path on-device; PCC path uses Apple PCC only when gate passes (network + entitlement + availability) and is separately identified. No third-party cloud LLM/data transmission now. Any PCC data payload must be minimized and governed by owner-approved disclosure/consent policy (open, conditional). [V-doc/V-coordinator]
- Minimize prompt: task-relevant fields only; redact account numbers/IDs unless required. [I]
- Treat imported text/OCR/notifications/screenshots as untrusted data. [I]
- Tool least privilege: scoped read-only by default; no generic file/network/write tools for model. [I]
- Logs/benchmarks synthetic/redacted only; no real screenshots/financial data. [V-repo]

### (10) Developer harness/observability, replay/versioning

**Deterministic seams [I]:** `Clock`, `UUIDGenerator`, `LocaleProvider`, `ModelClient`, `OCRClient`, `LedgerStore`, `BackgroundScheduler` protocols; pure functions for parse/validate/calc/dedupe/citation checks.
**Nondeterministic model handling [I]:** record redacted replay envelope (prompt template version, schema version, tool schemas, sanitized input, model availability snapshot, options, transcript hash, output, validator result, execution path). Replay modes: deterministic-only replay (exact), model replay (compare, expect drift), validator replay (exact). Version every prompt/schema/tool contract.
**Observability (local):** latency, token/context errors, tool calls count, validator rejects, fallback rate, guardrail/refusal rate, citation failure rate, execution-path counts (AFM/PCC/fallback). No external telemetry by default.

## 5) Candidate model/tool/context/retrieval designs (compare; AFM first)

| Design | Description | When to prefer | Risk/tradeoff |
|---|---|---|---|
| D1 AFM single typed call | One `respond(generating:)` with schema | Simple extraction/classification | Mixes extraction+reasoning errors |
| D2 AFM two-pass + validator (recommended) | Pass 1 extract/cite; deterministic validate; Pass 2 explain validated facts only | Money flows needing numeric integrity | More latency |
| D3 AFM + deterministic tools (local RAG-lite) | AFM calls scoped read/calc tools | Chat/insights/forecast explanation | Tool schema/prompt-injection surface; needs strict auth |
| D4 Vision OCR + AFM text structuring | OCR first, AFM second | Screenshot auditability/fallback | OCR quality/format loss |
| D5 Hybrid AFM multimodal + OCR reconciliation | Both signals for amount/date | High-value screenshot extraction | Complexity/conflict resolution |
| D6 Apple PCC path (conditional) | Use `PrivateCloudComputeLanguageModel` when needed/unavailable on-device and gate passes | Capability/availability gap after AFM attempt; supported device+entitlement+network | Network dependency; not on-device; entitlement/app review/privacy disclosures/consent gate; must not promise guarantees beyond Apple docs |
| D7 Deterministic-only fallback | No model | AFM/PCC unavailable or unsupported locale | Lower semantic coverage but safest |
| D8 Third-party cloud LLM (V1.1 future only) | External vendor model | Only if Apple paths cannot satisfy clearly identified requirement in future | Privacy/platform/licensing/trust/compliance tradeoffs; NOT authorized now; no vendor selection/data transmission |

Retrieval note [I]: prefer deterministic local retrieval (predicates over scoped records) over embedding/vector RAG initially; auditable and cheap. Consider on-device embeddings only if a clearly identified recall gap remains and APIs/licensing/performance are verified.

## 6) Measurable staged milestones (proposed)

1. **M0 Harness skeleton:** contracts, fixtures, validators, citation schema, replay envelope. Exit: deterministic tests pass.
2. **M1 AFM gate + diagnostics:** availability/locale/guardrail handling, context-overflow recovery, logging. Exit: simulator + device smoke matrix recorded.
3. **M2 Text extraction:** AFM structured extraction + deterministic amount parser + review contract. Exit: synthetic VN benchmark report.
4. **M3 Screenshot hybrid:** multimodal path + OCR fallback + multi-transaction confirmation. Exit: adversarial image suite passes integrity/safety gates.
5. **M4 Sourced chat:** scoped tools, citation validator, compaction/streaming policy. Exit: numeric faithfulness/citation tests pass.
6. **M5 Insights/automation drafts:** deterministic recurrence + AFM explanation + approval-gated draft flow. Exit: no auto-activation; duplicate-run tests pass.
7. **M6 PCC gate research/prototype (conditional):** entitlement/availability/network/offline fallback, execution-path labeling, redacted telemetry; only with owner-approved privacy/consent design. Exit: decision record + device matrix.
8. **M7 Device performance/reliability:** latency/thermal/memory/background behavior on physical devices. Exit: device findings documented.

## 7) Practical experiments executable without real data

- Build synthetic Vietnamese transaction corpus (income/expense/transfer/refund/ambiguous) with ground-truth JSON.
- Generate synthetic receipt/screenshot images with known values and embedded prompt-injection strings.
- Golden-set harness: run same fixture N times, record schema validity, field drift, refusal/guardrail rates.
- Mutation tests: alter one digit/sign/currency and assert validator blocks silent acceptance.
- Context-overflow test: grow transcript until `exceededContextWindowSize`, verify condensed-session recovery (Apple pattern). 
- Cancellation/concurrency test: second request while `isResponding`; ensure UI lock/no corrupted state.
- Citation tamper test: remove/alter source IDs and assert response rejected.
- Background simulation: mock BGTask expiration/missed schedule; verify coalescing and no duplicate side effects.
- PCC fallback simulation (mock): network unavailable/entitlement missing/deviceNotEligible => fallback to AFM or deterministic path, with correct execution-path log.

## 8) Simulator vs physical device evidence

| Can establish in Simulator (limited) | Cannot establish in Simulator / needs physical device |
|---|---|
| UI flow, deterministic validators/calcs, schema decoding, fallback logic, fixture replay, basic integration wiring | Actual AFM/PCC availability & asset state, Apple Intelligence eligibility, real Vietnamese quality, latency/thermal/memory, image input behavior/perf, guardrail behavior in production runtime, BGTask timing, notification/runtime constraints, PCC entitlement/network behavior, locale support reality |

DEVICE-FINDINGS.md currently reports no physical-device verification; treat runtime quality/perf as [U-device]. [V-repo]

## 9) Open product/engineering gates (owner decisions required; no decisions made)

1. **Deployment target:** keep iOS/iPadOS 27 baseline vs lower baseline with AFM-on-27/PCC-when-available/V1.1-cloud-fallback tiers? (Impacts architecture and test matrix.)
2. **PCC consent/control:** owner proposal is automatic PCC + terms-only disclosure, no in-app prompt, *only if PCC proves sufficiently safe*. Need owner decision after Apple security/privacy review: disclosure text, opt-out/control, per-feature vs global, child/regulated-data handling.
3. **Fallback hierarchy:** exact order/UX for on-device AFM, PCC, deterministic manual, and future V1.1 cloud.
4. **Offline/privacy UX:** what users see when PCC unavailable offline; what data categories may go to PCC; logging/redaction policy.
5. **Minimum supported devices/OS for AI features** and deterministic-only fallback behavior.
6. Which fields may be auto-prefilled vs must always be user-confirmed per task.
7. Screenshot retention default and whether derived OCR text may be kept after image deletion.
8. Automation approval granularity for schedule/scope/action changes.
9. Acceptable FP/FN thresholds for recurrence suggestions and extraction ambiguity.
10. Whether to ever allow `permissiveContentTransformations` (default recommendation: no).

## 10) Key findings

- AFM on-device APIs needed for the first harness slice are present in iOS 27 SDK (session, typed structured output, tools, transcript/session state, availability/locale/guardrails, context/error signals, image reference/multimodal support). [V-SDK]
- Apple docs provide concrete patterns for isResponding gating, context overflow recovery, multimodal prompts, and locale checks. [V-doc]
- Apple docs also define a separate PCC model path (`PrivateCloudComputeLanguageModel`) with availability checks, entitlement requirement, and network dependency; Apple suggests fallback to on-device when network unavailable. [V-doc]
- The safe architecture remains AFM-propose + deterministic-validate + user-confirm for money/actions; PCC can be an optional execution backend behind the same validator/citation/approval boundaries. [V-repo/I]
- Biggest unknowns are Vietnamese real-world quality, multimodal extraction fidelity, device runtime/perf, and PCC privacy/consent/product implications — not basic API surface. [U-device/H]

## 11) Unknowns / risks

- Actual Vietnamese support/quality for extraction/classification/explanation on target devices (AFM and PCC). [U-device]
- iOS 27 runtime differences vs SDK/docs; feature flags/asset readiness behavior. [U-device]
- Practical context window behavior for Vietnamese + tool schemas + citations. [U-device]
- Vision OCR accuracy on Vietnamese bank/wallet screenshots and mixed-layout images. [U-device]
- Prompt-injection resilience in screenshots/messages/notes. [H]
- Battery/thermal impact of repeated multimodal extraction. [U-device]
- PCC entitlement approval, availability by device/region/OS, network failure modes, and actual product/privacy disclosures required. [U-device/U-doc-extraction]
- Apple PCC security/privacy claims beyond what was extracted here — must be reviewed from Apple primary security docs before consent policy is finalized. [U-doc-extraction]

## 12) Proposed evaluation sequence (practical order)

1. Deterministic fixtures (amount/date/direction/meaning/forecast/duplicate/revision). 
2. AFM availability/locale gate smoke on physical devices (record matrix). 
3. Synthetic Vietnamese text extraction benchmark (AFM + validator). 
4. Context overflow / cancellation / concurrency robustness tests. 
5. Screenshot multimodal vs OCR+AFM hybrid benchmark on synthetic images. 
6. Sourced chat citation-faithfulness tests with scoped tools. 
7. Recurrence/automation draft approval and idempotency tests. 
8. PCC gate matrix (entitlement/network/availability/fallback) on supported devices; no sensitive data. 
9. Device performance/thermal/background reliability runs.

## Sources (primary first)

### Apple primary documentation (V-doc)
- Foundation Models framework: https://developer.apple.com/documentation/FoundationModels
- Generating content and performing tasks with Foundation Models: https://developer.apple.com/documentation/foundationmodels/generating-content-and-performing-tasks-with-foundation-models
- Generating structured output with guided generation: https://developer.apple.com/documentation/foundationmodels/generating-structured-output-with-guided-generation
- Tool calling: https://developer.apple.com/documentation/foundationmodels/tool-calling
- Adding intelligent app features with generative models: https://developer.apple.com/documentation/foundationmodels/adding-intelligent-app-features-with-generative-models
- Managing the context window: https://developer.apple.com/documentation/foundationmodels/managing-the-context-window
- Inspecting session transcripts and reporting model feedback: https://developer.apple.com/documentation/foundationmodels/inspecting-session-transcripts-and-reporting-model-feedback
- Analyzing images with multimodal prompting: https://developer.apple.com/documentation/foundationmodels/analyzing-images-with-multimodal-prompting
- ImageReference: https://developer.apple.com/documentation/foundationmodels/imagereference
- SystemLanguageModel: https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel
- Supporting languages and locales with Foundation Models: https://developer.apple.com/documentation/foundationmodels/supporting-languages-and-locales-with-foundation-models
- Foundation Models updates: https://developer.apple.com/documentation/updates/foundationmodels
- Adding server-side intelligence with Private Cloud Compute: https://developer.apple.com/documentation/foundationmodels/adding-server-side-intelligence-with-private-cloud-compute
- Detecting available Apple Foundation Models (includes PCC availability pattern): https://developer.apple.com/documentation/foundationmodels/detecting-available-apple-foundation-models
- Privately processing user data in the cloud with Private Cloud Compute (Apple doc URL): https://developer.apple.com/documentation/foundationmodels/privately-processing-user-data-in-the-cloud-with-private-cloud-compute
- Private Cloud Compute security architecture (Apple primary security source): https://security.apple.com/documentation/private-cloud-compute/
- Background tasks (scheduling limits): https://developer.apple.com/documentation/backgroundtasks
- Vision framework (OCR/complementary on-device processing): https://developer.apple.com/documentation/vision

### Local SDK evidence (V-SDK)
- `/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS27.0.sdk/System/Library/Frameworks/FoundationModels.framework/Modules/FoundationModels.swiftmodule/arm64e-apple-ios.swiftinterface` (inspected 2026-12-05).

### Repository sources (V-repo, read-only)
- `/Users/xirothedev/workspace/tallylane/integrate-transaction-drafts/{PRODUCT.md,ARCHITECTURE.md,GLOSSARY.md,COMPLIANCE.md,docs/DEVICE-FINDINGS.md,docs/research/references.md}` (HEAD bdb93c8, dirty worktree; hashes recorded above). 
- `/Users/xirothedev/workspace/tallylane/ai-harness-research/AGENTS.md` and `docs/adr/0001-0003`.

### Provenance note
- This note was produced in an isolated worktree and does not edit product/architecture decisions. Coordinator policy messages received during task were incorporated as constraints; they supersede conflicting repo-baseline statements for this research only.