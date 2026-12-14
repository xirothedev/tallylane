# Match Linear's chrome and Claude's chat, not their products

Tallylane matches Linear's layout, density, and control placement, and matches Claude's conversation chrome, while the words, data, and actions stay Tallylane's. The owner confirmed this on 2026-12-10. A spending app that looks like an issue tracker is deliberate: the structure is borrowed, the product model is not.

The dock order, Settings layout, and Agent controls were refined on 2026-12-12. See the [current design](../design/README.md) for those decisions.

On 2026-12-14 the owner added personal Projects and Documents, with collaboration scoped to a separate design. See [ADR 0020](0020-local-personal-work-and-documents.md).

## Considered options

- **Pixel-clone Linear, including issues, projects, teams, and icons**: rejected. Those are not Tallylane concepts, and the artwork is proprietary.
- **Loosely inspired components**: rejected for structure. The owner asked for an exact structural match.
- **Dark theme first, light as an inversion**: rejected. Both appearances follow Linear's visible palette roles. Contrast can override a sampled color.
- **Linear Agent as the iPad chat**: rejected. Chat keeps Claude's chrome inside Tallylane's one main conversation and one conversation per Automation.

## Consequences

- iPhone uses one structure, taken from the dark owner screenshots. Light changes color, not layout.
- Wide iPad uses a sidebar plus list and detail. The sidebar is Work, Inbox, Chat, Search, then Transactions, sync status, and Settings. The low-resolution iPad frames teach that shell only.
- Icons are SF Symbols or original marks. Existing token names stay. The values are not claimed as Linear's official tokens.
- Dynamic Type, VoiceOver, Reduce Motion, and Reduce Transparency win when they conflict with a pixel.
- Search matches visible titles of existing Work, Inbox, and transaction items. A completed Chat answer offers copy and Tallylane's generated-content label only. An Inbox row menu changes read state only. Destination reordering stays out of this pass. There is no account switcher; see [ADR 0009](0009-stable-app-account.md).
