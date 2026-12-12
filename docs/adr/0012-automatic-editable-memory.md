# Generate memory automatically and keep it user-editable

Memory and dreaming run without a user request: the system derives memory from conversations, and dreaming consolidates it opportunistically. The user can inspect, edit, disable, or delete a generated entry. The owner decided this on 2026-12-12; it settles the "automatic or user-authored" question, not retention or sync.

## Considered options

- **User-authored memory only**: rejected. It puts the burden on the user and loses context that the agent already observed.
- **Generated memory with a review gate before use**: not chosen. The owner wants memory available automatically and editable afterwards.
- **Fully automatic with no controls**: rejected. PRODUCT requires view, edit, delete, and disable controls, and model inferences stay distinguishable from confirmed information.

## Consequences

- A generated entry keeps its origin. It is marked confirmed only when the user edits or confirms it, and editing does not erase provenance.
- A memory never grants approval or establishes a financial fact.
- Consolidation is deterministic where possible (exact duplicates); contradictions need review and are never silently overwritten.
- Retention and deletion semantics are in [ADR 0013](0013-memory-lifecycle.md). The owner decided
  on 2026-12-12 that memory is included in account sync, subject to its provider authorization,
  privacy review, and deletion-propagation gates.
