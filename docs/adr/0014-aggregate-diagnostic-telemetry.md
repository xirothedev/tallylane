# Keep diagnostic telemetry independent of identity and financial data

We want broad evidence about which flows fail or perform poorly in production. The owner approved opt-in typed diagnostic events, aggregate Admin views, and a separately gated remote endpoint. This preserves debugging coverage across features without creating user histories or a place to reconstruct financial activity from logs.

Collect fixed event names, closed outcome codes, and coarse technical buckets. No event contains identifiers for a person, account, device, session, or app record, arbitrary text, precise timestamps, or financial content. Treat transport metadata, rare combinations, and other ways to reidentify as part of the design. Keep diagnostic aggregation separate from identity, support and audit records. A rejected event must not be copied into logs or error monitoring.

iOS initially counts events in memory only. Enable outbound diagnostics only after verifying meaningful opt-in and opt-out, validating the schema at both boundaries, suppressing low-volume aggregates, and confirming retention and access with the approved data-handling review. [API handoff](../handoffs/nestjs-api.md), [Admin handoff](../handoffs/admin-ui.md)
