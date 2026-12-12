# Memory lifecycle: generated, editable, forgettable, never silently suppressed

Memory is generated automatically from conversations and stays user-editable
([ADR 0012](0012-automatic-editable-memory.md)). This ADR settles what its controls mean.
Recorded on 2026-12-12 from the principles already in PRODUCT.md and the
[memory evidence research](../research/proactive-agent-memory-evidence.md).

- **Pause remembering** stops new generation and retrieval. It keeps existing entries until
  the user deletes them.
- **Edit** confirms an entry. Its origin stays, so a model inference is still distinguishable from
  user-confirmed content.
- **Forget** deletes an entry and reports whether the remaining sources could regenerate it. No
  suppression record is stored. To stop regeneration the user must also delete or edit the
  source conversation.
- **Delete a conversation with memory** deletes the entries derived from it and keeps entries with
  independent sources. **Delete history only** keeps memory, with a disclosure before confirmation.
- **Dreaming consolidation** merges exact duplicates deterministically. Contradictions are never
  overwritten; they stay for review.
- **Sync**: memory is included in account sync, decided by the owner on 2026-12-12. It stays
  subject to the existing sync gates: provider authorization, privacy review, and deletion
  propagation. Nothing is uploaded silently, and a local-only install keeps working.
- **Model review**: a dreaming model may propose merges and contradictions. The app applies only a
  merge that does not remove a user-confirmed entry, and it reports contradictions instead of
  overwriting either memory.

## Considered options

- **Store a "do not remember" suppression record**: rejected. It would keep the forgotten content
  as hidden negative data.
- **Delete all memory whenever any conversation is deleted**: rejected. It loses memory that an
  independent source supports.
- **Let memory follow Chat sync automatically**: rejected. Consent is not inferred from another
  switch.
- **Merge near-duplicates automatically during dreaming**: rejected. Different wording can carry a
  contradiction, and a model inference must not silently replace a user-confirmed rule.

## Consequences

- Settings need two separate actions: pause remembering, and delete all memory.
- The forget flow must explain regeneration instead of claiming permanent deletion.
- Sync of memory is a product decision, but its implementation, conflict handling and deletion
  propagation still require design and verification. Local storage, provider-managed backup and
  sync keep separate scopes.
