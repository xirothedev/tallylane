# Automation review in Agent

After Agent creates a draft, the review shares one Liquid Glass surface with the composer. Its choices are **Duyệt**, **Chỉnh các trường**, and the text input **Nhập chỉnh sửa**.

- **Duyệt** opens confirmation. Missing prerequisites keep the draft awaiting approval.
- **Chỉnh các trường** places the requested field and input below the selected row. Saving returns to the same three choices for the same draft, with the updated details in the conversation.
- **Nhập chỉnh sửa** sends a request to Agent for that draft. The model can revise the title and instructions. Schedule, sources, and actions remain in the field editor. A revision still requires explicit approval.

## Evidence

[V] In the iPhone 18 Pro Simulator on iOS 27.2, the Vietnamese sample flow showed the three choices. XCTest selected **Chỉnh các trường**, checked that the inline prompt followed the title field, saved a title change, and checked that the same controls returned. The regular Agent input was replaced while the review was open. The separate question test covered the submitted-answer summary. [Review after saving a field](screenshots/iphone-automation-after-save.png)

[V] The empty-data English flow used live Apple Foundation Models to draft a weekly grocery review. The request “Rename the draft to Friday Grocery Review” changed the title on the same draft. The status remained **Awaiting approval** and the input cleared back to its placeholder.

[U] Physical-device model behavior and scheduled Automation execution remain unverified.
