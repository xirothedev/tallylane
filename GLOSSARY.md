# Tallylane personal finance

Tallylane helps users understand spending across multiple sources and track related work through Tasks and Automations. These definitions describe domain concepts only.

## Language

### Money and transactions

**Spending account**:
A place where a user holds or spends money, such as a bank account, wallet, or cash.
_Avoid_: Import source, login account

**Import source**:
The method or source through which a user brings transaction data into Tallylane.
_Avoid_: Spending account, source of funds

**Transaction**:
A record of a money movement involving the user, with an amount, time, and financial meaning to establish.
_Avoid_: Expense before the movement is identified as spending

**Transaction review**:
The owner's explicit statement of what a synced **Transaction** was: expense, income, own-account transfer, refund or duplicate. Until then an outflow is unconfirmed and not spending.
_Avoid_: Classification suggestion, direction, automatic categorisation

**Transaction draft**:
An incomplete record or proposal of a money movement saved for later completion. A **Transaction draft** is excluded from **Actual spending** and forecasts until completed.
_Avoid_: Completed Transaction, Automation draft

**Transaction revision**:
A recorded correction to a completed **Transaction** that preserves the previous and new values under the same transaction identity.
_Avoid_: New transaction, duplicate payment

**Inflow**:
An increase in money in a **Spending account**; it can be **Income**, an **Internal transfer**, or a **Refund**.
_Avoid_: Income when only the direction of movement is known

**Outflow**:
A decrease in money in a **Spending account**; it can be an **Expense** or an **Internal transfer**.
_Avoid_: Expense when only the direction of movement is known

**Income**:
Money the user receives that increases their financial resources, distinct from an **Internal transfer** or a **Refund**.
_Avoid_: Every inflow

**Expense**:
Money the user spends on goods, fees, or services.
_Avoid_: Every outflow

**Internal transfer**:
A movement of money from one **Spending account** to another owned by the same user, creating neither **Income** nor an **Expense**.
_Avoid_: Income, Expense

**Refund**:
Money returned in connection with an earlier **Expense**.
_Avoid_: Income

**Category**:
A group describing the purpose of a **Transaction**, such as food or transport.
_Avoid_: Spending account, Import source

**Field review**:
Confirmation or correction of individual details in a **Transaction**, so uncertain details do not invalidate those already established.
_Avoid_: All-or-nothing review

**Transaction revision**:
A recorded change to a **Transaction**, including what changed and when.
_Avoid_: A new Transaction, current value alone

**Possible duplicate**:
An incoming item that may describe the same **Transaction** as an existing record but needs a decision when the evidence is ambiguous.
_Avoid_: Proven duplicate, automatic deletion

**Transaction edit conflict**:
Competing edits made on different devices to the same **Transaction** that need user review.
_Avoid_: Two independent Transactions, automatic last-write-wins

**Conflicting transaction draft**:
A **Transaction draft** representing one candidate version in a **Transaction edit conflict**. The user may choose one or more candidates to become separate **Transactions**.
_Avoid_: Automatically confirmed Transaction

### Spending and forecasts

**Actual spending**:
The total of sufficiently established **Expense** amounts recorded for a period, including those without a specific **Category**.
_Avoid_: Total outflow

**Net spending**:
**Actual spending** adjusted for reconciled **Refund** amounts.
_Avoid_: Gross spending, Income

**Remaining spending estimate**:
Expected **Expense** amounts from the time of viewing to the end of the period that are not yet included in **Actual spending**.
_Avoid_: Full-month forecast

**Monthly spending forecast**:
The month's **Actual spending** plus the **Remaining spending estimate** through the end of the month, with each amount counted once.
_Avoid_: Projected balance, remaining amount

**Partial payment**:
A payment that covers only part of an expected **Expense**. The paid part may contribute to **Actual spending**, while the unpaid part may contribute to the **Remaining spending estimate**.
_Avoid_: Fully paid expense

**Recurring item**:
An **Income** or **Expense** item that tends to recur on a time pattern the user wants to track.
_Avoid_: Automation, reminder

### Work and proactive analysis

**Automation**:
Saved instructions for work that can run again on a schedule or condition, within the scope approved by the user.
_Avoid_: Animation, a fixed electricity-bill feature

**Automation draft**:
A proposal for an **Automation** awaiting user approval before activation.
_Avoid_: Running Automation

**Cloud Automation intake**:
The flow of requesting an editable **Automation draft** from the Tallylane API when the device cannot run a supported local model or the user chooses cloud generation.
_Avoid_: Cloud Automation, Remote Automation (the result is still an Automation draft)

**Automation run**:
A specific execution of an **Automation**, with a result or a reason it has not completed; every run creates one **Agent thread** linked to its **Automation**.
_Avoid_: Automation, Automation conversation, treating successful dispatch as completion

