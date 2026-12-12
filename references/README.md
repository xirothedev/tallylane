# References

Upstream projects vendored as git submodules. Each keeps its own license and history; nothing here is Tallylane code.

| Path | Upstream | License | Useful for |
| --- | --- | --- | --- |
| `my-money-went-bot` | https://github.com/maingocanh1702/my-money-went-bot | MIT | iOS 27 notification capture notes, Techcombank/OCB/TPB parsers written from real samples, notification payload hardening, fixture anonymization |
| `6pm` | https://github.com/at6pm/6pm | Apache-2.0 | Reading Vietnamese bank and wallet alerts, skip taxonomy (code, failed, promo, balance, security, unread), payee shapes, bank sender catalogue |
| `vnlogos` | https://github.com/RinNguyens/vnlogos | MIT | Bank names, statement spellings, MCCs, and logos for identifying a bank |
| `ethio-bank-sms-parser` | https://github.com/eyobbegashaw/ethio-bank-sms-parser | see upstream | Generic SMS-to-transaction parsing patterns; not Vietnamese |
| `openbot` | https://github.com/nightly-labs/openbot | PolyForm Noncommercial 1.0.0 | Agent-workspace patterns, routine scheduling and missed-run policy, attention-queue delivery, mobile background limits |

## Rules

- Read-only: do not edit files inside a submodule. Changes belong to the upstream project or to Tallylane's own code.
- Copying or adapting material is allowed with the upstream license notice preserved. Keep attribution in the file or its nearby README.
- Never copy real notification samples or personal data from an upstream repository. Their fixtures describe formats, not our users.
- Sync with `Tools/sync-references.sh`, or let the scheduled workflow update the committed pointers.
