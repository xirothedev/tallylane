# SDK and device verification findings

**No device verification or application build has been run.** This document is a results template. API documentation that has been read must not be entered as experimental results.

## Environment for each test run

| Field | Value |
| --- | --- |
| Date, tester | Not recorded |
| Device and iOS build | Not recorded |
| Xcode, Swift, and SDK | Not recorded |
| App commit / capability configuration | Not recorded — no implementation yet |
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
