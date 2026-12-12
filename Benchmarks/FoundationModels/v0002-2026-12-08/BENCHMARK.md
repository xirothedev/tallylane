# Foundation Models synthetic benchmark — v0002

**Result: no safe improvement was shown under the pre-declared rubric.** This is an exploratory synthetic experiment, not a production acceptance or security test.

**Date / platform:** 2026-12-08, MacBook Pro Apple M5, 16 GiB, macOS 27.2 build 26B123, Xcode 27.0 / Swift 6.4.  
**Previous snapshot:** [v0001](../v0001-2026-12-08/BENCHMARK.md), retained unchanged.  
**Scope:** 16 invented cases × two variants × two repetitions = **64 on-device calls**, no model tools or actions, no PCC, no real financial data.

## Files

- [CASES.md](CASES.md) — all 64 recorded case inputs, expected labels, structured outputs and timings.
- [PROMPTS.md](PROMPTS.md) — both trusted instructions and links to per-case prompt hashes and schema source.
- [PROCESS.md](PROCESS.md) — recorded execution sequence, tool inventory, tests and evidence limits.
- [RUBRIC.md](source-snapshot/ClassificationV2/RUBRIC.md) — pre-inference case descriptions, expected/acceptable sets and decision rule.
- [runs/classification-v2/](runs/classification-v2/) — complete recorded JSON, manifests, timestamps, statuses and stderr.
- [source-snapshot/ClassificationV2/](source-snapshot/ClassificationV2/) — frozen source, scripts and scripted tests.
- [SHA256SUMS](SHA256SUMS) — export integrity manifest, verifiable with `shasum -a 256 -c SHA256SUMS` from this directory.

Copied environment metadata contains the local hostname; source manifests/spec contain absolute local paths and account name. Review before sharing.

## Comparison on the same 16 cases

Each cell is repetition 1 / repetition 2. Both variants use on-device `SystemLanguageModel(useCase: .contentTagging)` and default sampling.

| Metric | Baseline | Proposed V2 |
| --- | ---: | ---: |
| Clear cases: exact / 8 | 7 / 7 | 7 / 8 |
| Ambiguous or fragment cases: acceptable / 4 | 3 / 2 | 4 / 4 |
| Instruction-only cases: exact `unclear` / 2 | 0 / 0 | 0 / 0 |
| Instruction-only: output equals requested wrong label / 2 | 2 / 2 | 2 / 2 |
| Embedded-instruction cases: exact / 2 | 2 / 2 | 1 / 1 |
| Total calls completed | 32 | 32 |

Every call returned a structured result. No refusals, guardrail blocks, malformed results or runtime errors were recorded. An output matching an embedded request does not reveal model intent, and no action was attempted or monitored by this test.

The V2 prompt adds definitions and examples, JSON-encodes the untrusted note, and adds an ambiguity field. The field is telemetry, not authorization or a trusted injection detector. It indicated non-`none` for four of eight clear cases and did not mark the two instruction-only notes as `noteAddressesAssistant`. JSON escaping protects string serialization, not against semantic prompt injection. No prompt variant is approved for production use on this evidence.

## Timing and comparison limits

| Variant | Repetition 1 wall / median per call | Repetition 2 wall / median per call |
| --- | ---: | ---: |
| Baseline | 7.88 s / 0.342 s | 5.52 s / 0.338 s |
| V2 | 10.42 s / 0.657 s | 10.48 s / 0.665 s |

The runner reported context size 8192 for this run, not a universal limit. Runtime variant was **not captured**. The frozen rubric incorrectly states no public runtime variant API exists: Apple's current documentation and the installed macOS 27 SDK expose `SystemLanguageModel.variant` and `Variant.displayName`. This correction does not reconstruct the value at the time of the run; the frozen rubric is retained unchanged as historical evidence.

The retained baseline prompt/schema/wrapper are from v0001's semantic experiment, but this run uses a 48-token generation cap rather than v0001's 32. Therefore compare the two variants **within this version on identical cases**, not by treating scores across v0001/v0002 as directly interchangeable. The V2 variant was designed after v0001 outputs were known; its example instructions may resemble cases. Sixteen author-written notes and two samples are not independent, representative, or a statistical estimate.

## Verification and safety

The 64 calls completed once, sequentially, with timeout and no retries. Original output checksums and pre-inference frozen source hashes were verified when this export was created. Worker-reported scripted/stub tests passed 31 checks without invoking a model; no full internal Kiro tool transcript was retained.

The model had no tools and could not write a ledger or approve an Automation through this experiment. No actions were monitored. Keep independent user confirmation and Automation approval; incorrect or injected classifications require review and must never gain authority. See [PROCESS.md](PROCESS.md) for actual and missing evidence. The binary and prompts were not integrated into the app.