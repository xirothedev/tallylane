# Evidence: one conversation and bounded model context

> **Later product change:** Chat is now intended to be account-bound rather
> than device-bound, and the owner requests default account-wide sync subject
> to authorization and privacy review. References below to the earlier
> device-bound and optional-sync design are historical; see `PRODUCT.md`.

Research date: 2026-12-07. This note is research, not an implementation or a
product decision. It concerns a single continuous, device-bound Chat and how to
avoid putting the whole conversation into every model request.

**Evidence labels:** [V-doc] means an Apple primary source was read; [V-SDK]
means a declaration was inspected in the local SDK, not executed; [I] is a
design inference; [H] is a hypothesis to evaluate; [U] is unknown or untested.
No real financial or user data was sent to any research service.

## Short answer

One visible conversation does **not** require one permanent model session or
the full Chat history in every model request [I]. Keep the user-visible record
separate from the smaller, replaceable working context used for inference. A
bounded recent segment, carefully labeled summaries, and relevant authorized
source retrieval are candidate techniques. These techniques can lose detail or
retrieve the wrong information and need evaluation [I]/[H].

An active Foundation Models session keeps prior interactions in its transcript.
Apple describes a key-value (KV) cache that can reuse a stable prefix, so the
app need not manually resend the complete transcript on each call. This is a
latency optimization, **not** unlimited memory: the accumulated session still
occupies the context window. Cache behavior depends on the model provider and
is not guaranteed to survive a new session [V-doc]. [WWDC25: Meet the
Foundation Models framework](https://developer.apple.com/videos/play/wwdc2025/286/),
[Apple: Optimizing key-value caching](https://developer.apple.com/documentation/foundationmodels/optimizing-key-value-caching-in-language-model-sessions).

## Product and privacy constraints

- [PRODUCT.md](../../PRODUCT.md#one-conversation) specifies one continuous
  Chat, locally stored and deletable, without new/old thread controls. Chat
  deletion must not delete Transactions, Work items, or confirmed decisions.
  The interaction between device-bound Chat and earlier separately opt-in Chat
  sync remains undecided. Resetting an internal model session must not be
  presented as deleting or starting a new visible conversation [I].
- [ARCHITECTURE.md](../../ARCHITECTURE.md#foundation-models-and-utilities)
  keeps model suggestions separate from deterministic calculation, source
  checks, and user approvals. It requires limited, authorized input and
  treats imported or quoted material as untrusted. A model cannot activate an
  Automation or confirm a financial decision merely because a summary says it
  did.
- [COMPLIANCE.md](../../COMPLIANCE.md) prefers the on-device model; PCC is a
  separate cloud path and no financial data may be sent there until the
  security, privacy, disclosure, and platform gates are resolved. The
  device-bound/sync question is not resolved by selecting an on-device model.
- [ADR 0002](../adr/0002-transaction-revisions.md) requires changed or deleted
  Transaction sources not to appear current; it also records a narrow exception
  for an independent pending duplicate-review input. Do not reinterpret that
  exception as permission to retain deleted content in Chat-derived context.

## What Apple documents

| Topic | Evidence and scope |
| --- | --- |
| Session and transcript | [V-doc] A session retains interactions as a transcript; it includes instructions, prompts, responses, tool calls, and tool outputs. Apple documents `Transcript` serialization and initializing a new `LanguageModelSession` from it. This is an available mechanism, not evidence that the framework automatically persists Chat across launches. [Transcript inspection](https://developer.apple.com/documentation/foundationmodels/inspecting-session-transcripts-and-reporting-model-feedback), [WWDC25, stateful session](https://developer.apple.com/videos/play/wwdc2025/286/). |
| Restore and caching | [V-doc] Apple says a session restored from a saved transcript starts without a KV cache: the first response or prewarm reprocesses the restored transcript. A stable prefix and appended entries are cache-friendly; editing earlier context or changing instructions/tools can invalidate later cached values. Provider management and actual performance vary. Saving the full transcript and restoring it does not bypass its token limit. [KV caching](https://developer.apple.com/documentation/foundationmodels/optimizing-key-value-caching-in-language-model-sessions). |
| Context budget | [V-doc] Apple's current on-device guidance states **4,096 tokens per session** for its on-device foundation model. Instructions, prompt and response history, tool definitions/arguments/results, and generated-type schemas share the budget. This figure is not a universal limit for other models or a promise for every future OS. Reserve space for the next input, tool output, and response [I]. [Managing the context window](https://developer.apple.com/documentation/foundationmodels/managing-the-context-window), [TN3193](https://developer.apple.com/documentation/technotes/tn3193-managing-the-on-device-foundation-model-s-context-window). |
| Vietnamese and measurement | [V-doc] Apple's newer context guide gives approximately one character per token as a general heuristic for Vietnamese, unlike the older project's inherited note that the ratio was not stated. It is not a sizing guarantee: measure representative, synthetic Vietnamese inputs, schemas, tool output, and responses with `tokenCount(for:)` and Instruments; actual model/OS behavior remains [U-device]. [Managing the context window](https://developer.apple.com/documentation/foundationmodels/managing-the-context-window), [WWDC26: What's new](https://developer.apple.com/videos/play/wwdc2026/241/). |
| Overflow and compaction | [V-doc] Apple says open-ended sessions can exceed the limit; its context guide says to create a new session, carrying only necessary state or selected entries, then retry. Its newer transcript guide also documents in-place transcript trimming **before** the limit, and its KV guide describes history-property compaction. The sources differ in how they describe post-overflow recovery; prefer treating a fresh, bounded session as the conservative recovery path until actual behavior is tested [I]/[U-device]. Apple’s first-and-last-entry example is illustrative, not a safe policy for financial history or tool-call sequences. [Context management](https://developer.apple.com/documentation/foundationmodels/managing-the-context-window), [transcript inspection](https://developer.apple.com/documentation/foundationmodels/inspecting-session-transcripts-and-reporting-model-feedback), [KV caching](https://developer.apple.com/documentation/foundationmodels/optimizing-key-value-caching-in-language-model-sessions). |
| Tool calling | [V-doc] The model can choose to invoke app tools, and the framework adds tool output to the transcript. Calls can occur concurrently, including concurrent invocations of one tool. Apple recommends short definitions and roughly three to five tools as token-budget guidance, not as a hard API limit; it suggests directly fetching data when it is always required. [Tool calling](https://developer.apple.com/documentation/foundationmodels/expanding-generation-with-tool-calling), [TN3193](https://developer.apple.com/documentation/technotes/tn3193-managing-the-on-device-foundation-model-s-context-window). |
| Summaries and retrieval | [V-doc] Apple describes splitting large inputs into separate sessions, summarizing, and retrieving relevant snippets as ways to fit context. Its cache guidance warns that removing history or summarizing can lose constraints, distort decisions, cause hallucinations, or make the model repeat work. Neither method guarantees correct recall. [Context management](https://developer.apple.com/documentation/foundationmodels/managing-the-context-window), [KV caching](https://developer.apple.com/documentation/foundationmodels/optimizing-key-value-caching-in-language-model-sessions). |
| Sensitive transcript | [V-doc] Apple warns that transcripts contain prompts, responses, and tool data; inspect before storing or submitting and only capture and submit feedback with the person's knowledge and consent. On-device inference does not itself establish the app's storage, backup, logging, or deletion behavior. [Transcript inspection](https://developer.apple.com/documentation/foundationmodels/inspecting-session-transcripts-and-reporting-model-feedback). |

### Local SDK cross-check

[V-SDK] Read the public `FoundationModels.swiftinterface` in Xcode 27.0
(27A266a), iPhoneOS 27.0 SDK, `arm64e-apple-ios`. No code was compiled or run.
It declares `LanguageModelSession` transcript initialization; `Transcript`
entries for instructions, prompts, tool calls, tool outputs, and responses;
and iOS 27 reasoning entries. It declares `SystemLanguageModel.tokenCount(for:)`
overloads for prompts, instructions, tools, schemas, and transcript entries
available from iOS 26.4, as well as `contextSize`. The session transcript's
modifying accessor is available from iOS 27. The iOS 27 interface declares
`LanguageModelError.contextSizeExceeded`; the older
`LanguageModelSession.GenerationError.exceededContextWindowSize` is deprecated
at iOS 27. SDK declarations do not verify runtime behavior or guarantee that
an arbitrary trimmed tool transcript is accepted.

## Candidate context design — inference, not Apple API guarantees

1. **Separate records.** Keep the locally persisted, user-visible Chat as the
   record of what was shown; treat each model session as a temporary working
   view. Store confirmed domain decisions and ledger records in their own
   authoritative domain stores, not as conclusions extracted from model text.
   Do not persist the full framework transcript by default merely for
   convenience: it can contain hidden instructions and tool data. Its need,
   retention, protection, and versioning require a separate decision [I].
2. **Select a budgeted context.** Use stable, short instructions, the current
   request and visible attachment, a measured recent conversational segment,
   and only relevant authorized data. A local retrieval step can select older
   messages or source records on demand. If data is always required, fetch it
   in code rather than assuming the model will choose a tool. Account for
   instructions, schemas, tool definitions/results, and output headroom; do
   not use a fixed message count as a token guarantee [I].
3. **Carry forward only useful state.** At a safe boundary before the budget is
   exhausted, replace the internal session or compact its working context.
   Consider a short, explicitly derived summary with source IDs, versions,
   dates, uncertainty, and unresolved questions, plus a recent segment.
   Summary content is untrusted model-generated context, not a confirmed fact,
   permission, calculation, or instruction. Prefer fresh authoritative data
   for current figures and permissions. If recall is insufficient, say so or
   ask for the missing detail rather than guessing [I].
4. **Keep action boundaries in code.** Treat retrieved text, tool outputs,
   older Chat, and summaries as data, not authority. Check current permissions,
   inputs, source relevance, and versions at every tool execution. Perform
   financial calculations deterministically; retain explicit approval gates.
   Concurrency and retries require idempotency and duplicate prevention for
   side effects. Do not replay a partially completed action blindly after an
   overflow or other error [I].
5. **Budget and recover.** Measure before the window fills; compact in a batch
   at a natural boundary rather than rewriting old history on every turn, as
   Apple's caching guidance recommends. If the pending request or necessary
   tool output still cannot fit, reduce or split the task, or report the limit.
   Keep the visible user request and any unsent input intact. A retry needs
   explicit handling of partial output and completed tool side effects [I].

These are general system patterns applied to the project, not claims about
ChatGPT, Grok, or any other proprietary product's internal design. The choice
of retrieval method, summary model, thresholds, database, index, and dependency
is not settled. Evaluate suitable maintained dependencies against platform,
license, security, local-first, and privacy requirements before building a
custom solution [I].

## Deletion, correction, and persistence consequences

[I] A small context is not automatically a private or deletion-consistent
context. Before implementing, define and test a deletion inventory and source
dependency strategy for visible Chat, saved framework transcripts, working
summaries, retrieved snippets, indexes/embeddings, caches, temporary files,
attachments, logs, exports, and any approved backup or sync copies. Retained
assistant messages may themselves quote deleted source data; provenance links
alone do not remove copied values. Clarify policy for prior visible messages
when their supporting Transaction is edited or deleted, without violating the
separate Chat and Transaction deletion decisions.

On Chat deletion, prevent old derived Chat context or an in-flight response
from repopulating the cleared conversation; cancel or reject stale work and
discard or invalidate associated derived context. Preserve Transactions, Work,
and confirmed decisions as required. On source edits or deletion, invalidate or
rebuild dependent summaries, snippets, indexes, and active-session context;
recheck source versions immediately before use. Ensure any future opt-in sync
does not restore deleted material. Atomicity, crash recovery, and concurrent
delete/generation behavior need explicit tests [I]/[U]. These are proposed
safety properties, not a claim that deletion is implemented.

Logical deletion does not establish physical erasure from database pages,
sidecars, OS-managed files, backups, or external copies. File protection,
backup inclusion, locked-device access, index lifecycle, and any OS/model
internal cache persistence require platform-specific verification. Do not claim
all copies are erased or that data never leaves the device. See
[ADR 0002](../adr/0002-transaction-revisions.md),
[Apple Data Protection classes](https://support.apple.com/guide/security/data-protection-overview-secb010e978a/web),
and the project's [data protection research](apple-data-protection-20261206.md).

## What remains unverified

- [U-device] Real-device model availability, Vietnamese quality and token
  distribution, response latency, cache reuse/invalidation, token-count
  accuracy for mixed inputs, memory/thermal behavior, and practical thresholds.
- [U-device] Resume after termination, app interruption, locked-device access,
  in-place trimming and overflow recovery, transcript/tool-call consistency,
  concurrent tools, and safe retries on the target OS and model version.
- [U] Retrieval precision/recall, long-term summary drift, prompt injection
  resistance, stale source handling, and how to represent incomplete recall.
  Evaluate with synthetic Vietnamese multi-turn cases, corrections, deleted
  sources, contradictory summaries, and missing data; do not use real finances.
- [U] Persistence technology, protection class, backup and restore behavior,
  physical-erasure claims, Chat sync policy, deletion of dependent copies, and
  crash/concurrency safety. See [DEVICE-FINDINGS.md](../DEVICE-FINDINGS.md):
  its platform inventory and prior simulator checks do not verify this feature.
- [U] PCC availability, entitlement, privacy and disclosure review, plus
  applicability of Apple's general privacy statements to this integration.
  PCC is not the on-device model and is not authorized for financial data by
  this research. [Apple PCC documentation](https://developer.apple.com/documentation/foundationmodels/adding-server-side-intelligence-with-private-cloud-compute),
  [Apple Security: PCC](https://security.apple.com/blog/private-cloud-compute/).

**Verification scope:** Primary Apple documentation and WWDC25/WWDC26 transcripts
were read; local SDK declarations were inspected. Context7 resolved Apple
Foundation Models and its documentation was queried. No product code, builds,
simulator tests, physical-device operations, or real-data experiments were run.
