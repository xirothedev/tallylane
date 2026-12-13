# Tallylane owns App account identity and sign-in links

Tallylane owns the canonical App account ID, the Original sign-in method, and decisions about which verified provider subjects can sign into that account. Apple and Google establish control of their own identities. Matching email addresses have no effect on account resolution. This gives Tallylane one place to enforce original-method approval, even if a managed provider uses a different account-linking policy.

A managed service or library can provide verified identity proofs if it passes the [managed identity acceptance contract](../research/managed-identity-acceptance.md). Keeping account bindings in Tallylane requires durable, transactional enforcement and session revocation when a binding or account changes. The first implementation target is synthetic local verification. Provider and deployment approvals remain separate.
