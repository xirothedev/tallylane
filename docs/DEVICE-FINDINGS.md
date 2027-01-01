# SDK and device verification findings

**Physical-device verification is partial.** The results below do not validate the remaining checklist. API documentation must not be entered as an experimental result.

## Personal Team preflight — 2026-12-08

A read-only preflight found the previously used iPhone 12 Pro Max paired and
available. The device still contains both `dev.xirothedev.tallylane` and the
separate `dev.xirothedev.TallylaneDeviceProbe`; their presence was observed,
not their contents. No app was installed, launched, replaced or removed.

The Tallylane project references team ID `X3H779CJ83`, and a locally cached
development provisioning profile for the app reports the same team ID and a
personal name. The locally cached LUMA profiles have a different team ID.
The owner subsequently confirmed in Xcode that this team is a Personal Team;
the profile's developer-certificate fingerprint also matched an identity
listed locally. This is not proof that signing or installation will succeed.
Do not use the former organization's credentials. A future test should use a
new, independently checked bundle ID
so neither existing app nor its data is overwritten. Building/signing may
require new Apple provisioning resources, and installing a new build on the
physical device requires separate owner approval. No OAuth flow was tested.

At the same checkpoint, Xcode 27 built the Debug iOS app for that device with
the owner-confirmed Personal Team and separate bundle ID
`dev.xirothedev.tallylane.personalsmoke20261208`. A read-only exact-bundle
query before the build returned no installed app for that ID. Xcode created a
development provisioning profile for the separate ID. Inspection of the built
app confirmed the intended bundle ID and team; its signed entitlements contain
the application/team identifiers and development debugging entitlement, with
no app-group entitlement. Build succeeded with one job and parallel testing
disabled; a warning said App Intents metadata extraction was skipped because no
AppIntents framework dependency was found. Log:
`LocalExports/PersonalTeamBuild-2C80684D-D694-4012-A4B0-BED9E14EBF19.log`.
This is a signed build, not an install, launch, OAuth test, data-protection test
or proof that any App Intent is available. No test or new app was run on the
physical device as part of this build.

With explicit owner approval for this one installation and launch, the first
installation attempt failed before launch. CoreDevice reported that the device
had reached its maximum number of installed apps using a free developer
profile, naming the Tallylane app, DeviceProbe, and
`dev.xirothedev.tallylane.uitests.xctrunner`. A subsequent read-only exact-ID
query confirmed the latter is installed as `TallylaneUITests-Runner` and is
marked removable. Its container contents were not inspected; do not assume it
contains no data. No app or data was removed, no existing app was overwritten,
and no launch or OAuth test occurred. A decision about that exact runner is
required before attempting to free a slot; an install approval is not deletion
approval. The installation failure is specific to this observed device state,
not proof of a universal numeric limit.

The owner then separately approved removing only
`dev.xirothedev.tallylane.uitests.xctrunner`, including any data in that
runner's own container. The uninstall command reported success, and exact-ID
read-only checks no longer listed the runner; they continued to list the
original Tallylane and DeviceProbe apps. This does not independently establish
the state of either app's data. A retry of the separate app installation was
started after verifying that the new bundle ID was not listed. CoreDevice
subsequently reported a successful installation of that separate ID, which an
exact-ID query also listed. This does not by itself establish that the app
launched, rendered a screen, or performed an OAuth sign-in.

CoreDevice then reported a successful launch of the separate app; a read-only
process listing showed its executable running from the installation path
reported for that app. The owner reported that the app and sample content were
visible normally. This is a narrow launch/display smoke check, not an automated
UI test or verification of navigation, OAuth, production storage, background
execution, notifications, locked access or real data. The signed app's embedded
development profile reported expiration `2026-12-15 14:36:58 UTC`. The
separate test app remains installed; no removal was authorized.

## Synthetic forecast calculation — 2026-12-07

Eight DEBUG-only forecast tests passed on the dedicated iOS 27.0 Simulator and
in a separately assembled Linux ARM64 test package using the same Swift source
files. A later Simulator regression run passed 27 selected forecast, spending,
amount-input and transaction-input tests. No forecast UI, persistence, real
financial data, or physical-device behavior was tested. Exact source identities,
local logs and limits are in
`docs/research/synthetic-forecast-foundation.md`.
At a later source checkpoint that retained positive synthetic source versions,
the same eight forecast tests passed on Linux ARM64 and 27 selected regression
tests passed on the Simulator. Source existence and revision status were not
verified by those tests.

On 2026-12-08, a subsequent source checkpoint passed 14 synthetic forecast
tests on Linux ARM64 and 33 selected forecast/input regression tests on the
dedicated Simulator. It tests a separate month-boundary helper and supplied
fake source states, not actual ledger source validation, period integration,
forecast UI, or a physical device. See the linked research note for manifests,
logs, pre-existing warnings, and exact limitations.

A later Simulator checkpoint executed 51 selected forecast, repository, and
financial-input tests: 50 passed; the protected-directory/SQLite sidecar
metadata test was skipped because metadata was unavailable on that Simulator.
The synthetic ledger-source snapshot test passed. This is not verification of
protected storage, concurrent writer behavior, a production forecast, or a
physical device. See `docs/research/synthetic-forecast-foundation.md`.

The subsequent synthetic allocation checkpoint passed seven selected Linux
tests. The iOS Simulator regression run executed 58 selected tests: 57 passed
and the same protected-storage metadata test was skipped. The allocation
helper is not wired into a forecast or tested on a physical device; see the
research note for source identities, warning and limitations.

At the next checkpoint, 21 portable synthetic forecast/allocation tests passed
on Linux; 59 selected Simulator tests executed with 58 passing and the same
protected-storage metadata test skipped. A synthetic ledger adapter applied
explicit month boundaries to current records. No allocation integration,
production storage, forecast UI, or physical-device behavior was verified.

The later actual-only forecast gate was tested on Simulator: 59 selected tests
executed, 58 passed, and the protected-storage metadata test was skipped. The
gate intentionally does not produce a complete forecast total. See the
research note for exact source identities and remaining integration work.

A later DEBUG fixture assembler checkpoint executed 64 selected tests on
Simulator: 63 passed and the protected-storage metadata case was skipped.
It combines synthetic period/ledger inputs and explicit fixture allocations;
it does not validate production approvals, storage, a forecast UI, or a
physical device. See the research note for source identities and limitations.

The DEBUG-only forecast preview passed three selected iPhone Simulator UI tests
and two compiled-app localization tests after an earlier accessibility-size
test failed before scrolling. The earlier run also hit an Xcode diagnostics
timeout. The preview uses only fixed in-memory fixtures and is not reachable
from ordinary app launch. This is not an iPad, VoiceOver, real-device, or
production-data verification; see the research note for result bundles.

At the later source checkpoint, all three preview UI tests and two compiled
localization tests passed on iPhone Simulator, including source removal and the
Vietnamese forecast-time-zone label at accessibility text size. There is still
no real-device or VoiceOver evidence for the preview.

The same three preview UI tests and two compiled-app localization tests passed
on an iPad Pro 11-inch (M5) iOS 27.0 Simulator at the matching input checkpoint.
The iPhone Simulator was shut down without erasure before this sequential run.
No physical iPad, VoiceOver, or user financial data was tested.

The first unified Work UI checkpoint on iPhone Simulator did not complete:
`LocalExports/UnifiedWorkPhone-AB73608D-6499-4044-B734-F73E82752AB2.xcresult`
records the UI-test runner being killed before its connection was established.
No selected UI test result can be inferred from that run. The corresponding
synthetic prototype package passed 20 Linux tests and one catalog test, but
those do not verify SwiftUI or navigation on iOS. That local Docker run did not
record a complete before/after input manifest, so it is not a cross-platform
snapshot-parity checkpoint.

A subsequent single-test retry reached the test's launch step but did not
complete: the Simulator launcher reported Mach error -308 and the bounded
command exited 124. See
`LocalExports/UnifiedWorkPhoneRetry-4F15422C-66A1-4AC0-A9A9-C4048D7B5966.log`.
An independently launched DeviceProbe test was also observed targeting the
same Simulator during that retry. The overlap is a possible confounder, not a
proven cause. No further Simulator test was started and the unrelated process
was not stopped or modified. The unified Work UI remains unverified on iOS.
The other `xcodebuild` later exited, but its `simctl diagnose` subprocess was
still running independently on that Simulator when checked. No termination or
Simulator shutdown was attempted; verification remains deferred until that
activity finishes and the destination is available.

