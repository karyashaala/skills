---
name: shape
description: Stage 1 of the app pipeline — turn a raw app idea into a one-page brief at plan/00-brief.md by interviewing the user one plain-English question at a time. Use when the user has an idea and no plan/ folder yet.
disable-model-invocation: true
---

Turn a raw app idea into a one-page brief at `plan/00-brief.md`. The brief is the handoff artifact for every later stage (/architect, /plan, /build) — the quality bar is: a different model, in a fresh session, could pick it up with zero questions.

## How to interview

- **One question at a time.** Never stack questions.
- **Plain English.** Strip jargon; say what is being decided and why it matters for THIS idea.
- **Concrete options with trade-offs, and recommend one with reasoning.** The user is learning how pros think — the recommendation and its "why" are the lesson. When the options differ on several trade-offs, also show them as a decision card with the `explainer` skill.
- Use the AskUserQuestion tool when available; otherwise ask in prose.

**First question, always: project size.**

- **Toy** — a weekend experiment or learning exercise. → Brief only; afterwards tell the user to skip /architect and run /plan directly (it will make a light 3–6 ticket plan).
- **Real project** — something the user will use for months. → Full pipeline.
- **Serious product** — other people will depend on it. → Full pipeline; reviews later run at the `thorough` level.

Record the size in the brief header.

Then keep interviewing until you could state the idea back and the user would have nothing to correct. Cover at minimum: the problem, who exactly it's for, what's in the MVP, what's explicitly out, and how they'll know it worked. Push back bluntly on scope — for every feature the user names, ask whether v1 dies without it. If it doesn't, it goes in NOT-building.

**Stopping rule:** when you can no longer be surprised, state the idea back in 3–4 sentences. If the user corrects anything, keep going; if not, write the brief.

## The brief — write to plan/00-brief.md

```markdown
# Brief — <app name>

Size: toy | real project | serious product · Date: <today>

## Problem
2–3 sentences. What hurts, and for whom. No solution talk here.

## The one user
A concrete person ("me, tracking my gym sessions"), never a demographic.

## MVP — building
- Feature — one line of what "done" looks like

## NOT building in v1
- Feature — one line on why it's deferred

## Success check
How the user will know in ~2 weeks whether this was worth building.
```

The NOT-building list is the most valuable section — scope is defined by what you refuse. Future "should it also…?" debates get settled by pointing at it. When the brief is later revised, add a `Revised: <date> — <what>` line to the header rather than rewriting history.

## Afterwards

Tell the user the next stage: `/architect` (or `/plan` directly for a toy). Do not start architecture or implementation in this session.
