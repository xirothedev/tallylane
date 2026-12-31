# Bank notification verification

How to verify the V1 capture method for Vietnamese financial apps: user-configured Shortcuts automations (Notification, Message, and Wallet Transaction triggers; Email experimentally) that forward data to a Tallylane App Intent. Bank connections are out of scope, see [ADR 0007](../adr/0007-no-bank-connection-in-v1.md).

## Scope

Pilot apps: **MBBank, Techcombank, Vietcombank, Timo, MoMo**. Per-app status lives in [matrix.md](matrix.md).

A row is evidence only when it records an observed run on a device. Public documentation, an App Store listing, or a bank's SMS-banking page is not an observation of the Notification trigger.

## Support levels and claim thresholds

[PRODUCT.md](../../PRODUCT.md) defines three levels. Minimum evidence before a level may be claimed:

| Level | Meaning | Minimum evidence |
| --- | --- | --- |
| Captured | The notification or message text arrived in Tallylane and was stored. | 1-3 representative samples, each with the observed fields and the automation run recorded. |
| Parsed | Amount, time, and flow direction were established for a Transaction. | At least 20 redacted samples per app covering debit, credit, transfer in/out, fee, failed, and balance-present/absent variants where the app emits them. |
| Categorized | A Category was assigned automatically. | Parsed evidence plus fixture tests for the categorization rules. |

A parsed claim needs samples for every event kind that is claimed. If a kind has no sample, it is untested, not supported.

## Roles

- **Account holder:** runs the Shortcuts automations on the physical iPhone. Only they can install and sign in to the bank apps. Bank credentials never leave their device and are never shared with an agent.
- **Agent:** prepares the capture intent, the fixture format, parser stubs, and tests from redacted samples. It never logs in to a bank or handles raw samples.

## Prerequisites

1. A Debug build with the notification capture intent installed on the iPhone (DeviceProbe first, per the agreed plan).
2. The bank or wallet app installed and signed in on that iPhone.
3. A way to export the capture log from the app container, or a viewer in the app.
4. Real test transactions: small transfers between the owner's own accounts generate both debit and credit notifications.

## Setup per channel

### Notification trigger

1. Shortcuts > Automation > New Automation > **Notification**.
2. Choose one bank app per automation (separate automations make attribution unambiguous).
3. Leave filters empty unless a run proves they are needed: muted notifications and notifications without previews carry no text.
4. Add the capture action (the Tallylane/DeviceProbe intent) and map:
   - Title -> Title
   - Subtitle -> Subtitle
   - Body -> Body
   - Date -> Received At
   - App > Bundle Identifier -> Bundle Identifier (never the app name; it can be empty for third-party apps)
5. Turn the automation on. Whether it runs without a confirmation prompt is unverified and must be recorded per run.

### Message trigger (SMS)

1. Shortcuts > Automation > **Message**.
2. Filter by the bank's SMS sender when known; record the sender in the run log.
3. Map Message Content and sender fields to the same capture intent.
4. Message automations are listed by Apple as able to run without asking; verify on device.

### Email trigger (experimental)

1. Shortcuts > Automation > **Email**.
2. The bank sender must arrive in the iOS Mail app. No manual forwarding is needed when that account is configured there; a mail app that iOS cannot see is not covered.
3. Map Subject -> Title, Body -> Body, Date received -> Received At, Sender -> Sender, Channel = Email.
4. Record the delivery delay and whether the trigger runs without asking.
5. Reach caveat (owner observation [I]): few Vietnamese users use Apple Mail; most use the Gmail app. Email capture does not count toward V1 coverage unless the account is added to Mail, and a Gmail API integration remains a separate, unapproved research item.

### Wallet Transaction trigger

1. Shortcuts > Automation > **Transaction** (Wallet).
2. Requires the card in Apple Pay. Record the bank, card network, and whether a transaction event arrives.

## Recording a run

Every run records at least:

- Date and time, iPhone model, iOS build, app version and probe build.
- App and channel (notification / message / wallet).
- Did the automation run without a prompt? Yes / no / unknown.
- Was the device locked? Preview setting, Focus mode, muted or summary state.
- Observed fields: title, subtitle, body present, date, app name, bundle identifier, sender, recipients.
- Sample file name (redacted) and outcome: captured / empty text / not delivered / failed.

Write the summary in [matrix.md](matrix.md) and keep raw captures in local test data only.

## Bank Hub incoming-only coverage (unverified)

Bank Hub remains modeled behind default-off `BANK_HUB_ENABLED` and is not a direct bank connection. No bank is verified for Tallylane support yet: the verified bank list is empty, the API reports `enabled: false` and `verification: "unverified"`, and enabling the flag still reports `contract_terms_coverage_unverified`.

SePay's public Bank Hub documentation [V-doc] ([overview](https://developer.sepay.vn/vi/bankhub/tong-quan), [partner bank page](https://sepay.vn/sepay-bank-hub.html), accessed 2026-12-31; see [references](../research/references.md#sepay-and-bank-hub-reference--2026-12-31)) lists these banks and scopes relevant to an incoming-only flow:

- VPBank: personal main account syncs incoming; household business receives incoming via VA only; enterprise coming soon.
- BIDV: personal/household receive incoming via VA only; enterprise coming soon.
- OCB: personal receives incoming via VA only; household/enterprise coming soon.
- KienLongBank: personal/household/enterprise receive incoming via VA only.
- MSB: personal/household receive incoming via VA only; enterprise coming soon.

Other documented Bank Hub banks (TPBank, VietinBank, ACB, MBBank, Sacombank) list main-account incoming and outgoing sync, which is wider than the modeled incoming-only adapter. This public documentation is not contract, pricing, coverage, retention, security, or legal verification; no sandbox credentials or partner agreement are recorded. Any future list entry must name the bank, record the verified incoming-only scope, contract terms, retention, security and legal review, and update the adapter and published contract before enabling support.

## Incremental implementation

The owner decided on 2026-12-09 to implement parsers from the samples already collected rather than waiting for the full case list, and to collect the missing variants from beta users. Implementation may start early, but a parsed claim still requires the evidence in the table above: unsampled variants stay untested rather than assumed supported. Case lists live per app, for example [mbbank-cases.md](mbbank-cases.md).

## Samples and redaction

- Never commit raw notification text. Replace account numbers, names, amounts, and references with tokens that preserve structure, for example `TK <ACCOUNT> -<AMOUNT> VND`.
- Store redacted samples under [Fixtures/Notifications](../../Fixtures/Notifications) with a synthetic or redacted origin noted in each file.
- Keep the original capture only on the device or a local, non-synced workspace; delete it after redaction.

## Evidence rules

- Do not infer a bank's format from memory, another bank, or public screenshots.
- Do not generalize one app's behavior to another app, even from the same bank group.
- Record `unknown` rather than a guess. An untested row stays untested.
- A successful automation run does not prove future runs; triggers can change with iOS updates.

## Definition of done for the pilot

The pilot is complete when each of the five apps has a recorded status per channel, at least one captured sample or a recorded failure reason, and a report stating exactly what was verified on a physical device versus what remains unverified.
