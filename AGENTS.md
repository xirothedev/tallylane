# Tallylane

Read [PRODUCT.md](PRODUCT.md) before changing product behavior.
Use [GLOSSARY.md](GLOSSARY.md) for domain vocabulary.

## Task-specific documentation

- For UI or displayed copy changes, read [DESIGN.md](DESIGN.md).
- For data, AI, tools, or scheduling changes, read [ARCHITECTURE.md](ARCHITECTURE.md) and the relevant ADRs.
- For privacy, data source, or financial content changes, read [COMPLIANCE.md](COMPLIANCE.md).
- For platform verification or the initial iOS scaffold, read [TODO.md](TODO.md) and [docs/DEVICE-FINDINGS.md](docs/DEVICE-FINDINGS.md).
- For research evidence, read [docs/research/references.md](docs/research/references.md) and the relevant section of the original prompt.

## Core rules

- This repository currently contains context documentation; report the actual scope of verification performed.
- Validate and calculate amounts, totals, and forecasts with deterministic code; Foundation Models suggests, classifies, and explains.
- Create Automations as drafts; users approve them before activation.
- Preserve evidence tags [V], [S], [I], [H], [U], their sources, and the limits of verification.
- When using Apple APIs, check current documentation, the SDK, and device findings; identify what remains unverified.
- Write project and engineering documentation in English. Keep product UI copy Vietnamese-first, with English localization prepared.
- Use accurate Vietnamese diacritics in user-facing copy.

## Agent skills

### Issue tracker

Track development work with GitHub Issues in `xirothedev/tallylane`. See [docs/agents/issue-tracker.md](docs/agents/issue-tracker.md).

### Triage labels

Use the five default triage labels. See [docs/agents/triage-labels.md](docs/agents/triage-labels.md).

### Domain docs

Single context: root `GLOSSARY.md` and `docs/adr/`. See [docs/agents/domain.md](docs/agents/domain.md).
