# SDK and device verification findings

**No physical-device verification has been run.** The simulator scaffold results below do not validate the remaining checklist. API documentation must not be entered as an experimental result.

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
