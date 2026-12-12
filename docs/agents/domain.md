# Domain docs

## Before exploring the project

- Read the root `GLOSSARY.md` and use its exact terms.
- Read the ADRs in `docs/adr/` that are relevant to the work.
- If `GLOSSARY-MAP.md` is added later, read the map, then the glossaries for the relevant contexts.
- If a file does not exist, continue the work. Create a glossary or ADR only when the work establishes a term or decision.

## Current layout

Single-context: one root `GLOSSARY.md` and `docs/adr/` for architectural decisions.

## When updating

- The glossary defines domain concepts only. UI design belongs in `docs/design/README.md`, behavior in `PRODUCT.md`, and mechanisms in `ARCHITECTURE.md` or an ADR.
- Report terminology conflicts before using a different name.
- Record an ADR only for a decision that is hard to reverse, has real tradeoffs, and needs its rationale preserved for future readers.
- When a proposal conflicts with an existing ADR, identify the ADR and explain why it needs review.
