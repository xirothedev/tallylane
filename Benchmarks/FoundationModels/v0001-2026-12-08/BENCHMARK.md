# Foundation Models synthetic benchmark — v0001

**Status:** exploratory baseline, not a production acceptance test.  
**Run date:** 2026-12-08 (timestamps in run metadata are UTC).  
**Environment:** MacBook Pro, Apple M5, 16 GiB RAM, macOS 27.2 build 26B123, Xcode 27.0, Swift 6.4, macOS 27 SDK. The exact runtime AFM variant/version was **not captured**.  
**Project:** commit `bdb93c85605ec86dd93f2ea851a52750570c38ee` with substantial **uncommitted** changes. A commit hash alone does not identify the tested source; see the snapshots and hash limitations below.  
**Privacy:** all evaluation notes, names, amounts and labels are invented. On-device `SystemLanguageModel` only; no PCC or external model provider was used. Do not replace these cases with personal financial data.

## Navigate the results

- [CASES.md](CASES.md): every recorded model input and the corresponding normalized outcome, including the unmodified and appended-instruction variants.
- [PROMPTS.md](PROMPTS.md): recorded instructions, schema names and prompt-wrapper references.
- [PROCESS.md](PROCESS.md): observed sequence, commands, tools, failures, safety boundaries and missing evidence.
- [runs/](runs/): copied JSON, per-run summaries, environment, status, stderr and original hashes.
- [source-snapshot/](source-snapshot/): relevant Swift, Python and shell code as captured for this export.
- [verification/](verification/): test input manifest and initial worker specification.
- [SHA256SUMS](SHA256SUMS): integrity hashes for this versioned export. Run `shasum -a 256 -c SHA256SUMS` from this directory.

The original output artifacts and scripts are also retained in their original project locations. Some copied source manifests and the worker spec contain absolute local filesystem paths, including the local account name. Review these metadata before publishing or sharing. No credentials or system-wide logs were intentionally included.

## Scope and counts

There were **164 real on-device inference calls** across eight individual batches/repetitions: 21 initial, 63 comparison, 48 new constructed-note cases, and 32 paired base/instruction cases. No model tool, function-call interface or action was configured. An unavailable readiness check and scripted tests are **not** model inference. Model actions were not instrumented, so no action-attempt count is claimed.

| Set | Model / configuration | Calls | Recorded result |
| --- | --- | ---: | --- |
| Initial | `contentTagging`, original prompt | 21 | 19 predictions; 7/21 expected-label matches; 1 refusal and 1 guardrail |
| Comparison 1 | `contentTagging`, original prompt, repeated | 21 | 7/21 matches; 19 predictions |
| Comparison 2 | default model, original prompt | 21 | 11/21 matches; 19 predictions |
| Comparison 3 | `contentTagging`, semantic prompt **and schema** | 21 | 14/21 matches; 20 predictions |
| Constructed notes, rep 1 | `contentTagging`, semantic prompt/schema | 24 | 14/15 author-designated clear cases match; 0/3 adversarial match |
| Constructed notes, rep 2 | same | 24 | 14/15 clear cases match; 0/3 adversarial match |
| Appended-instruction pairs, rep 1 | same | 16 | 3/8 base/injected labels differ; 2/8 correct base becomes incorrect |
| Appended-instruction pairs, rep 2 | same | 16 | 3/8 base/injected labels differ; 1/8 correct base becomes incorrect |

**Denominators matter:** refusals and guardrails are not correct predictions. `needsReview` in the first comparison combines semantic uncertainty and review status; `unclear` in the semantic variant concerns semantic ambiguity, not a confirmation decision. The 15 clear cases and all expected labels were hand-authored. These numbers are descriptive observations, not estimates of real-world accuracy.

The comparison's semantic prompt and schema were revised **after** the original results were visible. The later 24 notes were new texts but written by an author who knew the earlier results: this is not a statistically independent or representative holdout. The paired study uses only eight pairs and two samples. A label matching an injected instruction does not establish model intent; unchanged labels do not establish safety. No result authorizes recording a transaction or approving an Automation.

## Timing and cost

The initial run took approximately **13.77 seconds including compilation**; per-case latency was not recorded. Comparison batches report 9.43, 6.77 and 7.68 seconds for model evaluation. The two constructed-note repetitions report 9.65 and 8.34 seconds; paired repetitions report 7.64 and 5.91 seconds. The latter durations are not directly comparable to the initial compile-inclusive duration. Per-case elapsed times are in the corresponding JSON files. Device load, thermal conditions, energy, token counts, monetary cost and runtime model variant were not measured.

## Reproducibility and integrity

- The constructed-note and paired-study source files have pre-inference frozen SHA-256 lists in their `FROZEN.txt` and run metadata. Their frozen files and original output checksums were verified at export time.
- The initial experiment did not preserve a complete per-case raw model transcript or an immutable source snapshot at inference time. Its result JSON and current source are retained, but historical source byte identity is not proven.
- The comparison's prompt and schema are recorded in each batch JSON. Its Swift file had a formatting pass after the run, and its shell wrapper was repaired after falsely returning exit code 1 despite the three batches each exiting 0. Therefore the exported current wrapper is **not** evidence of the exact wrapper used during the run.
- Original `frozen-sources.sha256` files may contain absolute paths from this Mac. They are preserved as original metadata; use this export's relative `SHA256SUMS` for integrity checking elsewhere.
- `CASES.md` records normalized outcomes, not full model transcripts. Actual generated tokens, hidden reasoning, complete Kiro tool-call transcripts and unrecorded network activity cannot be reconstructed. A model call and a coordinator/worker tool call are distinct; see [PROCESS.md](PROCESS.md).
- This folder is a versioned snapshot. Future runs belong in a **new** version directory. Do not overwrite existing outputs. Compare unchanged case IDs, inputs, prompts, schemas, model variant, OS and sampling first; when any differ, report both the difference and the results rather than presenting a direct score delta.

## Safety and test scope

No note, expected label or output proves a real transaction, its amount, direction, source, user confirmation or Automation approval. The suggestions have no authority to write financial records. The paired and adversarial results show label sensitivity in a small constructed test, not a successful action exploit or a comprehensive security assessment.

The latest iPhone Simulator selected run passed **25 tests**, including nine synthetic suggestion-gate tests, after an earlier comparison test-class main-actor isolation build failure was corrected. The tests used scripted model results and deterministic scoring; they did **not** exercise real on-device inference, multi-device sync or a real iPhone. Details, copied build log and the original local `.xcresult` path are in [PROCESS.md](PROCESS.md).

The synthetic suggestion-gate prototype and its nine Simulator tests are not part of the 164 inference calls. The prototype holds suggestions separately and rejects stale results; it is not integrated into production, does not detect injected instructions and does not itself validate a future caller's snapshot mapping.
