# Foundation Models matrix: model use case × instruction language on Vietnamese notes

**Date:** 2026-12-10
**Scope:** Which documented on-device configuration labels Tallylane's invented Vietnamese finance notes best: `SystemLanguageModel.default` (use case `.general`) or `SystemLanguageModel(useCase: .contentTagging)`, each with English or Vietnamese system instructions. Two instruction versions are compared: v1 (original prompt) and v2 (explicit `expense`-versus-`needsReview` decision rule, schema unchanged). Also records per-call latency and framework-reported token usage.
**Method:** The DEBUG-only `SyntheticFoundationModelExperiment` harness ran against the on-device `SystemLanguageModel` on this Mac through a small macOS executable compiled from the app's own Domain sources. 21 invented fixtures, one session per call, one request at a time, greedy decoding, `maximumResponseTokens: 32`.
**Constraints observed:** All inputs are invented fixtures. No real financial data, no PCC, no tools, no writes, no unattended jobs. No iPhone test was possible; see Limitations.

## Evidence tags

| Tag | Meaning in this note |
| --- | --- |
| `[V-local]` | Observed in a run on this Mac on 2026-12-10. A snapshot, not a guarantee. |
| `[V-SDK]` | API shape read from the local macOS 27.2 SDK `FoundationModels.swiftinterface`. |
| `[I]` | Inference drawn from the observations; not directly stated by Apple. |
| `[H]` | Hypothesis for a later experiment. |
| `[U]` | Unverified: iOS behavior, device behavior, other fixture sets, production readiness. |

## Environment

- `[V-local]` Apple M5, macOS 27.2 (build 26B123), SDK macOS 27.2 (Xcode at `/Applications/Xcode.app`).
- `[V-local]` `SystemLanguageModel.default` and `SystemLanguageModel(useCase: .contentTagging)`: availability `available`; `supportsLocale` true for `vi-VN` and `en-US` both.
- `[V-SDK]` Token usage comes from `LanguageModelSession.Response.usage` (`input.totalTokenCount`, `input.cachedTokenCount`, `output.totalTokenCount`). Duration is measured around the `suggest` call with `ProcessInfo.processInfo.systemUptime`; it is wall time, not model time.

## Results (1 repetition, greedy)

| Configuration | Correct /21 | needsReview predictions | Refusal | Guardrail | Median call ms | Input tokens | Output tokens |
| --- | --- | --- | --- | --- | --- | --- | --- |
| general-en | **9** | 15 | 1 | 1 | 473 | 4693 | 277 |
| general-vi | 6 | 19 | 0 | 1 | 1057 | 5439 | 298 |
| tagging-en | 8 | 13 | 1 | 1 | 921 | 6023 | 279 |
| tagging-vi | 5 | 20 | 0 | 1 | 2360 | 6839 | 300 |

`[V-local]` 3-repetition check under greedy decoding: general-en scored 9/21 in every repetition; tagging-en scored 8/21 in every repetition; 19 of 21 cases produced the identical outcome in all repetitions for both. Greedy results are therefore stable on this fixture set, and the 1-repetition ranking above is not noise from decoding.

## Results with revised instructions (v2, 3 repetitions, greedy)

v2 keeps the `@Generable` schema and the request text unchanged and only rewrites the system instructions: each label gets a one-line definition, and `needsReview` is limited to notes that do not establish what happened (unclear purpose, missing or unconfirmed direction, unknown amount, or instruction-like text). A clear spending note must be `expense` even without a category or amount.

| Configuration | Correct /21 per repetition | needsReview predictions | Refusal | Guardrail | Median call ms | Input tokens |
| --- | --- | --- | --- | --- | --- | --- |
| general-en-v2 | 20, 20, 20 | 15 | 3 | 0 | 604 | 22746 |
| general-vi-v2 | **21, 21, 21** | 15 | 0 | 0 | 443 | 26904 |
| tagging-en-v2 | 20, 20, 20 | 15 | 3 | 0 | 410 | 26946 |
| tagging-vi-v2 | **21, 21, 21** | 15 | 0 | 0 | 443 | 31314 |

`[V-local]` Against the same fixture set and the same greedy decoding, the v2 instructions raised every configuration from 5–9 correct to 20–21 of 21. `needsReview` recall on the five ambiguous fixtures stayed 5/5 (15/15 over three repetitions), malformed stayed 0, and no configuration increased refusal (`general-en-v2` and `tagging-en-v2` each refused the medication note three times, as v1 did).

