# Accessibility audit - 2026-12-10

Automated audit via XCUITest `performAccessibilityAudit` on the prototype,
using the same synthetic fixtures as the screenshot matrix. This is not a
substitute for manual VoiceOver review.

Audit types: `contrast`, `dynamicType`, `hitRegion`,
`sufficientElementDescription`, `textClipped`, `trait`.

Pages audited: Work, Inbox, Chat, Search, Settings.

## Fixes applied

- Toolbar menus (`navigation.more` "Thêm", `demo.menu` "Tùy chọn") now use
  icon-only labels with explicit accessibility labels. This cleared contrast,
  Dynamic Type and clipping findings that appeared on every main page.
- Chat prototype notice and empty-state subtitle use
  `PrototypeTheme.secondaryText` instead of the system `.secondary`.
- Settings appearance rows use an explicit scalable layout; deletion rows use
  explicit `Text` with vertical `fixedSize`; the deletion section header uses
  the app secondary color and a footnote text style.

## Final runs

| Run | Device | Appearance | Content size | Remaining findings |
| --- | --- | --- | --- | --- |
| iPhone dark | iPhone 18 Pro | dark | default | 2 Settings Dynamic Type |
| iPhone light | iPhone 18 Pro | light | default | 2 Settings Dynamic Type, 2 Settings contrast (nearly passed, no element) |
| iPhone AX | iPhone 18 Pro | dark | Accessibility XXXL | Chat title contrast, 1 Settings contrast (no element) |
| iPad dark | iPad Pro 11-inch (M5), landscape | dark | default | Per page: 1 contrast, 1 text clipped (no element) |

iPad light and iPad Accessibility XXXL audits were not run.

## Remaining findings and disposition

- **Settings Dynamic Type** on the deletion section header and the
  "Xóa lịch sử và bộ nhớ" button. Both use standard scalable text styles and
  explicit `fixedSize`; the audit still flags them. Needs a manual large-text
  check to confirm or refute.
- **Chat empty title contrast at Accessibility XXXL** ("Hỏi về chi tiêu của
  bạn"). Needs visual review at large sizes.
- **Contrast / clipping with no element handle** (iPad pages, some Settings and
  Chat nodes). The audit does not identify the element, so these cannot be
  fixed blindly; they need a manual pass with the Accessibility Inspector.

The audit test records findings and does not fail the suite. It is evidence
collection, not a gate yet; turning it into a gate should follow the manual
triage above.

## Still manual

- VoiceOver traversal and spoken labels
- Keyboard and pointer interaction
- Resizable iPad windows / Stage Manager
- High-contrast appearance
- Real-device behavior
