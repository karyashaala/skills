---
name: architect
description: Stage 2 of the app pipeline — read plan/00-brief.md and write numbered architecture decision records to plan/01-architecture.md. Use after /shape on a real project or serious product; toys skip it.
disable-model-invocation: true
---

Read `plan/00-brief.md` (if it's missing, tell the user to run /shape first and stop). Produce `plan/01-architecture.md` — numbered decision records D1, D2, … that /plan will build milestones from.

## Two kinds of decisions

Go through the standard menu below and decide honestly for each: is this **genuinely open** for THIS app, or does it have a **boring default**?

- **Boring default** → write the one-line record yourself (e.g. "D5 — Hosting: Vercel, because the user already deploys there"). Choose boring technology: the well-worn option the user already knows beats the exciting one for an MVP. Do NOT interview the user about these — just show the list at the end so they can veto.
- **Genuinely open** (usually only 2–3 per app) → interview, **one decision at a time**: frame in plain English what is being decided and why it matters for this app, give concrete options with trade-offs, recommend one with reasoning. When the options differ on several trade-offs, also show them as a decision card with the `explainer` skill. Use AskUserQuestion when available. The user decides.

Standard menu (adapt to the brief, don't force it): where data lives · how users sign in (or whether v1 needs accounts at all) · client/server split (static site, server-rendered, API + client) · hosting and deployment · external services/APIs · anything the brief makes unusual.

**Verify library claims before recording them.** If a decision rests on "library X supports Y", check X's current docs or package contents rather than assuming — an unverified assumption here becomes an escape-hatch stop in /build later.

## Decision record format — write to plan/01-architecture.md

```markdown
## D<n> — <the question, in plain words>
Options considered: A / B / C
Decision: <what was chosen>
Why: 1–3 lines, in words the user will still understand in six months
Revisit when: <the concrete signal that means this should be rethought>
```

"Revisit when" is mandatory on every record. Decisions aren't forever — writing down the tripwire ("you need two devices seeing the same data") stops future sessions from re-litigating settled choices and tells everyone when re-litigating is correct.

## Afterwards

Summarize all decisions in plain English — boring defaults included — and point the user to `/plan`. Do not start writing milestones or code in this session.
