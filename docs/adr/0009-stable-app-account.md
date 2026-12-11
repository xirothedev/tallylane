# One App account, no switcher

The app does not switch the user's **App account**. The owner rejected an account switcher on 2026-12-10 so the finance context stays stable. Linear's switcher is a reference image only, not a feature.

## Considered options

- **A session-only switcher between local profiles**: rejected. Switching would split transactions, Work, Inbox, Chat, and memory, and make spending totals depend on which profile is open.
- **A switcher that changes Spending account or sync provider**: rejected. A **Spending account** is where money is held. Provider selection stays separate from navigation.

## Consequences

- The menu and sidebar have no account row that opens a switcher, and no add-account action.
- Account deletion, and any later sign-in linking, stay in Settings and must not replace the finance context. The owner confirmed this on 2026-12-10. Linking remains the existing product rule, not a navigation feature.
