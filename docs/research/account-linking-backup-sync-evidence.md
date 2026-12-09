# Account linking, backup, and sync: evidence and open decisions

> **Later product changes:** The owner has since specified linking safeguards,
> default account-wide sync intent, a chosen primary storage destination, and
> separate opt-in backup. Earlier decision descriptions below are historical;
> see `PRODUCT.md` for the current intent and unresolved verification gates.

Research date: 2026-12-07. Scope: first-party Apple and Google documentation and the current Tallylane documents. `[V-doc]` means the cited provider documentation was inspected, not that this app, SDK, simulator, device, network, or account was tested. `[V-project]` describes repository decisions, not implemented capability. `[I]` is an engineering interpretation or option, not a provider promise or owner decision. `[U]` is unverified or undecided. No credentials, sign-ins, accounts, real data, builds, or external configuration were used. Context7 resolved and queried Apple AuthenticationServices, Google Sign-In for iOS, and Google Drive; feedback was submitted for each. Google and Apple primary pages were also read directly.

## Managed-identity compatibility check — 2026-12-08

The owner requires a proposed additional identity to remain pending until the
original method confirms it, and prohibits automatic account merging based on
email. This is a server-side authorization requirement, not merely a UI rule.
The owner subsequently chose managed-service evaluation; the resulting
[acceptance contract](managed-identity-acceptance.md) sets out the necessary
provider checks without selecting or provisioning a vendor.

