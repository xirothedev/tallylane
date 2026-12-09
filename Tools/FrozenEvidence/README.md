# Frozen benchmark evidence checks

`verify-frozen.sh` checks, read-only, that frozen Foundation Models evidence is unchanged:

- `Benchmarks/FoundationModels/v0001-2026-12-08/SHA256SUMS` and `v0002-2026-12-08/SHA256SUMS` (paths relative to each directory);
- `Tools/TallylaneAFMEvaluation/{ClassificationV2,Holdout,InjectionPairs}/FROZEN.txt` (header line, then paths relative to the repository root);
- every path between `FROZEN-EVIDENCE-EXCLUSIONS-BEGIN` and `-END` in `.swiftlint.yml` is an exact file listed in one of those manifests. A directory or a non-frozen file fails the check.

## What a passing check means

A pass means the files match the manifests **committed in the same tree**. It is an integrity and consistency check against accidental or unreviewed edits. It is not proof against someone who changes both a file and its manifest in one commit, and it is not a cryptographic authenticity guarantee: the manifests are unsigned, and SHA-256 here only detects that bytes differ. To detect a coordinated change, review diffs to `SHA256SUMS`, `FROZEN.txt` and the frozen files themselves, or compare against a trusted earlier commit (for example `git diff <trusted-sha> -- Benchmarks/FoundationModels/v0002-2026-12-08`).

## CI

CI runs it in the `frozen-evidence` job. The job runs only when `.github/workflows/ci.yml` runs: on pushes to `main`, on pull requests whose **base is `main`**, and on manual `workflow_dispatch`. A stacked pull request whose base is another branch (for example `stack/…`) does not trigger this workflow, so none of its jobs run there, including this one. Run the script locally, or dispatch the workflow on the branch, for stacked pull requests.

Run it from the repository root: `Tools/FrozenEvidence/verify-frozen.sh`. It uses `sha256sum` if present, otherwise `shasum -a 256`.

`test-verify-frozen.sh` runs eight offline cases on a temporary copy: an unchanged copy passes; editing either `V2Scoring.swift`, editing a v0001 file, or deleting a frozen file fails; excluding a non-frozen file or a whole directory fails.

## Why exclude instead of fix

The two `V2Scoring.swift` files that fail SwiftLint `for_where` are hashed in `ClassificationV2/FROZEN.txt` and in v0002 `SHA256SUMS`. Editing either one, including adding a `swiftlint:disable` comment, breaks the record that the v0002 run used those exact sources. Excluding them by exact path keeps lint on all live code. The exclusion list is guarded, so it cannot grow to cover unfrozen code without failing CI.

Alternatives considered:

| Option | Effect |
| --- | --- |
| Edit the files to satisfy lint, then re-hash | rewrites historic evidence; rejected |
| Inline `swiftlint:disable` | also changes the hashed bytes; rejected |
| Disable `for_where` globally | weakens lint for live code; rejected |
| Exclude all of `Benchmarks/**/source-snapshot` and frozen `Tools/` folders | simpler to maintain, but hides future violations in files that are not hashed; not chosen |
| Exact-file exclusion plus hash check (chosen) | each new frozen violation must be listed by hand, and only if it is already checksummed |
