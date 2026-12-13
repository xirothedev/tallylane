# iOS QA

Use this index for the current iPhone and iPad interface. The screenshots and test data are synthetic. Earlier UI galleries are available in Git history. Device, model, and transport results are dated because each describes a specific build and input.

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

[V] Three iPad UI cases passed. They cover access to Documents from the sidebar, footer placement for Search and Settings, and preserving the Agent draft through wide and compact transitions. The result bundles are `20261214-005952.xcresult` (initial iPhone suite), `20261214-010455.xcresult` (passing project lifecycle retest), and `20261214-010308.xcresult` (iPad suite).

- [iPhone project detail](2026-12-14/personal-work/iphone-project-detail.png)
- [iPhone document editor and tools](2026-12-14/personal-work/iphone-document-composer-tools.png)
- [iPhone document detail](2026-12-14/personal-work/iphone-document-detail.png)
- [iPhone document search](2026-12-14/personal-work/iphone-documents-search.png)
- [iPad Documents library](2026-12-14/personal-work/ipad-documents-library.png)

[U] The repository tests cover retaining and deleting attachment bytes. The system Photos and Files pickers, Quick Look on hardware, and signed-device protection and backup behavior remain unverified.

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