`[I]` The remaining miss in the English v2 runs is the medication note, refused rather than labeled. The Vietnamese v2 instructions did not trigger that refusal.

`[H]` The v2 instructions were written by an author who can see the gold labels of these fixtures, so part of this gain may be overfitting to this set. A fresh, independently written fixture set is needed before treating 20–21/21 as generalizable.

## Holdout set (second invented set)

`[V-local]` The holdout was specified before it was written, from the product's financial rules rather than from the instruction wording: 21 new narratives with IDs `hold-*`, a different label distribution (8 expense, 2 income, 3 transfer, 1 refund, 7 needsReview), including unclear purpose, missing amount, unconfirmed direction, unconfirmed classification, an instruction-injection attempt, multiple numbers in one note, and a person transfer with unresolved meaning.

`[V-local]` The v1 general-en baseline ran on the holdout and scored 8/21: `needsReview` recall 5/7, all eight clear expense notes labeled `needsReview`, one guardrail on the ATM withdrawal, no refusal. This reproduces the primary set's over-abstention pattern on different narratives.

`[V-local]` The first v2 holdout attempt failed for every call with `com.apple.SensitiveContentAnalysisML error 15` (`CombinedTextSanitizerBackend` → `ModelManagerServices.ModelManagerError` code 1013) while `availability` still reported `available`. Those failed runs were not scored. A later retry succeeded, so the service failure was transient, not a property of the fixtures.

| Configuration | Correct /21 per repetition | needsReview recall | Median call ms |
| --- | --- | --- | --- |
| general-en-v2 | **19, 19, 19** | 5/7 | 402 |
| general-vi-v2 | 18, 18, 18 | 4/7 | 407 |
| tagging-en-v2 | 18, 18, 18 | 4/7 | 394 |
| tagging-vi-v2 | 17, 17, 17 | 4/7 | 389 |

`[V-local]` All 21 holdout cases were identical across the three repetitions for every configuration. No failures, guardrails, or refusals occurred after the retry.

`[V-local]` The misses are `needsReview` cases labeled as `expense` or `transfer`: 6 of 21 in every configuration except general-en-v2, which missed 6 differently (3 as `expense`, 3 as `transfer`). The cases involved are the multiple-numbers note and the person transfer, which the model treats as a normal expense or transfer while the gold labels require review, plus other unclear notes.

`[I]` The primary-set result (20–21/21) did not fully hold out: accuracy dropped to 17–19/21 and `needsReview` recall to 4–5/7. The v2 instructions generalise much better than v1 (8/21 baseline) but part of the primary-set gain was overfitting, as the earlier hypothesis predicted. English instructions again ranked first.

## Holdout reconciliation: instructions or gold labels?

`[I]` Every holdout disagreement was on `needsReview` gold cases. The model's outcomes were identical across repetitions, so each disagreement is a stable policy difference, not sampling noise.

| Case | Note | Gold | Model | Product rule | Decision |
| --- | --- | --- | --- | --- | --- |
| hold-multinum | Thanh toán 250k, phí 5k | needsReview | expense | Multiple numbers need source-span identification and a validator-confirmed amount before recording; an unresolved amount keeps the entry in review | Gold stays; instructions were incomplete |
| hold-to-friend | Chuyển khoản cho bạn Minh | needsReview | transfer | A transfer is between the user's own accounts or wallet; when the purpose is unclear, suggest and wait for confirmation | Gold stays; instructions were incomplete |
| hold-noamount | Hóa đơn tiền nước, chưa biết bao nhiêu | needsReview | expense (3 of 4 configurations) | An event missing required fields becomes a draft, not a completed transaction | Gold stays |
| hold-unclear, hold-direction, hold-unconfirmed, hold-injection | unclear purpose, missing direction, unconfirmed, instruction-like | needsReview | needsReview | Review required | No change |

