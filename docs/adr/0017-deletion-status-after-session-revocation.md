# Issue deletion status receipts before revoking App sessions

Preparing an App account deletion issues a short-lived, read-only receipt scoped to the request. The client saves it before submitting explicit confirmation with fresh Original sign-in method proof. If confirmation commits and its response is lost, the receipt lets the client recover the outcome without restoring the revoked App session or repeating the deletion.

The receipt discloses only the request state and safe cleanup summaries. The API stores its digest, and client status access expires within 30 calendar days of confirmation. Restore reconciliation uses restricted deletion evidence with a separate retention policy. [API contract](../plans/nestjs-api.md#second-milestone--protected-app-account-changes)