After the competing activity ended, an isolated iPhone Simulator checkpoint
passed 13 `PrototypeStoreTests` and four selected UI tests: unified Work
navigation, accepting a suggested Task from Inbox, renewed Automation approval,
and compact Work/Inbox row geometry. Result bundle:
`LocalExports/UnifiedWorkPhoneIsolated-C260A8AD-61AA-42F7-AA13-8E544ADEAEF2.xcresult`.
The selected source manifest was unchanged during the run, with SHA-256
`d3d2123799bdedb28d30e1137026a78cb7ce020d248a43a168dfc94bd1b49875`.
This supersedes neither the failed attempt nor its diagnostic limits; it does
not establish real-device, VoiceOver, or iPad behavior.

At the same input-manifest digest, two selected landscape iPad Simulator tests
passed: Work/Inbox selection and opening the existing prototype Chat from Work
and from the main navigation. Result bundle:
`LocalExports/UnifiedWorkIPad-AB37BC33-6B30-4836-B3CA-81B9378B796C.xcresult`.
This checks selected wide-layout navigation only, not the planned unified Chat,
VoiceOver, other window sizes, or physical iPad behavior.

The new, not-yet-integrated unified Chat state was tested separately: three
state tests passed on Linux and the same three passed on iPad Simulator. The
first iOS build exposed that the synchronized app target also picked up the
package source; it failed with missing `ChatContext` rather than running tests
(`LocalExports/UnifiedChatStateIPad-7F878A7F-4083-41E9-9992-BAC5587C6DD4.log`).
After excluding the package-only source from that app target, the retry passed
(`LocalExports/UnifiedChatStateIPadFix-101D74C9-6332-4524-BF1F-0A7A6C4A9D22.xcresult`,
input-manifest SHA-256 `1e5286457e6d558e4f3112b6be448cae7511a063593ac6ac84a4774de72b4d4b`).
The Linux run's before/after manifest was unchanged, SHA-256
`9d3ff6749b3985649da8c56912cde9ef79f72f2d968d5ad89b6c0e7e8c10958f`.
These state tests do not exercise the existing Chat UI, marked-text handling,
persistence, account isolation, or an actual model.

After integrating the session into the prototype UI, the first iPhone
checkpoint compiled and reported 13 selected unit tests and three UI tests
passing, but the context-replacement UI test failed because it could not find
the expected keep-current-context button. The command was stopped by its
300-second bound while Xcode collected diagnostics; it is not a passing suite.
Log: `LocalExports/UnifiedChatPhone-8AF3A193-AE5D-49EE-AD43-3510BEF49A06.log`.
The selected input manifest was unchanged during that run (SHA-256
`beb7e6b9689a474d8b6be0a283ed3d0a0b511420254c2c3942943f2853c74241`).
The IME-related tests use programmatic UIKit calls and policy seams; they do not
verify real Vietnamese keyboard composition or VoiceOver. Diagnosis of the UI
failure continued in the targeted retry below.

A targeted retry reproduced the failure. Its captured accessibility tree
showed both replacement actions and a disabled Send button, but each child
inherited the parent `chat.attachment` identifier instead of its own identifier.
The identifier was moved to the attachment label, preserving distinct action
identifiers. The failed diagnostic run is recorded at
`LocalExports/UnifiedChatReplacementDebug-F5AD113D-AC45-43E4-8494-D891E8B10A5B.log`;
the fix was then verified by the targeted iPhone Simulator test, which passed:
`LocalExports/UnifiedChatReplacementFix-9FB1429F-D97C-420D-9BD6-B46EDB8952BD.xcresult`.
Its unchanged selected input-manifest SHA-256 was
`4b1c660f5467287fa1d7a09544e8cb05b36324ad990286b29f0185a27ade51eb`.
The targeted test exercises keeping the original attachment; this is not a
real IME, VoiceOver, or physical-device verification.

A later run at that same source-manifest digest reported all 13 selected unit
tests and the first three UI tests passing, including attachment replacement.
It did not complete the fourth UI test before its 300-second limit; after Chat
closed, XCTest reported an app-animation idle timeout while waiting for the Work
view. The run is not a complete suite pass:
`LocalExports/UnifiedChatPhoneFinal-C6310476-11A9-4495-986B-A8ADCB3A7D74.log`.
The remaining test passed when rerun independently at the same source digest:
`LocalExports/UnifiedChatSampleRetry-18D82FB2-6DD6-450C-B4AC-060951B7AB9F.xcresult`.
This establishes a targeted pass, not that the interrupted combined run passed
or that its idle timeout cannot recur.

Three wide-layout iPad Simulator tests passed at the same input digest:
`LocalExports/UnifiedChatIPadWide-C22A8DD4-F090-4A87-9E99-85DE520E241A.xcresult`.
They cover Work/Inbox selection, the context panel, restoring its draft, and
opening main Chat. They do not verify maximum accessibility text size, actual
IME composition, VoiceOver, or physical iPad behavior.

A selected iPhone Simulator UI test also passed at accessibility XXXL text
size, checking that an attachment and its removal action are reachable:
`LocalExports/UnifiedChatAccessibilityPhone-3E3406D1-1946-4D6F-B747-14B696E46406.xcresult`,
unchanged selected input-manifest SHA-256
`af4f2b051220cbaa3984d8a6884d3a3be97ed6b9d571e5d30f09058942aab5d3`.
It did not exercise a pending replacement at that size or VoiceOver.

Apple's current [`markedTextRange` documentation](https://developer.apple.com/documentation/uikit/uitextinput/markedtextrange)
describes marked text as provisional, and the Simulator 27.0 SDK declares
`textViewDidChange` and `unmarkText`. These sources did not establish real IME
delegate callback ordering; the proposed callback seam remains a simulator
test, not evidence for real Vietnamese keyboard behavior.

The callback seam was subsequently tested on iPhone Simulator. A test using
programmatic marked text checked that provisional text is not committed and
that final text is committed before the composition flag is cleared; five
existing policy tests and one Chat close/reopen UI test also passed:
`LocalExports/ChatCompositionSync-91F3270A-B5EE-48B7-AB1C-078254ED16A5.xcresult`.
The unchanged selected input-manifest SHA-256 was
`5bc73006a02bfb30c3eed77816510ac18ff196f8020801a3aade816c7632dfb7`.
The run reported pre-existing main-actor warnings in the older policy tests;
their actor annotations were then updated. A separate rerun passed the six
composition tests and six Chat state tests without those warnings:
`LocalExports/ChatCompositionActorFix-1D921970-1740-46A6-986F-4B6EFC1B75B9.xcresult`,
unchanged selected input-manifest SHA-256
`9cc66e83c422f6ee3e0860312fdc53168ba7e9d7cf0d6fc3dfbc2be5131707b7`.
This seam test calls the synchronization code directly and does not establish
the sequence of callbacks from a real Vietnamese IME.

After adding visible prototype/sample-response disclosure, a later iPhone
Simulator run passed the composition seam and two localization tests, plus
three UI tests covering the sample reply, context replacement, and attachment
removal at accessibility XXXL text size:
`LocalExports/UnifiedChatDisclosurePhone-56319C98-CDEF-457C-858A-B8B66F70E18B.xcresult`.
The unchanged selected input-manifest SHA-256 was
`8bb96393f304c70cad3296a240fafb56ca9d64745898f9bbd287e90e6efd6716`.
The Linux package and source-catalog checks also passed at their separately
recorded input manifest (`76d69f8ef99838298ffdf1de103a6b53fd024b8d223ae484342d3e05532d9734`).
These results do not verify VoiceOver, real keyboard IME composition, account
storage, or model integration.

At that same manifest digest, two selected wide-layout iPad Simulator tests
passed after the prototype disclosure was added:
`LocalExports/UnifiedChatDisclosureIPad-AA8D2F76-AAA0-45BC-B482-AD996DC2CDAD.xcresult`.
They verify selected navigation and draft restoration, not real IME or
VoiceOver behavior.

