# Bank capture matrix

Status of the V1 capture method per financial app. A level is claimed only with the evidence described in [README.md](README.md). `not tested` is the default; public documentation does not fill a cell.

## Pilot

Bundle identifiers were read from the App Store search API [S]; confirm each one in the Shortcuts app picker before relying on it. SMS channels are documented by the banks for MB, Techcombank, and Vietcombank [V-doc from official pages]; Timo documents app and email notifications; MoMo's channel documentation was not found [U].

| App | Bundle ID | Channels to test | Captured | Parsed | Categorized | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| MB Bank | `com.mbmobile` | Notification, Message (SMS), Wallet | captured (19 captures, 13 unique; 11 transaction legs, 1 promo, 1 empty) | not tested | not tested | "App" field returned the display name "MB Bank", not a bundle ID; Channel label `notification:mb` is the reliable source marker. The same outflow notification was delivered twice, so dedupe is required. |
| Techcombank Mobile | `vn.com.techcombank.bb.app` | Notification, Message (SMS), Wallet | not tested | not tested | not tested | |
| VCB Digibank | `com.vcb.VCB` | Notification, Message (SMS), Wallet | not tested | not tested | not tested | VCB Smart OTP is a separate app; do not attribute its notifications to Digibank. |
| Timo | `io.lifestyle.plusdigital` | Notification, Wallet | not tested | not tested | not tested | No SMS channel documented; app and email only. |
| MoMo | `com.mservice.com.vn.MoMoTransfer` | Notification, Wallet | not tested | not tested | not tested | Wallet channel only if a MoMo-linked card is in Apple Pay. |

## Run log

Add one row per observed run. Keep raw payloads out of this file.

| Date | App | Channel | Ran without prompt | Device locked | Preview / Focus | Fields observed | Sample | Outcome |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 2026-12-09 00:28 +07 | MB Bank | Notification | yes (owner-reported) | unknown | unknown | title, body, date, app name; bundle ID absent; sender/recipients empty | `mb-inflow-01.json` | captured |
| 2026-12-09 00:35 +07 | MB Bank | Notification | yes (owner-reported) | unknown | unknown | outflow includes recipient block (DEN); duplicate delivered | `mb-outflow-01.json` | captured |
| 2026-12-09 00:49 +07 | MB Bank | Notification | yes (owner-reported) | unknown | unknown | internal transfer: outflow without DEN and inflow, each delivered twice | `mb-internal-inflow-01.json` | captured |
| 2026-12-09 08:17 +07 | MB Bank | Notification | unknown | unknown | unknown | promo notification with amount-like text; must not become a transaction | `mb-marketing-noise-01.json` | captured, not a transaction |
| 2026-12-09 09:05 +07 | MB Bank | Notification | unknown | unknown | unknown | outflow with zero balance and paired inflow, each delivered twice; Bank preset MB works; one empty notification observed | `mb-internal-zero-balance-01.json` | captured |
| 2026-12-09 09:09 +07 | MB Bank | Notification | unknown | unknown | unknown | interbank inflow with TU (from) counterparty block and a bank reference in ND; delivered once in this pull | `mb-interbank-inflow-01.json` | captured |
| 2026-12-09 09:11 +07 | MB Bank | Notification | unknown | unknown | unknown | interbank outflow with DEN block; duplicate delivered one second later | `mb-interbank-outflow-01.json` | captured |
| 2026-12-09 09:34 +07 | MB Bank | Notification | unknown | unknown | unknown | MoMo wallet to MB, an internal transfer (owner-confirmed), no counterparty block | - | captured |
| 2026-12-09 09:35 +07 | MB Bank | Notification | unknown | unknown | unknown | QR merchant payment at a food shop (owner-confirmed), DEN present | `mb-merchant-outflow-01.json` | captured |
| 2026-12-09 09:39 +07 | MB Bank | Notification | unknown | unknown | unknown | annual fee; no space before SD; ND repeats the fee amount | `mb-annual-fee-01.json` | captured |

## Backlog

These apps were found on the Vietnam App Store in a survey [S]; bundle IDs are added only after they are confirmed. They are not in the pilot and have no evidence.

| Type | Apps |
| --- | --- |
| State-owned banks | BIDV, VietinBank, Agribank |
| Joint-stock banks | VPBank, ACB, Sacombank, SHB, HDBank, VIB, TPBank, Eximbank, MSB, SeABank, OCB, LPBank, Nam A Bank |
| Digital banks | Cake, TNEX, Vikki, Liobank |
| E-wallets | ZaloPay, VNPay, ShopeePay, TrueMoney, Viettel Money |
| Foreign banks | HSBC Vietnam, Shinhan Vietnam, CIMB Vietnam |
