# QA captures - 2026-12-10

Synthetic-fixture screenshots of the Tallylane prototype, captured with
`apps/ios/TallylaneUITests/QAScreenshotTests.swift`.

Environment: Xcode 27.2 (27B52), iOS 27.2 simulators, Vietnamese locale
(`vi_VN`), `samples` prototype scenario, no real data.

## Matrix

| Device | Appearance | Content size | Folder |
| --- | --- | --- | --- |
| iPhone 18 Pro | dark | default | `iphone/dark/` |
| iPhone 18 Pro | light | default | `iphone/light/` |
| iPhone 18 Pro | dark | Accessibility XXXL | `iphone/axxxl/` |
| iPad Pro 11-inch (M5) | dark | default | `ipad/dark/` |
| iPad Pro 11-inch (M5) | light | default | `ipad/light/` |
| iPad Pro 11-inch (M5) | dark | Accessibility XXXL | `ipad/axxxl/` |

Each folder contains: `work`, `work-detail`, `inbox`, `inbox-detail`,
`chat`, `search`, `transactions`, `sync`, `settings`.

On iPad the test runs in landscape so the wide three-column layout is active.
Detail captures select the second list row on iPad because the first row is
already selected by default.

## Reproduce

```sh
cd apps/ios
TEST_RUNNER_QA_VARIANT=ipad-dark \
TEST_RUNNER_QA_APPEARANCE=dark \
TEST_RUNNER_QA_CONTENT_SIZE=UICTContentSizeCategoryAccessibilityXXXL \
xcodebuild test -project Tallylane.xcodeproj -scheme Tallylane \
  -destination 'platform=iOS Simulator,id=<UDID>' \
  -only-testing:TallylaneUITests/QAScreenshotTests/testCapturePages \
  -jobs 1 -parallel-testing-enabled NO
```

Captures are written to `/tmp/tallylane-qa-capture/<variant>/`. Omit
`TEST_RUNNER_QA_CONTENT_SIZE` for the default text size and
`TEST_RUNNER_QA_APPEARANCE` for dark.

## Covered

- iPhone portrait and iPad landscape (wide layout)
- Dark and light appearance
- Default and Accessibility XXXL Dynamic Type

Automated accessibility findings are in [accessibility-audit.md](accessibility-audit.md).

## Not covered (manual QA still needed)

- VoiceOver traversal and spoken labels
- Keyboard and pointer interaction
- Resizable iPad windows / Stage Manager
- Measured contrast (the captures are visual evidence only)
- Owner UI/UX approval
- Real-device behavior
