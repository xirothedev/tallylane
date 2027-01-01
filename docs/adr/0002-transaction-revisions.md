# Retain transaction revisions and source provenance

Transactions may be imported repeatedly, corrected by the user, or used as evidence in older results. Store a revision history for each transaction and retain source relationships when an ambiguous manual duplicate overwrites an existing transaction, rather than replacing the record without a trace or treating revisions as new spending. This supports review and explains historical results, at the cost of storing sensitive prior values and requiring explicit deletion and stale-source handling. The user may delete a transaction's history; unavailable or changed sources must not be represented as current evidence.

## Deletion decision

For manual transactions the server now keeps up to 50 earlier versions, and deleting one erases the row, its history and any link pointing at it. No tombstone remains ([ADR 0029](0029-require-sign-in-and-network.md)).

The owner chose **delete all** when deleting a transaction and its history: remove its associated source-event snapshots, source identities, fingerprints or hashes, and possible-match links in the same atomic operation where possible. A previously deleted source event may therefore be imported again; do not promise replay prevention after its identifying information has been erased. Logical database deletion is not a guarantee of physical removal from SQLite pages or sidecars, device backups, or external copies.

The current repository retains a random transaction UUID tombstone only to represent deleted citations; it must not retain source identity or recreate the deleted data. Committed source-event provenance and possible-match decision links do not yet exist, so the full delete-all decision still requires an atomic implementation and rollback/reimport tests before it can be claimed. If a retained tombstone proves incompatible with this decision or cannot truthfully represent citations, seek an owner decision before changing it.

### Independent pending input

The owner approved a narrow exception for a separate incoming event awaiting duplicate review: deleting a candidate removes that candidate's links, but keeps the independent pending event and its other candidate links. If the last candidate is removed, the input remains pending for explicit review; it is not automatically recorded or declared unique. The pending event may contain similar sensitive source content, so users must be told that deleting the transaction does not erase the independent input; they may review or separately remove that input. Removing database rows does not establish physical deletion from sidecars, backups, or external copies.

A DEBUG-only synthetic adapter tests this exception with pending review snapshots and candidate links. It does not supply the required user notice or a real Inbox, and does not make a decision about shared committed source events.
