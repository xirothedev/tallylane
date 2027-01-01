# Offer optional Tallylane-hosted encrypted sync

> **Status: Superseded for account data by [ADR 0026](0026-server-first-account-data-and-bank-hub.md)** (2026-12-30): the Tallylane server is the source of truth for account-scoped Work, Inbox, Chat, Automation, Memory, and Artifact records, with a network-required client and a **Server cache** only. The optional client-encrypted hosted sync direction below is historical and not current product direction; no real-data encryption claim is authorized.

Tallylane-hosted sync is a third primary destination alongside iCloud and Google Drive. Users explicitly enable it, and an App account has one active sync destination at a time. The first hosted slice covers Transactions and Spending accounts, beginning with synthetic data. Tallylane stores ciphertext and the minimum metadata needed to coordinate sync. Trusted devices and user-held recovery material control the data keys, which limits service access to content and makes recovery depend on access to a device or the recovery material.

Confirmed App account deletion immediately ends access and fences sync writes. Tallylane purges its controlled copies as soon as practical and within 30 calendar days of confirmation. This includes object versions and backups. A restored backup must honor completed deletions before it can serve data. Track external provider, offline device and system backup outcomes separately from Tallylane's purge status.

Start by verifying user-held recovery material on a clean second device, then add trusted-device enrollment before accepting real data. During a destination change, the existing destination stays active until transfer is verified and the user confirms the switch. The user separately chooses whether to delete the previous remote copy and can see pending or failed cleanup.

Retain a minimal, restricted deletion record while a restorable backup could reintroduce deleted data. Define its fields, access permissions and expiry before staging. Exclude financial content and provider credentials.

[ADR 0004](0004-provider-managed-cloud-protection.md) governs iCloud and Google Drive. Hosted sync requires verification of key recovery, destination changes, offline conflict handling, and the purge deadline before any real data is accepted. See the [API plan](../plans/nestjs-api.md).
