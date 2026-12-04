# Issue tracker: GitHub

Development work is specified and tracked in GitHub Issues for `xirothedev/tallylane`.
Use the `gh` CLI and specify `--repo xirothedev/tallylane` when needed to avoid selecting the wrong repository.
An in-app Task is a separate concept and does not automatically create a GitHub issue.

## Conventions

- Read an issue: `gh issue view <number> --repo xirothedev/tallylane --json number,title,body,labels,comments`
- Create an issue: `gh issue create --repo xirothedev/tallylane --title '<title>' --body-file <path>`
- For multiline content, write the exact content to a file and use `--body-file`.
- Each issue describes one outcome, acceptance criteria, and relevant sources.
- Record dependencies and parent/child relationships with GitHub features when supported. Otherwise, include explicit links in the issue body.
- When a skill requires publishing or fetching a ticket, use GitHub Issues in this repository.
- Before creating the first issue in a session, check the target by running `gh repo view --json nameWithOwner` from this repository.
- Use the labels in [triage-labels.md](triage-labels.md) to express triage status.

## Pull requests as a triage surface

PRs as a request surface: no.
