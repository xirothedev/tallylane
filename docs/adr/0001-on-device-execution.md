# Execution on the device with background runtime granted by iOS

Tallylane chooses to process financial data and run AI on the device, with opt-in iCloud sync, rather than using a backend or cloud LLM to maintain continuous analysis. This tradeoff preserves control over data and offline functionality, but iOS does not guarantee when a new analysis run will start or finish: the app processes data when opened, when data arrives, or when granted runtime, then records timestamps and handles missed runs at the next valid opportunity. Prepared reminders are separate from new inference; schedules created by the user through Shortcuts still require device testing and do not establish a commitment that the agent is always running.

The project owner approved this decision on 2026-12-04. Platform evidence and verification limits are in [references](../research/references.md); mechanisms are in [ARCHITECTURE.md](../../ARCHITECTURE.md).
