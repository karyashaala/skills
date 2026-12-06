---
name: plan
description: Stage 3 of the app pipeline — turn the brief (and architecture, if any) into milestones with user-performed gates and one-file-per-ticket tickets, reviewed by a Codex critic reading as the implementer. Pass `amend` to replan mid-project from CORRECTIONS.md, FEEDBACK.md, and the git log without renumbering existing tickets.
disable-model-invocation: true
---

Read first: `~/.claude/skills/_pipeline/ticket-format.md` (the ticket template and the definition of "done") and `~/.claude/skills/_pipeline/workers.md` (how to dispatch the plan-critic).

Two modes:
- **fresh** (default) — no `plan/02-milestones.md` exists yet. Steps 1–5.
- **amend** (argument `amend`) — the project is underway and reality has diverged. Step A first, then Steps 1–5 in amend form.

Read `plan/00-brief.md` and `plan/01-architecture.md`. If the brief is missing, tell the user to run /shape and stop. For a **toy**-size brief the architecture file may legitimately not exist — proceed, and keep the whole plan to 3–6 tickets.

## Step A — amend only: read reality before touching the plan

1. Read `plan/INDEX.md`, `plan/CORRECTIONS.md`, `plan/FEEDBACK.md` (whichever exist), every ticket's Status line, and `git log --oneline` since the last commit whose message starts with `plan:`. Then run `~/.claude/skills/_pipeline/ticket-drift.sh all`: per open, in-progress and blocked ticket it lists every cite that is missing from the tree or touched since the ticket's base commit, and every dependency that is not in this tree. That output, not memory, is what "drifted" means in the next step.
2. Write a 5–10 line summary for the user: what was planned, what shipped, what drifted, what feedback is waiting. Confirm it before planning anything.
3. Any decision the replan needs (drop a feature? change an architecture record? reorder milestones?) is asked one at a time, in plain English, with options, trade-offs, and a recommendation. When the options differ on several trade-offs, also show them as a decision card with the `explainer` skill. Architecture changes get a new D-record in `plan/01-architecture.md` with the old one marked `Superseded by D<n>` — never deleted.

Amend rules:
- **Never edit a done ticket.** Never renumber. New work gets a new group prefix and subfolder (see ticket-format.md), e.g. `S1-1` under `plan/tickets/s1/`.
- An open ticket that changes gets a `Revised:` line and a row in `plan/CORRECTIONS.md`.
- Before touching an open ticket's text, run `ticket-drift.sh <ID>`. If any cite is `touched` or `MISSING`, re-verify every code claim in the ticket (Step 2 rules) — do not just patch the one line the correction mentions.
- A `/build` inline deviation (see the build skill, Step 1) is already recorded in CORRECTIONS and needs no amend. Only open a `/plan amend` for decisions that change what a ticket builds, a D-record, or a gate.
- Milestones for the new work are appended to `plan/02-milestones.md` under a dated heading; existing milestones stay as written, with a one-line note if their scope moved.
- FEEDBACK.md items the replan addresses are moved under a `## Addressed` heading with the ticket ID, not deleted.
- Finish with one commit: `plan: <what changed>`. The `plan:` prefix is how `ticket-drift.sh` finds a ticket's base commit, so plan edits never land under another prefix.

## Step 1 — milestones → plan/02-milestones.md

Break the MVP into milestones M1, M2, …, each finishable in a few /build sessions. Every milestone gets a **gate**: a pass/fail check the user performs by **using the app**, never by reading code — e.g. "M1 gate: I can sign up, close the browser, reopen it, and log back in." The user is the gate-keeper; only write gates they can actually perform themselves. `(device)` acceptance items in tickets roll up into these gates.

## Step 2 — tickets → one file per ticket

