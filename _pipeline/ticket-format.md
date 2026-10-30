# Ticket format

One file per ticket at `plan/tickets/<ID>-<slug>.md`. IDs from the original plan are T01, T02, …
A later replan (`/plan amend`) never renumbers: it adds a group prefix and a subfolder, e.g.
`plan/tickets/s1/S1-1-<slug>.md`. An ID is never reused.

```markdown
## <ID> — <title>
Milestone: M<n> · Status: open | stub | in progress | done (<commit>) | blocked (<why>)
Depends on: <ID>, <ID> | none
Build: 2–4 lines of exactly what to make. Cite files and symbol names (functions, components, settings) when the code already exists — never line numbers, they are stale after one merge. Every "today the code does X" sentence must have been checked against the tree when written.
Acceptance:
- [ ] concrete, checkable outcome
- [ ] (device) outcome only a real phone can show — counts toward the milestone gate, not toward done
Not in this ticket: the adjacent things an implementer will be tempted to add
Test budget: the seam first (the public function/command/RPC the tests go through; prefer an existing one, ideally one per ticket), then the exact NEW cases at that seam, e.g. "through `decideCommand`: one happy path + the already-started refusal. No more." Plus the existing tests this ticket is expected to update because they assert the behavior being changed, e.g. "update the 3 command-name cases in app.test.ts". Existing tests not named here are untouchable.
Escape hatch: (optional) the condition under which the implementer must STOP instead of working around, e.g. "if the library cannot round-trip the fixture HTML"
Effort: (optional) xhigh — tells /build to raise the implementer's reasoning effort for this ticket
Revised: (optional) <date> — one line on what changed, pointing at the plan/CORRECTIONS.md row
```

## Drift

There is no field for the commit a ticket was written against. `~/.claude/skills/_pipeline/ticket-drift.sh <ID>` derives it from the last `plan:` (or `docs(plan):`) commit that touched the ticket file, then checks every backticked cite and every `Depends on` ticket against the current tree. Two consequences: plan edits always land in `plan:` commits, and every file, symbol or setting a ticket names goes in backticks, because an unbackticked name is invisible to the check. `Depends on` is parsed for ticket IDs up to the first full stop, so extra prose goes after one.

## Stubs

A ticket beyond the next milestone is a **stub**: title, `Status: stub`, Depends on, and 2–3 lines of intent. No Build, Acceptance, fences or budget — those are written by `/plan amend` when the ticket comes up, against the code as it is then. /build refuses a stub.

## What "done" means

A ticket is done only when every acceptance box is either
- `[x]` followed by what was actually observed, or
- left `[ ]` and explicitly marked `→ M<n> gate` because only the user on a real device can check it.

An unchecked box that names no gate means the ticket is NOT done. The Status line records the
commit hash. Screenshots and code reading never check a `(device)` box.

## Why the fences exist

"Not in this ticket" and "Test budget" are mandatory on every ticket. They keep the implementer
from turning a 5-line change into a 500-line change with 2000 lines of tests. "Escape hatch"
turns "I'll just work around it" into a decision made by the user, not the model. Small deviations (how the ticket meets its acceptance) are approved inline in /build and recorded in CORRECTIONS.md; changes to what the ticket builds go through `/plan amend`.
