# QA captures - 2026-12-11 (after UI fixes)

Post-fix evidence for the 2026-12-10 handoff. The captures in
[../2026-12-10](../2026-12-10/README.md) predate these fixes and must not be
used as after-images.

Environment: Xcode 27, iOS 27.2 simulator (iPad Pro 11-inch (M5)) and iOS 27.0
simulator (iPhone 18 Pro), Vietnamese locale (`vi_VN`), `samples` prototype
scenario, synthetic session-only data.

## Matrix

| Folder | Device | Orientation | Appearance | Content size | Notes |
| --- | --- | --- | --- | --- | --- |
| `iphone-dark/` | iPhone 18 Pro | portrait | dark | default | Full 9 pages. |
| `iphone-dark-partial/` | iPhone 18 Pro | portrait | dark | default | First attempt timed out after 6 pages; superseded by `iphone-dark/`. |
| `iphone-dark-highcontrast/` | iPhone 18 Pro | portrait | dark | default | Increase Contrast and Reduce Transparency enabled; full 9 pages. |
| `ipad-portrait-dark/` | iPad Pro 11-inch (M5) | portrait | dark | default | Full 9 pages. |

Each folder contains `work`, `work-detail`, `inbox`, `inbox-detail`, `chat`,
`search`, `transactions`, `sync` and `settings` where the run completed.

## Reproduce

`QAScreenshotTests` now accepts `QA_ORIENTATION` (`portrait`, `landscape`,
`landscapeRight`, `portraitUpsideDown`) in addition to `QA_VARIANT`,
`QA_APPEARANCE` and `QA_CONTENT_SIZE`.

```sh
TEST_RUNNER_QA_VARIANT=iphone-dark \
TEST_RUNNER_QA_ORIENTATION=portrait \
TEST_RUNNER_QA_APPEARANCE=dark \
xcodebuild test -project Tallylane.xcodeproj -scheme Tallylane \
  -destination 'platform=iOS Simulator,id=<UDID>' \
  -only-testing:TallylaneUITests/QAScreenshotTests/testCapturePages \
  -jobs 1 -parallel-testing-enabled NO
```

High contrast and reduced transparency were enabled on the simulator before
the run:

```sh
xcrun simctl ui <UDID> increase_contrast enabled
xcrun simctl spawn <UDID> defaults write com.apple.Accessibility ReduceTransparencyEnabled -bool YES
```

## Limitations

- VoiceOver spoken output cannot be captured in this environment. Labels,
  traits, states, reading order and hit frames were checked through the
  accessibility tree and `AccessibilityContractUITests`; the spoken-order
  sign-off remains a human check.
- The first iPhone capture attempt timed out while synthesizing a tap after
  28 minutes. The retry, capped with `-default-test-execution-time-allowance
  600`, passed. This is a runner/simulator flake, not an app assertion.
- Keyboard/pointer interaction, Stage Manager window presets beyond the
  exercised drag, owner UI/UX approval and physical-device behavior remain
  uncovered. iPad landscape and Accessibility XXXL captures in
  `../2026-12-10` are still pre-fix evidence; iPad adaptivity in this pass was
  verified by `IPadAdaptivityUITests` rather than new landscape captures.

## Findings triage (2026-12-11)

Measured WCAG contrast from the semantic color assets in sRGB:

| Pair | Light | Dark |
| --- | --- | --- |
| Accent on Canvas | 6.07:1 | 9.79:1 |
| Accent on Surface | 6.54:1 | 9.79:1 |
| Accent on RaisedSurface | 5.52:1 | 8.63:1 |
| Secondary text on Canvas | 6.08:1 | 11.94:1 |
| Secondary text on RaisedSurface | 5.53:1 | 10.52:1 |

Lowest relevant text pair measured: 4.71:1 (accent on Separator). These
values do not certify system colors, glass materials, or high-contrast
variants.

Resolved in this pass:
- `chat.open` toolbar control was 36.5 pt tall with a clipped text label. It is
  now an icon-only 44 pt control with an explicit label; the portrait dark
  audit no longer reports it.
- Settings account/appearance section headers now use explicit scalable
  secondary text (the light audit had flagged near-pass contrast).

Remaining, deliberately not changed blindly:
- Contrast findings with no element handle (iPad Work/Inbox/Search/Settings
  pages, some Settings and Chat nodes). The audit cannot identify the element
  and the token pairs above pass. Requires Accessibility Inspector.
- Large navigation title contrast ("Công việc", "Hộp thư") in light mode. The
  system large title uses the primary label color on PageSurface, whose
  measured contrast is high. Likely material sampling; requires Inspector.
- Chat empty-state message contrast at landscape Accessibility XXXL. It uses
  SecondaryText, measured 5.75:1 or better on surfaces. Requires Inspector at
  that size.
- Settings Dynamic Type findings on the deletion header and the
  "Xóa lịch sử và bộ nhớ" row from the older audit. Both use scalable text
  styles; needs a manual large-text check.
- The pre-existing `AccessibilityAuditTests` failure: "Potentially
  inaccessible text" with no element handle on the Inbox draft detail. The
  accessibility tree exposes every visible text there; requires Inspector.
