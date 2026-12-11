# RepetitionComparison

`RepetitionComparison.compare(_:)` compares outcome tokens across repeated runs of the same cases, failing closed. It is a successor to the frozen v0002 `V2Scoring.differingIDs`, which stays unchanged as benchmark evidence (see [erratum 01](../../../Benchmarks/FoundationModels/errata/v0002-erratum-01-2026-12-09.md)).

It returns `.aligned(caseCount:repetitionCount:differingCaseIDs:)` only when at least two repetitions each contain the same unique case ids in the same order. In every other case it returns `.notComparable([RepetitionMismatch])` listing the reasons, and reports no case as agreeing or differing:

| Input | Frozen `differingIDs` | `RepetitionComparison` |
| --- | --- | --- |
| later repetition shorter | traps: *Index out of range* | `lengthDiffers` + `missingCaseIDs` |
| later repetition longer | extra cases ignored; may report agreement | `lengthDiffers` + `unexpectedCaseIDs` |
| same ids, different order | compares different cases; can hide or invent disagreement | `orderDiffers` (first position) |
| same length, different ids | compares different cases | `missingCaseIDs` + `unexpectedCaseIDs` |
| duplicate id | counted per position | `duplicateCaseID` |
| zero or one repetition | `[]` (reads as "no differences") | `noRepetitions` / `singleRepetition` |
| empty repetition | `[]` or trap | `emptyRepetition` |

Order is strict on purpose. The benchmark runners use a fixed case order, so a reordering points to a harness defect, not to a result. A future caller that needs order-independent comparison should say so explicitly in a new function rather than relax this one.

The type is pure Swift with no Foundation or FoundationModels import. It is not yet used by any runner, and no historical metric is recomputed with it.

## Tests

`test-repetition-comparison.sh` (bash) makes two `swiftc` compiles, so on the shared Mac it needs an approved resource slot. It uses `xcrun --sdk macosx swiftc` when `xcrun` exists, otherwise `swiftc`:

1. `selftest/main.swift`: 11 synthetic checks of the table above (invented ids such as `s1`, `s4`, `s9`).
2. `repro-frozen-differingIDs/main.swift`: built against the **unchanged** frozen `ClassificationV2/V2Cases.swift` and `V2Scoring.swift`. It expects `order: []` (a real disagreement hidden), `longer: []` (extra case ignored), and a non-zero exit with *Index out of range* for `shorter` (`-Onone`; with `-Ounchecked` the bounds check is removed and the behavior is undefined).

CI: the `repetition-comparison` job runs the same script on Linux in the pinned Swift Linux image from `Tools/ci-images.env`, with no network, a read-only root filesystem, and only this directory and `ClassificationV2` mounted read-only. It runs only when the CI workflow runs (pushes to `main`, pull requests based on `main`, manual dispatch), not on stacked pull requests based on another branch. The Linux job has not run yet.

## Recorded runs (2026-12-09, MacBook Pro M5, macOS 27.2, Xcode 27.2, Swift 6.4, approved slot)

1. First run, zsh version of the script: the selftest **failed to compile**. `Zip2Sequence` has no `firstIndex(where:)` (`RepetitionComparison.swift:66`). The repro half passed 4/4, and `shorter` exited with code 133 after printing `Fatal error: Index out of range`.
2. After the fix (`expectedIDs.indices.first(where:)`), second run of the same zsh script: 6/6 checks passed (selftest 11/11, repro 4/4, `shorter` exit code 133).
3. Third run, the portable bash version above (`xcrun` path): 6/6 checks passed (selftest 11/11, repro 4/4; bash reported `Trace/BPT trap: 5`, exit code 133).

The trap was observed only on macOS with `-Onone`. The Linux exit code will differ, so the script checks for a non-zero exit plus the message.
