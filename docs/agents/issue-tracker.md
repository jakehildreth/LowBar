# Issue tracker: GitHub

Issues and specs for this repo live as GitHub issues in jakehildreth/LowBar. Use the `gh` CLI for all operations.

## Conventions

- Create: `gh issue create --title "..." --body "..."`.
- Read: `gh issue view <number> --json number,title,body,labels,comments`.
- List: use `gh issue list` with the required label and state filters.
- Sub-issues: use `gh issue create --parent <parent>` or the repository sub-issues REST endpoint on older `gh` versions. If unavailable, put `Part of #<parent>` in the child body.
- Blocking: use GitHub native issue dependencies with `gh issue create --blocked-by <n>` or the dependencies REST endpoint. If unavailable, put `Blocked by: #<n>` in the child body.
- Comment: `gh issue comment <number> --body "..."`.
- Labels: `gh issue edit <number> --add-label "..."` or `--remove-label "..."`.
- Close: comment with the explanation, then run `gh issue close <number>`.

Infer the repository from the Git remote. File issues only into jakehildreth/LowBar.

**PRs as a request surface: no.**

## Publishing

When a skill says to publish to the issue tracker, create a GitHub issue. When it says to fetch a ticket, read that issue.

## Wayfinding operations

- Map: one issue labelled `wayfinder:map` containing Notes, Decisions so far, and Fog.
- Tickets: child issues labelled `wayfinder:research`, `wayfinder:prototype`, `wayfinder:grilling`, or `wayfinder:task`.
- Claim: assign the ticket to the driving developer.
- Resolve: comment with the answer, close the ticket, and link the decision from the map.
