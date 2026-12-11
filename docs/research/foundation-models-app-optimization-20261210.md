# Apple Foundation Models: optimizing usage in an iOS app

**Date:** 2026-12-10
**Scope:** Apple's primary documentation and WWDC guidance on optimizing Foundation Models usage in an iOS app: model selection and specialization, availability and language checks, prewarming and streaming, token and context budgeting, prompt and guided-generation quality, tool calling, transcript and history handling, dynamic instructions/profiles, evaluation and measurement, and when to use the on-device model versus Private Cloud Compute.
**Method:** Apple's documentation was fetched directly from developer.apple.com as DocC JSON and read. WWDC25 sessions 286 and 301 and WWDC26 sessions 241, 242 and 319 were read from their transcripts on Apple's video pages. The local iOS 27.2 SDK `FoundationModels.swiftinterface` (Xcode iPhoneOS27.2 SDK) was inspected for API availability. No app was built and no model was run.
**Constraints observed:** documentation and SDK review only; no device test, no model inference, no network transmission of personal data. The only file written is this note.

## Evidence and classification labels

The project's evidence tags are preserved and scoped as in [docs/research/references.md](references.md):

| Tag | Meaning in this note |
| --- | --- |
| `[V-doc]` | Claim read in an Apple DocC page (developer.apple.com) fetched for this note. Documentation evidence, not runtime evidence. |
| `[V-wwdc]` | Claim stated by Apple engineers in a WWDC session transcript. |
| `[V-sdk]` | Claim read in the local iOS 27.2 SDK interface (`FoundationModels.swiftinterface`, Xcode iPhoneOS27.2 SDK). |
| `[S]` | Secondary source (not used as fact here). |
| `[I]` | Inference drawn from the cited facts; not directly stated by Apple. |
| `[H]` | Hypothesis or starting-point design idea, to be tested. |
| `[U]` | Unverified, unknown, or not established by the available evidence. |

Where a tag is scoped (`[V-doc]`, `[V-wwdc]`, `[V-sdk]`), the scope covers only that kind of evidence. Device behavior remains `[U-device]` throughout.

## Summary

- **There is one on-device AFM per device, and your app cannot choose its variant.** `SystemLanguageModel.default` is the base model; `SystemLanguageModel(useCase:)` specializes it (currently `.general` and `.contentTagging`), and `variant` reports AFM 3 Core or AFM 3 Core Advanced at runtime. The PCC model (`PrivateCloudComputeLanguageModel`) is a separate, larger model with a 32K context window. `[V-doc]` [2] [3] [4] [5] [36]
- **Check availability first, and treat on-device and PCC checks separately.** On-device reasons are `deviceNotEligible`, `appleIntelligenceNotEnabled` and `modelNotReady`; PCC adds `systemNotReady`, an entitlement requirement, and a per-user daily quota that is orthogonal to availability. `[V-doc]` [2] [37]
- **Size the context at runtime.** Apple currently documents 4-8K tokens for the on-device models and 32K for PCC; `contextSize` and `tokenCount(for:)` are the runtime APIs to use instead of hard-coded numbers. `[V-doc]` [2] [6] [7] [16]
- **Prewarm only when a request is at least one to two seconds away, and keep the session prefix stable.** Instructions and tool definitions are the cacheable prefix; appending is cache-friendly, while editing instructions, tools or earlier history invalidates cached values. `[V-doc]` [12] [27]
- **Use non-streaming `respond` in the background.** Apple explicitly recommends the non-streaming method in the background to reduce the likelihood of errors. `[V-doc]` [28]
- **Spend effort on prompt and schema economy.** Apple's guidance is short instructions (1-3 paragraphs), only the needed context, simple generable types, short tool descriptions, and at most 3-5 tools per request. `[V-doc]` [16] [17] [18] [32]
- **Use Apple's evaluation loop before choosing a model or tuning a prompt.** The Evaluations framework supports datasets, code-based evaluators, model judges, tool-trajectory checks and metric aggregation; the Instruments template measures runtime token and latency behavior. `[V-doc]` [13] [14] [15]
- **Start on-device and move to PCC only when evaluation shows a capability gap.** Apple's own guidance is to evaluate the feature on the on-device model first, then use PCC if it needs more reasoning or context. `[V-doc]` [35] [45]

## 1. Model selection and specialization

### 1.1 The AFM family

Apple groups the models under "Apple Foundation Models" (AFM) and distinguishes three current entries: AFM Core Advanced (20 billion parameters, 8K context, on-device), AFM Core (3 billion parameters, 4-8K context, on-device) and AFM Cloud (32K context, server). All three are documented as capable of text and image understanding. `[V-doc]` [2]

