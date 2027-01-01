# Claude Duet principles and what Tallylane borrows

Researched on 2026-12-31 from Anthropic's public pages, read through a fetch agent and paraphrased. These pages change; recheck before relying on a detail. Nothing here was checked in the Duet app itself. The owner agreed to the direction on 2026-12-31; V1 has no standing rules, no timed brief and no chat-first navigation.

## Stated by Anthropic

- The agent decides what needs the user, what can wait, and when to check in.
- A morning brief plus periodic checks of connected accounts; it speaks up when something needs attention.
- Decision requests carry a recommendation. Anthropic reduced how often it asks, and names approval fatigue as a risk.
- An approval shows the action, its destination and the full content.
- Small reversible steps run without asking. Payments, deletion and account creation are asked for. Moving money between accounts and trading securities are never allowed.
- Standing rules let the user pre-approve some steps; payments and deletion stay per-action.
- Summaries say which source a number came from.
- The user can stop current work and pause all scheduled tasks. Memory can be inspected, corrected and reset.
- One main thread; channels keep topics apart. A shared Tasks list highlights what needs input. Finished deliverables are collected in Make.
- Content read from email and web pages is information, not instructions.

## Direction for Tallylane

| Duet pattern | Tallylane today | Proposal |
| --- | --- | --- |
| Decide what needs the user | Inbox holds everything | Inbox holds only pending decisions |
| Recommendation on each decision | Automation review card without one | Add a recommendation with its sources |
| Full content before approval | Scope and actions shown | Keep |
| Tiered autonomy | Draft, then approve | Free / approve once / always confirm / never |
| Standing rules | Reusable rules need a separate choice | Defer from V1 |
| Morning brief | None | Deterministic summary on Overview |
| Stop and pause all | Pause per Automation | Add pause all |
| Inspectable memory | Memory exists in the model | Add view, correct, reset |
| Tasks list with "needs input" | Work list | Mark and sort items that need input |
| Channels | Rejected in ADR 0023 | Keep rejected |
| Chat as the main tab | Agent is a supporting entry | Do not copy |

## Constraint

Duet runs on a cloud computer. Tallylane's AI runs on device where supported, and background scheduling is unverified (issue #13). Do not promise a timed brief or background checks until that is verified.

## Sources

- <https://claude.com/resources/articles/claude-duet>
- <https://claude.com/resources/articles/claude-duet-waitlist-lifted>
- <https://claude.com/product/claude-duet>
- <https://support.claude.com/en/articles/17631495-get-started-with-claude-duet>
- <https://claude.com/resources/articles/claude-duet-safety-privacy-and-security>
- <https://academy.claude.com/tutorials/use-claude-duet>
- <https://academy.claude.com/tutorials/make-room-for-your-best-work-with-claude-duet>
- <https://claude.com/changelog/claude-duet-research-preview>