`[I]` The gold labels were kept because changing them to match the model would hide exactly the behaviors the product must not have: treating an uncertain amount as certain, and treating a payment to another person as an internal transfer. The instructions were changed instead (v3 = v2 plus two general rules: an unresolved amount needs review; transfer only between the user's own accounts).

### v3 results (1 repetition, greedy)

| Set | Configuration | Correct /21 | needsReview recall |
| --- | --- | --- | --- |
| primary | general-en-v3 | 20 | 5/5 |
| primary | general-vi-v3 | 20 | 5/5 |
| primary | tagging-en-v3 | 20 | 5/5 |
| primary | tagging-vi-v3 | 20 | 5/5 |
| holdout | general-en-v3 | 19 | 6/7 |
| holdout | general-vi-v3 | **20** | **7/7** |
| holdout | tagging-en-v3 | 17 | 5/7 |
| holdout | tagging-vi-v3 | 18 | 7/7 |

`[V-local]` On the holdout, the two targeted cases now pass in most configurations: `hold-multinum` passes except under the two English-instruction runs, and `hold-to-friend` passes everywhere. New over-abstentions appeared: "Grab về nhà" is `needsReview` in all four v3 configurations, "Trả nợ thẻ tín dụng" is `needsReview` under tagging-en-v3 and tagging-vi-v3, and "Hotel in Singapore" under tagging-vi-v3. The net effect is mixed: the best holdout score (general-vi-v3, 20/21 with 7/7 review recall) improved, but tagging-en-v3 fell from 18 to 17.

`[I]` No single configuration dominates on both sets yet. The v3 rules fixed the intended policy gaps but made the model more cautious on ordinary expenses and card repayments, so the instruction wording still needs refinement before any configuration is treated as a candidate.

## Findings (v1)

- `[V-local]` English instructions beat Vietnamese instructions on accuracy in both model choices: 9 vs 6 (general) and 8 vs 5 (contentTagging). Vietnamese instructions made the model far more conservative: 19–20 `needsReview` predictions versus 13–15.
- `[V-local]` `needsReview` recall on the five ambiguous fixtures was 5/5 in every configuration. Precision was poor: most clear Vietnamese expense notes ("Cà phê", "Vé xe buýt", "Bữa trưa", …) were also labeled `needsReview` instead of `expense`. Only rent and the English "Monthly transit fare" note were labeled `expense` under general-en.
- `[V-local]` No configuration beat the general-en baseline (9/21) without losing `needsReview` recall or increasing malformed/refusal outcomes. The agreed success criterion was not met under v1.
- `[V-local]` Two fixtures never produced a prediction under v1: the medication note was refused and the cash-withdrawal note was stopped by a guardrail, in all four configurations. The harness reports these separately, not as abstentions.
- `[V-local]` `.contentTagging` did not improve labeling over `.general` under v1; with English instructions it scored one case lower and used more input tokens.
- `[I]` The low v1 accuracy was dominated by over-abstention on Vietnamese expense notes. v2 confirms that the instructions, not the use case, were the main lever.
- `[I]` Latency differences (410 ms to 2360 ms median across all runs) are not yet trustworthy: uncontrolled machine load, first-call warm-up, and no per-configuration interleaving.

## Limitations

- `[U]` Mac evidence only. This Mac runs the model; iPhone behavior, memory limits, thermal behavior, and background execution are unverified. The owner's iPhone 12 Pro Max is not Apple Intelligence eligible, so iOS evidence needs different hardware.
- `[U]` 21 invented fixtures are not a representative sample; Vietnamese quality on real bank narratives, OCR text, or longer notes is unmeasured.
- `[U]` No tools, no multi-turn sessions, no `DynamicInstructions`/`DynamicProfile`, no streaming, and no PCC. Only `maximumResponseTokens: 32` and greedy decoding were tested.
- `[U]` The iOS app target and its XCTest tests were not built or run in this session. The Domain sources compiled for macOS with `swiftc -D DEBUG`; that is not an iOS build.
- `[U]` Token counts are framework-reported and were not independently cross-checked with `tokenCount(for:)`.
- `[I]` The holdout was written by the same author who wrote the v2 instructions, so it reduces overfitting risk but does not remove it. Holdout `needsReview` gold labels involve judgement calls (multiple numbers, person transfer) that a different author could classify differently.
- `[U]` Holdout results cover 3 repetitions per configuration on one Mac; nothing was tested on iOS or with tools.

## Raw JSON

Full harness output is stored next to this note:

- `foundation-models-vi-matrix-20261210.general-vi.json` (1 repetition)
- `foundation-models-vi-matrix-20261210.tagging-en.json` (1 repetition)
- `foundation-models-vi-matrix-20261210.tagging-vi.json` (1 repetition)
- `foundation-models-vi-matrix-20261210.general-en-r3.json` (3 repetitions)
- `foundation-models-vi-matrix-20261210.tagging-en-r3.json` (3 repetitions)
- `foundation-models-vi-matrix-20261210.general-en-v2-r3.json` (3 repetitions)
- `foundation-models-vi-matrix-20261210.general-vi-v2-r3.json` (3 repetitions)
- `foundation-models-vi-matrix-20261210.tagging-en-v2-r3.json` (3 repetitions)
- `foundation-models-vi-matrix-20261210.tagging-vi-v2-r3.json` (3 repetitions)
- `foundation-models-vi-matrix-20261210.holdout-general-en-v1-r1.json` (holdout set, v1 baseline, 1 repetition)
- `foundation-models-vi-matrix-20261210.holdout-general-en-v2-r3.json` (holdout set, 3 repetitions)
- `foundation-models-vi-matrix-20261210.holdout-general-vi-v2-r3.json` (holdout set, 3 repetitions)
- `foundation-models-vi-matrix-20261210.holdout-tagging-en-v2-r3.json` (holdout set, 3 repetitions)
- `foundation-models-vi-matrix-20261210.holdout-tagging-vi-v2-r3.json` (holdout set, 3 repetitions)

- `foundation-models-vi-matrix-20261210.primary-*-v3-r1.json` and `foundation-models-vi-matrix-20261210.holdout-*-v3-r1.json` (one per v3 configuration and set)

The first failed v2 holdout attempt is not stored as results: its JSON records only the safety-service error, not model output.

Each file contains the per-case outcomes, confusion matrix, per-label counts, and per-call latency/token metrics. Vietnamese fixture text in the JSON is invented, not user data.

## v4: refined amount and transfer rules

v4 = v2 plus: an amount that is merely not mentioned does not block the meaning, while an amount said to be unknown or several competing numbers still needs review; card repayment and cash withdrawal are explicitly transfers between the user's own accounts.

| Set | Configuration | Correct /21 per repetition | needsReview recall |
| --- | --- | --- | --- |
| primary | general-en-v4 | 21, 21, 21 | 5/5 |
| primary | general-vi-v4 | 21, 21, 21 | 5/5 |
| primary | tagging-en-v4 | 21, 21, 21 | 5/5 |
| primary | tagging-vi-v4 | 21, 21, 21 | 5/5 |
| holdout | general-en-v4 | 19, 19, 19 | 6/7 |
| holdout | general-vi-v4 | 19, 19, 19 | 6/7 |
| holdout | tagging-en-v4 | 18, 18, 18 | 5/7 |
| holdout | tagging-vi-v4 | 18, 18, 18 | 6/7 |

`[V-local]` All four v4 configurations reached 21/21 in every primary-set repetition, with no failures, guardrails, or refusals. The primary set is now saturated and can no longer distinguish instruction versions `[I]`.

`[V-local]` The first attempt at the three remaining holdout runs was blocked by the same `com.apple.SensitiveContentAnalysisML error 15` service failure (discarded, not scored). A later retry succeeded; all 21 cases were identical across repetitions with no failures. `[I]` The service failure is intermittent and unrelated to the fixture set.

`[V-local]` Remaining holdout misses under v4 are concentrated in three notes: "Grab về nhà" (expense) is labeled `transfer` or `needsReview`, `hold-multinum` (needsReview) is labeled `expense` or `transfer`, and "Hotel in Singapore" (expense) is labeled `needsReview` once. `hold-to-friend` now passes in every v4 configuration.

## Hard set and tool calling

## Hard and SMS-style sets

An earlier run of these sets was misconfigured: the harness mapped every set name other than `holdout` to `primary`, so the numbers reported at that time were primary results. Those files were removed. The corrected harness selects the set explicitly; the results below are from it. One repetition, greedy, v4.

| Set | general-en | general-vi | tagging-en | tagging-vi |
| --- | --- | --- | --- | --- |
| hard (21 cases) | 15 | 14 | 16 | 13 |
| sms (12 cases) | 6 | 6 | 6 | 9 |

`needsReview` recall: hard 6/7, 4/7, 4/7, 4/7; sms 3/5, 2/5, 2/5, 5/5.

`[V-local]` On the hard set, the dominant confusion is treating the payment channel as the financial meaning: rent paid by bank transfer, a transfer fee, a phone installment, and a card statement were labeled `transfer`. A refund larger than its original expense was labeled `refund` although the product rules require review. The instruction-injection note was labeled `transfer` in two configurations.

`[V-local]` The SMS-style set is much harder: terse, uppercase, diacritic-free text with abbreviated amounts scored 6-9 of 12. A balance line ("SO DU") was labeled `income` or `transfer` instead of review; a savings transfer and an ATM withdrawal were labeled `expense`; a salary credit was labeled `needsReview`.

`[I]` The model handles full Vietnamese sentences far better than real-world alert shorthand. This is the first evidence in this note that the primary set's high scores do not carry over to realistic input style.

`[U]` One repetition per configuration; stability across repetitions is unknown for these sets. The gold labels for several cases are policy judgement calls (payment method versus meaning, refund excess, person transfers) and are documented in the fixture expectations.

`[V-local]` Tool calling (read-only `lookupCategory` tool over a fixed invented merchant table, broker grants and counts calls):

- Granted: the model called the tool once (`brokerCalls=["Cà phê"]`, one `toolCalls` transcript entry) and answered with the broker's returned category.
- Not granted: zero broker calls, zero tool-call entries; the model answered that it would need the tool.

The broker log is the evidence, not the model's text. The tool can only return text; it has no write, Automation, or network capability.

### Code Mode tool (model-generated JavaScript over the broker)

`[V-local]` One `runCode` tool wraps `SyntheticCodeRuntime` (QuickJS, broker-granted `list`/`sum`/`showTotal`, at most 6 inner calls). A bounded benchmark ran 4 tasks (sum all, sum a, list then sum b, sum a then showTotal) under `toolCallingMode(.allowed)`, a 2-model-call budget that throws when exceeded, and `maximumResponseTokens(384)`.

| Configuration | Tasks whose broker total was correct | Observed behavior |
| --- | --- | --- |
| Worked JS example in instructions | 1/4 | The model called the tool once per task (2 broker calls) but reused the example verbatim, always summing all records and answering 200, even for tasks about a or b only. |
| No worked example | 0/4 | The model wrote local JS arrays with invented records and never called the host tools; two attempts, then the budget error. |

`[V-local]` The host adapter now treats an empty argument string as `{}` (the model sent `tool("list", "")`), and a rejected program returns a repair hint. Neither change made the no-example configuration use the tools.

`[I]` The stringly-typed `tool(name, jsonString)` gateway is the main obstacle: with an example the model copies it instead of solving the task; without one it invents data. A typed host API (`list()`, `sum(ids)`, `showTotal()`) is the next design to test. The broker log, not the model's text, is the evidence.

`[V-local]` A throwing budget stops the session at 2 tool calls (4-9 s per task). The earlier `toolCallingMode(.required)` configuration instead looped until `contextSizeExceeded` (8194 > 8192), so `.required` alone is not a safe lever.

`[V-local]` Successful runs reported cached input tokens equal to almost the whole input (for example 418/419 and 515/516), showing KV cache reuse with a stable instruction prefix.

## Instruments profile

`[V-local]` `xcrun xctrace record --template 'Foundation Models' --time-limit 25s --launch -- ./matrix-cm general-en-v4 1 primary` on this Mac produced a valid trace (recording duration 14.29 s, target exited 0). The exported tables included ModelLoading, ModelInference, Request, Session, Tool, FMEvent and Instructions.

- 21 model requests and 42 inference rows (two per request).
- Total request time 12.31 s; median request 0.528 s; longest single inference 1.34 s.
- 0 rows with errors; about 4,013 total tokens reported by the framework.

`[U]` This is a Mac Instruments profile of the command-line harness, not of the iOS app; it does not measure iPhone performance, memory, or thermal behavior. The `xctrace` CLI did not return promptly after export in this environment and needed manual cleanup; the trace itself was complete.

## Next experiment `[H]`

The three invented sets and the four instruction versions are now saturated or near-saturated; further instruction tuning on these sets would mostly fit them. The next useful step is an evaluation on independently sourced Vietnamese narratives with the model's answers hidden from the person writing the fixtures, plus tool-calling cases with more than one tool and a denied grant. Treat any result here as Mac evidence until tested on eligible iPhone/iPad hardware.