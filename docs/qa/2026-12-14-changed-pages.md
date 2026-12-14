# QA for changed iOS and web pages

December 14, 2026. Tested the current working tree over `97691ef`. Xcode 27.2 built the Debug Simulator app with `Tools/ios.sh`. Chrome 159.0.8154.59 and Playwright WebKit 27.2 exercised a local copy of the new static Next.js export. All app data used for QA was synthetic.

## iOS findings

| Finding | Reproduction and evidence |
| --- | --- |
| Agent draft review failed the composer clearance assertion on iPhone. | Open Agent, select the sample question, close the resulting Automation review, then scroll to the reopen action. XCTest measured the button bottom at 669.0 pt and the captured composer top at 617.9 pt. The action was reported as hittable. The assertion stopped the test before the reopen and inline-edit steps. In manual QA, scrolling the conversation made the entire **Xem lại bản nháp** button visible above the composer. The button reopened the review, and saving a title edit returned to the same review with the change applied. [Test sequence](../../apps/ios/TallylaneUITests/PrototypeFlowTests.swift#L49) |
| Search transaction regression test uses a sheet-dismiss gesture for a pushed detail. | Search for `thue`, open the October rent transaction and use the native Back button labelled **Tìm kiếm**. Manual QA restored both `thue` and the rent result. The automated test timed out after a downward sheet-dismiss gesture. [Test step](../../apps/ios/TallylaneUITests/QAScreenshotTests.swift#L146) · [Search navigation](../../apps/ios/Tallylane/Presentation/Search/SearchView.swift#L13) |

## iOS coverage

- **iPhone 18 Pro, iOS 27.2.** Eight of ten selected UI tests passed. The gallery opened Work and its detail, Inbox and its detail, Agent, Search, Transactions, Sync and Settings. The scenarios that passed included the accessibility contract for labels, selection and key hit targets, the linked Document surviving a relaunch, the offline account with readable sync status, switching English and Vietnamese across a relaunch, the privacy notice, history-deletion confirmation, and the durable transaction draft through completion and deletion. Result bundle `20261214-171404.xcresult`.
- **iPad Pro 11-inch (M5), iPadOS 27.2.** All six selected UI tests passed on the same build. They covered the landscape gallery, portrait Search and sidebar navigation, Documents, Agent draft resizing, language switching and the privacy notice. Result bundle `20261214-172142.xcresult`.

## Web coverage

| Route or behavior | Result |
| --- | --- |
| `/`, `/features` and `/privacy` | All three loaded directly at 320, 390, 768, 1100 and 1440 CSS px on both engines with one main heading and no horizontal page overflow. The feature cards stack on narrow screens and pair on wide screens. |
| Landing forecast | Keyboard activation focused the forecast. Space and Enter toggled the five evidence rows, including the excluded parking expense. The total remained 8.500.000 VND. |
| Features | In Reduce Motion, the illustrations stayed still until requested. Manual play, stop, a forced GIF failure and retry passed on both engines. The first WebKit attempt reused an already loaded GIF. The error path passed in a fresh context with the failure handler installed before navigation. |
| Demo video | On-demand playback, Vietnamese caption cues and the download link passed on both engines. A forced MP4 failure displayed feedback and kept the download link visible. |
| Privacy notice and static fallback | The footer links from the home and feature pages reached the notice. Its return link and a direct refresh worked. Without JavaScript, the forecast, native video controls, six feature stills and privacy page remained reachable. An unknown URL returned HTTP 404 from the local server. |
| Build checks | Web lint, six unit tests, TypeScript validation and static production export passed. |

## Remaining verification

Physical iPhone and iPad use, native VoiceOver speech, Safari on a physical device, the live production host and signed Release remain separate verification. The current `/privacy` is the internal-build notice. The MDX legal pages `/support` and `/terms`, the approved public policy and the native legal browser remain part of the [App Review plan](../plans/app-store-review.md#legal-documents-on-the-landing-site).
