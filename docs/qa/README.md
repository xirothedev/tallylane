# iOS QA

Use this index for the current iPhone and iPad interface. The screenshots and test data are synthetic. Earlier UI galleries are available in Git history. Device, model, and transport results are dated because each describes a specific build and input.

- [Changed iOS and web pages · December 14, 2026](2026-12-14-changed-pages.md)

## Current interface

| Surface | Review |
| --- | --- |
| iPhone navigation | The dock shows Inbox, Work, Transactions, More, and Add in that order. More opens Search, Documents, Settings, and sync status. Add puts Agent first. Swipe Agent closed and confirm the underlying page and unfinished input are preserved. |
| iPad navigation | Search sits immediately above Settings at the bottom of the sidebar. Check both orientations and confirm switching destinations preserves the selected page where applicable. |
| Work and Inbox | Open the item you selected. Check one-line titles at default size and wrapping at accessibility sizes. Verify that Inbox read state and linked Task progress are independent. |
| Search and Transactions | Check initial focus, empty results, query restoration after viewing a result, and edge-swipe back from pushed transaction details. For the Debug editor, also test a draft across relaunch and confirm before deleting a saved transaction. |
| Personal work and Documents | Create a Task, choose a document location, create and link the document, then relaunch and reopen it from the Task. Check clean swipe dismissal, dirty swipe and Cancel confirmation, and edge-swipe back from document detail. Verify that deleting a document removes its attached bytes and leaves related Tasks available. [Personal work design](../adr/0020-local-personal-work-and-documents.md) |
| Agent and Automations | After creation, check Approve, Edit fields, and the revision composer in that order. Save a manual field edit and confirm the same review reappears for the same unapproved draft. [Automation review](2026-12-13/automation-review-question.md) |
| Accessibility | Check hit targets, the focused input and its label, and content at Accessibility XXXL. Manually review VoiceOver speech, hardware keyboard and marked-text input, live resizing, Reduce Motion, and Reduce Transparency. XCTest audit output can include findings without an element handle that require manual review. |

### Simulator screenshots

- [iPhone Add menu with Agent and creation actions](2026-12-13/screenshots/iphone-dock-add.png)
- [iPhone Automation review after saving a field](2026-12-13/screenshots/iphone-automation-after-save.png)
- [iPad sidebar with Search and Settings at the bottom](2026-12-13/screenshots/ipad-sidebar.png)

### Verification on December 14, 2026

[V] The PR checkout built for iOS 27.2 Simulator. The unit run passed 469 tests, with one device-protection test skipped on Simulator. Four iPhone UI cases passed across the initial run and targeted retest. They cover creating and linking a Document from a Task, reopening the link after relaunch, native edge swipe, clean and dirty sheet dismissal, creating and editing a Document inside a Project, finding it after deleting the Project, and recording a Transaction from a durable draft.

[V] Three iPad UI cases passed. They cover access to Documents from the sidebar, footer placement for Search and Settings, and preserving the Agent draft through wide and compact transitions. The initial iPhone run (`20261214-005952.xcresult`) failed to find the edited document text after inserting at an uncontrolled cursor position. The retest (`20261214-010455.xcresult`) placed the cursor explicitly, checked the editor value before saving, and passed. The iPad result is `20261214-010308.xcresult`.

- [iPhone project detail](2026-12-14/personal-work/iphone-project-detail.png)
- [iPhone document editor and tools](2026-12-14/personal-work/iphone-document-composer-tools.png)
- [iPhone document detail](2026-12-14/personal-work/iphone-document-detail.png)
- [iPhone document search](2026-12-14/personal-work/iphone-documents-search.png)
- [iPad Documents library](2026-12-14/personal-work/ipad-documents-library.png)

[U] The repository tests cover retaining and deleting attachment bytes. The system Photos and Files pickers, Quick Look on hardware, and signed-device protection and backup behavior remain unverified.

### Review regression verification on December 14, 2026

The tested application snapshot was `06318ebcb25cc97eb370d8d089573293459f617f`. The host was macOS 27.3 (26C60), arm64, with Xcode 27.2 (27B52) and Apple Swift 6.4.2. Simulator tests used the iOS 27.2 runtime.

[V] Each regression below failed at the expected assertion before the fix and passed after the fix. The result bundles are under `DerivedData/iPhone/Logs/Test/`.

| Behavior | Before the fix | After the fix |
| --- | --- | --- |
| Retrying an old Task editor preserves a newer save in SQLite | `20261214-011107.xcresult` | `20261214-011205.xcresult` |
| An empty Inbox Task note stays empty after reopening SQLite | `20261214-011247.xcresult` | `20261214-011311.xcresult` |
| Saved transaction drafts remain reachable with a Task filter active | `20261214-011423.xcresult` | `20261214-011507.xcresult` |
| The focused Agent editor has one attachment menu and a keyboard dismissal control | `20261214-011800.xcresult` | `20261214-011852.xcresult` |
| Transaction correction keeps receipt OCR out of its keyboard tools | `20261214-011915.xcresult` | `20261214-012018.xcresult` |
| A Task opened from a Project can open its original Inbox item | `20261214-012116.xcresult` | `20261214-092136.xcresult` |
| A failed Task deletion presents a local-storage error and keeps the detail open | `20261214-012516.xcresult` | `20261214-012624.xcresult` |

[V] The final Debug build passed 471 unit tests (`20261214-092351.xcresult`), with 1 test skipped for device protection. All 9 selected iPhone UI tests (`20261214-092410.xcresult`) and 4 selected iPad UI tests (`20261214-093510.xcresult`) passed. The iPhone run included Task and Document lifecycle, keyboard tools, draft filters, and transaction correction. The iPad run included sidebar placement, Documents access, and preserving Agent input across wide and compact layouts at standard and accessibility text sizes.