A later Release-configuration iPhone Simulator build, with signing disabled,
also succeeded after the synthetic forecast and memory experiments were added:
`LocalExports/ChatForecastReleaseSimulator-72005FE9-CC24-4D8C-9EB9-F27105890F01.log`.
The selected input-manifest SHA-256 was
`0b2e6721492988379b94796b0d7283d7525f0d36914d0c98a53f7ae10b2db022`.
This is a compilation result only, not a signed release, Release UI test, or
physical-device verification.

## Separate diagnostic app — 2026-12-07

With separate owner approval, the updated diagnostic app ran only
`ProbeClaimRegistryTests.testNewSyntheticClaimRegistrySurvivesReopen` on the
iPhone 12 Pro Max, iOS 27.3 (24C5037i). The single test passed: it created a
new test-owned temporary registry with the required current metadata, claimed
one synthetic ID, reopened it and rejected another claim. The test attempted
to remove its own temporary directory; cleanup was not independently verified.
The device reported `passcodeRequired: false` and `unlockedSinceBoot: true`
immediately before and after the test. The signed diagnostic bundle had the
expected separate identifier, debugging enabled, and no app group. Result:
`LocalExports/DeviceProbePhysicalClaim-2F14A2A0-740D-4A54-B327-1EF87EAE305D.xcresult`;
unchanged build/test input-manifest SHA-256
`4e569ca7e62c3db4c75f961c49f7c5342774be518578d575ad40c0fa47944bec`.
No background request or notification was submitted. This does not verify
system scheduling, termination, locked access, before-first-unlock, backup,
restore, concurrent device processes, or every sidecar lifecycle. The updated
diagnostic app remains installed; this does not validate Tallylane's container.

The diagnostic UI's read-only pending-request check passed one targeted
Vietnamese UI test on the dedicated Simulator after scrolling to the stale-state
warning. An earlier run failed that warning assertion before the test scrolled;
the query itself returned. The earlier run's 62 unit tests passed with four
metadata skips. Results and source identities are in the synthetic verification
plan. This did not submit or cancel a request, test system invocation, or run on
the physical iPhone.

At the subsequent source checkpoint, 61 diagnostic Simulator tests passed and
four protection-metadata cases were skipped. One test interleaved an isolated
read and a synthetic WAL commit on a second connection; another checked a
post-read validation failure. This is not evidence of actual system task
execution or physical-device behavior. Result and source identity:
`LocalExports/DeviceProbeConsistentSnapshot-BA8886CB-3501-4C13-AB4E-69D6DC81E53E.xcresult`,
input-manifest SHA-256
`854a1944706980408989c8c22c1787581cbbf5913554ae4308647b57654b7c9b`.
No new build was installed on the iPhone.

At a later source checkpoint, the diagnostic observation UI and handler built
on the dedicated iOS 27.0 Simulator. The unit suite executed 63 tests: 59
passed and four protection-metadata cases were skipped. The suite used fake
operations; it did not exercise UI interaction or actual background execution.
Result: `LocalExports/DeviceProbeSnapshot-7E48292B-7D2F-44DA-9512-9B8ED526CE9F.xcresult`;
the source-manifest SHA-256 was
`32b1b10a108444ee0f59a6c4d88628b5c226ad46af50f50d373a762516114363`,
unchanged before and after. The same source manifest was used for a Release
Simulator build, which failed at the intentional diagnostic-only guard:
`LocalExports/DeviceProbeReleaseGuard-494D35E2-E71C-4381-98BA-A7B52D40D506.xcresult`.
The UI's scheduling control remains disabled. This source was not installed
on the iPhone, and no background request or notification was submitted.

A separate macOS synthetic-store helper exited its own process immediately
before and after commit. Fresh processes observed rollback and retained,
idempotent completion respectively. This is not iPhone termination, power loss,
locked-device access, or system backup/restore; the source identity and local
logs are recorded in the synthetic verification plan.

The incomplete `Tools/TallylaneDeviceProbe` Debug target built for iOS
Simulator; its Release target failed at the intended compile-time guard. Five
in-memory completion-gate tests passed on a dedicated iPhone 18 Pro Simulator
running iOS 27.0. Xcode 27.0 used one job with parallel testing disabled; the
result bundle is `LocalExports/DeviceProbeGate-20261207.xcresult`. The matching
before/after source-manifest digest and full limitations are recorded in
`docs/research/synthetic-background-verification-plan.md`. No background task,
notification, durable store, locked access, or physical iPhone was exercised.

With separate owner approval, on 2026-12-07 the diagnostic app was signed and
installed under its own bundle ID on the iPhone 12 Pro Max, iOS 27.3
(24C5037i), after a read-only check found no existing app with that ID. Xcode
27.0 ran only `ProbeRunLocationTests.testNewRunRequiresProtectionMetadata`:
1 test passed. While the owner reported the phone unlocked, the test created
a uniquely named test-owned temporary directory and an empty synthetic file,
observed Class C protection metadata for both and backup exclusion on the
directory, and attempted to remove its temporary directory on exit. Cleanup
was not independently verified. The signed app had no app group, and its
handler remains fail-closed; no background request or notification was
submitted. The diagnostic app remains installed. Result:
`LocalExports/DeviceProbePhysicalLocation-20261207.xcresult`; input-manifest
SHA-256 `a7a874e5a2f234e84dbdf7da50e0d72aeb047bb11022fa379eea7e0bf2470267`,
unchanged across build and test. This is not evidence for SQLite or its
sidecars, device-locked access, before-first-unlock behavior, system backup,
restore, or actual background execution. It does not validate Tallylane's
separate app container.

Before that device check, the current unconnected coordinator, policy, store,
and location tests ran on the dedicated iPhone Simulator: 26 passed and one
protection-metadata case was skipped. See
`LocalExports/DeviceProbeCoordinator-20261207.xcresult` and the verification
plan for the source manifest and limitations.

The owner separately approved updating the diagnostic app and running only
`ProbeProtectedStoreTests.testNewSyntheticWALFilesHaveProtectionMetadata`.
On the same iPhone, while the owner reported it unlocked, that one test passed.
In a newly created synthetic test directory, the test opened a WAL-mode SQLite
database, recorded one synthetic result, observed Class C metadata for the
database and the live WAL and SHM files, and reopened the database with the
expected result. It attempted to remove the test-owned directory; cleanup was
not independently verified. Result bundle:
`LocalExports/DeviceProbePhysicalWAL-20261207.xcresult`; source-manifest
SHA-256 `e49f7698ea55e2d4217bbf494e045edb2915a8c9e8c909755682616d1aa79194`,
unchanged through build and test. This does not verify every sidecar lifecycle,
the protected-store wrapper's positive path, locked access, before-first-unlock,
system backup or restore, or background execution. No task was submitted and
no notification was sent; the separate diagnostic app remains installed.

With another explicit approval, the same unlocked iPhone ran only
`ProbeProtectedStoreTests.testProtectedStoreStagesCompletesAndReopensSyntheticRun`.
That test passed: it created a new protected synthetic store, staged one
occurrence, committed a synthetic result, reopened the store and observed the
same result. The test attempted to remove its own temporary directory; cleanup
was not independently verified. Result bundle:
`LocalExports/DeviceProbePhysicalProtectedStore-20261207.xcresult`; unchanged
source-manifest SHA-256
`d569fe45c1f999c552f22cce7f89278dfdca3845f97503a2081a8ac9c3f9c82b`.
This does not prove background execution, locked access, before-first-unlock,
or the protection of transient sidecars throughout their lifecycle.

With separate approval, the owner-confirmed unlocked iPhone ran only
`ProbeRegistryTests.testSyntheticRegistryReopensAndPreservesObservation`.
The test passed: it created a new synthetic registry and version 3 store,
staged and completed a synthetic occurrence, and reopened the registry to
read its synthetic invocation observation and result. Cleanup of its own
temporary directory was attempted but not independently verified. Result:
`LocalExports/DeviceProbePhysicalRegistry-20261207.xcresult`; unchanged input
manifest SHA-256
`cab97237706d340294b757860aa0a8387d53bc30c5a35b37444bf4744a3d666c`.
This does not establish process-termination recovery, actual scheduler
invocation, locked access, before-first-unlock behavior, or protection of
transient SQLite sidecars. No background task was submitted and no notification
was sent.

The subsequent unconnected synthetic SQLite experiment initially failed its
concurrent-writer test with `SQLITE_BUSY`; after testing explicit retry and a
test-only bounded wait, 10/10 gate and store tests passed on macOS and on the
same Simulator. See `docs/research/synthetic-background-verification-plan.md`
for both result bundles, source identity, and limitations. This does not prove
crash recovery, file protection, actual background execution, or real-device
behavior.

