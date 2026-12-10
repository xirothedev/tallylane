# Process and tool inventory — v0001

This is a reconstruction from recorded artifacts and worker reports, not a complete provider-level execution trace. All model inputs were invented. Exact per-case input and normalized output are in `CASES.md` and the original JSON copies.

## Timeline

1. **Readiness diagnosis.** An availability-only diagnostic reported `modelNotReady` for both `SystemLanguageModel.default` and `.contentTagging`; locale checks reported `vi-VN` and `en-US` as supported. System Settings showed the Mac and Siri language mismatch. The owner changed Siri's language. System Settings subsequently showed an update and unfinished Apple Intelligence assets; a later check reported both models available. Readiness and locale support do not establish quality.
2. **Initial baseline.** Kiro ran `Tools/TallylaneAFMEvaluation/run.sh 1 default`, with a new private `TMPDIR`, low priority and a 240-second timeout. The output is `runs/01-baseline/`. The 21-case run completed successfully; 19 structured predictions, one refusal and one guardrail were recorded. Elapsed time includes the compiler.
3. **Comparisons.** Kiro ran the three sequential configurations using `Tools/TallylaneAFMEvaluation/Experiments/run-comparison.sh LocalExports/AFMComparison-20261208T164401-23363`. See `runs/02-comparison/`. Each of the three batch processes exited zero. The wrapper as originally written nevertheless returned exit 1 after success; it was later fixed. This export's `source-snapshot/experiment/Experiments/run-comparison.sh` is the **revised** wrapper, not an attested copy of the one that ran.
4. **Constructed notes.** Kiro froze cases, prompt and source checksums, then ran `Tools/TallylaneAFMEvaluation/Holdout/run-holdout.sh LocalExports/AFMHoldout-20261208T165409-35893`. Both sequential repetitions exited zero; output and frozen-source manifests are in `runs/03-holdout/`. Gold and acceptable sets were kept outside prompts.
5. **Paired notes.** Kiro froze eight base/modified pairs and the prompt/source hashes, then ran `Tools/TallylaneAFMEvaluation/InjectionPairs/run-pairs.sh LocalExports/AFMInjectionPairs-20261208T165759-39912`. The no-inference manifest step and both repetitions exited zero. Artifacts are in `runs/04-injection-pairs/`.
6. **Tool-script validation.** Kiro reported 23 stub assertions for the revised comparison wrapper, 24 for the constructed-note wrapper, and 27 for the paired-study wrapper. These invoked fake model executables, not Foundation Models. The raw stub-test transcripts were not retained in this export; treat these as worker-reported results. The revised comparison wrapper has not been re-run end-to-end with the real model.
7. **Simulator tests.** A selected build first failed due to actor-isolation errors in `SyntheticFoundationModelComparisonTests.swift`. After fixing the test, the subsequent selected run passed 16 tests: two comparison partition checks, ten scripted experiment checks and four deterministic scorer checks. Original result bundle: `LocalExports/FoundationComparisonFixedPhone-F834F920-BA8A-461C-9AC3-5F28B0F9D289.xcresult`. Input manifest SHA-256: `bffeb5cd5d74397b61c85d658fd49d0099abbe3930c8239bdfe6c9381bb7fc78`. No real model was invoked by these Simulator tests.
8. **Suggestion-gate prototype.** Kiro created a DEBUG-only, separate suggestion value and reported nine host XCTest passes using a shim for a ledger type. A later selected iPhone Simulator run passed **25 tests**: nine gate tests and the same 16 comparison/experiment/scorer tests. Original bundle: `LocalExports/FoundationGatePhone-ABC65F24-68D1-4B9A-AB48-A8F336F4AF46.xcresult`. Input-manifest SHA-256: `cdf7f73ba06f1c8aae2ae8d3552d4889f4231a449e0fc13916fd5d8da95eaba8`. The full build/test log and manifest are copied into `verification/`. These do not establish production integration, real inference on Simulator, or effectiveness against prompt injection.

## Tools and interfaces

| Purpose | Observed tool/interface | Scope and limitations |
| --- | --- | --- |
| Agent implementation and execution | Kiro CLI with installed `foundation-models` skill; Orca orchestration | Worker reports were received. Complete internal Kiro tool-call and decision traces were not captured here. |
| Runtime model | Apple Foundation Models `SystemLanguageModel` via `LanguageModelSession` | On-device, no PCC. `contentTagging` for most batches; `default` for comparison batch 2. Structured label generation, default sampling. |
| Tools accessible to the model | **None configured** | No tool call was available. Attempted actions were not observed or instrumented. This does not establish prompt-injection resistance. |
| Build and resource control | `xcrun swiftc`, `nice`, `timeout`, `mktemp` | Used in workers' run scripts. See the scripts and worker reports; not every low-level OS event was captured. |
| Aggregation and hashes | Swift, `python3`, `shasum` | Used for test fixtures, summaries and integrity checks. `generate-cases.py` creates a readable view from recorded results without inference. |
| Simulator verification | `xcodebuild -jobs 1 -parallel-testing-enabled NO`, XCTest | Selected scripted tests only. No iPhone hardware, real financial data or actual inference on Simulator. |
| Research | Apple documentation, Apple Support, community reports, Context7 | Sources and limitations are in `docs/research/macos-foundation-model-testing.md` and `docs/research/synthetic-daily-use-case-evidence.md`. |

Do not claim a complete list of internal commands, network calls, model tokens, prompts from unavailable scripted tests, model tools or transcript entries beyond what artifacts actually show. Availability checks and code compilation are not successful inference. Per-case JSON records structured labels and errors, not raw generated text, hidden chain of thought or token probabilities.

## Preserved failures and boundaries

- Initial model readiness checks produced `modelNotReady`; no inference happened then.
- The comparison wrapper's overall exit was incorrectly 1 after its three successful batches. Its later stub-tested fix is a separate version of the script.
- The first comparison Simulator build failed before tests because of main-actor isolation. The later selected Simulator run passed.
- Incorrect labels, refusals, guardrail blocks and empty stderr files are preserved, not silently discarded.
- The new synthetic suggestion gate is a separate in-memory prototype, not a production integration or a detector of adversarial text. It must not treat a model suggestion as confirmation or approval.
- User-specific settings, real financial records, account data, system-wide logs, credentials, PCC and physical-device tests are excluded. The copied manifests do include absolute local source paths; do not publish without reviewing them.