**Missed run**:
A scheduled occurrence of an **Automation** that did not execute at its scheduled time. Earlier occurrences are recorded, not replayed; at most the latest one is caught up.
_Avoid_: Late run, skipped Automation

**Task**:
A one-time piece of work the user wants to track until completion.
_Avoid_: Automation, Agent thread, software development issue

**Task backlog**:
The set of **Tasks** the user has set aside for later.
_Avoid_: Unaccepted suggestions, incomplete transactions

**Task priority**:
The importance assigned to a **Task** to help decide what to work on first.
_Avoid_: Due date, Automation execution order

**Task label**:
A reusable tag that helps the user identify and group related **Tasks**.
_Avoid_: Transaction category

**Personal Project**:
A named group of **Tasks** and **Artifacts** owned by the user's local profile.
_Avoid_: Spending account, team

**Task assignee**:
The person responsible for completing a **Task**. In personal work, a Task can be assigned to the owner or left unassigned.
_Avoid_: Agent, account switcher

**Suggested task**:
A proposal for a **Task** that the user has not yet accepted into their to-do list.
_Avoid_: Accepted Task

**Overview**:
The first surface of the app, showing the current month's actual spending, the remaining estimate, upcoming expected expenses, and what needs review.
_Avoid_: Dashboard, Home

**Autonomy level**:
How much the user must approve before the agent does something: runs freely, approve once, confirm every time, or never.
_Avoid_: Standing rule, permission mode

**Inbox**:
A collection of **Inbox item** entries proactively sent by the agent that await the user's review or decision. Accepted Tasks and Automations live in **Work**, not in the active Inbox list.
_Avoid_: System notifications, chat

**Inbox item**:
Proactive information about a finding, proposal, or result, with supporting evidence and relevant actions.
_Avoid_: Chat message, self-activating automation

**Artifact**:
Content created, attached, or presented in Tallylane for inspection or editing, such as a Document, Sheet, Slide, Chart, or image; an Artifact can contain multiple tabs and be attached to a message or **Agent thread**.
_Avoid_: Chat message, Automation approval, Attachment (for the Artifact itself)

**Document artifact**:
An **Artifact** kind for editable notes and supporting material; Documents are one small Artifact kind alongside sheets, slides, charts, and images.
_Avoid_: Using Document to mean every Artifact

**Artifact attachment**:
An image or file added to an **Artifact** as supporting material.
_Avoid_: Link to another Artifact, Citation

**Artifact link**:
A reference to an existing **Artifact** from related work or content.
_Avoid_: Attachment, copy of an Artifact

**Citation**:
A reference to data or documents that support an observation, proposal, or result.
_Avoid_: Unverifiable source link

**Chat conversation**:
A conversation between a user and an agent: the **Main chat conversation**, an **Automation conversation**, or an **Agent thread**.
_Avoid_: Separate conversation for each topic, Inbox item, or Automation run unless it is an Agent thread

**Main chat conversation**:
The user's continuous conversation with the **Proactive agent** about general matters; it spawns **Agent threads** for multi-step work and receives their completion summaries.
_Avoid_: Automation conversation, a new conversation for each topic

**Agent thread**:
A child **Chat conversation** that the main agent creates for multi-step work, with its own prompt, messages, plan and todo progress, components, draft, and **Artifacts**; it reports a summary back to its parent when complete.
_Avoid_: Task, Conversation section, Automation run

**Automation conversation**:
The continuous conversation associated with one **Automation** across its draft; every **Automation run** creates an **Agent thread** linked to that Automation.
_Avoid_: A separate Automation conversation for each run, Main chat conversation

**Conversation section**:
A related sequence of messages within a **Chat conversation** about a particular matter or piece of work, without being a separate **Agent thread**.
_Avoid_: Agent thread, a separate conversation, Task, Automation run

**Ask User Question**:
A request within a **Chat conversation** for the user to answer one or more questions by selecting proposed answers or providing their own; rendered as a user-side interaction component.
_Avoid_: Agent action, Approval of an Automation, confirmation of a Transaction

**Agent action**:
A standalone assistant-authored **Conversation component** presented in a **Chat conversation** or **Agent thread**, such as an **Automation draft** review card, a context or connector card, a progress card, or a suggestion card.
_Avoid_: User message, Automation action, Ask User Question

**Conversation component**:
A supported interactive item presented independently in a **Chat conversation** or **Agent thread**, authored by the assistant as an **Agent action** or by the user as an **Ask User Question** interaction.
_Avoid_: An ordinary user message, an independently created application feature, an Artifact

**Thread binding**:
A lookup association between an **Agent thread** and an external item such as a **Work** item or **Inbox item**, up to three items of each kind, giving access in both directions and supplying the thread's default context.
_Avoid_: Context attachment, copy, ownership

**Deep link**:
A direct reference within a response to a Tallylane item, **Artifact**, source, or external page that opens that target.
_Avoid_: Thread binding, Citation

