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

### Spending and forecasts

**Actual spending**:
The total of sufficiently established **Expense** amounts recorded for a period, including those without a specific **Category**.
_Avoid_: Total outflow

**Remaining spending estimate**:
Expected **Expense** amounts from the time of viewing to the end of the period that are not yet included in **Actual spending**.
_Avoid_: Full-month forecast

**Monthly spending forecast**:
The month's **Actual spending** plus the **Remaining spending estimate** through the end of the month, with each amount counted once.
_Avoid_: Projected balance, remaining amount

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

**Automation run**:
A specific execution of an **Automation**, with a result or a reason it has not completed.
_Avoid_: Automation, treating successful dispatch as completion

**Task**:
A one-time piece of work the user wants to track until completion.
_Avoid_: Automation, software development issue

**Suggested task**:
A proposal for a **Task** that the user has not yet accepted into their to-do list.
_Avoid_: Accepted Task

**Inbox**:
A collection of **Inbox item** entries proactively sent by the agent for the user to review or act on.
_Avoid_: System notifications, chat

**Inbox item**:
Proactive information about a finding, proposal, or result, with supporting evidence and relevant actions.
_Avoid_: Chat message, self-activating automation

**Citation**:
A reference to data or documents that support an observation, proposal, or result.
_Avoid_: Unverifiable source link

**General conversation**:
A Chat conversation that is not tied to one specific **Task**, **Automation**, or **Inbox item**.
_Avoid_: Contextual conversation

**Contextual conversation**:
A Chat conversation associated with a specific **Task**, **Automation**, or **Inbox item** and kept separate from other conversations.
_Avoid_: General conversation

### Connections to other apps

**Shortcut setup test**:
A user-initiated test of a Shortcuts-to-Tallylane connection whose result reports the observed test, not a guarantee of future execution.
_Avoid_: Proof that an automation will always run

**Payment handoff**:
A user-initiated transfer of payment information to a supported financial app where the user reviews and authorizes any payment.
_Avoid_: Tallylane payment, automatic money transfer

**Bank connection**:
A direct data link to a **Spending account** provided through an official bank API or a licensed aggregator.
_Avoid_: Notification capture, Shortcuts import

**Notification capture**:
An **Import source** that receives another app's notification text through a user-configured Shortcuts automation.
_Avoid_: Bank connection, reading notifications directly
