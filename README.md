# Tallylane

A personal finance assistant for iPhone and iPad: combines spending from multiple sources, analyzes it on device, and suggests tasks or automations supported by evidence. A Mac app is planned for a later milestone.

**Status:** a SwiftUI scaffold builds and has navigation/localization smoke tests on iPhone and iPad simulators. The API and iOS domain seams include Server account data, SePay connection/transaction fetch, a durable GRDB Server cache, and modeled Bank Hub flag states with local API/simulator tests; most screens remain prototype placeholders and no real-device tests or real SePay/bank calls have been run.

## Direction

Tallylane serves people who do not use MoMo, whose banks lack suitable analysis tools, or whose spending spans multiple accounts and sources. The primary automated path is a user-owned SePay webhook (configured by the user in SePay) received by Tallylane server; users can also provide data manually, through shared screenshots, files, or Shortcuts. Chat handles requests and conversations; Inbox receives proactive information with sources; the Work (Công việc) view brings Tasks and Automations together.

Electricity bills, rent, and fee reminders are examples of automation content. The model can identify a need or receive a request through chat, create a draft, and send it to Inbox for user approval before activation.

## Start here

| Document | When to read it |
| --- | --- |
| [PRODUCT.md](PRODUCT.md) | Target users, approved behavior, and acceptance criteria |
| [GLOSSARY.md](GLOSSARY.md) | Domain vocabulary and distinctions between concepts |
| [docs/design/README.md](docs/design/README.md) | Screen structure, design references, and prototype criteria |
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
- Initial deployment target: iOS and iPadOS 27. macOS follows in a later milestone; its deployment target is not yet chosen.
- Repository and issue tracker: [xirothedev/tallylane](https://github.com/xirothedev/tallylane), private.

Financial processing and AI run on device. The Tallylane server is the source of truth for account/transaction data; the app requires network access and keeps only a durable GRDB Server cache (no offline mode). The earlier iCloud sync direction is superseded ([ADR 0026](docs/adr/0026-server-first-account-data-and-bank-hub.md)); Bank Hub is modeled behind a default-off unverified flag. V1 does not connect directly to banks, move money, use cloud LLMs, recommend financial products, or run remotely downloaded code. A verified, user-initiated handoff to a financial app may be offered without Tallylane performing the payment.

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

## Build and test

Open `apps/ios/Tallylane.xcodeproj` and select the `Tallylane` scheme and an iOS 27 simulator. For a resource-conserving simulator build, run from the repository root:

```sh
xcodebuild -project apps/ios/Tallylane.xcodeproj -scheme Tallylane \
  -configuration Debug -sdk iphonesimulator27.0 \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath DerivedData/iPhone \
  -jobs 1 -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO build
```

Run tests sequentially on one installed simulator at a time; reuse the corresponding `DerivedData` when possible. Simulator builds do not require a signing team with the override shown. A physical device requires an appropriate signing configuration and remains unverified. Debug builds configure authenticated Server calls with `TALLYLANE_SERVER_API_BASE_URL` (or `UserDefaults` key `serverAPI.baseURL`) and `TALLYLANE_SERVER_TEST_ACCESS_TOKEN`; legacy `TALLYLANE_API_BASE_URL`, `cloudAutomation.baseURL`, and `TALLYLANE_TEST_ACCESS_TOKEN` remain compatibility fallbacks. Release builds stay unconfigured until App sign-in ships. See [device findings](docs/DEVICE-FINDINGS.md) for the observed scaffold results and [TODO.md](TODO.md) for remaining milestones.

### Git hooks

Enable the committed hooks once per clone:

```sh
./Tools/install-hooks.sh
```

This sets `core.hooksPath` to `.githooks`:

- `pre-commit` runs fast checks on staged files: Swift Format and SwiftLint for Swift, ShellCheck for shell scripts, actionlint when workflows change, and a guard against conflict markers or whitespace errors.
- `commit-msg` enforces Conventional Commits, matching the PR title hygiene check.
- `pre-push` runs the full fast checks over the repository (SwiftLint, Swift Format, actionlint, ShellCheck). It does not build or run tests; CI covers those.

A hook stops with an install hint when a required tool is missing. Use `git commit --no-verify` or `git push --no-verify` to bypass a hook.
### Containers

`apps/api/Dockerfile` builds the NestJS API on Bun and `apps/web/Dockerfile` builds the static Next export served by nginx; both are multi-stage, run as non-root, and pin their base images by digest. Build from the repository root:

```sh
docker build -f apps/api/Dockerfile -t tallylane-api .
docker build -f apps/web/Dockerfile -t tallylane-web .
```

`docker-compose.yml` runs PostgreSQL, applies the Prisma migrations, and starts the API on http://localhost:3201 and the web export on http://localhost:8080:

```sh
docker compose up --build
```

The API image serves `/health` (liveness) and `/ready` (database readiness), and reads the same environment variables as a local run; `DATABASE_URL` is required.

### Portable prototype checks

`apps/ios/Package.swift` defines `TallylanePrototype`, the fixture-backed, session-only
prototype state used by the iOS app. It is not the financial domain layer and
cannot schedule, persist data, or run a model. Its existing unit tests can run on
macOS or Linux, independently of the app bundle:

```sh
swift test --jobs 1
```

On a trusted Linux machine with Docker, run the portable prototype and
source-catalog checks from a current checkout (the script pulls the pinned image
from `Tools/ci-images.env` when it is missing):

```sh
./Tools/test-linux.sh
```

The script mounts only the required sources read-only and limits CPU and memory;
it reuses build and SwiftPM caches from `~/.cache/tallylane` (or
`$XDG_CACHE_HOME/tallylane`) and does not register a runner or update a remote
checkout. The Swift 6.4.3 Linux image, pinned in `Tools/ci-images.env`, matches
the Mac's Swift 6.4 toolchain line. Containers do not make untrusted
pull-request code safe on a self-hosted machine with access to sensitive
services. Linux results do not replace app-bundle localization, simulator UI,
or physical-device tests. See [portable catalog checks](Tools/PortableChecks/README.md).

### Xcode MCP for OpenCode

Project-local `opencode.jsonc` configures Apple's `xcrun mcpbridge` as `xcode`; no separate third-party simulator server is configured. Apple documents the [external-agent setup](https://developer.apple.com/documentation/xcode/giving-external-agents-access-to-xcode). Xcode may require enabling **Settings → Intelligence → Model Context Protocol → Allow external agents to use Xcode tools**, opening the project, and approving the agent and folder. Connection and approval are machine/user-specific.

On the development machine, OpenCode connected and listed the Tallylane scheme and iPhone/iPad run destinations on 2026-12-04. The server advertises simulator interaction and screenshot tools, but those actions were not tested during setup. Do not launch another simulator while a worker is using one. The MCP build action does not expose a job limit in its current tool signature; use the resource-limited `xcodebuild` command above when building until an equivalent cap is verified.

Kiro also has a project-local Apple bridge in `.kiro/settings/mcp.json`. After the owner approved Kiro in Xcode, a supervised Kiro session opened this project and listed its scheme and simulator destinations; Kiro has not yet used the MCP to build or run the app. The prototype was separately exercised through OpenCode's Apple simulator interaction tools. MCP access can act on the approved project; project-local configuration is not a security sandbox.
