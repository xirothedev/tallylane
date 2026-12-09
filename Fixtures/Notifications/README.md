# Bank notification fixtures

Redacted samples of notifications and messages captured through the user-configured Shortcuts automations. These files feed parser tests; they are not the raw capture.

## Rules

- Never commit raw notification text. Redact account numbers, names, phone numbers, references, and any personal identifier. Keep the structure that a parser needs.
- Replace values with tokens like `<ACCOUNT>`, `<AMOUNT>`, `<BALANCE>`, `<REF>`, and say in `redaction` what was replaced.
- One JSON file per sample, named `<app>-<event>-<nn>`, for example `mb-transfer-out-01.json`.
- Mark whether the sample came from a real notification (redacted) or was invented for testing. Do not present a synthetic sample as a bank's format.
- Collect at least 20 samples per app before claiming a parsed level, covering debit, credit, transfer in/out, fee, failed, and balance-present/absent variants where they exist.

## Field summary

| Field | Meaning |
| --- | --- |
| `schemaVersion` | Fixture format version, currently 1. |
| `sourceBundleID` | Bundle identifier passed by the trigger. |
| `sourceAppName` | Display name at capture time; may be empty. |
| `trigger` | `notification`, `message`, or `wallet`. |
| `receivedAt` | ISO 8601 timestamp with offset. |
| `payload` | The observed fields exactly: title, subtitle, body, app, sender, recipients. Null when absent. |
| `expected` | What a correct parser should extract: currency, amount, direction, occurredAt, balance, eventKind. |
| `redaction` | What was replaced and how. |
| `origin` | `real-redacted` or `synthetic`. |
| `notes` | Parser-relevant remarks, such as a missing preview or a truncated body. |

See [example-synthetic.json](example-synthetic.json) for a fully synthetic example.
