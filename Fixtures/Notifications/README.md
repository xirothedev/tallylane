# Bank notification fixtures

Redacted samples of notifications and messages captured through the user-configured Shortcuts automations. They are format references, not the raw capture. The runnable parser tests use inline synthetic values, because a redacted body keeps tokens such as \`<AMOUNT>\` that a parser cannot read.

Current schema version: **2**. Version 2 renamed \`sourceBundleID\` to \`sourceApp\`, dropped the duplicated \`sourceAppName\`, and removed \`eventKind\`, which the parser does not produce.

## Rules

- Never commit raw notification text. Redact account numbers, names, phone numbers, references, and any personal identifier. Keep the structure that a parser needs.
- Replace values with tokens like `<ACCOUNT>`, `<AMOUNT>`, `<BALANCE>`, `<REF>`, and say in `redaction` what was replaced.
- One JSON file per sample, named `<app>-<event>-<nn>`, for example `mb-transfer-out-01.json`.
- Mark whether the sample came from a real notification (redacted) or was invented for testing. Do not present a synthetic sample as a bank's format.
- Collect at least 20 samples per app before claiming a parsed level, covering debit, credit, transfer in/out, fee, failed, and balance-present/absent variants where they exist.

## Field summary

| Field | Meaning |
| --- | --- |
| `schemaVersion` | Fixture format version, currently 2. |
| `sourceApp` | The App field's value at capture time. It is a display name ("MB Bank") today, not a bundle identifier, and can be empty. |
| `trigger` | `notification`, `message`, or `wallet`. |
| `receivedAt` | ISO 8601 timestamp with offset. |
| `payload` | The observed fields exactly: title, subtitle, body, app, sender, recipients. Null when absent. |
| `expected` | What a correct parser should extract: currency, amount, direction, occurredAt, balance. Null when the sample is not a transaction. |
| `redaction` | What was replaced and how. |
| `origin` | `real-redacted` or `synthetic`. |
| `notes` | Parser-relevant remarks, such as a missing preview or a truncated body. |

See [example-synthetic.json](example-synthetic.json) for a fully synthetic example.