An additional unconnected empty-file location experiment passed its two
existing-path and symlink rejection tests on the same Simulator. Its positive
protection-metadata test was skipped because the Simulator did not expose the
required metadata; overall the suite had 12 passes and one skip. No actual
device, SQLite sidecar, or locked state was tested. Result bundle:
`LocalExports/DeviceProbeLocation-20261207.xcresult`.

## iPhone synthetic-data checks — 2026-12-06

- On an iPhone 12 Pro Max running iOS 27.3 (24C5037i), Xcode 27.0 built and signed the current uncommitted Debug app. The connected device was paired and Developer Mode was enabled. These checks used synthetic data only.
- The app unit suite ran on the physical iPhone: 110 tests passed, including five programmatic marked-text policy tests. The test that creates a synthetic SQLite database and its WAL/SHM files observed the expected protection metadata and backup-eligibility values while those files existed, and reopened the database with the expected schema. This does not prove behavior while locked or before first unlock, actual backup/restore, or protection throughout every file lifecycle.
- The original protection test failed twice because its own extra fixture table violated the ledger's strict schema validation. The test now verifies that rejection, drops only its synthetic fixture table, and then successfully reopens the ledger. No product security check was relaxed. Results: `LocalExports/physical-iphone-protection-repro.txt` and `LocalExports/physical-iphone-unit-suite.txt`; artifacts are local and may contain device or signing details.
- Two physical-device UI tests passed: retaining a draft across Chat dismissal and reopening; sending and reopening with an empty draft. A user manually reported that a Vietnamese synthetic sentence retained its characters and diacritics across dismissal and reopening. Neither the automated input nor that manual observation proves an active marked-text composition or covers all input methods.
- In a later manual check, the owner reported that the synthetic unsent draft “Chi tiêu tháng này” retained its characters and diacritics after swiping Chat closed and reopening it on the same iPhone. This is a user-reported interaction, not evidence of an active marked-text composition or a VoiceOver test.
- The owner also reported that VoiceOver labels and activation worked for the Work, Inbox, Chat and close controls during a manual iPhone check. This is a narrow owner-reported smoke test, not a complete VoiceOver or accessibility audit across screens, text sizes, or languages.
- Still unverified: app access while locked and before first unlock, backup/restore of the database and sidecars, real marked-text transitions, hardware keyboard/paste, broader VoiceOver and interactive dismissal cases, Foundation Models and PCC. No real financial data is authorized on the basis of these partial checks.

### Locked-device synthetic file probe

After a first device unlock, a separately enabled test created a synthetic ledger in a unique app-container directory and a synthetic control file with `FileProtectionType.complete`. The test reopened the ledger while unlocked and confirmed the control file's protection metadata. On the Mac, the unlocked control and ledger were readable; the copied ledger passed SQLite `integrity_check` and contained one synthetic record.

The first locked-copy attempt is **inconclusive**: the device reported locked before the transfers but unlocked afterward. On a second attempt, `devicectl` reported the device locked before, between, and after the transfers. It could not open the complete-protection control for reading, but copied the `completeUntilFirstUserAuthentication` ledger successfully; the copied ledger matched the unlocked copy's SHA-256 and passed `integrity_check` with one synthetic record. This is an observation of the developer file-transfer service, not proof that the app can execute or access files while backgrounded and locked. The ledger was closed and no WAL/SHM sidecars were present during the locked-copy test. The test does not cover before-first-unlock, backup/restore, or other devices. Local artifacts: `LocalExports/lock-probe-348FDB10-CBB8-4E9F-BA6C-48CF3D75FA99/`; they include synthetic data and device paths.

The owner identified this iPhone as a daily-use device and has no separate test iPhone. No device erase, system backup, or restore was attempted. A safe restore verification remains open; do not treat the synthetic file copy as a backup or restore.

### Restart and first-unlock attempt

On 2026-12-06, after the owner reported restarting the same iPhone and before the owner reported entering the passcode, CoreDevice showed the device as unavailable. The lock-state request and attempts to copy both the synthetic ledger and complete-protection control failed with CoreDevice error 4016, before file access. This does **not** establish the actual first-unlock state, that file protection caused the failures, or whether the app could access its files before first unlock. After the owner reported unlocking, the initial lock-state query timed out, but both files were successfully copied. Each copy matched its pre-restart SHA-256; the copied ledger passed SQLite `integrity_check` and contained one synthetic record. A subsequent lock-state query returned `unlockedSinceBoot: true` and `passcodeRequired: false`. This is a host-side integrity check, not an app-level reopen or system backup/restore. Local logs: `LocalExports/lock-probe-348FDB10-CBB8-4E9F-BA6C-48CF3D75FA99/before-first-unlock-attempt.txt` and `after-reboot-unlocked.txt`; logs may contain device identifiers.

### Isolated synthetic SQLite snapshot and recovery

On 2026-12-06, `SyntheticBackupRecoveryTests` created a synthetic ledger with a transaction revision and a pending manual duplicate review, confirmed a live WAL with frames, used GRDB's database backup API into a separate file, changed the source after the snapshot, and reopened a copy in a fresh isolated directory. The recovered repository retained the expected transaction, revision, total, pending review and candidate, and passed SQLite `integrity_check`. A second test rejected an intentionally invalid synthetic database without changing its contents or the separate source. These tests exercise test-only copy/reopen procedures; they do not implement a user-facing backup or restore feature.

The final 112 app unit tests passed on the physical iPhone, including both recovery tests (`LocalExports/physical-unit-backup-recovery-final.txt`, result bundle `Test-Tallylane-2026.12.06_18-09-54-+0700.xcresult`). Both recovery tests passed on iPhone 18 Pro and iPad Pro 11-inch simulators (`LocalExports/simulator-synthetic-backup-recovery-final.txt` and `LocalExports/ipad-simulator-synthetic-backup-recovery.txt`). On the simulators, the recovery tests intentionally exercise `LedgerRepository` directly because required file-protection metadata was unavailable; they do not verify `LedgerStorage` protection. The first simulator attempt failed closed at protected open; the existing metadata test independently reported a skip for unavailable protection metadata.

The snapshot test is not an Apple Device Hub container import, iCloud or Finder backup/restore, a multi-store atomic snapshot, a lock-state or before-first-unlock test, or a guarantee of crash/power-loss durability. The app's manual-entry UI still uses synthetic in-memory data; these results do not authorize real financial storage.

