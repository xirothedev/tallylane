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

`test-repetition-comparison.sh` makes two `swiftc` compiles, so it needs an approved resource slot:

1. `selftest/main.swift`: 11 synthetic checks of the table above (invented ids such as `s1`, `s4`, `s9`).
2. `repro-frozen-differingIDs/main.swift`: built against the **unchanged** frozen `ClassificationV2/V2Cases.swift` and `V2Scoring.swift`. It expects `order: []` (a real disagreement hidden), `longer: []` (extra case ignored), and a non-zero exit with *Index out of range* for `shorter` (`-Onone`; with `-Ounchecked` the bounds check is removed and the behavior is undefined).

Status on 2026-12-09: **not compiled, not run**. Only static checks ran: SwiftLint 0.65.1 `--strict` reports no violations for these files. The expected trap message follows from Swift's `Array` subscript bounds check and has not been observed.
