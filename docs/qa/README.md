# iOS QA

Use this index for the current iPhone and iPad interface. The screenshots and test data are synthetic. Earlier UI galleries are available in Git history. Device, model, and transport results are dated because each describes a specific build and input.

## Current interface

| Surface | Review |
| --- | --- |
| iPhone navigation | The dock shows Inbox, Work, Transactions, More, and Add in that order. More opens Search, sync status, and Settings. Add puts Agent first. Swipe Agent closed and confirm the underlying page and unfinished input are preserved. |
| iPad navigation | Search sits immediately above Settings at the bottom of the sidebar. Check both orientations and confirm switching destinations preserves the selected page where applicable. |
| Work and Inbox | Open the item you selected. Check one-line titles at default size and wrapping at accessibility sizes. Verify that Inbox read state and linked Task progress are independent. |
| Search and Transactions | Check initial focus, empty results, query restoration after viewing a result, and swipe dismissal from transaction details. For the Debug editor, also test a draft across relaunch and confirm before deleting a saved transaction. |
| Agent and Automations | After creation, check Approve, Edit fields, and the revision composer in that order. Save a manual field edit and confirm the same review reappears for the same unapproved draft. [Automation review](2026-12-13/automation-review-question.md) |
| Accessibility | Check hit targets, the focused input and its label, and content at Accessibility XXXL. Manually review VoiceOver speech, hardware keyboard and marked-text input, live resizing, Reduce Motion, and Reduce Transparency. XCTest audit output can include findings without an element handle that require manual review. |

### Simulator screenshots

- [iPhone Add menu with Agent and creation actions](2026-12-13/screenshots/iphone-dock-add.png)
- [iPhone Automation review after saving a field](2026-12-13/screenshots/iphone-automation-after-save.png)
- [iPad sidebar with Search and Settings at the bottom](2026-12-13/screenshots/ipad-sidebar.png)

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