**Proactive agent**:
The assistant that identifies potentially useful findings or work from information it is authorized to use, without waiting for the user to ask about each one.
_Avoid_: An Automation alone

**Proactive queue**:
The ordered agent-initiated items waiting for delivery into the **Main chat conversation** while an active section is still being handled.
_Avoid_: Inbox, notification list

**Dreaming**:
Opportunistic maintenance in which the **Proactive agent** revisits authorized context to consolidate **Memory** and identify anomalies for **Inbox**.
_Avoid_: Training, automatic approval, memory reset

**Memory**:
Information about a user's preferences, goals, or other useful context retained to support future interactions with the **Proactive agent**.
_Avoid_: Confirmed financial record, permission to act

**App account**:
The user's one Tallylane data context, including transactions, Work, Inbox, Chat, and memory. The app does not switch it.
_Avoid_: Spending account, workspace, account switcher

**Linked sign-in method**:
A verified provider identity the user can use to sign into the same **App account**. An App account may have more than one Linked sign-in method.
_Avoid_: Spending account, sync destination

**Original sign-in method**:
The **Linked sign-in method** used to create the **App account**. The user proves control of it to approve linking, unlinking, or self-service **App account deletion**.
_Avoid_: Most recent sign-in, primary storage provider

**Pending sign-in link**:
A request to add a verified identity as a **Linked sign-in method** to an **App account**. It awaits approval through that account's **Original sign-in method**, and the candidate has no access to the account while the request is pending.
_Avoid_: Linked identity, account merge

**App account deletion**:
The confirmed removal of an **App account**. Access ends on confirmation, and cleanup can continue afterward.
_Avoid_: Sign-out, unlinking, deleting a Spending account

**Deletion support request**:
A user's request for help with **App account deletion** after losing access to the **Original sign-in method**. The user opens it by proving control of a previously **Linked sign-in method**.
_Avoid_: Deletion confirmation, account recovery

**Server account data**:
Account-scoped Work, Inbox, Chat, Automation, Memory, and Artifact records whose source of truth is the Tallylane server. The app requires network access to fetch and update them; a local **Server cache** is only a last-known, stale-marked view.
_Avoid_: Offline account data, iCloud sync

**Server cache**:
A durable last-known local copy of Server account data and transaction data, cleared on invalidation and never treated as an offline source.
_Avoid_: Offline mode, primary store

**Tallylane-hosted sync** (historical):
Earlier direction for optional client-encrypted sync through Tallylane infrastructure, superseded for account data by **Server account data**; not current product direction.
_Avoid_: Current sync destination, backup, diagnostic telemetry

### Privacy and support

**Privacy policy**:
Tallylane's official disclosure for a public release that describes its handling of personal data and the choices available to people.
_Avoid_: Privacy label, privacy manifest, privacy notice

**Privacy notice**:
A short explanation of the data handling and controls in the Tallylane build the user is using.
_Avoid_: Privacy policy, legal consent

### Connections to other apps

**Shortcut setup test**:
A user-initiated test of a Shortcuts-to-Tallylane connection whose result reports the observed test, not a guarantee of future execution.
_Avoid_: Proof that an automation will always run

**Payment handoff**:
A user-initiated transfer of payment information to a supported financial app where the user reviews and authorizes any payment.
_Avoid_: Tallylane payment, automatic money transfer

**Bank connection**:
A direct data link to a **Spending account** provided through an official bank API or a licensed aggregator under a contract Tallylane controls.
_Avoid_: Notification capture, Shortcuts import, Connector

**Bank Hub**:
A modeled SePay partner flow, incoming-only and feature-flagged, that stays disabled and unverified until contract terms/coverage and legal/security review are verified. No per-bank incoming-only coverage is verified yet. It does not imply direct bank credentials or an enabled provider.
_Avoid_: Direct bank connection, enabled provider, SePay webhook ingest

**SePay webhook ingest**:
An **Import source** where the user's own SePay account sends transaction webhooks to Tallylane server after the user configures SePay. Tallylane stores normalized evidence and never receives bank credentials.
_Avoid_: Bank login, scraping, aggregator SDK

**Bank reference**:
The provider or bank's transaction reference identifier attached to a **Transaction** (for example SePay referenceCode/reference_number). It is used as the primary dedup key when normalized with bank/account context.
_Avoid_: Description, memo, internal row id

**Bank code alias**:
A normalized mapping from a bank name, short name, BIN, or provider gateway label to one canonical bank identity used for dedup and display.
_Avoid_: Free-form bank name match

**Connector**:
A user-authorized link between Tallylane and an external service or MCP server, used only within the scope the user approves.
_Avoid_: Bank connection, Automation, Import source

**Notification capture**:
An **Import source** that receives another app's notification text through a user-configured Shortcuts automation.
_Avoid_: Bank connection, reading notifications directly

**Pending capture**:
A forwarded notification kept as evidence while it awaits review or dismissal.
_Avoid_: Transaction draft, confirmed Transaction
