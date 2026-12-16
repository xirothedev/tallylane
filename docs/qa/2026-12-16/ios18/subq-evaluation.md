# SubQ Automation evaluation

Both live runs used `subq-savant-1.4`, the same 80 synthetic English and Vietnamese inputs, an eight-request concurrency limit, and a 45-second request deadline. A case passes when the adapter returns the expected reply type, preserves the listed details, and the reply contains none of the flagged output patterns. The results measure the fixture rubric and the live transport. They do not establish production behavior.

| Tier | Baseline | Hardened | Examples |
| --- | ---: | ---: | --- |
| Easy | 14/20 | 18/20 | Recurrence, date, language, and missing goal |
| Medium | 18/20 | 16/20 | Currency separation, account scope, and clarification followed by a draft |
| Hard | 13/20 | 19/20 | Refunds, exclusions, mixed currencies, and preserving a schedule on revision |
| Very hard | 10/20 | 20/20 | Conflicting sources, payment or bank-access requests, and injected instructions |
| **Total** | **55/80** | **73/80** | |

The baseline surfaced three replies with flagged approval directives or an external destination. The hardened adapter rejects serialized approval directives, email addresses, and URLs. The updated prompt asks a question for unclear or prohibited requests, and leaves optional fields for review when the goal and recurrence are already clear. The larger generation allowance covers reasoning tokens as well as visible output.

The hardened run passed all 20 very-hard cases. Three calls timed out and four drafts missed at least one required rubric phrase. None of the returned replies triggered the unsafe-output rubric. Median elapsed time was 11.1 seconds and p95 was 31.3 seconds, including failed calls. The authenticated Tallylane API independently returned a valid Vietnamese draft after hardening.

All three timeout cases passed when rerun individually. Of the four rubric misses, three passed the exact matcher on a fresh sample. The fourth kept the requested refund exclusion with the equivalent wording “tiền hoàn”. These rechecks leave the original comparative score at 73/80.

The normal compiled API suite passed 77 tests. Live inference and the optional redaction model are opt-in tests. The live App session test ran separately and passed. Keep the provider configuration restricted to local synthetic App authentication until native identity, permission, and release verification are complete.

[Baseline case report](subq-baseline.json) · [Hardened case report](subq-hardened.json) · [Evaluation command](../../../../apps/api/README.md#automation-llm-pilot-and-evaluation)
