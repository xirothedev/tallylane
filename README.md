# Tallylane

A personal finance assistant for iPhone: combines spending from multiple sources, analyzes it on device, and suggests tasks or automations supported by evidence.

**Status:** the project owner approved this context set on 2026-12-04. There is no Swift code, Xcode project, build, or device test result yet.

## Direction

Tallylane serves people who do not use MoMo, whose banks lack suitable analysis tools, or whose spending spans multiple accounts and sources. Users provide data manually, through files, or through Shortcuts. Chat handles requests and conversations; Inbox receives proactive information with sources; the Work (Công việc) view brings Tasks and Automations together.

Electricity bills, rent, and fee reminders are examples of automation content. The model can identify a need or receive a request through chat, create a draft, and send it to Inbox for user approval before activation.

## Start here

| Document | When to read it |
| --- | --- |
| [PRODUCT.md](PRODUCT.md) | Target users, approved behavior, and acceptance criteria |
| [GLOSSARY.md](GLOSSARY.md) | Domain vocabulary and distinctions between concepts |
| [DESIGN.md](DESIGN.md) | Screen structure and three reference images |
| [ARCHITECTURE.md](ARCHITECTURE.md) | AI orchestration, utilities, data, and the automation lifecycle |
| [COMPLIANCE.md](COMPLIANCE.md) | Product, data, and source boundaries; verification before release |
| [TODO.md](TODO.md) | Implementation order and open decisions |
| [docs/DEVICE-FINDINGS.md](docs/DEVICE-FINDINGS.md) | Recording SDK checks and real-device findings |
| [docs/research/references.md](docs/research/references.md) | Apple, MoMo, OpenCode v2, and original research sources |
| [AGENTS.md](AGENTS.md) | Entry point for agents working in this repository |

## Name and scope

- App and technical name: **Tallylane**; project slug: `tallylane`.
- Initial market: Vietnam; product UI copy is Vietnamese-first, with English localization prepared for international markets.
- Project and engineering documentation is written in English; the original research is preserved unchanged.
- Initial currency: VND. Present totals for different currencies separately until conversion rules have been confirmed.
- Platform target from the research: iOS 27; verify the Xcode version and API capabilities when coding begins.
- Repository and issue tracker: [xirothedev/tallylane](https://github.com/xirothedev/tallylane), private.

Financial processing and AI run on device. iCloud sync is opt-in. V1 does not connect directly to banks, move money, use cloud LLMs, recommend financial products, or run remotely downloaded code.

## Sources and evidence levels

| Tag | Meaning |
| --- | --- |
| [V] | Primary source opened; read the accompanying description of the verification scope |
| [S] | Secondary source; cross-check before relying on it for release |
| [I] | Inference or design choice |
| [H] | Hypothesis, price, or threshold requiring evaluation |
| [U] | Unverified, missing evidence, or conflicting evidence |

Approved product decisions are recorded separately in [PRODUCT.md](PRODUCT.md). A [V] tag on API documentation does not mean that code has compiled or behavior has been tested on an iPhone.

The original research prompt is preserved [unchanged](docs/research/ios-finance-habit-app-scaffold-prompt.md). When an earlier design proposal differs from current decisions, use PRODUCT.md for the behavior to build; preserve the tags and sources of research findings.

## Next development step

Complete the SDK and device spike in [TODO.md](TODO.md) before creating the app scaffold. Build and test commands will be added after the toolchain is selected and verified. Current checks can cover documentation integrity, references, and repository configuration; there is no app test suite to run yet.
