# Automation approval covers a data scope

An Automation that reads real transactions is approved for a data scope: all transactions, or one bank account. The approval covers transactions recorded after it, without asking again, and the approval screen says so.

The alternative was to approve a fixed list of transactions, as the sample data does. A recurring Automation would then never see a new week's spending.

## Consequences

- Changing the scope returns the Automation to awaiting approval.
- "All transactions" includes manual and SePay transactions, and any later kind of transaction record. A new kind of data that is not a transaction needs its own approval.
- A run must read only what the scope allows. Runs are still simulated and read nothing; enforcing the scope belongs to the first real run.
- A bank account is identified by its bank code and account number, stored in the Automation record. The screen shows the last four digits, and more when another account at the same bank ends the same way.