The initial iPad run (`20261214-092945.xcresult`) failed at Accessibility XXXL. The failure recording and accessibility hierarchy (`20261214-093307.xcresult`) showed the pinned Settings button received the tap while Agent was below the visible list. The iPad retest built commit `579e74d3d42785d4dc28304048c0ce4471abdb80`, which scrolls the sidebar until the test can tap a visible row.

[V] The pinned Linux image ran Ubuntu 24.04.5 LTS on aarch64 with Swift 6.4.3. It passed 189 Debug package tests, 1 targeted Release test, and 2 source-catalog and fixture checks. File type, executable bits, and SHA-256 were checked for the 138 allowlisted inputs on the Mac and inside Linux. The SHA-256 of the content manifest is `fd3421487d12d7026f22d8da7fe81d25d6dfb91107060be5743ddc410cd0b42a`.

[U] The signed-device and system-picker limits above still apply.

The review used these commands.

```sh
Tools/ios.sh build --force --device 'Tallylane QA 27.2'
Tools/ios.sh test --device 'Tallylane QA 27.2' --keep-booted --only-testing TallylaneTests
Tools/ios.sh test --device 'Tallylane QA 27.2' --keep-booted \
  --only-testing TallylaneUITests/PersonalWorkUITests \
  --only-testing TallylaneUITests/ChatQuestionFlowUITests/testFocusedComposerUsesOneAttachmentControl \
  --only-testing TallylaneUITests/ChatQuestionFlowUITests/testMentionGroupAndItemRemainAccessible \
  --only-testing TallylaneUITests/SyntheticDraftFlowUITests/testSavedDraftIsReachableFromWorkAndInboxAfterLeavingForm \
  --only-testing TallylaneUITests/TransactionLifecycleUITests/testDurableDraftCanBeCompletedAfterRelaunchAndDeletedFromDetail
Tools/ios.sh build --force --device 'Tallylane QA iPad'
Tools/ios.sh test --device 'Tallylane QA iPad' --keep-booted --only-testing TallylaneUITests/IPadAdaptivityUITests
Tools/test-linux.sh
```

### Document picker popup and Project appearance

[V] The iOS 27.2 Simulator build of `a31b787056514a298a799be00653e2bf7aefbf9d` passed the iPhone popup and Project appearance flow (`20261214-095823.xcresult`) and the iPad popup presentation and dismissal flow (`20261214-095936.xcresult`). The iPhone test chooses a Project icon and color, opens and cancels the picker from Documents, filters Projects in the picker from Add, creates a Document in the selected Project, and searches for the Project to link its Document from a Task.

[V] The preceding build passed six SQLite personal-work tests and three localization tests, including reading a legacy Project and reopening the saved icon and color. It also passed the existing iPhone create-from-Task, relaunch, and native back flow.

- [iPhone destination popup](2026-12-14/personal-work/iphone-document-destination-popup.png)
- [iPhone Project icon and palette](2026-12-14/personal-work/iphone-project-appearance.png)
- [iPad destination popup](2026-12-14/personal-work/ipad-document-destination-popup.png)

### Verification on December 13, 2026

[V] The Debug Simulator build succeeded. The targeted runs passed 13 iPhone UI tests, four lifecycle unit tests, and seven iPad UI tests. The iPad-only Search test skipped on iPhone and passed on iPad. Two iPhone QA tests passed on rerun after updating Search and Agent dismissal in the test. The local result bundles are `20261213-125935.xcresult`, `20261213-142143.xcresult`, and `20261213-130802.xcresult`.

[V] The iPhone accessibility audit recorded four findings for follow-up even though its XCTest completed. The Agent sample prompt hit target measured about 100 × 18 pt. The Settings privacy header and Shortcut setup row each flagged partial Dynamic Type support, and the on-device diagnostics label flagged contrast.

[U] This pass covered selected Simulator tests. Full-suite results, live model inference on this build, and signed-device verification remain unverified.

## Run and export

Build once and use the same test product sequentially on both simulators.

```sh
Tools/ios.sh build --force --device 'Tallylane QA 27.2'
Tools/ios.sh test --device 'Tallylane QA 27.2' \
  --only-testing TallylaneUITests/QAScreenshotTests/testCapturePages \
  --only-testing TallylaneUITests/PrototypeFlowTests/testChatCreatesSampleDraftWithoutSeparateHistory
Tools/ios.sh test --device 'Tallylane QA iPad' \
  --only-testing TallylaneUITests/QAScreenshotTests/testCapturePages \
  --only-testing TallylaneUITests/QAScreenshotTests/testSearchOpensMatchingWorkAndTransaction \
  --only-testing TallylaneUITests/IPadAdaptivityUITests/testSearchAndSettingsStayAtBottomOfSidebar
```

The wrapper prints a result bundle path. Export the named XCTest attachments from that bundle. Repeat with a distinct output directory for each destination.

```sh
xcrun xcresulttool export attachments \
  --path '<result bundle>' \
  --output-path LocalExports/ios-qa/current-run
```

## Platform evidence

- [Lifecycle and signed-device limits](2026-12-13/ios-lifecycle-audit.md)
- [Live Apple model and real input paths](2026-12-13/live-model-transport.md)
- [Receipt OCR and MB Bank Shortcut setup](2026-12-13/agent-photo-shortcuts.md)
- [Physical-device findings](../DEVICE-FINDINGS.md)