- [V-doc] [Firebase Authentication's user documentation](https://firebase.google.com/docs/auth/users)
  describes automatically linking two trusted providers with the same email
  in certain cases, giving Apple followed by Google as an example. It also
  describes conditions under which a trusted provider can replace an
  untrusted provider. This conflicts with the stated product policy unless a
  provider configuration or an independently enforced architecture prevents
  every such path; neither has been demonstrated. The documentation does not
  imply every Apple/Google pair or every email will link automatically.
- [V-doc] [Supabase Auth identity documentation](https://supabase.com/docs/guides/auth/identities)
  describes automatic linking of identities with the same email, and its
  [identity linking guide](https://supabase.com/docs/guides/auth/auth-identity-linking)
  describes manual linking as beta. The reviewed documentation did not
  establish a supported hosted-project setting that disables every automatic
  email-link path. This is not proof no such configuration exists.
- [V-source, U] In upstream Supabase Auth commit
  [`10ef10789d1e`](https://github.com/supabase/auth/blob/10ef10789d1ee4fb422b448047e67e3e264c0482/internal/conf/configuration.go#L359-L405),
  an **experimental** provider-linking-domain configuration partitions some
  email-linking domains, and the corresponding
  [matching code](https://github.com/supabase/auth/blob/10ef10789d1ee4fb422b448047e67e3e264c0482/internal/models/linking.go#L65-L164)
  filters identities by domain. This is a possible research lead, not a
  validated design: hosted availability, version support, all sign-in and
  manual-link paths, original-provider confirmation, account recovery, and
  cross-device atomicity remain unverified. No service was configured.
- [V-doc] [Firebase blocking functions](https://firebase.google.com/docs/auth/extend-with-blocking-functions)
  state that linking another provider retriggers a before-sign-in function.
  The docs reviewed do not prove that this hook alone can enforce original
  provider reauthentication, prevent all direct SDK/API paths, or make linking
  atomic with Tallylane's account registry. These properties require a
  documented design, threat review and tests, not a client-side assumption.
- [I] Treat both managed systems as **unselected candidates**; do not connect,
  provision or transmit financial content to either. A separate registry or
  verified policy gate might be possible, but only if provider auto-linking,
  direct APIs, concurrency, replay and recovery are proven unable to bypass
  the owner's decision. If a candidate cannot enforce that, reject it or ask
  the owner before changing the requirement. Provider identity, storage
  authorization, sync, encryption and backup remain separate.

No provider, configuration, pricing, legal terms, account or network behavior
was tested. These observations are documentation review, not a security audit
or production recommendation. Context7 and the directly opened provider pages
were used; feedback was submitted for each documentation set.

## Decision boundary

- `[V-project]` The owner wants Apple and Google sign-in methods linkable to one existing account and proposes iCloud for Apple sign-in and Google Drive for Google sign-in. These are research inputs, **not** an approved rule that sign-in automatically selects, authorizes, or activates storage. The current product requires sync opt-in, preserves local use, gives Chat history a separate optional sync choice, and leaves storage when both identities are linked open. Memory consent and sync are undecided; propose a distinct explicit memory choice rather than treating Chat or ledger consent as memory consent. Retained source images are not synced by default. [PRODUCT](../../PRODUCT.md), [ARCHITECTURE](../../ARCHITECTURE.md), [COMPLIANCE](../../COMPLIANCE.md).
- `[V-project]` There is no default backend/account service or selected sync implementation. ADR 0003 selects GRDB for a **synthetic-only local ledger foundation**, not a cloud sync design. ADR 0002 requires revision provenance and defines deletion limits. Do not interpret the older SwiftData/CloudKit direction in ARCHITECTURE as the selected ledger technology. [ADR 0003](../adr/0003-local-ledger-storage.md), [ADR 0002](../adr/0002-transaction-revisions.md).
- `[I]` A unified app account, two identity credentials, one or more provider storage authorizations, a local dataset, and optional backup/sync are five different concepts. An app account is not a financial **Spending account**. An account-linking registry needs durable, recoverable, tamper-resistant authority across devices; a server-backed registry is one option, not an assumed requirement. A fully local/provider-hosted registry and recovery scheme is another design to evaluate, not a demonstrated secure solution `[U]`.

## Identity and storage are independent

| Layer | Evidence and consequences |
| --- | --- |
| Sign in with Apple | `[V-doc]` AuthenticationServices supplies an opaque Apple `user` identifier and a credential-state check; Apple documents handling revoked or missing authorization. It authenticates a sign-in relationship, not a grant to a particular iCloud dataset. [Apple provider](https://developer.apple.com/documentation/authenticationservices/asauthorizationappleidprovider), [Apple sign-in sample](https://developer.apple.com/documentation/authenticationservices/implementing-user-authentication-with-sign-in-with-apple). |
| Device iCloud | `[V-doc]` CloudKit separately checks whether the system can access the device's iCloud account, and advises checking again on account-change notification before private database access. Thus sign-in status and iCloud availability/account changes are distinct states; do not assume the iCloud account and Apple login represent the same person or account. [CloudKit account status](https://developer.apple.com/documentation/cloudkit/ckcontainer/accountstatus(completionhandler:)). `[U]` Verify the exact identity/account mapping and observable indicators for the selected iCloud mechanism; do not infer equality from an email address. |
| Google Sign-In | `[V-doc]` Google documents iOS sign-in and validating an ID token, including its intended audience, and using the stable `sub` rather than mutable email as the account key. A Drive authorization is a separate scope grant. [Google iOS backend authentication](https://developers.google.com/identity/sign-in/ios/backend-auth), [API access](https://developers.google.com/identity/sign-in/ios/api-access). An identity token is not a Drive access token. `[I]` |
| Google Drive | `[V-doc]` `https://www.googleapis.com/auth/drive.appdata` is Google's documented non-sensitive scope for `appDataFolder`; its contents are hidden from the Drive UI and other apps and it is separate from Drive's device-backup folder. It is a candidate application-owned snapshot store, **not** proof of automatic iOS device backup, transactional database replication, or guaranteed recovery. [Google app data folder](https://developers.google.com/workspace/drive/api/guides/appdata). Request an additional scope in context, check actual grants, and handle denial. [Google iOS API access](https://developers.google.com/identity/sign-in/ios/api-access). |
| iCloud Backup, iCloud app storage, and Drive | `[V-doc]` Ordinary iCloud device backup, CloudKit private data, iCloud Drive documents, and files uploaded by an app to Drive are different mechanisms with different account, availability, retention, and recovery behavior. The project research documents that device backup can include app data even when app sync is off; backup exclusion is system guidance rather than an absolute guarantee. [Apple file-system guidance](https://developer.apple.com/documentation/foundation/using-the-file-system-effectively), [Apple backup guidance](https://developer.apple.com/documentation/foundation/optimizing-your-app-s-data-for-icloud-backup), [existing protection evidence](apple-data-protection-20261206.md). `[I]` A proposed mapping from login provider to destination therefore requires a separate informed action and a check of the actual storage account; it cannot make a different device's iCloud account become the Apple sign-in account. |

`[V-doc]` Google documents asking for extra scopes from its iOS Sign-In SDK. Its separate [desktop OAuth page](https://developers.google.com/identity/protocols/oauth2/native-app) also contains an installed-app incremental-authorization caveat. Their precise applicability to a future SDK/version and flow must be checked `[U]`; do not assume behavior from desktop examples. Request the minimum needed scope; verification/consent requirements depend on the actual configuration and applicable Google policies. [Google scopes](https://developers.google.com/workspace/drive/api/guides/api-specific-auth).

`[V-doc]` Apple provides native iOS sign-in and Google publishes an iOS/macOS Sign-In SDK. At the observed upstream `main` snapshot, Google's [package manifest](https://github.com/google/GoogleSignIn-iOS/blob/main/Package.swift) declares iOS 15 and newer, and its [license](https://github.com/google/GoogleSignIn-iOS/blob/main/LICENSE) is Apache 2.0. This is a mutable upstream snapshot, not an approved dependency or compatibility/security audit. `[U]` Check the selected release, transitive SDKs, privacy manifests, licensing, iPad presentation, iOS/iPadOS target, Google account restrictions, and App Review with real devices before any commitment. Google Drive API access on iOS is a separate integration and is not demonstrated by the sign-in package alone. [Google getting started](https://developers.google.com/identity/sign-in/ios/start-integrating).

## Linking without account takeover

### Synthetic policy experiment

`SyntheticIdentityLinkProbe` is a DEBUG-only in-memory policy experiment. It
uses fabricated provider/subject identifiers and deliberately fabricates every
proof; it does not authenticate people, validate tokens, contact providers,
store an account, or merge datasets. Within one actor, a candidate remains
pending until the fixture's original identity approves, a claimed identity
cannot be bound to two fixture accounts, and removing an additional linked
identity requires the fixture's original identity. It does not implement
unlinking the original identity, lost-origin recovery, or account deletion;
its conservative handling must not be presented as a final product decision.

Four synthetic tests passed in the Linux package (33 package tests and one
catalog test overall), with unchanged input-manifest SHA-256
`514efc05a5813865f852f27f927d939ac7ca6dbeb5369e5bf6237525303f0349`:
`LocalExports/IdentityLinkProbeLinux-F71FCB2C-7C4A-4F60-9889-8B0FC045FD09.log`.
The same four tests passed on iPhone Simulator, unchanged selected
input-manifest SHA-256
`8db49ca904d6232b1f1bfc09dc774b1cd9b2cb4fbb094eb8aef156943d8db207`:
`LocalExports/IdentityLinkProbePhone-34E78CBD-E929-4CC7-B7E7-18444983BF97.xcresult`.
Actor serialization and one-use fixture tokens do not establish a production
identity registry, cryptographic verification, token expiry, cross-process
atomicity, replay resistance, recovery, or provider behavior.

The experiment was extended to invalidate a fixture proof or pending proposal
if the candidate identity was linked and then unlinked elsewhere. Five identity
tests passed on Linux (`LocalExports/IdentityStaleProofLinux-276A356A-A705-4823-B629-1B2DBD634D49.log`,
unchanged input-manifest SHA-256
`3bd1647dc0e39a95d2ce2e88966eec68d632c07f737605a1c31f6082f66fd593`).
The first Simulator attempt was interrupted by a server restart before any
test ran (`LocalExports/IdentityStaleProofPhone-4DE4F616-C2A9-4FBD-A2C4-D49EB0750021.log`);
a post-restart manifest comparison matched its pre-run inputs. It is not a
Simulator test pass. This remains an actor-local fixture experiment, not a
provider or distributed replay guarantee.
The retry passed all five identity and two backup-preview fixture tests on
iPhone Simulator at the same selected input-manifest SHA-256
`cd7369723e298c359daa4ae9958b8dd8b5c909261be96f7783698c7839f49f52`:
`LocalExports/IdentityStaleProofPhoneRetry-278C5150-8ABA-491B-B5DC-F7B4BF171163.xcresult`.
The interruption remains recorded separately; no real identity or backup was
used in either run.

`[I]` Security invariant: only someone who can currently prove control of **both** the existing app account and the additional provider identity may bind them; a successful link gives the new identity potential access to existing private financial data. A provider sign-in alone is not authorization to attach it to a different account. Email matching, even when marked verified, must **never** auto-merge accounts: email can change, Apple may relay it, and equal email does not establish control of both existing accounts. Google's own guidance says use `sub`, not email, as the Google account identifier. [Google ID-token verification](https://developers.google.com/identity/sign-in/ios/backend-auth), [Apple authentication overview](https://developer.apple.com/documentation/authenticationservices/asauthorizationappleidprovider).

Candidate flow `[I]`, not selected implementation:

1. Start from an explicitly selected, locally identified existing account; reauthenticate that account using a currently valid linked method and then authenticate the new provider. Bind the verified issuer/provider and stable subject to one canonical account in an atomic, replay-resistant operation. Validate token signature, issuer, intended audience, expiry, and request-specific nonce/state where the chosen protocol requires them. Treat an unverified client-supplied subject as untrusted. Google documents token validation and audience checks; Apple's exact token-validation requirements for the selected flow remain `[U]` and must be checked against current Apple documentation and SDK. [Google token validation](https://developers.google.com/identity/sign-in/ios/backend-auth).
2. Show the accounts and request an explicit link confirmation; reject or require a controlled recovery process if the identity is already linked elsewhere. Never silently combine, delete, or replace either dataset. If both app accounts have data, authentication of both is necessary but is not itself permission to merge financial histories. Show collision, data ownership, duplicates, and reconciliation consequences; merging remains an explicit future product decision `[U]`.
3. Notify the user about a new link and permit inspection and unlinking. Reauthenticate sensitive link/unlink, recovery, storage migration, and deletion actions; prevent accidentally removing the last usable recovery method without a clear warning and alternate path. Recovery after lost credentials must not bypass dual-control proof merely because an email matches `[I]`.
4. Defend the authorization callback against malicious redirects, intercepted codes, login CSRF, and replay: use the platform-supported external authorization flow, strict registered redirect handling, request binding/state and nonce as applicable, and PKCE where applicable to the selected OAuth flow. Avoid an embedded secret as a trust anchor in a public mobile app. Google describes secure token handling and PKCE in its [OAuth best practices](https://developers.google.com/identity/protocols/oauth2/resources/best-practices) and disallowed embedded user-agent cases in its [OAuth guidance](https://developers.google.com/identity/protocols/oauth2/native-app). Exact SDK guarantees and redirect-collision behavior are `[U]` until version-specific review.
5. Protect tokens using platform secure storage with an explicitly chosen accessibility and migration policy; do not log tokens, financial content, or callback URLs containing secrets. Google recommends securely storing, revoking, and deleting tokens when no longer needed. [Google best practices](https://developers.google.com/identity/protocols/oauth2/resources/best-practices), [Apple Keychain accessibility](https://developer.apple.com/documentation/security/restricting-keychain-item-accessibility). A `ThisDeviceOnly` key or inaccessible recovery key can prevent cross-device restore; the actual key lifecycle is `[U]`.

`[I]` Linking is a different action from signing in, connecting a storage provider, opting into backup, opting into sync, and merging existing data. Provider identity revocation, app-session expiry, Drive permission revocation, iCloud sign-out/account change, device lock, network failure, quota, and service errors are independent failure modes. Identify the failed layer and preserve the local dataset; never silently switch to another provider/account or upload to it. Apple documents revoked/not-found sign-in states and CloudKit account changes; Google documents revocation/disconnect and token invalidation. [Apple state](https://developer.apple.com/documentation/authenticationservices/implementing-user-authentication-with-sign-in-with-apple), [Apple account status](https://developer.apple.com/documentation/cloudkit/ckcontainer/accountstatus(completionhandler:)), [Google disconnect](https://developers.google.com/identity/sign-in/ios/disconnect), [Google OAuth best practices](https://developers.google.com/identity/protocols/oauth2/resources/best-practices).

## Backup is not synchronization

`SyntheticBackupPreview` is a DEBUG-only comparison of caller-supplied fixture
account IDs, record IDs, versions, and known-deletion IDs. It distinguishes
backup records matching known deletions, backup-only records whose deletion
history is unknown, conflicting versions, local-only records, and matching
version numbers whose content remains unverified. It rejects conflicting
account IDs, duplicate records, invalid versions, and contradictory local
deletion evidence. It does not read a backup, authenticate an account, verify
integrity, recover keys, merge, delete, or restore anything. In particular,
missing deletion evidence does not establish that an old record was never
deleted, and equal version numbers do not establish identical content.

Two synthetic tests passed on Linux (`LocalExports/BackupPreviewLinux-CAD147C7-556D-4791-B263-5CAC91466B82.log`,
unchanged input-manifest SHA-256
`c56e32ac2861ad7f2ad85fae432b457bc46d3602b18a6820e955745a4aba9f7c`)
and iPhone Simulator (`LocalExports/BackupPreviewPhone-3DD13050-8854-4456-A210-5B8802ED9750.xcresult`,
unchanged selected input-manifest SHA-256
`d9c5fbbebe5a6eba9873f642dae5c6f2e7f814a3cfa892737a0714145a00dacb`).
These results are not evidence that any provider backup or restore works.

| Choice | What it could mean | Required limits |
| --- | --- | --- |
| Local only | `[I]` Continue local reads and writes without an app login or cloud permission, subject to the product's final account policy. | `[V-project]` Normal OS device-backup eligibility is a separate owner-selected synthetic-storage direction; app sync being off does not prove the OS made no copy. [ADR 0003](../adr/0003-local-ledger-storage.md). |
| App-managed backup | `[I]` An explicitly authorized, point-in-time, versioned snapshot in a chosen provider, followed by an explicit inspect/restore flow. | A backup can be stale, fail, be unavailable, or restore old deletions; do not describe it as live sync. Display destination/account, data scope, last confirmed successful backup, failure/pending state, and overwrite/restore consequences. Verify snapshot integrity and schema compatibility before any restore. Restore/merge policy and safeguards are `[U]`. |
| Multi-device sync | `[I]` A separate replication protocol for incremental updates, identity, concurrent writes, offline replay, and deletion, not simply uploading a whole database. | `[V-project]` For conflicting offline transaction edits, preserve conflicting versions for review, subject to deletion rules. For a delete versus offline edit, prioritize deletion, report the conflict, and do not retain the edited content as a hidden recovery copy; the edit can be lost. Merge independent fields only when independence, history, and confirmations are preserved. Independent pending input has the ADR 0002 exception. [PRODUCT](../../PRODUCT.md), [ADR 0002](../adr/0002-transaction-revisions.md). |

`[I]` A viable sync design must specify stable record/version identities, provenance, idempotent retry, atomic local commits, change cursors, duplicate/replay behavior, conflict and deletion propagation, offline-device rejoin, migrations, and observability. Tombstones/version epochs must prevent an old device or snapshot from silently resurrecting deleted data without retaining forbidden source content; distinguish minimal deletion metadata from full transaction history. Handle Chat and memory independently; do not replicate approval/Automation authority or execute work on a second device without a specific policy. Google exposes [Drive change tracking](https://developers.google.com/workspace/drive/api/guides/manage-changes), but that is not a ready-made Tallylane record conflict or financial-consistency protocol. Actual availability, background timeliness, compatibility with appDataFolder, and multi-device behavior remain `[U]`.

`[I]` For any SQLite snapshot, use a transactionally consistent database-aware approach, protect associated sidecars and temporary files, and verify recoverability rather than naively copying a live database file. Existing synthetic backup tests are limited project evidence, not proof of iCloud/Drive restore, multi-store atomicity, lock-state behavior, or power-loss safety. [Project protection evidence](apple-data-protection-20261206.md), [ADR 0003](../adr/0003-local-ledger-storage.md).

## Privacy, encryption, and deletion

- `[V-doc]` Apple says third-party iCloud data is encrypted in transit and on server; with Advanced Data Protection, third-party data in iCloud Backup and CloudKit **encrypted fields and assets** are end-to-end encrypted. This does not prove every possible app field, account configuration, metadata, or storage mode is end-to-end encrypted. [Apple iCloud data security](https://support.apple.com/en-us/102651). `[U]` Google Drive storage encryption, operator access, metadata exposure, and any app-level end-to-end encryption for the actual chosen flow have not been established here; do not claim Google backup is E2EE, zero-knowledge, or private from the provider.
- `[I]` If client-side authenticated encryption is considered, specify key generation, recovery, rotation, authentication, multi-device key sharing, lost-key consequences, metadata leakage, secure deletion, and backup key availability before making security claims. A key stored only on one device can make a replacement-device backup unreadable. Encryption is an option, not an approved scheme.
- `[V-project]` Ledger, Chat, memory, source images, revision history, independent pending inputs, credentials, and backups have different scopes and deletion semantics. `[I]` Offer clear controls for local deletion, provider backup deletion, sync disablement, identity unlink, consent withdrawal, export, and app-account deletion; do not conflate sign-out with deletion. The user needs to know what remains on other devices or in older backups, the provider's retention limits, and that deletion may be pending while offline. Do not promise physical erasure of SQLite pages, system-managed copies, or unreachable devices. [ADR 0002](../adr/0002-transaction-revisions.md), [COMPLIANCE](../../COMPLIANCE.md).
- `[V-doc]` Google says users can manually delete the app-data folder and that it is deleted when the app is uninstalled **from My Drive**; that wording does not mean uninstalling the iOS app necessarily deletes Drive content. [Google appDataFolder](https://developers.google.com/workspace/drive/api/guides/appdata). Plan authorized remote deletion before revoking the only storage grant, record failed or inaccessible deletions honestly, and explain how to manage provider-held copies if access is already revoked `[I]`; revocation alone is not proof of content deletion.
- `[V-doc]` Apple's [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) 5.1.1(v) require an in-app account-deletion offering when an app supports account creation; 4.8 has an equivalent-login-service requirement for covered third-party primary logins, subject to stated exceptions. Whether and how those provisions apply to the final product and provider combination is `[U]`, not a legal conclusion. Apple also requires privacy disclosures and permission under applicable guidelines. Review actual data flows, Google verification, privacy labels, regional law, and legal retention before release `[U]`.

## Open design and verification gates

1. `[U]` Is an app account mandatory for local use? What is the canonical account registry, threat model, trust anchor, recovery path, and migration/recovery procedure if both providers are linked and one is lost? Is there any backend, and if not, how is the registry protected and recovered across devices?
2. `[U]` With both sign-ins linked, who chooses the active storage destination, and can the user select none, one, or both? Does changing login ever suggest a migration? Define explicit confirmation, source/destination account identification, separate consent, no duplicate upload, rollback, and restore semantics. Apple login does not select the system iCloud account; Google login does not grant Drive scope.
3. `[U]` Define backup separately from optional sync, and explicit choices for ledger, Chat, memory, and images. Current Chat sync is separately opt-in; memory sync and extraction consent are not yet decided. Account linking alone enables none of them.
4. `[U]` Validate sign-in and revocation with synthetic accounts only after authorization: cancelled sign-in, expired credential, missing/revoked iCloud, different Apple login versus device iCloud identity, Google scope denial/revocation and account switching, offline edits, restore, account collision, and failed provider deletion. Check accessibility, iPhone/iPad, and current SDK/OS behavior. No such test occurred in this research.
5. `[U]` Threat-test with synthetic principals: attacker knows victim email, attempts to link their own credential to victim account; identity already bound elsewhere; stale session versus reauthentication; callback injection, wrong audience/issuer/nonce, replay, and malicious redirect; network interruption during link; revoked storage access; lost recovery method. Verify failures do not disclose or replace another user's data.
6. `[U]` Before live sync, exercise two offline devices editing the same transaction, delete-versus-offline-edit, rejoining long-offline devices, restoring old backups, duplicate imports, concurrent approved Automations, separate Chat/memory consent, and partial failures. Verify no deleted financial content is silently resurrected and no confirmation is fabricated. Agree retention and an honest pending-deletion state where a device remains unreachable.
7. `[U]` Verify the selected local protection class, all database sidecars and temporary snapshots, background/first-unlock restrictions, token and encryption-key lifecycle, provider quotas and outage behavior, data residency, retention, App Review, and Vietnamese privacy/legal obligations. Synthetic metadata or successful one-device backups do not establish these guarantees.

This note supplies evidence and options only. It does not change product behavior, select a vendor or sync architecture, establish legal compliance, or authorize handling real financial data.
