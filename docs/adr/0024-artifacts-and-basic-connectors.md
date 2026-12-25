# Expand Documents into Artifacts and add basic server-backed connectors

Decided on 2026-12-25. The owner wants the Documents feature renamed and expanded to **Artifacts** as the umbrella term, with Document as one small kind beside sheets, slides, charts, and images. Artifacts support the detailed layout shown in the Claude Duet references (multiple tabs, collapsible summary, title/date/author metadata, share/export sheet, comments, version history, and a bottom request-changes composer), attached to messages or Agent threads and openable through deep links. Layout and interaction patterns are borrowed; Tallylane's color tokens, spacing, padding, and typography remain authoritative.

The owner also wants basic **connectors**, **skills**, and **file** support in the same plan, kept small: linking Google services and MCP servers such as Context7, with link/authorization calls routed through the Tallylane API server rather than embedded credentials. This is not a marketplace or a general connector platform. External calls remain subject to explicit user authorization, scope checks, and the privacy/security gates in [COMPLIANCE.md](../../COMPLIANCE.md); no bank connection or third-party LLM claim is created by this decision. [Plan](../plans/agent-threads-artifacts-refactor.md) · [Glossary](../../GLOSSARY.md)

## Considered options

- **Keep Documents as a narrow notes feature**: rejected; the owner wants one Artifact model covering rich content and attachment to Agent threads.
- **Client-only mock connectors or connectors without a server boundary**: rejected; the owner asked for real linking with the server handling links.
- **Full plugin marketplace**: deferred; only basic Google services and MCP/skill links are in scope.

## Consequences

- The API, shared contracts, and iOS client need connector-link endpoints and tests before real external data is transmitted; prototype verification uses synthetic data and fakes.
- Artifact storage, access control for sharing/private links, comments, and version history need their own identity/privacy review; existing local personal-work data needs a migration or compatibility path.
- The Artifact terminology replaces Documents in the glossary, product copy, and navigation as the staged work lands.