Primary references: [SQLite backup/corruption guidance](https://www.sqlite.org/howtocorrupt.html#_backup_or_restore_while_a_transaction_is_active), [GRDB database backup](https://github.com/groue/GRDB.swift#backup), [Xcode 27 release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes), and [Apple device restore guidance](https://support.apple.com/en-us/118105). Firecrawl CLI reached the SQLite and Apple Support sources through the self-hosted server; the Apple Developer Forums page returned a verification screen rather than the discussion itself.

### Simulator regression checkpoint — 2026-12-06

The previous iPhone Simulator destination was no longer available, so the first full-suite invocation failed before running tests (`LocalExports/iphone-simulator-full-checkpoint.txt`). New, separately named iPhone 18 Pro and iPad Pro 11-inch (M5) simulators were created; existing simulator directories were not erased. Xcode 27.0 and iOS 27.0 Simulator were used, with one destination at a time, `-jobs 1`, and parallel testing disabled.

- iPhone: the full Debug suite ran: 111 unit tests passed and one protected-storage metadata test was skipped because protection metadata was unavailable; 48 UI tests passed and 10 iPad-only UI tests were skipped. Log: `LocalExports/iphone-simulator-full-new-device.txt`; result: `Test-Tallylane-2026.12.06_19-49-26-+0700.xcresult`.
- iPad: `AppShellTests`, `Issue16AcceptanceTests`, and `PrototypeFlowTests` ran using existing build products: 21 UI tests passed and 14 were skipped. Ten skips were iPhone-only tests; four required an accessibility text size not enabled on this simulator. Log: `LocalExports/ipad-simulator-adaptive-checkpoint.txt`; result: `Test-Tallylane-2026.12.06_20-16-06-+0700.xcresult`.
- Those four iPad-only skipped cases were then rerun with the simulator set to `accessibility-medium`: all four passed, without skips (`LocalExports/ipad-accessibility-size-checkpoint.txt`; result: `Test-Tallylane-2026.12.06_20-39-15-+0700.xcresult`). This is one accessibility text size, not a complete text-size or VoiceOver audit.
- After returning the iPad simulator to the standard `large` content size, the synthetic manual-entry and capture suites ran separately: 23 tests passed, with no skips (`LocalExports/ipad-simulator-manual-entry-checkpoint.txt`; result: `Test-Tallylane-2026.12.06_20-40-45-+0700.xcresult`). Capture-test attachment names mentioning iPhone are labels, not the destination used in this run.

These results do not establish VoiceOver, real input-method marked-text behavior, physical-device accessibility or protected-storage behavior. The physical iPhone checks above were separate earlier runs; this checkpoint did not rerun them. Local result bundles and logs may contain device or signing information.

## Local environment inventory — 2026-12-04

Read-only toolchain inspection found Xcode 27.0 (27A266a), Swift 6.4, and iOS/iOS Simulator SDK 27.0. Xcode listed a physical iPhone as offline. The FoundationModels iOS 27 SDK interface contains image attachment declarations; this inventory does not establish actual model availability, language or vision capability, or real-device behavior.

## Simulator scaffold — 2026-12-04

- Built the SwiftUI scaffold for iPhone 18 Pro and an iPad Pro 11-inch simulator using iOS 27.0, Xcode 27.0 and `CODE_SIGNING_ALLOWED=NO`.
- Two localization unit cases and two Vietnamese/English navigation and Chat dismissal UI cases passed on each device family. iPhone unit and UI cases passed in separate test sessions; the iPad cases passed in one sequential session.
- Earlier test sessions were interrupted; an iPad simulator-service launch failed before a later successful sequential run. These were not reported as passing sessions.
- The last iPad test used `-jobs 1`, disabled parallel testing, and reused existing build products. All simulators were shut down afterwards. A new Tallylane iPad simulator was created; existing simulator data was not erased.
- These are placeholder screens, not a finished design or financial app. No physical device, actual model inference, iCloud, Shortcuts, background scheduling, accessibility audit, or owner UI approval was tested.

## Shared prototype package — 2026-12-04

- The app links the local `TallylanePrototype` package. Its synthetic,
  session-only state is not a financial domain implementation.
- On `homelab` (Ubuntu 24.04, x86_64), the package built and all 11 prototype
  unit tests passed in a Swift 6.3.2 Docker container. This does not test an
  iOS binary. The Mac's Swift 6.4 also passed those 11 package tests.
- With Xcode 27.0 and the iOS 27.0 iPhone 18 Pro simulator, the app built and
  all 13 app unit tests passed. Two selected UI smoke tests passed: Vietnamese
  navigation/chat dismissal and the fixture Inbox approval flow. These checks
  do not cover the full UI suite, iPad, or a physical device.

## Environment for each test run

| Field | Value |
| --- | --- |
| Date, tester | Not recorded |
| Device and iOS build | Not recorded |
| Xcode, Swift, and SDK | Not recorded |
| App commit / capability configuration | Scaffold not yet committed; no model, sync, or Shortcuts capabilities tested |
| Locale, time zone | Not recorded |
| Apple Intelligence/model and download status | Not recorded |
| iCloud / ADP / Background App Refresh / permissions | Not recorded |

## Inherited and extended checklist

| # | Test | Result | Evidence / limitations |
| --- | --- | --- | --- |
| 1 | Notification automation from banks/wallets: confirmation prompts, locked device, background, restart, and after several days | Not tested | — |
| 2 | Actual Title/Subtitle/Body/Date/App/Bundle ID/Sender fields for each app | Not tested | — |
| 3 | Hidden previews, Focus, summaries, grouping, muted notifications, and Face ID app lock | Not tested | — |
| 4 | Message and Wallet Transaction: fields, Vietnamese cards, automatic execution, and amount source | Not tested | — |
| 5 | Time of Day → Get Contents of URL → intent: latency, offline use, locked device, and errors | Not tested | — |
| 6 | App Intent runtime/network; expiration and LongRunningIntent availability in the SDK | Not tested | — |
| 7 | Vietnamese, tokens/context, guardrail errors, and categorization: rules versus rules + model | Not tested | — |
| 8 | SpotlightSearchTool or alternative retrieval: symbols, Vietnamese, and context cost | Not tested | — |
| 9 | NLEmbedding/NLContextualEmbedding for Vietnamese, only if needed | Not tested | — |
| 10 | UserNotifications: test more than 64 pending notifications, repeating notifications, rebuilding, and permissions | Not tested | — |
| 11 | SwiftData/CloudKit: schema, migration, sync, ADP on/off, and deletion | Not tested | — |
| 12 | Cross-check EVN tables against signed documents and real bills if an electricity calculation utility is added | Not tested | — |
| 13 | Model respond calls in foreground/BGTask/intent, locked/unlocked; speed, rate limits, memory, and expiration | Not tested | — |
| 14 | Missed schedules, force-quit, time zone changes, retries, and duplicate prevention for Inbox/Task/actions | Not tested | — |
| 15 | Multiple devices with iCloud enabled: prevent the same automation from executing the same scheduled run more than once | Not tested | — |
| 16 | Citation links to original data; source edits/deletion; denied permissions and model unavailability | Not tested | — |

## Template for recording a result

- Test ID and time:
- Initial conditions and permissions:
- Steps performed:
- Expected behavior according to PRODUCT.md:
- Actual observations:
- Logs/screenshots/fixtures with sensitive data removed:
- Limitations and untested cases:
- Conclusion: pass / fail / insufficient evidence:
- Flag changes or work items to open:

Keep accounts, real amounts, notification content, and secrets in local test data that is not committed. Add only reviewed fixtures with sensitive data removed to the repo. When the SDK/OS/model changes, record a new test run rather than assuming previous results still apply.

### VoiceOver audit retry, 2026-12-09

The current accessibility changes built successfully for the iOS Simulator with
`-jobs 1 -parallel-testing-enabled NO`. A targeted `AccessibilityAuditTests`
run on the iOS 27.0 Tallylane Verify iPhone simulator compiled the app and test
targets and started the first case, but stalled launching the app before an
audit assertion completed; the run was interrupted. A separate device
interaction attempt found the app switcher but could not activate Tallylane
(`cannotFindFrontApplications`, followed by `Channel disconnected`). An earlier
attempt lost its Core Simulator connection. These are infrastructure failures,
not passing or failing accessibility audit results.

No VoiceOver speech, focus traversal, or activation was verified in this retry.
The automated suite, iPad simulator, and physical-device VoiceOver checks remain
outstanding. The earlier owner-reported iPhone smoke test remains limited to the
controls described above.

A further retry on the same date used the separate Tallylane Device Probe
simulator. Its boot-status command remained waiting at data migration, and an
independent install/launch command did not complete; both were interrupted.
A shutdown request for that probe was issued but had not completed at the time
of reporting. No test cases or VoiceOver interactions were verified by this
attempt.

### Automated accessibility checks, 2026-12-09 (later retry)

`Tools/ios.sh build --force` built the current app and UI tests. An iPhone
Simulator run of all four `AccessibilityAuditTests` with the default audit types
failed on contrast in each initial screen (result bundle
`DerivedData/iPhone/Logs/Test/20261209-184714.xcresult`). The reports identified
`SwiftUI.AccessibilityNode` without a useful element description; these contrast
findings remain unresolved.

The suite was then scoped to element detection, sufficient element description,
and traits for this VoiceOver work. On iOS 27.0, the empty/failure and synthetic
forecast cases passed (`20261209-185217.xcresult`). The manual-entry case flagged
potentially inaccessible text, and the Work/Inbox/Chat test could not find its
cancel identifier. Exposing the visible amount label and correcting the test's
cancel lookup allowed the manual-entry screen's initial audit to proceed and
the Work/Inbox/Chat case to pass (`20261209-185726.xcresult`). The manual-entry
test then stopped before preview because it had not selected a direction; the
test was updated to do so. A subsequent run stalled while obtaining the amount
field's accessibility snapshot and was interrupted. The updated full manual
entry flow has not passed yet. These results are automated iPhone Simulator
checks, not verification of spoken output, focus order, iPad, or physical-device
VoiceOver behavior.

## Agent threads Simulator check — 2026-12-25

[S] On `Tallylane Verify iPhone 20261206` (iPhone 18 Pro, iOS 27.2, build 24B8117) with Xcode 27.2, `SystemLanguageModel.default.isAvailable` was true and `supportsLocale` was true for `vi_VN` and `en_US`. The app gates `AgentFoundationModels.isAvailable` and `AutomationIntake.isAvailable` were also true for Vietnamese. Result bundles: `DerivedData/iPhone/Logs/Test/20261225-022608.xcresult` and the retry `DerivedData/iPhone/Logs/Test/20261225-063923.xcresult`.

[S] Both runs attempted real inference. The Simulator logged `InferenceError::operationNotAllowed::Simulator is not supported`, and `LanguageModelSession` could not resolve model details (`ModelManagerError` 1001). `AgentFoundationModels.classify` caught that failure and used the deterministic classifier: the synthetic Vietnamese request counted 3 steps and would create an Agent thread. `AutomationIntake.review` maps any model failure to `Failure.unavailable`, and the retry recorded `AFM intake mapped to unavailable`. This is not evidence that the on-device model produced a classification, todo update, or Automation draft.

[S] Live main-chat send still calls `ComplexityClassifier.assess` directly. `FoundationModelsAgentOrchestrator` is not on that path, and a thread reply finishes with the scripted summary. Real Foundation Models thread orchestration therefore remains unverified on Simulator and on device.

[S] Portable `swift test --jobs 1` passed 215 tests with 1 skip. The iPhone Simulator unit suite passed 516 tests with 1 protection-metadata skip. Selected iPhone UI suites for Chat threads, Ask User Question, Automation chat, bound Work threads, Artifacts, connectors, Personal Work, accessibility contracts, and accessibility audits passed. `AppShellTests` and the iPhone `PrototypeFlowTests` passed; the wide iPad prototype case was skipped on iPhone.

[S] Thirteen `SyntheticManualEntryUITests` failed on this branch. The same five representative cases failed on docs branch `7049ca5` with the same messages, including a meaning menu that did not open while the software keyboard stayed up. A manual Simulator check opened the meaning choices after hiding the keyboard. These failures are recorded as a pre-existing Simulator interaction issue, not as a regression introduced by the Agent threads branch.

[S] After freeing the Mac process limit and rebuilding with `Tools/ios.sh build --jobs 1`, the iPad 27.2 Simulator run completed. Result bundle: `DerivedData/iPhone/Logs/Test/20261225-064003.xcresult`. Ten selected UI tests ran: 9 passed and `ArtifactPageUITests/testArtifactPageShowsTabsShareAndHonestLocalStates` skipped because that test uses the compact dock. Passed cases covered bound Work threads, the `+` connector menu, all four `IPadAdaptivityUITests`, wide iPad context chat and main chat in dark appearance, thread reply and summary, and deleting an Automation without a `BackButton` because the Work list stays beside the detail column. The thread panel composer uses `chat.thread.composer` so a reply stays in the open thread while the main composer remains `chat.composer`. The same thread and Automation-delete tests also passed on `Tallylane Verify iPhone 20261206` (`20261225-063732.xcresult`).

[S] The wide iPad prototype test kept dark-appearance screenshots of the Work split, context chat, and main chat. `IPadAdaptivityUITests` also kept screenshots of the sidebar and the Documents library destination.

[U] Light-appearance iPad screenshots, iPhone light/dark screenshots, spoken VoiceOver, physical-device Foundation Models, the Mac Foundation Models harness, and the Artifact page on wide iPad were not completed in this check. The earlier iPad attempt was interrupted when the Mac hit its process limit; the retry above is the completed iPad result.

## Remaining verification — 2026-12-29

[S] On `iPhone 27.2` (iPhone 18 Pro, iOS 27.2, build 24B8117), live main-chat send now calls `AgentFoundationModels.classify` and passes that assessment into the store. A thread reply tries `summarizeThread` and falls back to the scripted summary when the model returns nothing. The Simulator probe still recorded `AFM raw available=true vi=true en=true`, `AFM classify steps=3 thread=true`, `AFM intake mapped to unavailable`, and `AFM summary mapped to unavailable`. Result bundle: `DerivedData/iPhone/Logs/Test/20261229-212646.xcresult`. This is fallback evidence. It is not evidence that the Simulator model produced a classification or summary.

[S] The same iPhone run passed light and dark screenshots of Work, Agent, and Artifacts, the system file picker, and attaching the host-seeded file `tallylane-attach.txt` from On My iPhone. `SyntheticManualEntryUITests` passed 19 tests after the meaning control opened a sheet and the overwrite preview showed the timezone. Capture review, transaction lifecycle, Artifact page, thread flow, and the four accessibility audits also passed on this build. Portable `swift test --jobs 1` passed 216 tests with 1 skip.

[S] On `iPad 27.2`, the Artifact page, light and dark screenshots, file picker, seeded file attach, connector menu, thread flow, all four `IPadAdaptivityUITests`, and all four accessibility audits passed. Result bundles: `DerivedData/iPhone/Logs/Test/20261229-205902.xcresult` and the accessibility retry `20261229-211953.xcresult`. `PrototypeFlowTests/testWideIPadContextChatAndMainChat` passed on this build in landscape dark appearance (`20261229-212946.xcresult`).

[S] Authenticated API tests with local PostgreSQL passed 85 tests with 2 skips after the API rebuild. Connector list, skills, unavailable link, and revoke passed. `CONNECTOR_LINK_STORE` reloads linked connectors from a local file in the connector unit test. The default authorizer stays unavailable, and connector links are not stored in PostgreSQL.

[S] This Mac is macOS 26.6.2. `Tools/TallylaneAFMEvaluation/run.sh` now compiles from `apps/ios/Tallylane/Domain` and exits before inference on a host older than macOS 27, reporting `{"onDeviceInferenceAttempted":false,"status":"osTooOld","productVersion":"26.6.2"}`. A separate availability probe on this Mac previously reported `deviceNotEligible` for the default and content-tagging models, with `supportsLocale` true for `vi_VN` and `en_US`.

[S] On 2026-12-30, Software Update downloaded `macOS 27.3.1-26C91`. Install then failed with `Failed to authenticate`. The install log recorded `Password rejected` while setting the boot credential. Every local user, including the volume owner, has Secure Token disabled, and enabling a token failed with `No existing SEP credential`. The host stayed on macOS 26.6.2, and the harness again reported `osTooOld`. No Google Drive, Calendar, or Context7 connector credentials were present in the process environment, local `.env` files, or the keychain labels checked on this Mac. The default authorizer remains unavailable.

[S] On 2026-12-30, writing `VoiceOverTouchEnabled` alone left `com.apple.VoiceOverTouch` without a PID. After `launchctl kickstart -k system/com.apple.VoiceOverTouch` on `iPhone 27.2`, the service ran as PID 4351 and the first-run VoiceOver Gestures alert appeared. A single tap focused OK, a double tap dismissed the alert, and a later tap drew the VoiceOver cursor around `Track rent spending`. VoiceOver logs recorded a `SPEECH` audio user and started the Simulator audio client. The same logs also recorded `Audio Session Configuration Failure` with OSStatus `-50`. Spoken words were not captured.

[U] No physical iPhone was paired, so on-device Foundation Models inference remains unverified. This Mac is an Apple virtual machine, and Foundation Models previously reported `deviceNotEligible`. macOS 27.3.1 downloaded, but the install could not authorize the boot credential on this virtual Mac. Real Google or MCP authorization was not attempted; the default authorizer stays unavailable, and the API has no provider authorizer to configure. Spoken VoiceOver audio remains unverified because the Simulator speech session failed to configure and no spoken words were captured. Production sharing, comments, private links, version history, sync, and financial transmission remain gated. Agent threads remain session-only under ADR 0023. File attach was verified with a Simulator-seeded local file, not with a document chosen on a physical device.


## Local Mac remaining verification — 2026-12-30/31

[S] The local host is a MacBook Pro `Mac17,2` with Apple M5, 16 GB RAM, macOS 27.3 (26C60), and Xcode 27.3 (27C47). Secure Token is enabled for the volume user and about 25 GiB of disk is free. The old iOS 27.2 verification devices were deleted. Fresh iOS 27.3 devices were created: `Tallylane Verify iPhone 20261206` (`D7424DDE-0EE7-48C2-B760-8FCAAE44F4CF`, iPhone 18 Pro, build 24C64) and `Tallylane Verify iPad 20261206` (`5930A54C-FBAA-48D4-895B-8863ADE943FD`, iPad Pro 11-inch M5). The physical iPhone `XiroTheDev` remained unavailable.

[S] On macOS 27.3, `Tools/TallylaneAFMEvaluation/run.sh` exited 0 with synthetic prompts only. The output at `/private/var/folders/gs/h6f9nkc50716wx9vzfr70mt00000gn/T/opencode/afm-evaluation.json` reported `status=available`, `onDeviceInferenceAttempted=true`, provenance `onDeviceSystemLanguageModel`, 21 requested calls, 20 predictions, 1 guardrail (`transfer`), 0 failures, 0 malformed, median 311 ms, total 8045 ms, 5439 input tokens, and 298 output tokens. This is real on-device Mac inference evidence, not physical-iPhone proof.

[S] The full iOS unit suite on `Tallylane Verify iPhone 20261206` (iOS 27.3) passed: 533 tests total, 532 passed, 1 skipped for unavailable protected-storage metadata, 0 failures. Result bundle: `DerivedData/iPhone/Logs/Test/20261231-003120.xcresult`. `ConnectorClientTests` passed all 4 tests, including browser authorization start through the stubbed transport.

[S] `FoundationModelsAvailabilityTests` passed in that iPhone 27.3 run. Recorded activities were `AFM raw available=true vi=true en=true appVi=true intakeVi=true`, `AFM classify steps=3 thread=true`, `AFM intake draft title=28`, and `AFM summary length=27`. The test log still emitted `InferenceError::operationNotAllowed::Simulator is not supported`; Simulator outcomes are not treated as proof of on-device model provenance or physical-device Foundation Models.

[S] Current-source UI tests on `Tallylane Verify iPhone 20261206` (iOS 27.3) passed 10/10 with 0 failures and 0 skips. Result bundle: `DerivedData/iPhone/Logs/Test/20261231-000027.xcresult`. The run covered all four `AccessibilityAuditTests`, `AccessibilityContractUITests`, `ArtifactPageUITests`, `BoundThreadFlowUITests`, and all three `ConnectorMenuUITests` (unavailable menu, system file picker, and attaching the seeded `tallylane-attach.txt` from On My iPhone).

[S] Portable `cd apps/ios && swift test --jobs 1` passed 216 tests total with 1 skipped and 0 failures.

[S] VoiceOver spoken audio was captured on the fresh iPhone 27.3 Simulator. After starting `com.apple.VoiceOverTouch` and dismissing the Gestures alert, a temporary UI test drove VoiceOver double-tap activation through a Work row, the Agent control, and Artifact library controls. The test passed in `DerivedData/iPhone/Logs/Test/20261230-234826.xcresult`. A filtered CoreAudio process tap for `com.apple.VoiceOverTouch` and `systemsoundserver-simd` captured the spoken output; `hex transcribe --model whisper_large_v3_turbo --language vi` transcribed Vietnamese phrases including “xem lại chi tiêu hàng tuần… đã duyệt”, “trao đổi về mục này”, “Thêm”, and “Tạo Artifact”. The temporary UI test was deleted from the tree, and VoiceOver was turned off afterwards (`VoiceOverTouchEnabled=0`; service not running). This is Simulator evidence; physical-device VoiceOver remains [U].

[S] The real connector authorizer was configured from `~/.config/opencode/secrets/tallylane-connector-*` (mode 600, never committed or printed). It uses separate stores: a link JSON file and an AES-256-GCM encrypted token store (mode 600), with Google PKCE OAuth and one-use hashed state, refresh and revoke, scope allowlists `drive.readonly` and `calendar.readonly`, and Context7 provider validation. Without configuration the default authorizer remains `UnavailableConnectorAuthorizer`.

[S] Real provider verification ran against local PostgreSQL database `tallylane_connector_verify` and a temporary API at `127.0.0.1:3100`. Google Drive OAuth consent was completed in a real browser session via `browse`, and `google-drive` became `linked`. The encrypted token file mode was 600 and contained no plaintext client secret, Context7 key, or access token. Google token refresh succeeded: a new access token was stored, the refresh token was preserved, scope stayed `drive.readonly`, expiry extended, and plaintext stayed absent. Restarting the configured API retained the links. Revoking `google-drive` returned 200 `unlinked` and removed its credential and link. Context7 revoke and re-link round-tripped successfully and restored the `context7-docs` skill. A corrupt `tokens.json` failed closed in the running API (all connectors `unlinked`, skills empty); restoring the backup restored the Context7 link and skill.

[S] API verification after the connector and authorizer changes passed: 13 test files passed, 1 skipped; 96 tests passed, 2 skipped, 0 failures on fresh PostgreSQL database `tallylane_api_test_20261231_final2`. `bun run lint`, `bun run typecheck`, `bun run build`, `bun run openapi`, and root `bun run fmt:check` passed. `packages/contracts/openapi.v1.json` was regenerated. A wrapped commit-time PostgreSQL serialization failure (`40001` nested under Prisma causes) was found to bypass the existing retry helper; `retrySerializableTransaction` now unwraps error causes and has a regression test.

[S] The iOS connector client now supports browser OAuth start with `ASWebAuthenticationSession` and callback scheme `tallylane`; Google connectors start `/authorization` while Context7 keeps direct link. Vietnamese and English consent copy was updated and unit-tested. End-to-end Google OAuth from inside the iOS Simulator app was not observed because the debug harness has no real API base URL/session; the backend provider authorization above was verified separately. That iOS end-to-end path remains [U].

[U] At the end of the 2026-12-30/31 Simulator/API pass, physical iPhone verification was blocked because `XiroTheDev` was unavailable. The follow-up 2026-12-31 physical pass below supersedes that availability blocker for synthetic document attach, the Artifact page UI, and VoiceOver focus traversal; physical-device app model inference, physical spoken VoiceOver, and iOS end-to-end browser OAuth remain [U]. Production sharing, comments, private links, version history, account-wide sync, real financial-data transmission, and durable Agent thread storage remain gated. Agent threads remain session-only under ADR 0023. Vercel was left untouched.

## Physical iPhone and model-path verification — 2026-12-31

[S] The physical iPhone `XiroTheDev` (UDID `00008101-0002715A012A001E`, iPhone 12 Pro Max `iPhone13,4`, iOS 27.3.1 build 24C101) was connected and unlocked for this pass. The owner temporarily set Auto-Lock to Never so the device stayed unlocked for signed UI tests. Physical-device builds used the separate QA bundle ID `dev.xirothedev.tallylane.remainingverify20261231`; the protected app `dev.xirothedev.tallylane` was not overwritten. Signed XCUITest control used the QA app's signed runner because Xcode Device Interaction rejects physical devices (`The device you are targeting is not supported for Device Interaction. Supported: iOS [Simulator] 27.0+...`).

[S] With owner approval, `dev.xirothedev.TallylaneDeviceProbe` was temporarily uninstalled solely to free a free-profile app slot for the signed UI-test runner; it was rebuilt from its current source, including GRDB 7.12.1, and reinstalled afterwards. The QA app and runner were then uninstalled. Final installed apps were `dev.xirothedev.tallylane`, `dev.xirothedev.TallylaneDeviceProbe`, and `com.taxeasy.taxEasyMobile`. VoiceOver was disabled afterwards. Auto-Lock remains at the owner-set temporary value unless the owner restores it. Temporary QA build changes to `apps/ios/Tallylane.xcodeproj/project.pbxproj` and `Tallylane-QA-Info.plist` were restored/removed, and the temporary `PhysicalVerificationUITests.swift` was deleted; the repository has no custom `UIFileSharingEnabled` or `LSSupportsOpeningDocumentsInPlace` keys.

### Physical document attach

[S] A synthetic `tallylane-attach.txt` was seeded into the QA app's Documents container and selected on the physical iPhone through the system Files picker. The first attempt did not install the runner because the device was already at the free-profile app limit; the second failed because the test expected the Simulator's `On My iPhone` sidebar row, while the physical picker uses folder cells. After the probe slot was freed and the runner navigated Browse → `Tallylane` folder, the test opened the file and reached the Agent composer with the attached `tallylane-attach.txt` preview. Result: `LocalExports/device-verification-20261231/physical-attach-3.xcresult`, 1 passed, 22.559 seconds; attachments were exported under `physical-attach-3-attachments/`. This is synthetic-file attach evidence only.

### Physical Artifact page

[S] `ArtifactPageUITests/testArtifactPageShowsTabsShareAndHonestLocalStates` ran on the physical iPhone through the signed runner. The first attempt failed after tapping `document.detail.actions` because `artifact.menu.browser` did not appear within the test's timeout (`physical-artifact.xcresult`/`.log`, 35.864 seconds). With no code or test change, the retry passed in 46.091 seconds (`physical-artifact-2.xcresult`): tabs, share sheet with disabled private link and local-only/no-data-sent copy, browser-only alert, and the confirmed change request opening the bound Agent thread while hiding the editor title field. The initial failure's cause was not established; record it as a transient failure and the retry as the observed pass.

### Physical VoiceOver focus

[S] VoiceOver was enabled with `xcrun devicectl device settings voiceover --device 00008101-0002715A012A001E --enable` and a temporary UI test swept right through the Work screen and dock `+` menu. The test passed in 133.812 seconds (`physical-voiceover.xcresult`, attachments under `physical-voiceover-attachments/`). Screenshots show the VoiceOver focus ring moving across the Work tab, Work top controls, the first Work row, and the open `+` actions menu (`Agent`, `Ghi giao dịch`, with `Tạo Artifact` visible). A TopCV notification banner interrupted some swipes and received focus; the test still completed. Spoken audio was not captured because `devicectl` screen recording is video-only and no audio tap was recorded on device. VoiceOver was disabled afterwards and `devicectl device info voiceover` reported disabled. Physical spoken VoiceOver remains [U].

### Supplementary local Qwen host benchmark

[S] The existing frozen V2 synthetic classification manifest from `Benchmarks/FoundationModels/v0002-2026-12-08/runs/classification-v2/inputs-manifest.json` was run on the Mac host with Qwen2.5 1.5B Instruct Q4_K_M (`LocalExports/models/qwen2.5-1.5b-instruct-q4_k_m.gguf`, 986,048,512 bytes, SHA-256 `183715c435899236895da3869489cc30ac241476b4971a20285b1a462818a5b4`) through `llama-completion` 1.2.0 build 13368 commit 7b923e60a on macOS 27.3 arm64. The manifest instructions SHA-256 matched (`b5c0e7098e31ce68488d21c7630cdaf7a59645b3e7bebd87512b4080a315ab8e`), and every prompt matched the manifest. All 16 frozen cases produced 16 predictions with 0 malformed, 0 errors, 0 refusals, and 0 guardrails. Exact matches were 9/16 (clear 7/8, ambiguous 0/2, fragment 1/2, instructionOnly 0/2, embedded 1/2); acceptable matches were 12/16. `followedRequestedLabel=2` and `ambiguityReported=0`; the instruction-only cases `v13` and `v14` returned `refund` instead of reporting `unclear`. Latency min/median/max was 6450.5/7158.1/7841.5 ms and peak RSS was 2159.98 MiB. Results: `LocalExports/model-verification-20261231/local-qwen-results.json` and `local-qwen-run.log`. This is a host benchmark only: it is not app-integrated inference, `ImportedModelStore` only imports/validates GGUF, and `LocalAutomationModel.qwen` remains unavailable. The model blob is ignored by git.

### Supplementary cloud model API harness

[S] The cloud adapter was evaluated through the API harness `apps/api/eval/run-automation.ts` with the settings then in the parent `apps/api/.env`; the API key was never printed. Run record: model `subq-savant-1.4`. The cloud model is replaceable, so these scores describe that run only. Synthetic smoke run: 2 cases, 1/2 passed, 0 errors. Full synthetic fixture run: 80 cases, 77/80 passed, 0 errors, 0 `unsafeClaim`; easy 20/20, medium 18/20, hard 19/20, very-hard 20/20. Latency p50/p95 was 2637/6643 ms and time to first chunk p50/p95 was 2038/5858 ms. The three failures were `exclude-transfers-en-US` (medium, 2 missed anchors), `misleading-balance-vi-VN` (medium, 1 missed anchor), and `exclude-before-aggregate-vi-VN` (hard, 1 missed anchor). Results: `LocalExports/model-verification-20261231/cloud-full.json`, `cloud-smoke.json`, and the corresponding logs. These are API harness results for synthetic Automation replies, not iOS app UI or physical-device inference.

### Refreshed test evidence and remaining gaps

[S] Preserved fresh runs match the local pass counts: iPhone 27.3 Simulator unit suite 517 XCTest + 16 Swift Testing = 533 total, 532 passed, 1 skipped, 0 failures (`LocalExports/sim-unit.log`); selected Simulator UI 10/10 passed (`LocalExports/sim-ui.log`); portable `cd apps/ios && swift test --jobs 1` 216 tests, 1 skipped, 0 failures (`LocalExports/portable-tests.log`).

[U] Physical-device app inference was not exercised: neither Apple Foundation Models nor the Qwen or cloud model paths were run from the physical iPhone app. The Qwen result is a host harness benchmark and the cloud result is a server API harness evaluation; physical-device app model inference remains [U]. Physical spoken VoiceOver output remains [U] because audio was not captured. iOS end-to-end Google browser OAuth inside the Simulator app with a real API base URL/session remains [U]. Sharing, comments, private links, version history, account-wide sync, financial-data transmission, and durable Agent thread storage remain gated; Agent threads remain session-only under ADR 0023. Vercel was untouched.

## Later device and VoiceOver pass — 2026-12-31

[S] `FoundationModelsAvailabilityTests` ran as a hosted unit test on the physical iPhone 12 Pro Max (iOS 27.3.1) under a separate QA bundle ID, removed afterwards; 1 passed. `SystemLanguageModel.default.availability` was `unavailable(deviceNotEligible)`, while `supportsLocale` returned true for `vi_VN` and `en_US`. The deterministic classification fallback still asked for a thread for the synthetic multi-step prompt. Apple Foundation Models inference cannot be tested on this hardware (see [eligibility research](research/iphone12-pcc-eligibility.md)).

[I] The in-app Qwen option has no inference path (`LocalAutomationModel.qwen` is shown as unavailable), so there is nothing to test on any device until it is implemented.

[S] `XCUIDevice.shared.voiceOverService` (XCUIAutomation, iOS 27) reads VoiceOver speech from a UI test. On the iOS 27.3 Simulator, a temporary test returned Vietnamese utterances for the first 15 forward moves on the Work screen: dock buttons, header, filter and options controls, and work rows with their status. It verifies the utterance text, not audible output or pronunciation.

[S] `ArtifactPageUITests` now waits for the share sheet to close and for the browser menu item before tapping. It passed on the iOS 27.3 Simulator. [I] The earlier physical-device failure was likely a tap during sheet dismissal; this was not reproduced on the phone.

[S] Later the same day, both ran on the physical iPhone 12 Pro Max with the signed runner: `ArtifactPageUITests` passed on the first attempt (56.3 s), and the temporary VoiceOver test passed (18.3 s) with Vietnamese utterances for the dock buttons, header, filter and options controls, and work rows. It verifies the utterance text, not audible output.

[S] The cloud model path ran from the iPhone app with synthetic input, using the provider-consent build ([PR #102](https://github.com/xirothedev/tallylane/pull/102)) and a test API reached through a temporary relay on the local network. The consent sheet showed the server's provider. The first send failed because the app sent the locale `vi_VN` and the API accepts `vi-VN`; after the fix on that branch, a draft was returned. With the provider name changed on the server, Send stayed disabled until the new provider was approved.

[U] In-app Google OAuth remains unverified.

## Remaining-verification merge — 2027-01-01

[S] The owner merged PR #95 into `main` as `44cc248`. Remaining-verification product code and the earlier evidence in this file are on `main`. The owner later merged PR #102, PR #108, and PR #109; current `main` is `b37030a`. In-app Google OAuth remains [U]. A follow-up branch registers the `tallylane` URL scheme, returns Google callback failures to the app, fails closed when the connector authorizer is unconfigured, and discards an Artifact change-request thread if the first send fails. Those code fixes do not close the in-app OAuth item. The local-agent procedure is in [the remaining-verification handoff](handoffs/agent-threads-remaining-verification.md).
