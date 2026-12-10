# Tallylane

Read [PRODUCT.md](PRODUCT.md) before changing product behavior.
Use [GLOSSARY.md](GLOSSARY.md) for domain vocabulary.

## Task-specific documentation

- For UI or displayed copy changes, read [docs/design/README.md](docs/design/README.md).
- For data, AI, tools, or scheduling changes, read [ARCHITECTURE.md](ARCHITECTURE.md) and the relevant ADRs.
- For privacy, data source, or financial content changes, read [COMPLIANCE.md](COMPLIANCE.md).
- For platform verification or the initial iOS scaffold, read [TODO.md](TODO.md) and [docs/DEVICE-FINDINGS.md](docs/DEVICE-FINDINGS.md).
- For test routing, Linux offloading, or cross-platform behavior, read [docs/agents/cross-platform-testing.md](docs/agents/cross-platform-testing.md).
- For build or test performance work, read [docs/agents/build-performance.md](docs/agents/build-performance.md).
- For research evidence, read [docs/research/references.md](docs/research/references.md) and the relevant section of the original prompt.

## Core rules

- During the MVP, evaluate existing third-party packages and libraries before building functionality from scratch; prefer a suitable, maintained dependency even when it increases app size. Check platform compatibility, license, security, and compliance with the app's local-first and privacy boundaries; use custom code when no suitable dependency exists.
- Report the actual scope of build, simulator, and real-device verification performed.
- Conserve host resources: use `Tools/ios.sh` for builds and simulator tests (it caps jobs at 1, serializes builds across worktrees, reuses `DerivedData/iPhone`, and skips documentation-only changes); never run two Xcode builds at once and avoid clean builds.
- Validate and calculate amounts, totals, and forecasts with deterministic code; Foundation Models suggests, classifies, and explains.
- Create Automations as drafts; users approve them before activation.
- Preserve evidence tags [V], [S], [I], [H], [U], their sources, and the limits of verification.
- When using Apple APIs, check current documentation, the SDK, and device findings; identify what remains unverified.
- Write project and engineering documentation in English. Keep product UI copy Vietnamese-first, with English localization prepared.
- Use accurate Vietnamese diacritics in user-facing copy.

## Reference submodules

`references/` holds upstream projects as submodules, each under its own license (see `references/README.md`). Agents may read them and adapt material into Tallylane while preserving the upstream license notice. Do not edit files inside a submodule; sync with `Tools/sync-references.sh` or the scheduled workflow.

## Grok Cloud Agents

Cloud agents (Grok Cloud Agents dashboard) run on a Linux VM; see [docs/agents/cloud-agents.md](docs/agents/cloud-agents.md) for the environment setup.

- No Xcode or iOS simulator here: you cannot build the iOS app or run simulator tests. Verify portable code with `swift test --jobs 1` from `apps/ios` and say what remains unverified.
- Run one Swift build or test at a time and reuse build products.
- Before pushing, run `swift format lint`, `swiftlint`, `actionlint`, and `shellcheck`; the enabled git hooks do this.
- Treat `references/` submodules as read-only inputs.

## Agent skills

### Issue tracker

Track development work with GitHub Issues in `xirothedev/tallylane`. See [docs/agents/issue-tracker.md](docs/agents/issue-tracker.md).

### Triage labels

Use the five default triage labels. See [docs/agents/triage-labels.md](docs/agents/triage-labels.md).

### Domain docs

Single context: root `GLOSSARY.md` and `docs/adr/`. See [docs/agents/domain.md](docs/agents/domain.md).