- `SystemLanguageModel` is the on-device model type; `PrivateCloudComputeLanguageModel` is the PCC model type. Both conform to `LanguageModel`, so the same session, prompt, guided-generation and tool APIs apply. `[V-doc]` [2] [35] [36]
- Each device has exactly one on-device AFM. Apple explains that an on-device model is a large asset in storage and memory, so the OS ensures only one variant and one version is present; the app cannot select it. `[V-doc]` [2]
- PCC requires a network connection, has a per-user daily request limit, and is available only on Apple Intelligence devices. It is available on iOS, iPadOS, macOS, visionOS and watchOS 27; the on-device `SystemLanguageModel` is unavailable on watchOS. `[V-doc]` [2] [35] [36] [46]

### 1.2 Default versus specialized on-device models

- `SystemLanguageModel.default` is documented as "the base version of the model", a generic model that is "not specialized to any particular use case". `[V-doc]` [3]
- The specialization API is `SystemLanguageModel.UseCase`: `.general` ("a use case for general prompting") and `.contentTagging` ("a use case for content tagging"). `init(useCase:guardrails:)` defaults to `.general`. `[V-doc]` [4] [46]
- `SystemLanguageModel.UseCase` is a struct with static values, not a Swift enum; the same applies to `Variant`. `[V-sdk]` [46]
- The `.contentTagging` model is an "adapted" on-device model that produces short lowercase topic, action, object and emotion tags. It supports guided generation, so a `@Generable` result type with `@Guide` descriptions and maximum counts can shape its output. `[V-doc]` [11]
- Apple's content-tagging article recommends matching the maximum counts in the instructions and in the guides, putting the larger maximum in the instructions if they differ, and limiting counts to improve focus and decoding time. `[V-doc]` [11]
- The custom-adapter path from iOS 26 is not a foundation for new work: `SystemLanguageModel.Adapter` and `init(adapter:guardrails:)` are marked obsoleted in iOS 27.0 in the local SDK. `[V-sdk]` [46]
- The task brief mentions a "Role" concept. No `Role` symbol exists in the iOS 27.2 FoundationModels interface; the documented specialization concepts are `UseCase` and `Variant`, plus session instructions. `[V-sdk]` [46] `[I]`

### 1.3 Availability checks

Apple documents the same two-property shape for both models: `isAvailable` for a Boolean check and `availability` for the reason. `[V-doc]` [2]

| Model | Unavailable reasons documented |
| --- | --- |
| `SystemLanguageModel` | `deviceNotEligible`, `appleIntelligenceNotEnabled`, `modelNotReady` |
| `PrivateCloudComputeLanguageModel` | `deviceNotEligible`, `systemNotReady` |

The on-device reasons and the recommendation to handle `@unknown default` are in [2]; the PCC reasons are in [2] and [35]. `[V-doc]`

Additional documented points:

- Check `.default` before a specialized use case: specialized use cases "aren't available unless the default use case is available". `[V-doc]` [2]
- For PCC, creating `PrivateCloudComputeLanguageModel()` performs an authentication and readiness check. Without the PCC entitlement, the app crashes with a fatal error on the first prompt, even though `availability` may report available, because the OS-level check assumes authentication succeeded. `[V-doc]` [2]
- PCC quota is separate from availability: a model can be available after its usage limit is reached. `[V-doc]` [37]
- In iOS 27, iPadOS 27, macOS 27 and visionOS 27 or later, Apple Intelligence is on by default and can no longer be turned off. `[V-doc]` [2]

### 1.4 Variant, model version and prompt maintenance

- `SystemLanguageModel.variant` (iOS 27) returns `SystemLanguageModel.Variant`, with `.core3` ("AFM 3 Core"), `.coreAdvanced3` ("AFM 3 Core Advanced") and `displayName`. `[V-doc]` [5] `[V-sdk]` [46]
- Apple maps OS generations to model versions: AFM 2 Core on iOS 26.0-26.3, AFM 2.1 Core on iOS 26.4, and AFM 3 Core/Core Advanced on iOS 27. The app must treat the model as a moving target. `[V-doc]` [2]
- PCC is documented as a single model across devices, but AFM Cloud "occasionally updates ... at any time", so prompts may need occasional updates. On-device variants differ by device, so Apple recommends customizing to the model present. `[V-doc]` [2]
- Apple's prompt-versioning guidance: record the old model's output, compare against the new model, version prompts when needed, and load the right version with `#available` checks ordered newest to oldest. Server-managed prompts allow faster updates and rollback. `[V-doc]` [34]
- For the deeper API-level treatment of variants, use cases and profiles, see [apple-foundation-models-dynamic-instructions-and-profile-20261210.md](apple-foundation-models-dynamic-instructions-and-profile-20261210.md).

### 1.5 Language and locale support

