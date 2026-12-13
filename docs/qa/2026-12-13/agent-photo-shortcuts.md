# Agent, receipt OCR, and MB Bank setup

## MB Bank template

The signed shortcut is bundled at `apps/ios/Tallylane/Resources/MB Bank.shortcut`. Its sole action is Tallylane's existing `IngestNotificationIntent`. The shortcut maps App, Title, Subtitle, Body, and Date from the Notification trigger. MB Bank (`com.mbmobile`) is the sole trigger source. The template has no import questions, accounts, URLs, bank data, or credentials. Only the bank app's published trigger identity and Tallylane's app action descriptor are included.

The workflow structure is adapted from [6pm's template and build notes](../../../references/6pm/tools/scripts/bank-alert-shortcut/README.md) under Apache-2.0. See the [upstream license](../../../references/6pm/LICENSE). The original [device capture matrix](../../bank-verification/matrix.md) documents which fields were observed for MB Bank. Other banks still require their own pilot evidence.

Generate the unsigned workflow with `python3 Tools/build-mb-shortcut.py /tmp/mb-unsigned.shortcut`. Sign it with `shortcuts sign --mode anyone --input /tmp/mb-unsigned.shortcut --output '/tmp/MB Bank.shortcut'` before replacing the bundled resource. Apple validated the signed file on the Mac. The shareable workflow is distinct from the notification automation enabled on an owner's device.

## Simulator evidence

iPhone 18 Pro Simulator, iOS 27.2, Xcode 27.2. The QA build used fresh prototype data for Automation and the user's explicit photo picker for the receipt. Runtime inputs were synthetic.

| Path | Result |
| --- | --- |
| New automation | The request appeared in Agent immediately. The recording shows Thinking and Creating, followed by an Apple Foundation Models draft whose instructions kept Friday and the seven-day window. The draft remained manual and awaiting review. |
| Record from photo | The real picker returned a synthetic receipt. The scan showed a centered spinner over the blurred photo, then resized to a compact preview. Amount 73,500 VND, outflow, December 12 at 22:00, and the printed memo populated the form. Meaning remained unresolved. |
| MB Bank import | Exported the bundled signed file from Settings, selected Shortcuts in the share sheet, and accepted Add Shortcut. The imported editor showed the MB Bank notification trigger and all five field mappings with no user-entered parameters. Shortcuts initially left the automation turned off. |
| MB Bank sample test | Ran the fixed sample from Settings and observed the timestamp after a full app relaunch. Then ran the same parameterless App Shortcut from Apple's Shortcuts app and observed its success dialog. |
| Number input | Opened Settings → Accessibility and checked the number convention row. Receipt parsing uses the printed notation independently of the user's new-entry preference. |

Original videos, trimmed videos, screenshots, the invented receipt, and the signed shortcut are in `LocalExports/agent-quick-setup-2026-12-13/`.

The Debug verification run passed 33 focused tests for OCR, notification parsing and intake, and editor lifecycle. Three existing UI scenarios passed for Agent draft creation, Inbox approval, and renewed approval after editing. The result bundle is `DerivedData/iPhone/Logs/Test/20261213-101034.xcresult`. The unsigned Release Simulator build also compiled.

## Verification boundaries

- The signed template can be imported locally from the system share sheet. Confirm live MB Bank notification delivery on a physical iPhone with the imported trigger enabled. The Release build still guards raw financial capture.
- The parameterless Shortcuts test delivers an App Intent invocation and checks MB Bank's parser with a fixed synthetic alert. Its timestamp is local. A completed sample test does not establish that the bank trigger has been enabled or that it will fire.
- Automation intake uses the real on-device model on compatible devices. The status in the conversation reflects intake and draft creation. Approval remains explicit, and schedule, data sources, and actions still require review.
- Composer suggestions rank a remembered topic and recent questions from the current chat. The explicit remembered topic is a fixed local preference. The cold-start prompts about spending, recurring reviews, and uncategorized transactions are product defaults.
- Receipt OCR treats a field as an editable suggestion. Conflicting times and ambiguous amounts stay unresolved. Receipt times parsed from these Vietnamese bank and wallet formats use Vietnam time. A photo's capture timestamp never becomes the transaction timestamp.
