# Give multi-step agent work real child conversations and standalone actions

Decided on 2026-12-25. The owner reversed the earlier "one continuous main Chat conversation only" boundary for multi-step work. The main agent creates an **Agent thread** whenever it judges that a request needs multiple steps (the owner's starting threshold is three or more steps; the measurement and classification rule still need research). Creation works like dispatching a subagent: the main agent writes the thread prompt, the thread assesses difficulty, creates a todo list, and updates todo/progress in real time through tools. On completion the thread reports a summary back to its parent conversation; full detail remains in the thread. Each **Automation run** creates one Agent thread linked to its Automation without exception, while each Automation keeps its single **Automation conversation** for its draft. An Agent thread may bind up to three items of each bindable kind, such as Work items and Inbox items, for two-way lookup and default context; responses may also deep-link to any Tallylane item, Artifact, source, or web page. Assistant-authored standalone components are **Agent actions** (present in both Agent and Automation conversations); **Ask User Question** is a separate user-side interaction component. They render independently in the timeline instead of occupying the composer. [Plan](../plans/agent-threads-artifacts-refactor.md) · [Glossary](../../GLOSSARY.md)

## Considered options

- **Keep one continuous main conversation with sections (previous direction)**: rejected because the owner wants durable child threads, parallel multi-step work, and subagent-style prompts and summaries.
- **Presentation-only child sections inside the same conversation**: rejected because each thread needs its own messages, draft, todo progress, artifacts, and reply composer.
- **Create an Automation conversation per run**: still rejected. Each Automation keeps one Automation conversation; each run creates an Agent thread linked to the Automation Work item.
- **User-created topic threads or channels**: not adopted; threads are created by the main agent for complexity, or reached through bound Work/Inbox items and the thread list.

## Consequences

- Supersedes conflicting wording in [PRODUCT.md](../../PRODUCT.md), [GLOSSARY.md](../../GLOSSARY.md), [design notes](../design/README.md), and the single-conversation/runs parts of ADRs 0008, 0010, 0011 and 0005. Those documents are updated or pointed here as implementation lands.
- Conversation storage, deletion, and sync designs must eventually represent child threads, parent relationships, bindings, default context, components, and tombstones; prototype work remains session-only until storage gates are met.
- Thread lifecycle, binding deletion rules, and complexity measurement remain implementation decisions to settle in the staged plan.
