# Swift workflow candidates for the Citation harness

Research date: 2026-12-09. [V-doc] means source inspected, not independently verified behavior.
This is a preliminary dependency screen, not approval to install a package, transmit data, or
change production behavior. No model call, package installation, build, security audit, or device
test was performed. See [Foundation Models harness evidence](foundation-models-harness-evidence-2026-12-09.md)
for the financial safety boundaries and research basis.

## Candidates

| Candidate and source snapshot | What its authors describe [V-doc] | Initial relevance and limits [I]/[U] |
| --- | --- | --- |
| [Square Workflow Swift, commit 9058f15](https://github.com/square/workflow-swift/tree/9058f15b8dee2fdc90187b98abdb0b500c40f325) | Apache-2.0; composable state machines and UI navigation. The [README](https://github.com/square/workflow-swift/blob/9058f15b8dee2fdc90187b98abdb0b500c40f325/README.md) lists iOS 17.1 and macOS 14 minimums. The [manifest](https://github.com/square/workflow-swift/blob/9058f15b8dee2fdc90187b98abdb0b500c40f325/Package.swift) declares several package dependencies and multiple products; the actual selected-target dependency graph was not verified. | Actively updated in the inspected GitHub metadata. Primarily documented as UI/application state management, not proven to add claim-to-source validation, deterministic arithmetic, financial authorization, or prompt-injection defense. Platform build compatibility, full dependency security, privacy, and local-only data handling are unverified. |
| [State Machine, commit 52c945e](https://github.com/kylehughes/swift-state-machine/tree/52c945e4cce5ea1e21c203d6a26de256b15e2d9d) | MIT; its [README](https://github.com/kylehughes/swift-state-machine/blob/52c945e4cce5ea1e21c203d6a26de256b15e2d9d/README.md) describes phase-typed graphs, async work and stale-result handling; it lists Swift 6.4, iOS 16 and macOS 13 requirements for its core package. | Conceptually relevant to explicit lifecycle and stale responses. Small project (nine stars when inspected); maintenance resilience, implementation correctness, security, actual platform compatibility, local-only data handling and dependency graph remain unverified. A stale-response mechanism alone does not prove record-version or citation correctness. |

## Decision boundary

[I] Do not install either package solely because a graph is desired. Compare the actual candidate
against the bounded harness and deterministic validator on the same synthetic dev tasks, including
failure paths, stale data, resource cost and maintenance burden. The project requires evaluating
suitable maintained dependencies before custom implementation; this screen is not a completed
selection or security/license review. Any adoption still needs target-specific build verification,
dependency and license review, privacy review, and tests of the actual code.

## Source and lookup limitations

The GitHub repository metadata and README/manifest were inspected on 2026-12-09; activity, stars
and default-branch content can change. Context7 resolution returned Kotlin Workflow rather than
Workflow Swift and generic Swift rather than the State Machine package. Thus Context7's
package-specific docs were not available for either candidate; no package APIs were verified here.
Firecrawl Alexandria search returned HTTP 405, so GitHub's original repository data was used.
No exhaustive package search, independent security analysis, or project integration test was done.