Follow `ticket-format.md` exactly. Number tickets across the whole plan, grouped under milestones. A ticket is one /build session of work. "Not in this ticket" and "Test budget" are mandatory on every ticket; add "Escape hatch" whenever the ticket depends on a library or service doing something you have not verified; add `Effort: xhigh` for tickets touching sync, concurrency, migrations, or auth.

**Show the breakdown before writing any ticket.** Present a numbered list — title, blocked by, what it delivers end to end — with no Build/Acceptance detail yet, and ask the user in plain English: does the granularity feel right (too coarse / too fine), should any be merged or split, are the blockers real? Iterate until they approve. Only then write the ticket files. This is the moment the user can say "that's too many" without having to read fifteen tickets.

**Slice vertically where the shape allows.** A ticket should cut one narrow but complete path through the layers it touches (contract → server → one client), so it is demoable on its own. In this repo "one client" is the natural cut: server + web in one ticket, mobile in a sibling ticket that depends on it. Avoid a ticket that is only a layer ("the contract field") with nothing a user can see.

**Wide refactors get expand–contract, not feature tickets.** A wide refactor is one mechanical change whose blast radius fans across the whole tree (a rename, a retyped shared symbol) so no single edit can land green. Sequence it as three kinds of ticket: **expand** (add the new form beside the old; nothing breaks), **migrate** in batches sized by package or directory (each its own ticket, blocked by expand, green on its own because the old form still exists), **contract** (delete the old form, blocked by every migrate batch). The rebrand track is the reference case: RB05–RB15 tried to be feature tickets and nine were thrown away unbuilt; RN03's package rename broke 140 Effect service keys because the old name vanished in the same commit the new one appeared.

**Detail only what builds next.** Write full tickets (Build, Acceptance, fences, budget) only for the next milestone. Every later ticket is a stub: title, Depends on, and a 2–3 line intent. The test for stub vs ticket is whether you can state the question precisely *now*, not whether you can answer it now — if the question is still foggy, do not pre-slice the fog into ticket-sized pieces. Stubs are filled in by a later `/plan amend`, against the code as it is then. A detailed ticket that sits for two weeks in a codebase that merges upstream weekly is wrong by the time it is built.