- The on-device model is multilingual: one model understands and generates in any language Apple Intelligence supports, and prompt, instructions and output may use different languages. `[V-doc]` [10]
- `supportsLocale(_:)` defaults to `Locale.current`, accounts for app-specific language settings, and returns true when a locale is supported or "considered similar enough" to a supported locale (Apple's example is en-US and en-GB). `supportedLanguages` returns the full set. `[V-doc]` [8] [9] [10]
- Unsupported input language causes the session to throw an unsupported-language error at generation time. Apple recommends explaining the limitation, disabling the feature, or offering an alternative experience. `[V-doc]` [10]
- Apple recommends writing prompts in a supported language, and for non-US-English locales adding the exact instruction phrase "The person's locale is <locale identifier>." It says this phrase comes from training and reduces multilingual hallucination. It also recommends explicitly instructing the output language (for example "You MUST respond in Italian") when input and prompt languages may differ. `[V-doc]` [10]
- Guardrails only operate for supported languages and locales; short unsupported-language fragments mixed into supported text may evade both language detection and guardrails. `[V-doc]` [10]

## 2. Performance

### 2.1 Prewarming

- `LanguageModelSession.prewarm(promptPrefix:)` loads the session's resources into memory before a request. Apple recommends it when the user is likely to interact within a few seconds, for example when they start typing. `[V-doc]` [27]
- Pass a known prompt prefix to have it processed eagerly and reduce the first request's latency. `[V-doc]` [27]
- Apple's window guidance: use prewarm only when at least one second remains before a `respond` call [27], and the KV-cache article says prewarm "when you know usage is at least one or two seconds in the future" [12].
- Prewarming does not guarantee immediate asset loading, "particularly if your app is running in the background or the system is under load". `[V-doc]` [27]

### 2.2 Streaming versus non-streaming

- `streamResponse` returns a `ResponseStream` of snapshots. With `@Generable` types, the stream yields `PartiallyGenerated` values whose properties are optional and fill in as generation proceeds. `[V-doc]` [26] [41] [42]
- Apple's streaming guidance for the background is explicit: "If running in the background, use the non-streaming method to reduce the likelihood of encountering errors." `[V-doc]` [28]
- Streaming changes delivery and perceived latency, not the total computation [I]: tokens still have to be generated, and input tokens must be processed before output begins [42]. WWDC25 frames streaming as turning latency into a better experience through SwiftUI updates [41].
- A session handles one request at a time. `isResponding` is true while generating, and Apple says not to call any `respond` method while it is true; disable UI that could submit a second prompt. `[V-doc]` [29] [40]

### 2.3 Token limits and context size

- `contextSize` returns the maximum tokens for one session, including input prompts and generated responses [6]. `tokenCount(for:)` has overloads for prompts, instructions, tools, schemas and transcript entries [7] [46].
- Current Apple figures: on-device AFM Core 4-8K, AFM Core Advanced 8K, PCC 32K [2]. TN3193 (revised 2026-03-31) still states 4,096 tokens per session for the on-device model [17]. The local SDK returns a back-deployed 4,096 before iOS 26.4 and the real value at iOS 27 [46]. These are different snapshots in time [I]; the runtime property is authoritative for the device.
- `maximumResponseTokens` protects against runaway generation. If hit, the framework ends the response early without throwing; if unset, the model may use the longest answer the context supports, and a response that exceeds the context without terminating throws. Apple warns that strict limits can produce malformed or grammatically incomplete output. `[V-doc]` [22]
- `GenerationOptions` and `ContextOptions` properties are optional; `nil` means the framework defers to the model, and defaults can differ by model and version and are not guaranteed stable. `[V-doc]` [19] [24]

### 2.4 Latency and token accounting

- Tokens are not free: each token in instructions and prompt adds latency, and longer outputs take longer to generate because the input must be processed before the first output token [42].
- The KV cache lets the provider skip reprocessing unchanged prefixes; a changed token forces recomputation from that point forward, which the user experiences as latency [12].
- `LanguageModelSession.usage` accumulates input, output, metadata and total token counts across a session's responses; the WWDC26 overview adds that cached input tokens and reasoning tokens are reported [30] [43] [47].
- The Foundation Models instrument in Xcode shows per-request instructions, prompts, responses, tool calls, durations and token metrics, including cache hit rate (cached input tokens divided by total input tokens). Apple recommends it to decide whether cache invalidation is causing reprocessing [12] [13].

### 2.5 Background use

- The documented background-specific guidance found in this review is to prefer non-streaming `respond` [28] and the warning that prewarm may not load assets in the background [27].
- Actual background runtime is governed by the OS's background-execution machinery, not by the model. The project's earlier background research is summarized in [references.md](references.md); actual inference time in the background remains `[U-device]`.

## 3. Quality and context

### 3.1 Instructions and prompt design

Apple's on-device prompting guidance, from [18] unless noted:

- Keep prompts simple, specific and short; an on-device model is much smaller than a server model and does not have the resources for long or confusing prompts.
- Focus each prompt on a single well-defined goal, use imperative verbs, name a role or persona, and avoid hedging, passive voice and jargon.
- Limit prompts to one to three paragraphs.
- Reduce the model's reasoning burden: provide a step-by-step plan, or split a complex task into simpler requests with fresh context.
- Replace conditional instructions ("IF the guest is a bard...") with programmatic branching that builds only the applicable instruction text.
- Few-shot examples help, but on-device examples should be simple: roughly 2-15 examples; long examples can be repeated or hallucinated.
- When asking for reasoning, give the model a dedicated reasoning property placed first in the `@Generable` type, so reasoning text does not leak into structured fields.

Instruction hierarchy and safety:

- The model obeys instructions at a higher priority than prompts [33] [40] [41]. Instructions are therefore the right place for trusted policy, and the wrong place for user or external input: Apple warns that unverified input in instructions enables prompt injection [33].
- Wrap untrusted input in the prompt with your own framing text, and give the model a clear role and domain in the instructions to reduce over-blocking [33].
- The on-device model is documented as suitable for summarization, extraction, classification, editing, tagging and similar tasks, but not basic math, code creation or logical reasoning [40]. Apple's own examples put arithmetic in that "avoid" list, which is consistent with keeping deterministic calculations in code [I].

### 3.2 Guided generation

- `@Generable` types are converted to a schema and generated with constrained decoding, which masks invalid tokens and guarantees structural correctness. Apple says this also tends to improve accuracy and enables inference optimizations. `[V-doc]` [31] [41]
- `@Guide` adds descriptions and constraints (range, count, anyOf, regex, and others). Properties are generated in declaration order. `[V-doc]` [31] [42]
- The guarantee is structural, not semantic: a valid `Int` can still be the wrong number, and a well-formed enum can still be the wrong category. Semantic validation and source checks remain the app's responsibility. `[I]` from [31] [14]
- Keep types small and property names descriptive; add `@Guide` only where needed. Long descriptions consume context and can add latency. `[V-doc]` [16] [17] [31] [32]
- `includeSchemaInPrompt: false` (or `ContextOptions.includeSchemaInPrompt`) avoids resending schema text when the model already knows the type, which Apple says can save hundreds of tokens per request. `[V-doc]` [13] [24]

### 3.3 GenerationOptions

- `temperature`: 0 through 1 inclusive; 1 makes no adjustment, values below 1 sharpen the distribution. `nil` lets the system choose a default. `[V-doc]` [21]
- `SamplingMode`: `.greedy`, `.random(top:seed:)` (fixed number of high-probability tokens) and `.random(probabilityThreshold:seed:)` (variable number above a threshold). Apple's WWDC25 deep dive describes random sampling as the default, greedy as deterministic for a given model version and session state, and notes that a model update can change output even under greedy sampling. `[V-doc]` [20] [42]
- `maximumResponseTokens`: see section 2.3. `[V-doc]` [22]
- `toolCallingMode`: `.allowed` (default), `.disallowed`, `.required`. Required mode loops on tool calls, so the app must supply an exit condition (throw from a tool or change the mode dynamically). `[V-doc]` [23] [32] [44]

### 3.4 Tool calling

- The model decides whether a tool helps, generates arguments through guided generation, the framework runs the tool, and the output is inserted into the transcript before the final response. The session waits for the tool to return. `[V-doc]` [32] [42]
- Tool calls can run concurrently, including multiple calls of the same tool, so tool implementations must be safe for parallel invocation. `[V-doc]` [32] [42]
- Tool names and descriptions are prompt text. Keep descriptions to a short phrase, avoid implementation detail, and give the model no more than three to five tools per request. `[V-doc]` [16] [17] [32]
- If the model always needs specific information, fetch it directly and put it in the prompt instead of relying on tool calling. For complex workflows, split argument generation, tool execution and output processing across sessions. `[V-doc]` [16] [17]
- Tool errors surface as `LanguageModelSession.ToolCallError` with the tool and underlying error. By default the transcript rolls back to a known valid state; `transcriptErrorHandlingPolicy` can preserve it instead, at the cost of the app having to repair the transcript. `[V-doc]` [32] [44]

### 3.5 Context-window management

Apple's managing-the-context article and TN3193 describe these techniques [16] [17]:

1. **Measure first.** Use the Foundation Models instrument and `tokenCount(for:)`.
2. **Write concise prompts and instructions.** Only the information needed for the task; one to three paragraphs.
3. **Ask for less output.** Specify length in the prompt and use `.maximumCount` guides for arrays. Do not use `maximumResponseTokens` as a general length control.
4. **Simplify generable types.** Fewer and flatter types, short names, guides only where needed.
5. **Use tools efficiently.** Short descriptions, few tools, and skip tool calling when the data is always required.
6. **Split large tasks across sessions.** Example: summarize article chunks in separate sessions, carry the previous summary into the next prompt, then combine.
7. **Use retrieval (RAG).** Retrieve only relevant snippets instead of placing a whole corpus in context; Apple describes chunking, embedding, storage, query retrieval and feeding the top chunks to the model.
8. **Recover deliberately.** Catch the context-size error, create a new session, and seed it with a summary or selected entries.

Token heuristics from [16] [17]:

- English and other Latin-alphabet languages: roughly 3-4 characters per token.
- Chinese, Japanese, Korean and Vietnamese: roughly one character per token. Vietnamese is explicitly named in [16].

Apple's own first-and-last-entry recovery example is a minimal illustration. It is not a safe policy for financial history or tool-call sequences, because removing middle entries can orphan tool outputs and remove constraints [I]. The KV article separately warns that transcript modification can confuse the model [12].

### 3.6 History, transcript and KV cache

- The session transcript records instructions, prompts, responses, tool calls, tool output, reasoning and other entries. It is inspectable, `Codable`, and (in iOS 27) mutable [38] [46].
- A restored session starts without a KV cache: the first response or prewarm reprocesses the restored transcript, with latency proportional to its size. Apple recommends trimming a large saved transcript before rehydration and prewarming after restore. `[V-doc]` [12]
- Cache-friendly structure: stable instructions and tools first; append new turns at the end; avoid changing the prefix; batch trims into one consolidation instead of trimming every turn; prefer stateless `historyTransform` over stateful mutation. `[V-doc]` [12]
- Accuracy cost of rewriting history: the model cannot distinguish information that never existed from information that was removed, and it reasons confidently from incomplete evidence. Removing a tool while its outputs remain in the transcript can produce unexpected results. `[V-doc]` [12]
- Transcript privacy: transcripts contain prompts, responses and tool data. Apple says to review them before storing or submitting, avoid sensitive personal information, and capture/submit feedback only with the person's knowledge and consent. `[V-doc]` [38]
- `logFeedbackAttachment(sentiment:issues:...)` serializes the transcript plus an assessment for a Feedback Assistant report; app context can be embedded in the issue explanation. `[V-doc]` [38]

### 3.7 DynamicInstructions and DynamicProfile

These APIs are documented in depth in [apple-foundation-models-dynamic-instructions-and-profile-20261210.md](apple-foundation-models-dynamic-instructions-and-profile-20261210.md); the optimization-relevant points are:

- `DynamicInstructions` re-evaluates before every request, so placing constant instructions and tools first and conditional content last preserves more of the cache. `[V-doc]` [12] [39]
- Switching profiles typically changes the entire prefix and invalidates the full transcript cache; design transitions at natural conversation boundaries rather than every turn. `[V-doc]` [12] [44]
- A `Profile` can bind a model, temperature, reasoning level, token limit and tool-calling mode to one active configuration; a `DynamicProfile` resolves to exactly one active profile at a time. `[V-doc]` [39] [44]
- Apple's two orchestration patterns in WWDC26 242: **baton-pass** (profiles share the transcript; a tool toggles the active profile) and **phone-a-friend** (a tool spawns a short-lived child session with an isolated transcript and returns its answer as tool output). `[V-wwdc]` [44]

## 4. Evaluating and measuring model output

Apple documents evaluation as a continuous cycle that drives quality improvement [14], ships an Evaluations framework for it [15], and recommends deciding between models and reasoning levels based on measured results [43] [45].

**Design the evaluation** [14]:

- Turn vague goals into measurable criteria (for example "beginner recipe" means 3-6 ingredients and under 20 minutes).
- Build test inputs from key success scenarios, challenge/edge cases, adversarial inputs and known failure modes, with examples from every region, experience level and use case the app serves.
- For each criterion choose a measurement method: rule-based checks, comparison to ground truth, or model-based judgment. Apple recommends combining approaches.
- Run the five-step loop: define success scenarios, develop with testability in mind, run evaluations, analyze failure patterns, make targeted improvements ("hill climbing"), then re-run to catch regressions.
- Synthetic data generation can expand the dataset, for example "Generate 50 different ways a person might ask for a low-carb recipe".

**Run it with the Evaluations framework** [15]:

- An `Evaluation` supplies a dataset (`ModelSample(prompt:expected:)`), a `subject` that calls the feature, `evaluators` and `aggregateMetrics`.
- Evaluators can be code-based (`Metric` with `passing()`, `failing()`, `scoring()`, `ignore()`), model judges (`ModelJudgeEvaluator` with a numeric rubric and a judge model such as `SystemLanguageModel.default`), or tool-trajectory checks (`ToolCallEvaluator` with `TrajectoryExpectation` and `ToolExpectation` for exact arguments and order).
- `@Test(.evaluates(evaluation))` runs the loop before the test body; results are available through `EvaluationContext.current.result`, including aggregate values and per-sample DataFrames for failure inspection.
- Apple's example shows a tool lifting mean exact-match from 58% to 100%, illustrating why tool-calling behavior should be measured rather than assumed.

**Measure runtime separately** [13]:

- Use the Foundation Models Instruments template to see token consumption, tool timing and per-request duration.
- Keep the device in a good thermal state, and remember the trace stores prompts and responses unencrypted; handle trace files as sensitive.

**Re-run after model changes**: Apple says to re-run prompt and adversarial safety tests when the model updates, because behavior may change [33] [34].

## 5. Choosing on-device or Private Cloud Compute

Apple's documented decision procedure is: start with the on-device model, evaluate the specific feature, and use PCC if the feature needs more reasoning capability or context size [35]. WWDC26 319 repeats "based on data, not just vibes" [45].

| Capability | On-device `SystemLanguageModel` | `PrivateCloudComputeLanguageModel` |
| --- | --- | --- |
| Preserves privacy (Apple's design claim) | Yes | Yes |
| Works offline | Yes | No |
| Usage limits | Unlimited | Per-user daily limit |
| Reasoning | Not supported | Multiple levels (`light`, `moderate`, `deep`, `custom`) |
| Context size | 4-8K | 32K |

Table from [35]; reasoning-level cases from [25] and [46].

Additional PCC details:

- Switching is one line: `LanguageModelSession(model: PrivateCloudComputeLanguageModel())`. Respond methods, tools and instructions are unchanged because both models conform to `LanguageModel`. `[V-doc]` [35] [36]
- PCC requires the managed `com.apple.developer.private-cloud-compute` entitlement (request access from Apple) and an Apple Intelligence device; check availability and handle `systemNotReady`. `[V-doc]` [2] [35]
- Handle quota proactively with `quotaUsage.isLimitReached`, `quotaUsage.status` (including `isApproachingLimit`), `quotaUsage.resetDate` and `quotaUsage.limitIncreaseSuggestion`. Apple recommends persistent inline UI, not a dismissible alert, and provides Xcode scheme simulations for approaching/reached limits. `[V-doc]` [2] [35] [37]
- If a request fails for lack of network, Apple says to retry with the on-device model. `[V-doc]` [35]
- Reasoning spends tokens: the reasoning segment is generated text, is included in the transcript, and counts against the 32K context. Deep reasoning can produce a reasoning segment longer than the answer and may take noticeable time; observe the transcript for progress. `[V-wwdc]` [45] `[V-doc]` [25]
- Cost model as stated at WWDC26: no token costs to the developer for PCC; each user has a daily limit, with higher limits for iCloud+ subscribers; the PCC offer is described as available to apps with fewer than 2 million first-time downloads. `[V-wwdc]` [43] [45] These program terms can change and were not checked against the current entitlement agreement [U].

Why a profile-based handoff is the optimization: a `DynamicProfile` can keep one session and choose the on-device model for cheap, frequent work while routing a harder phase to PCC with a specific reasoning level, at the cost of a prefix-cache reset when the model changes [12] [39] [44] [I].

## 6. Implications for Tallylane [I]

These are inferences, not product decisions:

- **Default to on-device.** Tallylane's compliance boundary prefers on-device processing, and PCC is a gated cloud path. Apple's "evaluate on-device first" guidance aligns with that boundary. Any PCC use still requires the security, privacy, disclosure, entitlement and platform review recorded in [COMPLIANCE.md](../../COMPLIANCE.md) and [references.md](references.md).
- **Budget for Vietnamese.** At Apple's heuristic of about one character per token for Vietnamese, the same text costs roughly three to four times the tokens of English. Short instructions, small schemas and measured truncation matter more than they would in an English-only app. Use `tokenCount(for:)` with representative synthetic Vietnamese inputs.
- **Do not assume 8K.** Ask `contextSize` at runtime; older devices may expose 4K. A 4K session with instructions, tools, schema and a long receipt could overflow quickly.
- **Keep financial arithmetic deterministic.** Apple itself puts basic math and logical reasoning outside the on-device model's strengths; use the model for extraction, classification, summarization and explanation, then validate amounts and totals in code.
- **Treat `@Generable` as a format guarantee.** Validate category membership, source references, dates and amounts against authoritative local data before presenting or acting on them.
- **Use `.contentTagging` only for tag-shaped work.** It is a specialized tagger, not a general financial classifier; whether it helps Tallylane's transaction categorization is an open experiment [H].
- **Evaluate with synthetic data only.** The Instruments trace and feedback attachments can contain full prompts and responses; use invented financial inputs and inspect trace privacy before sharing.
- **Consider baton-pass over phone-a-friend when a phase needs the full conversation**, and phone-a-friend when a sub-question should be isolated; both are documented patterns, but their quality and latency in Tallylane remain to be measured.

## Verification

### Verified against primary sources

| Claim | Evidence |
| --- | --- |
| AFM Core (3B, 4-8K), AFM Core Advanced (20B, 8K) and AFM Cloud (32K) exist; each device has one on-device AFM. | `[V-doc]` [2] |
| `UseCase` has `.general` and `.contentTagging`; `Variant` has `.core3` and `.coreAdvanced3` with `displayName`. | `[V-doc]` [4] [5] [46] |
| Availability reasons differ between the on-device and PCC models; PCC quota is separate. | `[V-doc]` [2] [35] [37] |
| `supportsLocale`, `supportedLanguages` and the unsupported-language error are documented; the locale instruction phrase is an exact quoted format. | `[V-doc]` [8] [9] [10] |
| Prewarm needs at least 1-2 seconds before a request and is not guaranteed in the background. | `[V-doc]` [12] [27] |
| Background use should prefer non-streaming respond. | `[V-doc]` [28] |
| `contextSize` and `tokenCount(for:)` exist; the on-device context is 4-8K and PCC is 32K in current docs. | `[V-doc]` [2] [6] [7] [16]; `[V-sdk]` [46] |
| Temperature is 0...1; sampling modes are greedy, random(top:) and random(probabilityThreshold:). | `[V-doc]` [20] [21]; `[V-sdk]` [46] |
| Stable prefixes preserve the KV cache; transcript changes can invalidate it and hurt accuracy. | `[V-doc]` [12]; `[V-wwdc]` [44] |
| The Evaluations framework supports datasets, code evaluators, model judges, tool trajectories and aggregate metrics. | `[V-doc]` [15] |
| Start on-device, evaluate, then use PCC if the feature needs more reasoning or context. | `[V-doc]` [35]; `[V-wwdc]` [45] |

### Uncertain or unverified

- `[U-device]` Actual latency, throughput, thermal behavior and output quality on an iPhone or iPad: no app was built and no model was run for this note.
- `[U]` Vietnamese language support and quality, and the actual token ratio for Tallylane's prompts; Apple's one-character-per-token figure is a heuristic, not a measurement.
- `[U]` The exact context size of a given device and OS at runtime; only `contextSize` can answer it.
- `[U]` Whether passing `ContextOptions.reasoningLevel` to an on-device session is ignored or errors; Apple documents reasoning as a PCC capability, and the property page has no discussion.
- `[U]` The system-chosen defaults for temperature and sampling for each model version; Apple says they are not guaranteed stable.
- `[U]` PCC entitlement approval, current quota terms, and whether the "<2 million downloads" offer applies to Tallylane; the WWDC26 statements are program descriptions, not a contract review.
- `[U]` Background inference reliability and the amount of runtime iOS grants; only the non-streaming recommendation and prewarm caveat are documented here.
- `[U]` Whether `.contentTagging` has the same context size or variant behavior as the general model.
- `[U]` Behavior of the dynamic-profile cache when models switch, and the quality impact of history transforms; Apple says to measure with the Instruments template.

## Sources

1. Apple Developer Documentation, Foundation Models framework index. https://developer.apple.com/documentation/foundationmodels
2. Apple Developer Documentation, "Detecting available Apple Foundation Models". https://developer.apple.com/documentation/foundationmodels/detecting-available-apple-foundation-models
3. Apple Developer Documentation, `SystemLanguageModel` (including `default`). https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel
4. Apple Developer Documentation, `SystemLanguageModel.UseCase`. https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel/usecase
5. Apple Developer Documentation, `SystemLanguageModel.Variant`. https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel/variant-swift.struct
6. Apple Developer Documentation, `SystemLanguageModel.contextSize`. https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel/contextsize
7. Apple Developer Documentation, `SystemLanguageModel.tokenCount(for:)`. https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel/tokencount(for:)
8. Apple Developer Documentation, `SystemLanguageModel.supportedLanguages`. https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel/supportedlanguages
9. Apple Developer Documentation, `SystemLanguageModel.supportsLocale(_:)`. https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel/supportslocale(_:)
10. Apple Developer Documentation, "Supporting languages and locales with Foundation Models". https://developer.apple.com/documentation/foundationmodels/supporting-languages-and-locales-with-foundation-models
11. Apple Developer Documentation, "Categorizing and organizing data with content tags". https://developer.apple.com/documentation/foundationmodels/categorizing-and-organizing-data-with-content-tags
12. Apple Developer Documentation, "Optimizing key-value caching in language model sessions". https://developer.apple.com/documentation/foundationmodels/optimizing-key-value-caching-in-language-model-sessions
13. Apple Developer Documentation, "Analyzing the runtime performance of your Foundation Models app". https://developer.apple.com/documentation/foundationmodels/analyzing-the-runtime-performance-of-your-foundation-models-app
14. Apple Developer Documentation, "Evaluating prompts to measure performance and improve model responses". https://developer.apple.com/documentation/foundationmodels/evaluating-prompts-to-measure-performance-and-improve-model-responses
15. Apple Developer Documentation (Evaluations framework), "Evaluating language model responses". https://developer.apple.com/documentation/evaluations/evaluating-language-model-responses
16. Apple Developer Documentation, "Managing the context window". https://developer.apple.com/documentation/foundationmodels/managing-the-context-window
17. Apple Developer Technical Note TN3193, "Managing the on-device foundation model's context window". https://developer.apple.com/documentation/technotes/tn3193-managing-the-on-device-foundation-model-s-context-window
18. Apple Developer Documentation, "Prompting an on-device foundation model". https://developer.apple.com/documentation/foundationmodels/prompting-an-on-device-foundation-model
19. Apple Developer Documentation, `GenerationOptions`. https://developer.apple.com/documentation/foundationmodels/generationoptions
20. Apple Developer Documentation, `GenerationOptions.SamplingMode`. https://developer.apple.com/documentation/foundationmodels/generationoptions/samplingmode-swift.struct
21. Apple Developer Documentation, `GenerationOptions.temperature`. https://developer.apple.com/documentation/foundationmodels/generationoptions/temperature
22. Apple Developer Documentation, `GenerationOptions.maximumResponseTokens`. https://developer.apple.com/documentation/foundationmodels/generationoptions/maximumresponsetokens
23. Apple Developer Documentation, `GenerationOptions.ToolCallingMode`. https://developer.apple.com/documentation/foundationmodels/generationoptions/toolcallingmode-swift.struct
24. Apple Developer Documentation, `ContextOptions`. https://developer.apple.com/documentation/foundationmodels/contextoptions
25. Apple Developer Documentation, `ContextOptions.ReasoningLevel`. https://developer.apple.com/documentation/foundationmodels/contextoptions/reasoninglevel-swift.enum
26. Apple Developer Documentation, `LanguageModelSession`. https://developer.apple.com/documentation/foundationmodels/languagemodelsession
27. Apple Developer Documentation, `LanguageModelSession.prewarm(promptPrefix:)`. https://developer.apple.com/documentation/foundationmodels/languagemodelsession/prewarm(promptprefix:)
28. Apple Developer Documentation, `LanguageModelSession.streamResponse(to:options:)`. https://developer.apple.com/documentation/foundationmodels/languagemodelsession/streamresponse(to:options:)
29. Apple Developer Documentation, `LanguageModelSession.isResponding`. https://developer.apple.com/documentation/foundationmodels/languagemodelsession/isresponding
30. Apple Developer Documentation, `LanguageModelSession.usage`. https://developer.apple.com/documentation/foundationmodels/languagemodelsession/usage-swift.property
31. Apple Developer Documentation, "Generating Swift data structures with guided generation". https://developer.apple.com/documentation/foundationmodels/generating-swift-data-structures-with-guided-generation
32. Apple Developer Documentation, "Expanding generation with tool calling". https://developer.apple.com/documentation/foundationmodels/expanding-generation-with-tool-calling
33. Apple Developer Documentation, "Improving the safety of generative model output". https://developer.apple.com/documentation/foundationmodels/improving-the-safety-of-generative-model-output
34. Apple Developer Documentation, "Updating prompts for new model versions". https://developer.apple.com/documentation/foundationmodels/updating-prompts-for-new-model-versions
35. Apple Developer Documentation, "Adding server-side intelligence with Private Cloud Compute". https://developer.apple.com/documentation/foundationmodels/adding-server-side-intelligence-with-private-cloud-compute
36. Apple Developer Documentation, `PrivateCloudComputeLanguageModel`. https://developer.apple.com/documentation/foundationmodels/privatecloudcomputelanguagemodel
37. Apple Developer Documentation, `PrivateCloudComputeLanguageModel.QuotaUsage`. https://developer.apple.com/documentation/foundationmodels/privatecloudcomputelanguagemodel/quotausage-swift.struct
38. Apple Developer Documentation, "Inspecting session transcripts and reporting model feedback". https://developer.apple.com/documentation/foundationmodels/inspecting-session-transcripts-and-reporting-model-feedback
39. Apple Developer Documentation, "Composing dynamic sessions with instructions and profiles". https://developer.apple.com/documentation/foundationmodels/composing-dynamic-sessions-with-instructions-and-profiles
40. Apple Developer Documentation, "Generating content and performing tasks with Foundation Models". https://developer.apple.com/documentation/foundationmodels/generating-content-and-performing-tasks-with-foundation-models
41. Apple, WWDC25 session 286, "Meet the Foundation Models framework". https://developer.apple.com/videos/play/wwdc2025/286/
42. Apple, WWDC25 session 301, "Deep dive into the Foundation Models framework". https://developer.apple.com/videos/play/wwdc2025/301/
43. Apple, WWDC26 session 241, "What's new in the Foundation Models framework". https://developer.apple.com/videos/play/wwdc2026/241/
44. Apple, WWDC26 session 242, "Build agentic app experiences with the Foundation Models framework". https://developer.apple.com/videos/play/wwdc2026/242/
45. Apple, WWDC26 session 319, "Build with the new Apple Foundation Model on Private Cloud Compute". https://developer.apple.com/videos/play/wwdc2026/319/
46. Local SDK evidence: `/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS27.2.sdk/System/Library/Frameworks/FoundationModels.framework/Modules/FoundationModels.swiftmodule/arm64e-apple-ios.swiftinterface` (inspected 2026-12-10).
47. Apple Developer Documentation, `LanguageModelSession.Usage`. https://developer.apple.com/documentation/foundationmodels/languagemodelsession/usage-swift.struct