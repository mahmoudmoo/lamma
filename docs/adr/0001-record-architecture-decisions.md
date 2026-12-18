# 0001. Record architecture decisions

Status: Accepted

## Context

Lamma is built by one engineer across many small issues, often with an AI agent doing the
implementation. Decisions that shape the code (hosting, realtime transport, fairness scheme, data
model) need to survive beyond the conversation or PR in which they were made, so later work does not
undo them by accident. Engineering Standards §2 also says the stack may not change without an ADR.

## Decision

- We keep Architecture Decision Records in `docs/adr/`, one Markdown file per decision, numbered
  `NNNN-short-title.md`, in the format of this file: **Status**, **Context**, **Decision**,
  **Consequences**.
- An ADR is written in the same PR as the change it describes. Accepted ADRs are not edited later;
  a new ADR supersedes an old one and the old one's status becomes `Superseded by NNNN`.
- Lamma reuses the foundations of its sister project Mawid (`mahmoudmoo/mawid`) — root tooling, the
  shared ESLint/tsconfig/Prettier presets and the API's config validation, logging, error envelope
  and health module — adapted, not reinvented (LAM-42).

## Consequences

- Reviewers and future contributors can see why the code is the way it is.
- Changing the stack has a visible cost: an ADR and a review.
