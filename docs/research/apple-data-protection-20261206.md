# Apple data protection and App Review evidence for Tallylane iOS storage

**Date:** 2026-12-06
**Scope:** Apple first-party documentation and App Review guidance relevant to storing financial data on iOS, compared with the Tallylane documents in this worktree. This is an evidence note, not a decision, a legal conclusion, or an App Review result.
**Method:** Context7 was queried before Apple API facts (`/websites/developer_apple_de`, `/websites/developer_apple_app-store_review`, `/websites/developer_apple_security`). Primary Apple and SQLite pages were then opened directly where possible. The Apple Platform Security guide (August 2026) was read from Apple's published PDF because the support.apple.com guide page renders its content dynamically. Quotes are short and attributed; everything else is paraphrase.
**Constraints observed:** synthetic context only; no device access, no build, no account change, no git operation, and no network transmission of personal data. The only file written or revised is this note, at the authorized path.

## Evidence and classification labels

The project's evidence tags are preserved and scoped as in [docs/research/references.md](references.md):

| Tag | Meaning in this note |
| --- | --- |
| `[V-doc]` | Claim read in a primary Apple or SQLite document opened for this note. This is documentation evidence, not SDK, build, device, or App Review evidence. |
| `[V-project]` | Claim taken from the existing Tallylane documents in this worktree (PRODUCT.md, ARCHITECTURE.md, COMPLIANCE.md, docs/DEVICE-FINDINGS.md); not re-verified here. |
| `[I]` | Inference drawn from the cited facts; not directly stated by the source. |
| `[U]` | Unverified or not established by the available evidence. |

A second label distinguishes the kind of requirement:

| Label | Meaning |
| --- | --- |
| **AR** | App Review rule: a mandatory review criterion in Apple's current guidelines. The quoted wording is Apple's; applicability to Tallylane is not decided here. |
| **REC** | Apple recommendation or guidance: not a review criterion. |
| **PLAT** | Documented platform behavior: how the operating system is documented to behave. |
| **UNV** | Not verified: needs SDK, simulator, device, backup/restore, or App Review evidence. |

## 1. Protection classes and device states

### 1.1 The four file protection classes

