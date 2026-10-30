# Worker report format

Every worker ends its final message with exactly this block and nothing after it. For a
child thread this block IS the final message, which is what `task_status` returns as `summary`
(Backend B) or `subthread_await` returned (Backend A).

```
VERDICT: pass | fail
FINDINGS (max 10, most severe first; empty if none):
- [F1] <file>:<line> | blocker|bug|nit | <claim, max 2 sentences> | evidence: <concrete input/state that misbehaves, or the exact fence/criterion violated>
CHECKS: one line per criterion in the brief — "<id> → pass" or "<id> → fail (F<n>)"
SCORE: <n>/10 — reviewers only; one sentence on what holds it back
```

Severity:
- **blocker** — a fence violation ("Not in this ticket" touched), a deleted or weakened test,
  test-budget drift, or anything that can lose data.
- **bug** — concrete misbehavior on a real input or state.
- **nit** — style, naming, cosmetic. Never blocks.

Rules for workers: no prose walkthroughs, no code quotes longer than 3 lines, no restating the
diff. A criterion id (G3, Q2, V1) on every CHECKS line.

Rule for the orchestrator: if a worker returns a wall of text, extract the verdict and findings;
do not re-read the code to compensate.

## Fixer format (multi-review step 4) — one line per finding, then the standard block

```
[R1-3] fixed: <what changed, one sentence> | tests: <targeted command run and its result>
[R1-4] disagree: <evidence — a file:line that handles the case, a test that covers it, or a command and its output>
[R1-5] declined: <the brief item or fence it falls outside of>
```

"I think it's fine" is not evidence. A fixer never agrees just to end the review and never
disagrees to avoid work.

## Re-check format (multi-review step 5) — reviewers in round 2 and later

```
[R1-3] resolved | still open: <reason, naming what you checked>
NEW FINDINGS (changed code only; same line format as FINDINGS above, ids F1…):
SCORE: <n>/10 — one sentence on what holds it back
```

A `disagree` reply is `resolved` only after the reviewer checked its evidence against the code.
