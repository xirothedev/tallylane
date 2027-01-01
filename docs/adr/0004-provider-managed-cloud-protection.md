# Use provider-managed protection and recovery for cloud sync

> **Status: Superseded for account data by [ADR 0026](0026-server-first-account-data-and-bank-hub.md)** (2026-12-30): provider-managed iCloud/Google Drive sync described below is historical for account data. No provider-managed protection or end-to-end-encryption claim applies to Server account data.

This decision applies to iCloud and Google Drive. [ADR 0016](0016-opt-in-tallylane-hosted-encrypted-sync.md) defines the separate protection and recovery policy for opt-in Tallylane-hosted sync.

The owner originally required app-level end-to-end encryption of financial data, Chat, and memory before cloud upload, with recovery through a trusted device or a user-held recovery key, to avoid giving support access to plaintext. The owner has reversed that requirement and selected the storage provider's managed protection and recovery instead, using iCloud or Google Drive with one user-selected primary provider and no custom key-management UI. This accepts dependence on the provider's account security, recovery, metadata handling, and access model in exchange for avoiding user-managed keys and the total-loss risk when every trusted device and key is lost; it does not authorize an end-to-end-encryption or provider-access claim without verification. Sync passes data through provider infrastructure, and provider-managed protection is not the same as the earlier end-to-end-encryption requirement. Local and offline usability, actual provider authorization, data isolation, privacy and security review, normal permission and privacy disclosures, and verified deletion and restore behavior remain required. Provider encryption behavior, account recovery, metadata exposure, backups, and cross-border handling are unverified. See [PRODUCT.md](../../PRODUCT.md) and [COMPLIANCE.md](../../COMPLIANCE.md).

## Considered options

- **Keep app-level end-to-end encryption with user-held recovery keys:** strongest against provider access, but requires custom key management and risks unrecoverable data after losing all trusted devices and the key.
- **Client-side encryption over provider storage with managed identity:** reduces what the provider can read, but still needs a key-recovery design and was not selected.
- **Provider-managed protection and recovery (selected):** less custom cryptography and simpler recovery, at the cost of trusting the provider's protection, account recovery, and metadata handling; actual properties require verification.

## Consequences

The earlier requirement remains historical context in [PRODUCT.md](../../PRODUCT.md), not current policy. Do not remove local/offline use or the privacy, permission, and isolation requirements because the protection model changed.