Apple documents the classes in [FileProtectionType](https://developer.apple.com/documentation/foundation/fileprotectiontype) and in the [Apple Platform Security guide](https://support.apple.com/guide/security/data-protection-overview-secd0f5b1f4d/web) (PDF: <https://help.apple.com/pdf/security/en_US/apple-platform-security-guide.pdf>, "Data Protection classes", pp. 92-94). `[V-doc]` **PLAT**

| Class | API value | Documented access | Default for third-party apps |
| --- | --- | --- | --- |
| A, Complete Protection | `.complete` (`NSFileProtectionComplete`) | "The file is stored on disk in an encrypted format and cannot be read from or written to while the device is locked or booting." The class key is discarded shortly after lock (Apple says 10 seconds when Require Password is Immediately), rendering the data inaccessible until the next passcode or biometric unlock. | No |
| B, Protected Unless Open | `.completeUnlessOpen` (`NSFileProtectionCompleteUnlessOpen`) | A file can be created while locked, but after it is closed it can only be reopened when unlocked. If it was opened before lock, access can continue while locked. | No |
| C, Protected Until First User Authentication | `.completeUntilFirstUserAuthentication` (`NSFileProtectionCompleteUntilFirstUserAuthentication`) | Behaves like Complete Protection except that the decrypted class key is not removed from memory when the device is locked. Apple describes it as protecting data from attacks that involve a reboot. | **Yes** |
| D, No Protection | `.none` (`NSFileProtectionNone`) | Always accessible; the key is protected only by the device UID. Not supported on macOS. | No |

Key platform statements from the Platform Security guide `[V-doc]` **PLAT**:

- "User-installed apps that don't opt in to a specific Data Protection class receive Protected Until First User Authentication by default."
- "Data Protection is available for file and database APIs, including Core Data, NSData, NSFileManager, and SQLite."
- Class C "protects data from attacks that involve a reboot", which differentiates it from Class A, whose key is discarded on lock.

### 1.2 Unlocked, locked, and before-first-unlock states

Apple uses **Before First Unlock (BFU)** and **After First Unlock (AFU)** states in its Automatic Restart description: after a reboot, Class C data is not available until the user unlocks once; after that first unlock it remains available while locked until the next restart. `[V-doc]` **PLAT** BFU is a distinct state from an ordinary lock, and the class descriptions do not establish uniform BFU behavior: Class B documents create-while-locked and open-file behavior, and its exact BFU behavior is `[U]`.

- `UIApplication.isProtectedDataAvailable` is "false when data protection is enabled and the device is currently locked." When it is false, "files assigned the protection key `complete` or `completeUnlessOpen` cannot be read or written by your app. The user must unlock the device before your app can access them." ([isProtectedDataAvailable](https://developer.apple.com/documentation/uikit/uiapplication/isprotecteddataavailable)) `[V-doc]` **PLAT**
- Automatic Restart: "If a device remains locked for a prolonged period, it automatically restarts, transitioning from an After First Unlock state to a Before First Unlock state" and purges sensitive keys ([Platform Security guide](https://support.apple.com/guide/security/data-protection-overview-secd0f5b1f4d/web)). `[V-doc]` **PLAT**
- Apple posts `protectedDataWillBecomeUnavailableNotification` shortly before protected files become unavailable and advises clients to "release all references to protected files" ([UIApplication](https://developer.apple.com/documentation/uikit/uiapplication/protecteddatawillbecomeunavailablenotification)). `[V-doc]` **REC**

Consequences for a local financial database `[I]`:

- A Class A database is unreadable and unwritable while locked, including from a background task or notification extension. A Class C database is documented as accessible while locked after the first unlock; actual SQLite behavior is still `[U]`.
- The sources read here do not establish that only Class D is available before first unlock: Class B documents create-while-locked and open-file behavior, and its exact BFU behavior is `[U]`. BFU must not be conflated with an ordinary lock. A background launch before first unlock cannot rely on A or C data.
- After a long lock, Automatic Restart can move the device to BFU, so even a Class C database becomes unavailable until the next unlock.
- Because Class A keys are discarded on lock, an app that keeps a SQLite connection open must expect I/O failures after lock. Attempting to checkpoint and close on `protectedDataWillBecomeUnavailableNotification` is a best effort, not a guarantee: the notification does not promise enough time or a successful checkpoint, so the design must also handle expiry, an incomplete WAL, and recovery on the next unlock. The exact SQLite failure modes are not documented by Apple (`[U]`).

### 1.3 Tallylane device evidence

`docs/DEVICE-FINDINGS.md` `[V-project]` records a partial physical-iPhone check on 2026-12-06: a synthetic ledger with Class C protection was copied successfully while the device was locked, while a Class A control file could not be opened; the copied ledger matched SHA-256 and passed `integrity_check`. The before-first-unlock attempt was **inconclusive**: CoreDevice returned error 4016 before file access, so it does not establish that file protection caused the failure or whether the app could run before first unlock. No WAL/SHM sidecars were present during the locked-copy test. The document explicitly says this is not proof that the app can execute or access files while backgrounded and locked.

## 2. Defaults, entitlements, and where the class is set

- The **Data Protection capability** adds the `com.apple.developer.default-data-protection` entitlement, described as "the level of data protection for sensitive user data when an app accesses it on a device." ([Data Protection Entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.default-data-protection)) `[V-doc]` **PLAT**
- Individual files use `FileAttributeKey.protectionKey`, whose value is a `FileProtectionType` ([FileAttributeKey](https://developer.apple.com/documentation/foundation/fileattributekey)); `FileManager.setAttributes(_:ofItemAtPath:)` applies attributes to a file or directory ([FileManager](https://developer.apple.com/documentation/foundation/filemanager/setattributes(_:ofitematpath:))). `[V-doc]` **PLAT**
- Core Data's SQLite store accepts `NSPersistentStoreFileProtectionKey`; Apple documents the default as Class C for apps built on iOS 5.0 or later ([NSPersistentStoreFileProtectionKey](https://developer.apple.com/documentation/coredata/nspersistentstorefileprotectionkey)). `[V-doc]` **PLAT**
- Apple silicon Macs and macOS do not implement the same class behavior as iPhone/iPad: macOS uses a volume key and classes are accessible while the volume is mounted ([Platform Security guide](https://support.apple.com/guide/security/data-protection-overview-secd0f5b1f4d/web)). The iOS Simulator runs on macOS, and the Tallylane simulator test skipped protection metadata because it was unavailable (`docs/DEVICE-FINDINGS.md`). `[V-doc]`/`[V-project]` `[I]`

The entitlement sets a **default**; Apple's documents do not say that a directory's protection class is automatically inherited by every file created inside it. Setting the attribute on the database file, its directory, and every sidecar file, then verifying each file, is the conservative reading of the per-file model `[I]`.

## 3. Background runtime and notifications

### 3.1 Documented runtime limits

All from Apple's [Choosing background strategies for your app](https://developer.apple.com/documentation/backgroundtasks/choosing-background-strategies-for-your-app): `[V-doc]` **PLAT**

| Opportunity | Documented limit |
| --- | --- |
| `BGAppRefreshTask` | "The system decides the best time to launch your background task, and provides your app up to 30 seconds of background runtime." |
| Background push (`content-available: 1`) | "up to 30 seconds to complete its work"; the system decides when to launch; rate limits apply when sending more than three per hour. |
| Notification service extension | "only about 30 seconds to modify the payload and call the provided completion handler" ([Modifying content in newly delivered notifications](https://developer.apple.com/documentation/usernotifications/modifying-content-in-newly-delivered-notifications)). |
| Local notification delivery | The system delivers the notification; "when your app isn't running or is in the background, the system interacts with the user for you" ([Scheduling a notification locally](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app)). No app runtime is implied. |

Apple also documents that background time is limited, the app can be suspended or terminated, and expiration handlers must be used ([Choosing background strategies](https://developer.apple.com/documentation/backgroundtasks/choosing-background-strategies-for-your-app)). `[V-doc]` **PLAT**

### 3.2 Protected data during background work

- While the device is locked, `isProtectedDataAvailable` is false and Apple documents that files assigned `complete` or `completeUnlessOpen` cannot be read or written; the Class B documentation also describes special behavior for files already open before lock. Treat the exact open-handle outcome as `[U]` and check `isProtectedDataAvailable` rather than assuming. `[V-doc]` **PLAT**
- For Keychain, Apple recommends `kSecAttrAccessibleAfterFirstUnlock` (or the `ThisDeviceOnly` variant) for items a background app needs, and notes that the default is accessible only while unlocked ([Restricting keychain item accessibility](https://developer.apple.com/documentation/security/restricting-keychain-item-accessibility)). `[V-doc]` **REC**
- Therefore a background analysis, WAL write, or notification-content extension that needs the ledger cannot rely on a Class A ledger while the device is locked; Class C is the documented class that remains available after first unlock. `[I]`
- If a background task runs before first unlock, it cannot rely on A or C data. The sources read here do not establish that only D is available: Class B's exact BFU behavior is `[U]`, and BFU must not be treated as an ordinary lock. `[V-doc]`/`[U]`

### 3.3 Comparison with Tallylane

- PRODUCT.md's draft reminder is "subject to system permission and runtime/notification limits", uses "generic, privacy-safe copy containing no amount or source", and does not claim guaranteed scheduling or background execution. This matches the documented limits and the local-notification model. `[V-project]`/`[V-doc]`
- ARCHITECTURE.md's execution table proposes bounded BGTask work with checkpoints and expiration handling, and lists locked-device behavior as unverified. That matches Apple's documentation. `[V-project]`
- Open question for the owner: whether background analysis is allowed while the device is locked. If yes, a Class A ledger conflicts with that; if no, the app must defer work when `isProtectedDataAvailable` is false. This note does not choose. `[U]`

## 4. SQLite WAL, sidecars, and protection

### 4.1 WAL mechanics

From SQLite's [Write-Ahead Logging](https://www.sqlite.org/wal.html): `[V-doc]` **PLAT**

- "While a database connection is open on a WAL-mode database, SQLite maintains an extra journal file called a 'Write Ahead Log' or 'WAL File'", usually `<database>-wal`.
- "The WAL file is part of the persistent state of the database and should be kept with the database if the database is copied or moved. If a database file is separated from its WAL file, then transactions that were previously committed to the database might be lost, or the database file might become corrupted."
- The wal-index is a separate `-shm` file, memory-mapped, in the same directory as the database; readers need write permission on it (or on the directory).
- The WAL is usually deleted when the last connection closes cleanly, but may remain after a crash or when `SQLITE_FCNTL_PERSIST_WAL` is used.
- Automatic checkpointing occurs at about 1000 pages (roughly 4 MB) by default.

Apple documents that Core Data creates SQLite stores with WAL mode enabled by default, and that query generations depend on the `-wal` file in the same directory ([Accessing data when the store changes](https://developer.apple.com/documentation/coredata/accessing-data-when-the-store-changes)). `[V-doc]` **PLAT**

### 4.2 Protection of the database and its sidecars

- File protection is per file; the `-wal` and `-shm` files are separate files created by SQLite, not by the app. `[V-doc]`
- Apple's default for third-party app data is Class C. Nothing in the Apple documents read for this note states that the `-wal` and `-shm` files automatically inherit the protection class set on the main database file. The documented per-file model makes Class C the expected default unless the app sets each file explicitly. `[I]` `[U]`
- With a Class A database, locking the device discards the class key. An open WAL connection then cannot be assumed to read or write safely. Checkpointing and closing on `protectedDataWillBecomeUnavailableNotification` is an attempted best effort, not a documented guarantee: the notification does not promise enough time or a successful checkpoint, and actual SQLite error behavior is not documented. Design for expiry and recovery. `[I]` `[U]`
- The Tallylane physical-device test observed the expected protection metadata and backup-eligibility values on a synthetic SQLite database and its WAL/SHM files while those files existed, and reopened the database with the expected schema (`docs/DEVICE-FINDINGS.md`). `[V-project]` This is file-metadata evidence, not proof of locked or before-first-unlock behavior, and the document says so.

### 4.3 Backups of a WAL database

SQLite's [How to corrupt](https://www.sqlite.org/howtocorrupt.html) documents that a copy made while a transaction is active can contain mixed old and new content and be corrupt. It lists safe approaches: `sqlite3_rsync`, `VACUUM INTO`, or the backup API; copying the database file is safe only if no transaction is in progress, and if a previous write failed, the `-journal` or `-wal` file must be copied with the database. `[V-doc]` **PLAT**

Tallylane's `SyntheticBackupRecoveryTests` used GRDB's backup API, changed the source after the snapshot, reopened a copy, and retained the expected transaction, revision, total, pending review and candidate, passing `integrity_check` (`docs/DEVICE-FINDINGS.md`). `[V-project]` This matches SQLite's documented safe approach, but it is not an Apple Device Hub container import, iCloud or Finder backup/restore, a multi-store atomic snapshot, or a crash/power-loss guarantee.

## 5. Backups and storage locations

### 5.1 Which app files are backed up

From Apple's [Using the file system effectively](https://developer.apple.com/documentation/foundation/using-the-file-system-effectively): `[V-doc]` **PLAT**

| Location | Documented backup behavior |
| --- | --- |
| `Documents` | Backed up on USB connection or iCloud backup; also visible in Files and file sharing. |
| `Application Support` | "The system also includes the contents of this folder as part of regular backups." |
| `Library/Caches` | Normally not backed up; purgeable. Do not treat this as a guarantee for sensitive data. |
| `tmp` | Normally not backed up; purgeable. Do not treat this as a guarantee for sensitive data. |

Apple's [Optimizing your app's data for iCloud Backup](https://developer.apple.com/documentation/foundation/optimizing-your-app-s-data-for-icloud-backup) adds: `[V-doc]` **REC**

- `isExcludedFromBackup` "exists only to provide guidance to the system about which files and directories it can exclude; it's not a mechanism to guarantee those items never appear in a backup or on a restored device."
- "Because certain file operations can reset resource values, make sure you set an excluded file's resource values each time you save it."

### 5.2 iCloud Backup and restore

From the Apple Platform Security guide: `[V-doc]` **PLAT**

- iCloud Backup includes "App data" and occurs "only when the device is locked, connected to a power source, and has Wi-Fi access to the internet."
- For files in Data Protection classes that are not accessible while the device is locked, "their per-file keys are encrypted, using the class keys from the iCloud Backup keybag and backing the files up to iCloud in their original, encrypted state."
- On restore, the files are "written as new files to the file system, thus reencrypting them according to their Data Protection class."
- With Advanced Data Protection for iCloud, the iCloud Backup service key is end-to-end encrypted; without it, the service key is backed up to Apple's HSMs and is available after authentication.

Implication `[I]`: app data can leave the device through iCloud Backup even when the app has no iCloud sync and no server. Setting `isExcludedFromBackup` is guidance, not a guarantee that the database is absent from a backup or a restored device; conversely, including it does not guarantee that a restore is complete or that a live WAL database is copied consistently. This is a tradeoff for the owner, not a decision made here. Whether the App Privacy label treats such backup as "collected" is `[U]` (see 6.2).

Local Finder/Device Hub backups were not verified in this note; treat their protection-class and Keychain behavior as `[U]` until tested.

## 6. Privacy and security requirements

### 6.1 App Review rules found

Quoted from Apple's current [App Store Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) (opened 2026-12-06): `[V-doc]` **AR**

| Guideline | Quoted requirement | Relevance to Tallylane |
| --- | --- | --- |
| 5.1.1(i) Privacy Policies | "All apps must include a link to their privacy policy in the App Store Connect metadata field and within the app in an easily accessible manner." The policy must identify data collected and uses, confirm equal protection by third parties, and "Explain its data retention/deletion policies and describe how a user can revoke consent and/or request deletion of the user's data." | Applies to any App Store app; the retention/deletion section matters for local, backup, sync, and model paths. |
| 5.1.1(ii) Permission | Apps that collect user or usage data must secure consent, allow withdrawal, and provide clear purpose strings. | Applies if data is transmitted to a service the app uses (lookup, telemetry, sync, or a cloud model path); the PCC case is `[U]`. |
| 5.1.1(v) Account Sign-In | "If your app supports account creation, you must also offer account deletion within the app." | Tallylane has no account today; applies if accounts are added. |
| 5.1.1(ix) Regulated fields | Apps providing services in "highly regulated fields (such as banking and financial services, healthcare...)" or requiring sensitive user information "should be submitted by a legal entity that provides the services, and not by an individual developer." | Financial-data handling may bring this into scope; applicability is `[U]`. |
| 5.1.2(i) Data Use and Sharing | Cannot "use, transmit, or share someone's personal data without first obtaining their permission"; must disclose third-party sharing, "including with third-party AI", and obtain explicit permission. | May apply to any model/service that receives financial data. Whether PCC counts as third-party AI, Apple's vendor role, and what permission is required are `[U]`. |
| 3.2.1(viii) Financial services | "Apps used for financial trading, investing, or money management should be submitted by the financial institution performing such services and must have necessary licensing and permissions in the locations where you make them available." | Applicability to a personal expense tracker is `[U]`; COMPLIANCE.md already lists this item. |

No App Review guideline was found that mandates a specific file protection class or SQLite journal mode. `[V-doc]` The guidelines regulate privacy disclosure, consent, and regulated-field submission, not the choice between Class A and Class C.

### 6.2 App privacy details

From [App privacy details on the App Store](https://developer.apple.com/app-store/app-privacy-details/): `[V-doc]`

- "'Collect' refers to transmitting data off the device in a way that allows you and/or your third-party partners to access it for a period longer than what is necessary to service the transmitted request in real time."
- "Data that is processed only on device is not 'collected' and does not need to be disclosed in your answers."
- The Financial Info category includes Payment Info, Credit Info, and "Other Financial Info: Such as salary, income, assets, debts, or any other financial information."

Whether iCloud Backup or CloudKit private-database sync counts as "collected" for Tallylane's label is not resolved by this note. `[U]` The definition turns on developer access, and Apple's page does not explicitly address iCloud Backup. COMPLIANCE.md already records the privacy label as an open item.

### 6.3 Privacy manifest and required-reason APIs

From [Privacy manifest files](https://developer.apple.com/documentation/bundleresources/privacy-manifest-files): `[V-doc]`

- Apps and third-party SDKs "can contain a privacy manifest file, named `PrivacyInfo.xcprivacy`", which records collected data types and required-reason API use.
- Required-reason API information is needed "for your app or third-party SDK on iOS, iPadOS, tvOS, visionOS, and watchOS."
- The categories include `NSPrivacyAccessedAPICategoryFileTimestamp`, `DiskSpace`, `SystemBootTime`, `UserDefaults`, and `ActiveKeyboards` ([TN3183](https://developer.apple.com/documentation/technotes/tn3183-adding-required-reason-api-entries-to-your-privacy-manifest)). `[V-doc]`

The actual required-reason APIs used by Tallylane's SDKs and its own code still need an audit. `[U]`

### 6.4 Encryption export compliance

From [Complying with encryption export regulations](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations): `[V-doc]`

- App submission is an export of encryption software if the app "uses, accesses, contains, implements, or incorporates encryption", regardless of the developer's location.
- "Typically, the use of encryption that's built into the operating system -- for example, when your app makes HTTPS connections using URLSession -- is exempt from export documentation upload requirements, whereas the use of proprietary encryption is not."
- `ITSAppUsesNonExemptEncryption` in Info.plist can streamline the App Store Connect questionnaire.

File protection is OS-provided encryption, so it is likely in the exempt category, but the declaration still has to be answered and the App Store Connect question remains. `[I]` A legal/export determination is `[U]`.

### 6.5 Apple recommendations

- Adopt Data Protection and use the SDK's file and database APIs to do so (Platform Security guide: "Adopting Data Protection in apps"). `[V-doc]` **REC**
- Store secrets in Keychain, choose accessibility deliberately, and avoid `Always` ([Restricting keychain item accessibility](https://developer.apple.com/documentation/security/restricting-keychain-item-accessibility): "This option isn't recommended"). `[V-doc]` **REC**
- Keep purgeable data in `tmp` or `Library/Caches`, which Apple documents as normally excluded from backup ([Using the file system effectively](https://developer.apple.com/documentation/foundation/using-the-file-system-effectively)). `[V-doc]` **REC**

## 7. Comparison with the Tallylane documents

| Tallylane statement | Apple evidence | Status |
| --- | --- | --- |
| PRODUCT.md: reminders are generic, contain no amount or source, and are subject to runtime/notification limits. `[V-project]` | Local notifications are delivered by the system without app runtime; extensions and background pushes have about 30 seconds. `[V-doc]` | Consistent. |
| PRODUCT.md: iCloud sync is opt-in and after the core milestone. `[V-project]` | iCloud Backup is a separate path that includes app data by default and runs while the device is locked. `[V-doc]` | Needs a separate decision: opt-in sync does not by itself control backup. |
| ARCHITECTURE.md: database technology, schema, migration, and sync are not yet selected; SwiftData/CloudKit is a direction `[I]`. `[V-project]` | Core Data SQLite stores use WAL by default; `NSPersistentStoreFileProtectionKey` defaults to Class C. `[V-doc]` | Consistent; if SwiftData is chosen, confirm its store and sidecar behavior `[U]`. |
| ARCHITECTURE.md: locked device, retries, and deletion are listed as things to verify before real use. `[V-project]` | Class A is inaccessible while locked; Class C is available after first unlock; BFU is different again. `[V-doc]` | Consistent; still `[U]` at the app level. |
| COMPLIANCE.md: do not claim "never leaving the device" when iCloud or PCC can be used. `[V-project]` | iCloud Backup includes app data even without app sync; a restore that succeeds re-encrypts according to class. `[V-doc]` | Supported and broader than the current wording: backup is a path even without iCloud sync. Exclusion and inclusion are not guarantees. |
| COMPLIANCE.md: privacy label and privacy manifest are open; App Store 3.2.1(viii) and 5.1.1(ix) are listed. `[V-project]` | The guidelines text is confirmed; no specific protection class is mandated. `[V-doc]` | Consistent. Applicability of 3.2.1(viii)/5.1.1(ix) remains `[U]`. |
| COMPLIANCE.md: lookup secrets belong in Keychain. `[V-project]` | Keychain accessibility controls background access and migration; `ThisDeviceOnly` items do not restore to another device. `[V-doc]` | Consistent; the accessibility choice remains open. |
| DEVICE-FINDINGS.md: protection metadata was observed on a synthetic SQLite database and WAL/SHM files. `[V-project]` | Protection is per file; Apple does not document automatic sidecar inheritance. `[V-doc]`/`[I]` | Project evidence, not a general guarantee. |
| DEVICE-FINDINGS.md: locked copy of a Class C ledger succeeded; a Class A control could not be opened. `[V-project]` | Matches the documented class behavior. `[V-doc]` | Consistent, but it is a developer file-transfer observation, not app execution. |
| DEVICE-FINDINGS.md: before-first-unlock attempt was inconclusive (CoreDevice 4016). `[V-project]` | Class C is not available before first unlock; Class B's exact BFU behavior is not established by the sources read here. `[V-doc]`/`[U]` | App-level BFU behavior remains `[U]`. |
| DEVICE-FINDINGS.md: synthetic backup/recovery passed with GRDB's backup API. `[V-project]` | SQLite's backup API is a documented safe way to copy a live database. `[V-doc]` | Consistent; not a system backup/restore test. |

## 8. Tradeoffs (no choice made)

The owner requested no separate in-app explanation of the protection-class tradeoff, preferring to request any applicable background permission and address publication disclosures with Apple. This is a product preference, not a determination that such a system prompt exists or that App Review or legal disclosure requirements are met. Apple's documented background-refresh status and system scheduling do not make `.complete` files readable while locked. The earlier synthetic experiments did not themselves finalize a production policy. On 2026-12-08 the owner subsequently selected Class C as the production design direction; the real-data, sidecar, first-unlock, backup/restore, migration, and key-management gates remain open, as recorded in [ADR 0003](../adr/0003-local-ledger-storage.md). Actual authorization, notice, and App Review requirements remain open. See [backgroundRefreshStatus](https://developer.apple.com/documentation/uikit/uiapplication/backgroundrefreshstatus), [background task timing](https://developer.apple.com/documentation/backgroundtasks/bgtaskrequest/earliestbegindate), and [complete file protection](https://developer.apple.com/documentation/foundation/fileprotectiontype/complete).

### 8.1 File protection class for the ledger

| Criterion | Class A `.complete` | Class C `.completeUntilFirstUserAuthentication` | Hybrid (A for ledger, C for background-needed files) |
| --- | --- | --- | --- |
| At-rest protection while locked | Key discarded on lock per Apple; the most restrictive file class described. | Key stays in memory while locked; Apple describes it as protecting against reboot attacks. Its precise threat model against a locked-device attacker is not established here `[U]`. | Depends on which files are in each class. |
| Background analysis after lock | Blocked; must defer until unlock. | Allowed after first unlock. | Only the C-class parts are available; a ledger in A is not. |
| Notification service extension reading data | Blocked while locked. | Allowed after first unlock. | Only if the extension only needs C-class data. |
| SQLite WAL writes while locked | Risky: key discarded; checkpoint/close is best effort and may not complete. `[I]` `[U]` | Workable in principle; actual behavior still needs testing. `[U]` | Depends on where the DB and sidecars live. |
| Operational complexity | Higher: best-effort checkpoint/close on lock, recovery from an incomplete WAL, defer tasks, handle failures. | Lower: background work can continue. | Highest: two policies to keep consistent. |
| Backup/restore | A successful iCloud restore re-encrypts according to class; restore success is not guaranteed. | Same. | Same, per file. |
| App Review | No specific class mandated. | No specific class mandated. | No specific class mandated. |

### 8.2 Keychain accessibility

| Option | Background access | Migration in backup | Tradeoff |
| --- | --- | --- | --- |
| `kSecAttrAccessibleWhenUnlocked` (default) | No | Not blocked by this attribute; actual migration depends on the backup type `[U]` | Default; blocks background use. |
| `kSecAttrAccessibleAfterFirstUnlock` | Yes, after first unlock | Not blocked by this attribute; actual migration depends on the backup type `[U]` | Apple recommends for background apps; less restrictive than WhenUnlocked. |
| `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` | Yes, after first unlock | No (documented for ThisDeviceOnly) | Does not migrate to another device; background works. |
| `kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly` | No | No (documented for ThisDeviceOnly) | Tied to a passcode and device; Apple lists it as the most restrictive option. |

### 8.3 Backup inclusion

| Option | User-data survival | Exposure | Tradeoff |
| --- | --- | --- | --- |
| Include the database and all sidecars in backup | May survive device replacement/restore; not guaranteed, especially for a live WAL database. | Data may be copied to iCloud or a computer (encrypted in transit/at rest; ADP changes key protection). | Requires consistent SQLite backup and privacy-label review. |
| Exclude the database from backup | Exclusion is guidance, not a guarantee; the data may still appear in a backup or restore, and a restore may omit it. | Reduces, but does not guarantee, data leaving the device. | Needs an explicit export/restore story and user communication; do not rely on exclusion for deletion. |

## 9. Remaining questions

1. Can the app open, read, write, and checkpoint the ledger while the device is locked (Class C) and after a long lock/Automatic Restart? `[U]`
2. What happens to an open WAL connection when a Class A file locks: which SQLite errors occur, and can the app checkpoint/close from `protectedDataWillBecomeUnavailableNotification` before expiry? `[U]`
3. Do `-wal` and `-shm` files keep the intended protection class across create, checkpoint, crash recovery, and deletion? `[U]`
4. Can the app run at all before first unlock, and if so, what can it do without protected data? Exact Class B behavior at BFU is also unverified. `[U]`
5. Does a Finder/Device Hub backup and restore preserve protection classes and WAL consistency, and what happens to `ThisDeviceOnly` Keychain items? `[U]`
6. Does iCloud Backup of app data count as "collection" for App Privacy details, or is it covered by "data collected by Apple"? `[U]`
7. Which required-reason APIs do Tallylane and its SDKs actually use? `[U]`
8. Is Tallylane's app a "money management" app under 3.2.1(viii), or a regulated field under 5.1.1(ix), and who is the submitting legal entity? `[U]` (not a legal conclusion)
9. What is the export-compliance answer for file protection plus any future PCC or third-party model path? `[U]`
10. Which Keychain accessibility do lookup secrets and sync tokens need, given background and restore requirements? `[U]`

## 10. Sources opened for this note

| Source | Evidence | Limits |
| --- | --- | --- |
| [FileProtectionType](https://developer.apple.com/documentation/foundation/fileprotectiontype) | `[V-doc]` | API abstracts; class behavior details also from Platform Security. |
| [isProtectedDataAvailable](https://developer.apple.com/documentation/uikit/uiapplication/isprotecteddataavailable) | `[V-doc]` | Documents locked-state access for A/B, not SQLite specifics. |
| [Data Protection Entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.default-data-protection) | `[V-doc]` | Entitlement purpose; no class-by-class table. |
| [NSPersistentStoreFileProtectionKey](https://developer.apple.com/documentation/coredata/nspersistentstorefileprotectionkey) | `[V-doc]` | Core Data store option and default. |
| [Apple Platform Security guide](https://support.apple.com/guide/security/data-protection-overview-secd0f5b1f4d/web) / [PDF](https://help.apple.com/pdf/security/en_US/apple-platform-security-guide.pdf) | `[V-doc]` | August 2026 edition; classes, keybags, iCloud Backup. |
| [App Store Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) | `[V-doc]` | Current on 2026-12-06; applicability to Tallylane not decided. |
| [App privacy details on the App Store](https://developer.apple.com/app-store/app-privacy-details/) | `[V-doc]` | Definition of collect; Financial Info category. |
| [Privacy manifest files](https://developer.apple.com/documentation/bundleresources/privacy-manifest-files) | `[V-doc]` | Manifest contents; actual API use not audited. |
| [Complying with encryption export regulations](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations) | `[V-doc]` | General guidance; not a legal determination. |
| [Restricting keychain item accessibility](https://developer.apple.com/documentation/security/restricting-keychain-item-accessibility) | `[V-doc]` | Keychain options and recommendations. |
| [Using the file system effectively](https://developer.apple.com/documentation/foundation/using-the-file-system-effectively) | `[V-doc]` | Directory backup behavior. |
| [Optimizing your app's data for iCloud Backup](https://developer.apple.com/documentation/foundation/optimizing-your-app-s-data-for-icloud-backup) | `[V-doc]` | Exclusion guidance, not a guarantee. |
| [Choosing background strategies for your app](https://developer.apple.com/documentation/backgroundtasks/choosing-background-strategies-for-your-app) | `[V-doc]` | 30-second limits; system scheduling. |
| [Modifying content in newly delivered notifications](https://developer.apple.com/documentation/usernotifications/modifying-content-in-newly-delivered-notifications) | `[V-doc]` | Extension time limit. |
| [Scheduling a notification locally](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app) | `[V-doc]` | System delivery; no app runtime implied. |
| [Accessing data when the store changes](https://developer.apple.com/documentation/coredata/accessing-data-when-the-store-changes) | `[V-doc]` | Core Data WAL default. |
| [SQLite: Write-Ahead Logging](https://www.sqlite.org/wal.html) | `[V-doc]` | SQLite's own documentation, not Apple. |
| [SQLite: How to corrupt](https://www.sqlite.org/howtocorrupt.html) | `[V-doc]` | Backup safety and corruption modes. |
| Tallylane PRODUCT.md, ARCHITECTURE.md, COMPLIANCE.md, docs/DEVICE-FINDINGS.md | `[V-project]` | Existing evidence and decisions; not re-verified. |

Context7 documentation was used for lookup, but the citations above are the primary pages. No Firecrawl or web search was needed after the primary URLs were identified.