**Verify before you promise — against the code, not memory.** Every ticket sentence of the form "today the code does X", "function F exists", "the UI shows Y" is a claim. Open the tree and confirm each one while writing the ticket. Same for libraries: if a ticket says "library X does Y", check it now (docs, package contents, a quick script). Eleven of thirty corrections in one month were tickets asserting code facts nobody checked (T11's nonexistent effect and button, CH5's preview search that never existed, CH10's `messages: []` read model and phantom toast).

**Cite symbols, never line numbers, always in backticks.** `resolveComposerRuntimeMode` in `use-thread-composer-state.ts` survives a merge; `:4712` survives an afternoon. `ticket-drift.sh` checks every backticked name against the tree at build time, and an unbackticked name is invisible to it. There is no "written against" field to fill in: the script takes the base from the `plan:` commit that lands the ticket.

**Run every acceptance command once, now.** If an acceptance line contains a command (`git grep …`, `vp test …`, a curl), run it at planning time on this machine and record the current output in the ticket ("today: 14 hits"). If it must return empty or zero after the ticket, confirm the fences allow reaching that — an acceptance that needs a fenced file to change is a contradiction, and the implementer will stop on it. Do not write `\b` in `git grep -E`; it is not a word boundary on macOS Git (this bit RB03, RB04 and RB05).

**Test budget names the seam, then the count.** A seam is the public doorway a caller actually uses — the function, command, or RPC — and it is where the test goes. Prefer an existing seam; the ideal number per ticket is one; name it ("tests go through `decideCommand` with a `thread.chat-sub-mode.set` command"). Then the new cases to write at that seam. Existing tests at the same seam that assert the behavior this ticket changes are updated as part of the ticket and named ("update the 3 cases in `app.test.ts` that assert the old command name"). A budget that forbids touching them makes a rename or refactor unbuildable. A budget that is only a count tells the implementer nothing about where.

**Do not design algorithms in prose.** If a ticket needs a matching rule, an ordering, a parser — write the smallest runnable check (a script in /tmp, a one-off node -e) and confirm it against real inputs before the ticket prescribes it. RB02's allowlist rule and RN01's "most-specific first" were both specified untested and both wrong.

## Step 3 — implementer review (cheap, adversarial)

Dispatch the **plan-critic** role (workers.md) with this prompt:

> Read plan/00-brief.md, plan/01-architecture.md (if present), plan/02-milestones.md, and every file in plan/tickets/ that is `open` (skip stubs and done tickets). You are about to implement this plan ticket by ticket. Do two passes. **Pass 1 — check the tickets against the code, not against each other:** for every file, function, component, setting, or "today the code does X" claim a ticket makes, open the tree and confirm it (grep for the symbol, read the function). A claim you cannot confirm is a finding. For every acceptance line that names a command, run it and report what it prints today. For every acceptance line, check that it can be met without touching anything in that ticket's "Not in this ticket" list — if not, that is a contradiction finding. **Pass 2 — read as the implementer:** list anything ambiguous, missing, contradictory, or that you would be tempted to work around. Do not implement anything. End with: `VERDICT: ready | not ready` and `FINDINGS:` one line per item as `- [F<n>] <ticket or file> | <what is wrong> | <confirmed against code: yes/no> | <what you would do instead>`.

If the critic fails entirely, say so plainly and continue — never silently skip.

Judge each finding yourself: real → fix the plan docs; noise → note in one line why it's wrong. The question this review answers is not "is the plan smart?" but "will the implementer misread it, and is what it says about the code true?". A critic that only read the plan files passed eleven false code claims in one month.

## Step 4 — plan/INDEX.md and AGENTS.md

Write `plan/INDEX.md`, the authority table every future session reads first. In amend mode, update the existing file rather than rewriting it.

```markdown
# Plan Index — read this first

| Topic | Live document |
|---|---|
| Product idea & scope | plan/00-brief.md |
| Architecture decisions | plan/01-architecture.md |
| Milestones & gates | plan/02-milestones.md |
| Tickets | plan/tickets/ |
| Plan vs reality | plan/CORRECTIONS.md (created on first use) |
| User feedback backlog | plan/FEEDBACK.md (created on first use) |
| Ticket ledger | plan/LOG.md (written by /build) |
| Design spec | <path, only if the project has one — /build runs its visual step when this row exists> |

## Rules
1. One live doc per topic. If two docs conflict, the Live one in this table wins.
2. **Shipped code beats any plan doc.** Plans do not inventory code; check git log and the tree.
3. When reality diverges from a plan, add a row to plan/CORRECTIONS.md (date · what the plan said · what the code does · why). Never silently edit history or pretend a doc is still true.
4. Plan changes happen in `/plan amend`, never mid-implementation.
```

Then `AGENTS.md` at the repo root. If the file already contains a `## Plan discipline` heading, replace that section only; otherwise append it. Never clobber other content.

```markdown
## Plan discipline
- Read plan/INDEX.md before any work.
- Implement only the ticket you were given. Respect its "Not in this ticket" and "Test budget" lines exactly.
- If a ticket can't be done as written, or its Escape hatch condition is met, STOP and report exactly what's wrong and the smallest change that would unblock it. Do not work around it silently. The orchestrator will ask the user; a small approved deviation is recorded in plan/CORRECTIONS.md, anything larger goes to a separate planning session.
```

## Step 5 — afterwards

Finish with one commit: `plan: <what was planned>` — same rule as amend, the prefix is `ticket-drift.sh`'s anchor. Then tell the user, in plain English: which ticket to run first, that implementation happens via `/build <ID>` (an implementer agent writes the code; the orchestrator routes and judges), and — if the brief says serious product — that reviews should run `thorough`. Do not start implementing.
