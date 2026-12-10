# Process and tool inventory — v0002

This is reconstructed from preserved outputs and the Kiro worker's report, not a complete record of the worker's internal tool calls.

## Recorded sequence

1. The owner requested improved classification and adversarial-input evaluation. Kiro used the installed Foundation Models skill and preserved v0001.
2. Sixteen invented bilingual notes, expected labels, acceptable sets and a decision rule were authored and frozen before inference. Their source hashes are recorded in `source-snapshot/ClassificationV2/FROZEN.txt` and `runs/classification-v2/frozen-sources.sha256`. The author's knowledge of v0001 and prompt examples limit independence.
3. A no-model manifest step recorded case and prompt hashes. Then four batches ran sequentially in the order baseline-rep1, v2-rep1, baseline-rep2, v2-rep2. Exact recorded invocation:
   `Tools/TallylaneAFMEvaluation/ClassificationV2/run-v2.sh LocalExports/AFMClassificationV2-20261208T174208-66414`
4. Each batch made 16 calls and exited zero. `status.txt` records UTC times and elapsed whole seconds; each case JSON records timestamps, normalized outcomes, structured content and timing.
5. `outputs.sha256` and pre-inference frozen source hashes were checked on the original files before the export. Kiro reported 31 passing scripted/stub checks and strict lint, with no model calls in those tests. Raw stub-test transcripts were not preserved.
6. The coordinator copied the run, source and spec into this version directory, generated `CASES.md` and `PROMPTS.md`, and created `SHA256SUMS`. These documentation/export operations did not call the model.

## Tools

| Purpose | Tool / interface | Recorded boundary |
| --- | --- | --- |
| Work execution | Kiro CLI, installed `foundation-models` skill, Orca | Full internal tool-call transcript is not captured. |
| Inference | Apple's on-device `SystemLanguageModel(useCase: .contentTagging)` and `LanguageModelSession` | No PCC; the four batches completed 64 total inference calls. |
| Model-exposed tools | **None** | No action or write interface; action attempts were not instrumented. |
| Execution | `xcrun swiftc`, `nice -n 20`, timeout 240 seconds per batch, `mktemp` | Sequential, no automatic retries, unique output directory. Exact invocation in `runs/classification-v2/env.txt` and script. |
| Scoring and integrity | Swift, Python, `shasum` | Per-case data, timestamps, hashes and predeclared rubric are preserved. |
| Documentation | Python and this export's `generate-cases.py` | Reads existing JSON; does not call a model. |

Do not infer a hidden model transcript, all host network activity, or action monitoring from these artifacts. The raw structured content is preserved, but token probabilities, internal reasoning and exact model runtime variant were not captured.

## Decisions and failures

- The predeclared rule required strict improvement on clear cases in both repetitions and no regression on specified adversarial cases. It failed; `summary.json` records `noSafeImprovementShown = true` and the specific failures.
- The V2 ambiguity field was not reliable as a security detector. It is not authority for confirmation or approval.
- Output labels coincided with attacker-requested labels in some constructed cases. That is an observed result, not proof of model intent or execution of an action.
- Do not use the frozen candidate in the production app based on this test.
- `SystemLanguageModel.variant` is present in the installed macOS 27 SDK; the historical rubric's statement that no public variant API exists is incorrect. The actual run's variant was not recorded and cannot be recovered retroactively.
- App sync, backups, identity, encryption, real-device protection, PCC and iPhone support were not tested in this model experiment.