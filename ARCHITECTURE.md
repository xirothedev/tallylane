# Proposed Tallylane architecture

This design document [I] follows the approved behavior in [PRODUCT.md](PRODUCT.md). There is no implementation, build, or device measurement yet. The APIs below have been checked against documentation [V] in the [references](docs/research/references.md); compilation and specific behavior on iOS 27 still need to be recorded in [DEVICE-FINDINGS](docs/DEVICE-FINDINGS.md).

## Execution boundaries

Financial data and model analysis remain on device. Use `SystemLanguageModel` for AI, checking model status and language before each relevant flow. iCloud sync is opt-in. Other connections are used only for functions the user has requested or configured, under [COMPLIANCE.md](COMPLIANCE.md).

V1 orchestration uses explicit steps, short instructions, and a finite set of utilities. The number of Swift packages is not settled. The 13-package `HF*` diagram in the research prompt is an earlier proposal, not a current scaffold requirement.

## Data and decision flow

```mermaid
flowchart TD
    Input[Manual entry / CSV / Shortcuts] --> Validate[Parse data and validate amount, flow direction]
    Validate --> Match[Match sources and confirmed choices]
    Match --> Suggest[Foundation Models structured suggestions when needed]
    Suggest --> Review[Field review and financial meaning]
    Review --> Ledger[Sufficiently supported transactions]
    Ledger --> Compute[Swift utilities calculate reports and forecasts]
    Compute --> Analyze[Model analysis and explanation with sources]
    Analyze --> Inbox[Inbox item]
    Chat[Chat request] --> Draft[Automation draft]
    Analyze --> Draft
    Draft --> Inbox
    Inbox --> Approval[User approval]
    Approval --> Automation[Active Automation]
    Automation --> Runtime[Wait for a valid execution opportunity]
    Runtime --> Run[Automation run within approved scope]
    Run --> Compute
    Inbox --> Task[Task accepted by user]
```

These are logical boundaries [I], not yet an Xcode target or module structure.

## Data import and field review

Keep the original import event, interpretation, and validated transaction separate. Record the import source, spending account if known, time, certainty of each field, and evidence links. Use the bundle identifier to identify the source app when Shortcuts provides it; each field's behavior requires device testing [S]/[U] under original prompt §3.1.

Build specific parsers only from real samples with sensitive data removed. A string with multiple numbers can contain a transaction amount, balance, or fee; the model must identify the source span, and the validator confirms the amount before recording it. Without samples, keep a stub or send the data for review; do not invent bank formats.

Duplicate detection uses source evidence, event identifiers when available, and transaction matching. The source + content + minute hash formula in original prompt §6.4 is only [H]; it does not yet address imports across CSV/Shortcuts or two identical items in the same minute. Ambiguous transactions require review rather than automatic deletion.

Internal transfers can have two sides in two spending accounts, but do not assume both sides are always available. Specify matching rules, associated fees, and refunds across periods through fixtures before using them in official figures.

## Foundation Models and utilities

Apple documentation confirms `LanguageModelSession`, structured generation with `@Generable`, instructions, and `Tool` [V-doc]. A data type matching the schema does not prove the content is correct; sources, fields, and action permissions must be validated.

| Area | Responsibility |
| --- | --- |
| Confirmed rules and choices | Reuse clear classifications before asking the model |
| Model | Suggest categories/meanings, identify behavior, draft proposals, select suitable utilities, and explain |
| Swift utilities | Read data within scope, filter, group, calculate amounts, forecast, identify recurrence patterns, and execute approved actions |
| Validator | Validate data, permissions, citations, inputs, and action scope |
| UI | Show figures from validated results, sources, and edit/approval controls |

Initial utility set [I]: read transactions within the allowed scope; total by period/category; calculate forecasts; find recurring-item candidates; draft proposals; create approved reminders; retrieve sources for a result. Bill calculation or lookup utilities are added once inputs, permissions, and sources meet the requirements.

The model has no unrestricted write access. Drafting uses permission to create proposals; activation requires evidence of user approval. The app checks permissions for each tool call. Because Apple allows concurrent tool calls [V-doc], write actions need duplicate prevention and concurrency control.

Notifications, CSV, lookup responses, and quoted content are input data. Keep them separate from app instructions and tool scope. Include only the data needed for the task in context. Use user-confirmed information and utility results for personalization; do not rely on claims that the model remembers or fine-tunes itself.

When the model is unavailable, fails, does not support the locale, or exhausts the context budget, fall back to direct controls and existing deterministic results. Do not switch to a cloud LLM. Context truncation, utilities per run, timeouts, and Vietnamese quality require measurement [U].

## Automation definitions and Automation runs

A proposed definition [I] stores a name, instructions, inputs, a condition or schedule with a time zone, permitted actions, origin, version, and approval trail. The definition is validated configuration data, not a script supplied by the model or the network.

| Definition state [I] | Meaning |
| --- | --- |
| draft | Being drafted or missing information; not running |
| awaitingApproval | Sent to Inbox for user review |
| active | Has valid configuration and user approval |
| paused | Stops creating new runs until resumed |
| archived | Kept for reference; no longer creates new runs |

Each run separately stores its scheduled time, actual time, definition version, data used, result, errors, and any reason for delay or skipping. States such as pending/running/succeeded/failed/deferred/skipped are design details [I] to check when writing the schema. Successful dispatch does not mean the model or action has completed.

Changes to the data read or actions performed require renewed approval. Implementation must further specify schedule and instruction changes, edits during execution, and pausing an ongoing run. Previous approval does not automatically authorize a new scope.

Runs and actions have duplicate-prevention keys based on the automation, version, and processing window or event. Save results before redelivering them through the UI; retries must not create duplicate transactions, Tasks, or Inbox items. Do not promise exactly-once execution from end to end without evidence.

## Background execution and scheduling

Apple describes non-streaming `respond` as more suitable for background use [V-doc]. This does not grant runtime. `BGTaskRequest.earliestBeginDate` does not guarantee a start time, and background tasks and App Intents can expire or terminate [V-doc].

| Execution opportunity | Proposed use [I] |
| --- | --- |
| Foreground | Chat, requested analysis, and processing outstanding data |
| New data from an intent | Validate input, record it safely, and analyze within permitted runtime |
| iOS grants a BGTask | Bounded work with checkpoints and expiration handling |
| User-configured Shortcuts | Invoke an approved automation; no SLA for latency or completion |
| UserNotifications | Deliver reminders with prepared content; do not start a new AI run |

Store the intended schedule, time zone, and last execution time to detect missed runs. At the next valid opportunity, process outstanding data and state its freshness. Policies for coalescing missed occurrences, expiring work that is no longer useful, time-zone changes, and rate limits must be settled before enabling automatic execution; do not blindly replay all old reminders.

The iOS 27 documentation describes `LongRunningIntent` for lengthy work, but integration, actual runtime, and locked-device behavior remain [U-SDK/device]. `BGContinuedProcessingTaskRequest` continues work the user initiated in the foreground [V-doc]; it does not replace an autonomous scheduler.

Lessons from OpenCode v2: separate definitions, triggers, state, and results; save instructions with enough context to run independently. The proposal → Inbox → approval flow and Citations are Tallylane-specific requirements. Do not carry shell/code executors or desktop assumptions of an always-running service into iOS.

## Result provenance and feedback

A Citation can point to a transaction, data scope, calculation, Automation run, or external document. Accept only sources that exist, are within the read scope, and were actually used in the result. Store enough time, version, and input information to check the calculation; rules for edited or deleted sources must be specified before beta.

The UI renders amounts from validated utility results. The model can explain them but must not create new financial figures. Observations without valid sources are held for handling or replaced with a message that evidence is insufficient.

Helpful/not-helpful feedback, category corrections, and personal rules stay on device. Persistent rules can be viewed, edited, and deleted; retroactive application requires a separate user action.

## Storage and calculations

SwiftData with a CloudKit private database is a design direction [I] from the research; model constraints have not been checked [U]. Before choosing a schema, verify defaults, optionality, migration, separation of local-only data, and synchronization of approvals.

Money uses integer minor units and an ISO currency code; VND uses đồng units [I]. Multiplication by measured quantities or exchange rates needs explicit Decimal, rounding, and overflow rules. Transaction and schedule dates retain their time zones; the default for the Vietnamese market is `Asia/Ho_Chi_Minh` [I].

Proposed domain records: transactions, spending accounts, import sources, categories, recurring items, estimates/forecasts, Automation draft/definition/run, Task/Suggested task, Inbox item, Citation, and feedback. These are responsibility groups, not a confirmed schema.

For forecasts, the calculator returns actual/remaining components and the relationships needed to remove double counting. Provenance can combine multiple inputs; do not force a figure derived from several sources into a single label that loses its supporting evidence.

## Boundaries to isolate and verify

| Capability | Proposed boundary | Before real use |
| --- | --- | --- |
| On-device model | Model client by task | Availability, locale, schema, tokens, errors, and background use |
| Clock and time zones | Time provider for scheduling | Month end, time-zone changes, missed schedules |
| Notifications/Calendar/Alarm | Planning and platform adapters | Permissions, pending limits, cancellation, and rescheduling |
| Storage/sync | Repository for the required data | SwiftData/CloudKit, locked device, retries, deletion |
| Lookup/secrets | Fetcher, data mapping, and secret store | Endpoint, rate limit, Keychain, transmitted data |
| Knowledge retrieval | Retriever and answer policy | Sources, licenses, Citations, refusals, SDK |

Create abstractions only when needed to isolate uncertain APIs or verify important behavior. Do not generate every wrapper, target, and dependency merely because it appears in the earlier prompt.

## Checks when coding begins

Prioritize evidence-based fixtures for amounts/flow direction, internal transfers, refunds, duplicate imports, field review, actual + remaining forecasts, the automation approval lifecycle, retries, and Inbox sources. Use spies to check that work stays within scope and invalid sources are not attached to results.

Evaluate the model and background execution on real devices; test money and schedules with deterministic utilities. This document does not confirm that any app tests have run.
